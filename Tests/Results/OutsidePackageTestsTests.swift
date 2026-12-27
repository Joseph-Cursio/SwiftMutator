import Foundation
@testable import muterCore
import TestingExtensions
import XCTest

/// Real folders: which files are a package's own tests depends on its manifest, its folders and the links to them.
final class OutsidePackageTestsTests: MuterTestCase {
    static let core = #"[.target(name: "Core"), .testTarget(name: "CoreTests")]"#
    var project = ""

    override func setUpWithError() throws {
        try super.setUpWithError()
        project = try makeTemporaryDirectory() + "/project"
        try FileManager.default.createDirectory(atPath: project, withIntermediateDirectories: true)
    }

    func test_aPackagesOwnTests_areTheFilesOfItsTestTargets() throws {
        try write([
            "../Core/Package.swift": """
            [.target(name: "Core"), .testTarget(name: "CoreTests"), .testTarget(name: "Specs", path: "Checks")]
            """,
            "../Core/Checks/Specs.swift": "",
            "../Core/Sources/Core/Core.swift": "",
            "../Core/Sources/Core/CoreTests.swift": "",
            "../Core/Tests/CoreTests/CoreTests.swift": "",
            "../Core/Tests/CoreTests/Fixtures/input.json": "",
            "Tests/AppTests/AppTests.swift": "",
        ])

        XCTAssertEqual(try ownTests(), [
            "../Core/Checks/Specs.swift",
            "../Core/Tests/CoreTests/CoreTests.swift",
            "../Core/Tests/CoreTests/Fixtures/input.json",
        ])
    }

    // A manifest's one test target can have its files in the test folder itself.
    func test_theOnlyTestTarget_canHaveTheWholeTestFolder_butNotOneOfSeveral() throws {
        try write([
            "../One/Package.swift": Self.core,
            "../One/Sources/Core/Core.swift": "",
            "../One/Tests/CoreTests.swift": "",
            // It has no folder for `OldTests`, and the header is no test target's.
            "../Two/Package.swift": """
            [.target(name: "Core"), .testTarget(name: "CoreTests"), .testTarget(name: "OldTests")]
            """,
            "../Two/Sources/Core/Core.swift": "",
            "../Two/Tests/CoreTests/CoreTests.swift": "",
            "../Two/Tests/Shared/value.h": "",
        ])

        XCTAssertEqual(try ownTests(), ["../One/Tests/CoreTests.swift", "../Two/Tests/CoreTests/CoreTests.swift"])
    }

    // The folders that lead to a package aren't its own, whatever their names (#441).
    func test_theFoldersThatLeadToAPackage_dontCount() throws {
        try write([
            "../SharedTests/Net/Package.swift": Self.core,
            "../SharedTests/Net/Sources/Core/Core.swift": "",
            "../SharedTests/Net/Tests/CoreTests/CoreTests.swift": "",
        ])

        XCTAssertEqual(try ownTests(), ["../SharedTests/Net/Tests/CoreTests/CoreTests.swift"])
    }

    // The project can build a library, a plugin or a binary target that a package keeps in its test folder, with its
    // resources (#543). A file in no target may be a header that a C target finds by a search path.
    func test_whatIsInTheTestFolder_butInNoTestTarget_isNoTest() throws {
        try write([
            "../Core/Package.swift": """
            [.target(name: "CoreTestSupport", path: "Tests/CoreTestSupport"), .target(name: "SnapshotTests"),
             .plugin(name: "Lint", capability: .buildTool(), path: "Tests/Lint"), .testTarget(name: "CoreTests"),
             .binaryTarget(name: "Bin", path: "Tests/CoreTests/Bin.xcframework"),
             .binaryTarget(name: "Zip", path: "Tests/CoreTests/Zip.zip"),
             .binaryTarget(name: "Remote", url: "https://example.com/Remote.zip", checksum: "1")]
            """,
            "../Core/Sources/SnapshotTests/Snapshot.swift": "",
            "../Core/Tests/CoreTestSupport/Resources/samples.json": "",
            "../Core/Tests/CoreTestSupport/Samples.swift": "",
            "../Core/Tests/CoreTests/Bin.xcframework/macos/lib.a": "",
            "../Core/Tests/CoreTests/CoreTests.swift": "",
            "../Core/Tests/CoreTests/Zip.zip": "",
            "../Core/Tests/Lint/Lint.swift": "",
            "../Core/Tests/Shared/value.h": "",
        ])

        XCTAssertEqual(try ownTests(), ["../Core/Tests/CoreTests/CoreTests.swift"])
    }

    // A library's folder can hold a test target's, or be in it. Only what the library excludes is a test: it can name
    // files there as its sources or resources.
    func test_aFileThatATestTargetAndAnotherHold_isATestOnlyIfTheOtherExcludesIt() throws {
        for (manifest, tests) in [
            (#".target(name: "Core", path: ".", exclude: ["Tests"])"#, ["../Core/Tests/Unit/CoreTests.swift"]),
            (#".target(name: "Core", path: ".", exclude: ["Tests/Unit/CoreTests.swift"])"#, [
                "../Core/Tests/Unit/CoreTests.swift",
            ]),
            (#".target(name: "Core", path: ".", exclude: ["Tests/"])"#, ["../Core/Tests/Unit/CoreTests.swift"]),
            (#".target(name: "Core", path: ".", exclude: ["./Tests"])"#, ["../Core/Tests/Unit/CoreTests.swift"]),
            (#".target(name: "Core", path: ".", exclude: ["Tests/Un"])"#, []),
            (#".target(name: "Core", path: ".", exclude: excluded)"#, []),
            (#".target(name: "Core", path: ".", sources: ["Tests/Unit/Support"])"#, []),
            (#".target(name: "Core", path: "Tests/Unit/Support")"#, ["../Core/Tests/Unit/CoreTests.swift"]),
            (#".target(name: "Core", path: "Tests/Unit")"#, []),
            // `.copy` takes a folder whole, whatever is excluded in it, but not one that is excluded itself.
            (#".target(name: "Core", path: ".", exclude: ["Tests/Unit"], resources: [.copy("Tests")])"#, []),
            (#".target(name: "Core", path: ".", exclude: ["./Tests/Unit"], resources: [.copy("Tests")])"#, []),
            (#".target(name: "Core", path: ".", exclude: ["Tests/Unit"], resources: [.copy(".")])"#, []),
            (#".target(name: "Core", path: ".", exclude: ["Tests/Unit"], resources: [.copy(folder)])"#, []),
            (#".target(name: "Core", path: ".", exclude: ["Tests/Unit"], resources: [data])"#, []),
            (#".target(name: "Core", path: ".", exclude: ["Tests/Unit"], resources: resources)"#, []),
            (#".target(name: "Core", path: ".", exclude: ["Tests"], resources: [.copy("Tests")])"#, [
                "../Core/Tests/Unit/CoreTests.swift",
            ]),
            (#".target(name: "Core", path: ".", exclude: ["Tests/Unit"], resources: [.process("Tests")])"#, [
                "../Core/Tests/Unit/CoreTests.swift",
            ]),
        ] {
            try write([
                "../Core/Package.swift": #"[\#(manifest), .testTarget(name: "CoreTests", path: "Tests/Unit")]"#,
                "../Core/Tests/Unit/CoreTests.swift": "",
            ])

            XCTAssertEqual(try ownTests(), tests, manifest)
        }
    }

    // Which manifest is used depends on the version of Swift.
    func test_everyManifestOfAPackageCounts() throws {
        try write([
            "../Core/Package.swift": #"[.target(name: "Kit", path: "Tests/Kit"), .testTarget(name: "CoreTests")]"#,
            "../Core/Package@swift-6.0.swift": #"[.target(name: "Core"), .testTarget(name: "Kit")]"#,
            "../Core/Tests/CoreTests/CoreTests.swift": "",
            "../Core/Tests/Kit/Kit.swift": "",
        ])

        XCTAssertEqual(try ownTests(), ["../Core/Tests/CoreTests/CoreTests.swift"])
    }

    // Wrong results would be kept if a file the project builds were taken for a test.
    func test_whenTheManifestDoesntSay_nothingIsATest() throws {
        for manifest in [
            #"[.target(name: name), .testTarget(name: "CoreTests")]"#,
            #"[.binaryTarget(name: "Bin", path: path), .testTarget(name: "CoreTests")]"#,
            "makeTargets()",
            #"[.target(name: "Core").with(\.path, "Tests/CoreTests"), .testTarget(name: "CoreTests")]"#,
        ] {
            try write(["../Core/Package.swift": manifest, "../Core/Tests/CoreTests/CoreTests.swift": ""])

            XCTAssertEqual(try ownTests(), [], manifest)
        }
    }

    // The project may build a package in another's test folder by a path that the other's manifest computes, which
    // isn't followed. A fixture there can't be told from one.
    func test_aPackageInAnothersTestFolder_isJudgedByItsOwnFolder() throws {
        try write([
            "../Core/Package.swift": Self.core,
            "../Core/Tests/CoreTests/CoreTests.swift": "",
            "../Core/Tests/CoreTests/Net/Package.swift": Self.core,
            "../Core/Tests/CoreTests/Net/Shared/value.h": "",
            "../Core/Tests/CoreTests/Net/Sources/Core/Net.swift": "",
            "../Core/Tests/CoreTests/Net/Tests/CoreTests/NetTests.swift": "",
        ])

        XCTAssertEqual(try ownTests(), [
            "../Core/Tests/CoreTests/CoreTests.swift",
            "../Core/Tests/CoreTests/Net/Tests/CoreTests/NetTests.swift",
        ])
    }

    // The package around it can have a library there, and must say that it doesn't.
    func test_aPackageAroundAnother_canHaveATargetInItsTests() throws {
        for (manifest, tests) in [
            (Self.core, ["../Core/Net/Tests/CoreTests/NetTests.swift"]),
            (#"[.target(name: "NetSupport", path: "Net/Tests/CoreTests")]"#, []),
            (#"[.target(name: name)]"#, []),
        ] {
            try write([
                "../Core/Package.swift": manifest,
                "../Core/Net/Package.swift": Self.core,
                "../Core/Net/Tests/CoreTests/NetTests.swift": "",
            ])

            XCTAssertEqual(try ownTests(), tests, manifest)
        }
    }

    // SwiftPM finds a target's folder in another case on a disk that ignores it, and git can list a file in another.
    func test_theCaseOnDisk_isTheOneCompared() throws {
        try write([
            "../Core/Package.swift": """
            [.target(name: "Support", path: "tests/coretests/support"), .testTarget(name: "CoreTests")]
            """,
            "../Core/Tests/CoreTests/CoreTests.swift": "",
            "../Core/Tests/CoreTests/Support/samples.json": "",
        ])
        try XCTSkipUnless(FileManager.default.fileExists(atPath: project + "/../core"), "the disk minds the case")
        let listed = "../Core/Tests/coretests/support/samples.json"

        XCTAssertEqual(try ownTests(), ["../Core/Tests/CoreTests/CoreTests.swift"])
        XCTAssertFalse(sut([["../Core/Package.swift": "1", listed: "1"]]).contains(listed))
    }

    // Only the recorded tree has its manifest, and nothing says any more what it built, even in a package still there.
    func test_aPackageThatIsGone_hasNoTests() throws {
        try write(["../Core/Package.swift": Self.core, "../Core/Tests/CoreTests/CoreTests.swift": ""])
        let test = "../Core/Tests/CoreTests/Net/Tests/NetTests.swift"
        let recorded = ["../Core/Package.swift": "1", "../Core/Tests/CoreTests/Net/Package.swift": "1", test: "1"]

        XCTAssertFalse(sut([recorded, ["../Core/Package.swift": "1"]]).contains(test))
        XCTAssertFalse(sut([["../Core/Package.swift": "1"], recorded]).contains(test))
    }

    // An Xcode project is no package: its folder is the package's own fixture.
    func test_anXcodeProjectAmongAPackagesTests_isOneOfThem() throws {
        let fixture = "../Core/Tests/CoreTests/Fixtures/App.xcodeproj/project.pbxproj"
        try write(["../Core/Package.swift": Self.core, fixture: ""])

        XCTAssertEqual(try ownTests(), [fixture])
    }

    // `../CoreNetTests` isn't in `../Core`, though its path starts the same.
    func test_aFileInNoKnownPackage_isNoTest() throws {
        try write([
            "../Core/Package.swift": Self.core,
            "../CoreNetTests/Tests/NetTests.swift": "",
            "../SharedTests/Tests/SharedTests.swift": "",
        ])

        XCTAssertEqual(try ownTests(), [])
    }

    /// The paths, sorted, of the files and links there are, in the project and beside it, that are taken for an
    /// outside package's own tests.
    func ownTests() throws -> [String] {
        let root = project.deletingLastPathComponent
        var files: [String: String] = [:]
        for path in try FileManager.default.subpathsOfDirectory(atPath: root) {
            let type = try FileManager.default.attributesOfItem(atPath: root + "/" + path)[.type] as? FileAttributeType
            guard type != .typeDirectory else { continue }
            let relative = path.hasPrefix("project/") ? String(path.dropFirst("project/".count)) : "../" + path
            files[relative] = type == .typeSymbolicLink ? "link:1" : "1"
        }
        let sut = sut([files])
        return files.keys.filter(sut.contains).sorted()
    }

    func sut(_ trees: [[String: String]], testedBy buildSystem: BuildSystem = .swift) -> OutsidePackageTests {
        let projectTrees = trees.map { files in
            ProjectTree(listedBy: .git, files: files, excluded: [], treeSHA256: ProjectTree.treeHash(of: files))
        }
        let root = project
        return OutsidePackageTests(in: projectTrees, testedBy: buildSystem) { root + "/" + $0 }
    }

    /// Writes each file, by its path relative to the project, making its folders.
    func write(_ files: [String: String]) throws {
        for (path, contents) in files {
            let file = URL(fileURLWithPath: project + "/" + path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(contents.utf8).write(to: file)
        }
    }

    func link(_ path: String, to destination: String) throws {
        try FileManager.default.createSymbolicLink(
            atPath: project + "/" + path,
            withDestinationPath: destination
        )
    }
}
