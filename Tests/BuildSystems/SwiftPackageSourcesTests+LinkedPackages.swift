@testable import muterCore
import XCTest

/// Local packages in the project that it reaches through a symbolic link.
extension SwiftPackageSourcesTests {
    // SwiftPM looks for the Base that the linked Core names beside the link, however the manifest writes its path, but
    // describes Core as if it named one beside the folder the link points to, where there may be none.
    func test_whatALinkedPackageNames_isDescribedFromTheLink() async throws {
        let swiftPath = "/usr/bin/swift"
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: swiftPath), "no \(swiftPath)")
        let root = try makeTemporaryDirectory().canonicalPath
        try makePackage(
            in: root,
            manifest: manifest("App", naming: [#""Packages/Core""#: "Core"], tests: true),
            files: ["Sources/App/App.swift", "Tests/AppTests/AppTests.swift"]
        )
        let core = root + "/Vendor/deep/Core"
        try makeFiles(["Sources/Core/Core.swift"], in: core)
        try makePackage(in: root + "/Packages/Base", manifest: manifest("Base"), files: ["Sources/Base/Base.swift"])
        try FileManager.default.createSymbolicLink(
            atPath: root + "/Packages/Core",
            withDestinationPath: "../Vendor/deep/Core"
        )

        for path in [#""../Base""#, #"above + "/Base""#, "\"\(root)/Packages/Base\""] {
            try manifest("Core", naming: [path: "Base"])
                .write(toFile: core + "/Package.swift", atomically: true, encoding: .utf8)

            let files = await SwiftPackageSources.files(
                inProjectAt: root,
                testedBy: MuterConfiguration(executable: swiftPath, arguments: ["test"])
            ) { MuterProcessFactory.makeProcess() }

            XCTAssertEqual(files, .success([
                "Packages/Base/Sources/Base/Base.swift",
                "Sources/App/App.swift",
                "Vendor/deep/Core/Sources/Core/Core.swift",
            ]), path)
        }
    }

    // Each link has neighbours of its own, so what a package names is looked for from both, though it is described, and
    // its files are listed, once. A circle through a link, each time round which is a new path, ends.
    func test_aPackageReachedByTwoLinks_isFollowedFromEach_butDescribedOnce() async throws {
        let root = try makeTemporaryDirectory().canonicalPath
        for folder in ["shared/Core", "one/Base", "two/Base"] {
            try makePackage(in: "\(root)/\(folder)", manifest: "", files: [])
        }
        // No package is at `../Unused` from either link, as a build can go without one that no target uses.
        try #"[.package(path: "../Base"), .package(path: "../Unused")]"#
            .write(toFile: root + "/shared/Core/Package.swift", atomically: true, encoding: .utf8)
        for folder in ["one", "two"] {
            try FileManager.default.createSymbolicLink(
                atPath: "\(root)/\(folder)/Core",
                withDestinationPath: "../shared/Core"
            )
        }
        try FileManager.default.createSymbolicLink(atPath: root + "/two/Base/up", withDestinationPath: "../..")
        let library = { (name: String) in [self.target("library", path: "Sources", sources: ["\(name).swift"])] }
        describing(
            [
                root: library("App"), root + "/shared/Core": library("Core"), root + "/one/Base": library("Base"),
                root + "/two/Base": library("Base"),
            ],
            dependencies: [
                root: [root + "/one/Core", root + "/two/Core"],
                root + "/shared/Core": [root + "/shared/Base", root + "/shared/Unused"],
                root + "/two/Base": [root + "/two/Base/up/two/Core"],
            ]
        )

        let result = await files(in: root)

        XCTAssertEqual(result, .success([
            "Sources/App.swift", "one/Base/Sources/Base.swift", "shared/Core/Sources/Core.swift",
            "two/Base/Sources/Base.swift",
        ]))
        XCTAssertEqual(process.commandsRun.compactMap { $0.dropFirst(3).first }.sorted(), [
            root, root + "/one/Base", root + "/shared/Core", root + "/two/Base",
        ])
    }

    /// The manifest of the package `name`, with a library of that name, which uses the products named, each of the
    /// local package at the path that is its key, as Swift code.
    private func manifest(_ name: String, naming dependencies: [String: String] = [:], tests: Bool = false) -> String {
        let packages = dependencies.map { ".package(path: \($0.key))" }.joined(separator: ", ")
        let products = dependencies.values.map { #".product(name: "\#($0)", package: "\#($0)")"# }
            .joined(separator: ", ")
        let testTarget = tests ? #", .testTarget(name: "\#(name)Tests", dependencies: ["\#(name)"])"# : ""
        return """
        // swift-tools-version:5.9
        import PackageDescription

        let above = ".."
        let package = Package(
            name: "\(name)",
            products: [.library(name: "\(name)", targets: ["\(name)"])],
            dependencies: [\(packages)],
            targets: [.target(name: "\(name)", dependencies: [\(products)])\(testTarget)]
        )
        """
    }
}
