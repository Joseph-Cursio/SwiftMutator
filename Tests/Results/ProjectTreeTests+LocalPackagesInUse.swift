@testable import muterCore
import XCTest

extension ProjectTreeTests {
    // Asking SwiftPM which packages one uses takes seconds, so it isn't asked of one that names only packages already
    // known to be in use.
    func test_aPackageThatNamesOnlyPackagesInUse_isntAskedAbout() async throws {
        let root = project
        project = "\(root)/App"
        let names = (1...5).map { "Package\($0)" }
        let list = { (names: [String]) in "[\(names.map { ".package(path: \"../\($0)\")" }.joined(separator: ", "))]" }
        try write(["Package.swift": list(names)])
        for (index, name) in names.enumerated() {
            try write(["\(name)/Package.swift": list(Array(names[(index + 1)...].prefix(1)))], in: root)
        }
        let asked = Locked<[String]>([])
        let inUse = Set(names.map { "\(root)/\($0)".canonicalPath })

        let found = await LocalPackageDependencies.outside(
            projectURL,
            manifests: ["Package.swift"],
            readIn: projectURL
        ) { folder in
            asked.change { $0.append(folder.lastPathComponent) }
            return inUse
        }

        XCTAssertEqual(found.map(\.relativePath), names.map { "../\($0)" })
        XCTAssertEqual(asked.value, ["App"])
    }

    // A manifest's text doesn't say which of the packages it names are in effect, so each package that names one
    // outside the project is asked about, once for all its manifests. One it doesn't use is left out, with what that
    // one names. When a package can't tell, as Core can't here, all it names counts. An Xcode project has no branches,
    // so it isn't asked about, and nor is a package that names only what is in the project or isn't there.
    func test_localPackagesThatArentInUse_areLeftOut() async throws {
        let root = project
        project = "\(root)/App"
        try write([
            "Package.swift": """
            dependencies: [.package(path: "../Core"), .package(path: "Packages/Util")]
            if useLocal { dependencies += [.package(path: "../Unused")] }
            """,
            "Package@swift-5.9.swift": #"[.package(path: "../Core"), .package(path: "../Older")]"#,
            "Packages/Util/Package.swift": #".package(path: "../../../Gone")"#,
            "App.xcodeproj/project.pbxproj": "isa = XCLocalSwiftPackageReference; relativePath = ../Kit;",
        ])
        try write([
            "Core/Package.swift": #".package(path: "../Base")"#,
            "Base/Package.swift": "base",
            "Unused/Package.swift": #".package(path: "../UnusedToo")"#,
            "UnusedToo/Package.swift": "unused",
            "Older/Package.swift": "older",
            "Kit/Package.swift": "kit",
        ], in: root)
        let answers = [project.canonicalPath: Set(["\(root)/Core".canonicalPath])]
        let asked = Locked<[String]>([])

        let tree = await fingerprint(list: { _ in nil }, packagesInUse: { folder in
            asked.change { $0.append(folder.lastPathComponent) }
            return answers[folder.path.canonicalPath]
        })

        XCTAssertEqual(
            tree.files.keys.filter { $0.hasPrefix("../") }.sorted(),
            ["../Base/Package.swift", "../Core/Package.swift", "../Kit/Package.swift"]
        )
        XCTAssertEqual(asked.value, ["App", "Core"])
    }

    // SwiftPM doesn't resolve the links in a local package's path, so it is listed under that path, and the two are
    // compared with their links resolved.
    func test_aLocalPackageInUse_namedThroughALink_isKept() async throws {
        let root = project
        project = "\(root)/App"
        try write(["Package.swift": #".package(path: "../Link/Core")"#])
        try write(["Shared/Core/Package.swift": "core"], in: root)
        try FileManager.default.createSymbolicLink(atPath: "\(root)/Link", withDestinationPath: "Shared")
        let core = "\(root)/Shared/Core".canonicalPath

        let tree = await fingerprint(list: { _ in nil }, packagesInUse: { _ in [core] })

        XCTAssertEqual(tree.files.keys.sorted(), ["../Link/Core/Package.swift", "Package.swift"])
    }

    // SwiftPM describes what a package names relative to where a link to it points, and builds it relative to the link,
    // so a package reached through one isn't asked about, and all it names counts. A package that can't be told is
    // asked about once, too, for all its manifests.
    func test_aPackageReachedThroughALink_isntAskedAbout_andOneThatCantBeTold_isAskedOnce() async throws {
        let root = project
        project = "\(root)/App"
        try write([
            "Package.swift": #".package(path: "\#(root)/Link")"#,
            "Package@swift-5.9.swift": #".package(path: "../Kit")"#,
        ])
        try write([
            "Elsewhere/Core/Package.swift": #".package(path: "../Base")"#,
            "Base/Package.swift": "base",
            "Kit/Package.swift": "kit",
        ], in: root)
        try FileManager.default.createSymbolicLink(atPath: "\(root)/Link", withDestinationPath: "Elsewhere/Core")
        let asked = Locked<[String]>([])

        let tree = await fingerprint(list: { _ in nil }, packagesInUse: { folder in
            asked.change { $0.append(folder.lastPathComponent) }
            return nil
        })

        XCTAssertEqual(asked.value, ["App"])
        XCTAssertNotNil(tree.files["../Base/Package.swift"], "\(tree.files.keys.sorted())")
        XCTAssertNotNil(tree.files["../Kit/Package.swift"])
    }

    // A test plan's tests are built in its copy, with the manifests the plan was made with, whatever the project's say
    // now.
    func test_theManifestsOfTheCopy_areTheOnesRead() async throws {
        let root = project
        project = "\(root)/App"
        let copy = "\(root)/App_plan"
        try write(["Package.swift": "now without it"])
        try write(["Package.swift": #".package(path: "../Core")"#], in: copy)
        try write(["Core/Package.swift": "core"], in: root)

        let tree = await fingerprint(hashingIn: copy) { _ in ["Package.swift"] }

        XCTAssertEqual(tree.files.keys.sorted(), ["../Core/Package.swift", "Package.swift"])
    }

    // SwiftPM can build the tests with what a manifest gave before a file it looks for, or its repository, changed,
    // and describe would say what it gives now. One that only reads its environment is asked about, whatever a comment
    // says.
    func test_aManifestThatLooksAtFilesOrGit_isntAskedAbout() async throws {
        let root = project
        project = "\(root)/App"
        try write(["Core/Package.swift": "core"], in: root)
        let conditions = [
            #"!FileManager.default.fileExists(atPath: "Core.xcframework")"#: true,
            #"(try? String(contentsOfFile: "local.txt")) != nil"#: true,
            "Context.gitInformation?.currentTag == nil": true,
            #"fopen("local.txt", "r") != nil"#: true,
            #"Context.environment["USE_LOCAL_DEPS"] != nil"#: false,
            #"ProcessInfo.processInfo.environment["CI"] == nil"#: false,
        ]
        for (condition, counts) in conditions {
            let manifest = """
            // FileManager would find it.
            if \(condition) { dependencies += [.package(path: "../Core")] }
            """
            try write(["Package.swift": manifest])

            let tree = await fingerprint(list: { _ in nil }, packagesInUse: { _ in [] })

            XCTAssertEqual(tree.files["../Core/Package.swift"] != nil, counts, condition)
        }
    }

    // On a disk that ignores case, a manifest can name a package's folder in another case than its own. That isn't a
    // link, so the package is asked which packages it uses, as one named in its own case is, and is listed by its name
    // on disk; one in the project is left to the project's listing.
    func test_aPackageNamedInAnotherCase_isAskedAbout_andListedByItsNameOnDisk() async throws {
        let root = project
        project = "\(root)/App"
        try write([
            "Package.swift": #"[.package(path: "../core"), .package(path: "packages/util")]"#,
            "Packages/Util/Package.swift": #".package(path: "../../../CORE")"#,
        ])
        try write([
            "Core/Package.swift": #"[.package(path: "../base"), .package(path: "../Unused")]"#,
            "Base/Package.swift": "base",
            "Unused/Package.swift": "unused",
        ], in: root)
        try skipUnlessTheDiskIgnoresCase(at: project)
        let used = ["App": ["Core", "App/Packages/Util"], "Util": ["Core"], "Core": ["Base"]]
            .mapValues { Set($0.map { "\(root)/\($0)".canonicalPath }) }
        let asked = Locked<[String]>([])

        let tree = await fingerprint(list: { _ in nil }, packagesInUse: { folder in
            asked.change { $0.append(folder.lastPathComponent) }
            return used[folder.lastPathComponent]
        })

        XCTAssertEqual(
            tree.files.keys.filter { $0.hasPrefix("../") }.sorted(),
            ["../Base/Package.swift", "../Core/Package.swift"]
        )
        XCTAssertTrue(asked.value.contains("Core"), "\(asked.value)")
    }
}
