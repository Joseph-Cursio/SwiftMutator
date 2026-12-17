@testable import muterCore
import XCTest

extension SwiftPackageSourcesTests {
    // Asked with the test command's swift and the options describe needs too. Its `.build` goes to a temporary folder,
    // as the package may be outside the project. A package from a repository isn't a local one.
    func test_localPackagesInUse_areThoseDescribeGives() async throws {
        arguments = ["test", "--disable-sandbox", "--parallel"]
        process.environment = [:]
        describing(["/Core": []], dependencies: ["/Core": ["/Base", nil]])

        let used = await localPackagesInUse(in: "/Core")

        XCTAssertEqual(used, ["/Base"])
        let command = try XCTUnwrap(process.commandsRun.first)
        XCTAssertEqual(process.commandsRun.count, 1)
        XCTAssertEqual(Array(command.prefix(5)), [swift, "package", "--package-path", "/Core", "--scratch-path"])
        XCTAssertEqual(
            Array(command.dropFirst(6)),
            ["--manifest-cache", "none", "--disable-sandbox", "describe", "--type", "json"]
        )
        // The tests' build has it too, and a manifest can read it.
        XCTAssertEqual(process.environment?[isMuterRunningKey], isMuterRunningValue)
        XCTAssertEqual(process.currentDirectoryURL?.path, "/project", "where the tests run")
        let temporaryFolder = FileManager.default.temporaryDirectory.path
        XCTAssertTrue(command[5].hasPrefix(temporaryFolder), command[5])
    }

    // Nil, not none: what the manifest's text names then counts.
    func test_localPackagesInUse_areUnknown_whenDescribeFails_orTheTestCommandIsntThisSwift() async {
        describing([:])
        let failed = await localPackagesInUse(in: "/Core")
        XCTAssertNil(failed)
        XCTAssertEqual(process.commandsRun.count, 1)

        let withXcodebuild = await SwiftPackageSources.localPackagesInUse(
            buildingIn: URL(fileURLWithPath: "/project"),
            testedBy: MuterConfiguration(executable: "/usr/bin/xcodebuild", arguments: ["test"])
        ) { [process] in process }(URL(fileURLWithPath: "/Core"))
        XCTAssertNil(withXcodebuild)
        XCTAssertEqual(process.commandsRun.count, 1, "xcodebuild was asked to describe a package")

        for option in [["--toolchain", "/other.xctoolchain"], ["--toolchain=/other.xctoolchain"]] {
            arguments = ["test"] + option
            let withAnotherToolchain = await localPackagesInUse(in: "/Core")
            XCTAssertNil(withAnotherToolchain, "\(option)")
        }
        XCTAssertEqual(process.commandsRun.count, 1, "the default toolchain was asked to describe a package")
    }

    // SwiftPM's own answer for a package on disk: a dependency in a branch that isn't taken, and one in a manifest for
    // an older Swift, aren't in use. One named through a link, which SwiftPM doesn't resolve, is given by where it is.
    // Asking leaves nothing in the package, nor in the temporary folder.
    func test_localPackagesInUse_ofARealPackage() async throws {
        let swiftPath = "/usr/bin/swift"
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: swiftPath), "no \(swiftPath)")
        let directory = try makeTemporaryDirectory()
        let manifest = { (tools: String, dependencies: String) in
            """
            // swift-tools-version:\(tools)
            import PackageDescription

            let package = Package(name: "App", targets: [.target(name: "App")])
            \(dependencies)
            """
        }
        try makePackage(in: directory + "/App", manifest: manifest("5.9", """
        package.dependencies += [.package(path: "../Link")]
        if Context.environment["SWIFTMUTATOR_TESTS_NEVER_SET_THIS"] != nil {
            package.dependencies += [.package(path: "../Unused")]
        }
        """), files: ["Sources/App/App.swift"])
        try manifest("5.5", #"package.dependencies += [.package(path: "../Older")]"#)
            .write(toFile: directory + "/App/Package@swift-5.5.swift", atomically: true, encoding: .utf8)
        let before = try FileManager.default.contentsOfDirectory(atPath: directory + "/App").sorted()

        try makeFiles(["Core/Package.swift"], in: directory)
        try FileManager.default.createSymbolicLink(atPath: directory + "/Link", withDestinationPath: "Core")
        let temporaryFolder = FileManager.default.temporaryDirectory.path
        let describeFolders = {
            try FileManager.default.contentsOfDirectory(atPath: temporaryFolder)
                .filter { $0.contains("muter-describe-") }
        }
        let foldersBefore = try describeFolders()
        let inUse = SwiftPackageSources.localPackagesInUse(
            buildingIn: URL(fileURLWithPath: directory + "/App"),
            testedBy: MuterConfiguration(executable: swiftPath, arguments: ["test"])
        ) { MuterProcessFactory.makeProcess() }

        let used = await inUse(URL(fileURLWithPath: directory + "/App"))
        XCTAssertEqual(used?.map(\.lastPathComponent), ["Core"])

        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory + "/App").sorted(), before)
        XCTAssertEqual(try Set(describeFolders()).subtracting(foldersBefore), [])
    }

    // `swift package edit --path` builds a folder in place of the dependency the manifest gives, which describe doesn't
    // know of, so it isn't asked. SwiftPM keeps that in the build folder, wherever the test command or package has it.
    func test_localPackagesInUse_areUnknown_whenADependencyIsInEditMode() async throws {
        let root = try makeTemporaryDirectory()
        describing(["/Core": []], dependencies: ["/Core": ["/Base"]])
        let state = { (name: String) in
            #"{"object": {"dependencies": [{"state": {"name": "\#(name)"}}]}, "version": 7}"#
        }
        let places = [
            (folder: ".build", arguments: ["test"]),
            (folder: "App/.build", arguments: ["test", "--package-path", "App"]),
            (folder: "out", arguments: ["test", "--scratch-path", "out"]),
            (folder: "out", arguments: ["test", "--build-path=\(root)/out"]),
        ]
        for place in places {
            arguments = place.arguments
            let folder = "\(root)/\(place.folder)"
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            let base: Set<FilePath> = ["/Base"]
            let expectations: [(text: String, used: Set<FilePath>?)] = [
                (state("edited"), nil), ("unreadable", nil), (state("sourceControlCheckout"), base),
            ]
            for (text, expected) in expectations {
                try text.write(toFile: folder + "/workspace-state.json", atomically: true, encoding: .utf8)
                let used = await localPackagesInUse(in: "/Core", buildingIn: root)
                XCTAssertEqual(used, expected, "\(place): \(text)")
            }
            try FileManager.default.removeItem(atPath: folder)
        }
    }

    private func localPackagesInUse(in folder: String, buildingIn root: String = "/project") async -> Set<FilePath>? {
        await SwiftPackageSources.localPackagesInUse(
            buildingIn: URL(fileURLWithPath: root),
            testedBy: MuterConfiguration(executable: swift, arguments: arguments)
        ) { [process] in process }(URL(fileURLWithPath: folder))
    }
}
