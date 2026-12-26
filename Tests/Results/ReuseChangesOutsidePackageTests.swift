@testable import muterCore
import XCTest

/// Which changes to the local packages outside the project a reuse counts, and as what (#441).
final class ReuseChangesOutsidePackageTests: XCTestCase {
    /// A package under a folder named as a test folder is, and its manifest, which didn't change.
    private static let net = "../SharedTests/Net"
    private static let netManifest = ["\(net)/Package.swift": "1"]

    // The folders that lead to a package aren't its test folders, whatever their names.
    func test_aPackageUnderAFolderNamedTests_losesOnlyItsOwnTests() {
        let files = [
            "\(Self.net)/Package.swift": "1",
            "\(Self.net)/Sources/Net/Net.swift": "1",
            "\(Self.net)/Tests/NetTests/NetTests.swift": "1",
            "\(Self.net)/Tests/NetTests/Fixtures/input.json": "1",
        ]

        let changes = reuse(from: files, to: files.mapValues { _ in "2" })

        XCTAssertEqual(
            changes.otherFiles.map(\.path),
            ["\(Self.net)/Package.swift", "\(Self.net)/Sources/Net/Net.swift"]
        )
        XCTAssertEqual(changes.testFiles, [])
    }

    // As a test file, it would have only some results tested again, and no glob would let it through.
    func test_aSourceFileThatImportsXCTest_underSuchAFolder_isNoTestFile() {
        let helper = "\(Self.net)/Sources/NetTesting/Mock.swift"
        let (recorded, current) = (with(helper, "1"), with(helper, "2"))

        let changed = reuse(from: recorded, to: current)
        let waived = reuse(from: recorded, to: current, waiving: ["../SharedTests/*"])

        XCTAssertEqual(changed.otherFiles, [.init(path: helper, kind: .changed)])
        XCTAssertEqual(changed.testFiles, [])
        XCTAssertEqual(waived.waived, [helper])
    }

    // A removed file in a test folder may have been a test, which no glob lets through. This one wasn't in one.
    func test_aRemovedSourceFile_underSuchAFolder_canBeLetThrough() {
        let removed = "\(Self.net)/Sources/Net/Old.swift"

        let changes = reuse(from: with(removed, "1"), to: Self.netManifest, waiving: ["../*"])

        XCTAssertEqual(changes.waived, [removed])
        XCTAssertEqual(changes.otherFiles, [])
    }

    // Only a changed test file has the others read, to see which kills still hold.
    func test_theTestSources_leaveOutASourceFileThatImportsXCTest_underSuchAFolder() {
        let test = "Tests/AppTests/AppTests.swift"
        let files = with("\(Self.net)/Sources/NetTesting/Mock.swift", "1")

        let changes = reuse(from: files.merging([test: "1"]) { $1 }, to: files.merging([test: "2"]) { $1 })

        XCTAssertEqual(Set(changes.testSources.keys), [test])
    }

    // A link to a package in the project has an entry, by where it leads, and no manifest of its own here. Pointed
    // elsewhere, it may lead to a package that is listed by another path, or not be in use any more.
    func test_aLink_alwaysCounts() {
        let manifest = ["../Core/Package.swift": "1"]
        for link in ["../SharedTests/Net", "../Core/Tests/Net"] {
            let linked = { (hash: String) in manifest.merging([link: hash]) { $1 } }
            for (recorded, current, kind) in [
                (linked("link:1"), linked("link:2"), ProjectTree.FileChangeKind.changed),
                (linked("link:1"), manifest, .removed),
                (manifest, linked("link:2"), .added),
            ] {
                let changes = reuse(from: recorded, to: current)

                XCTAssertEqual(changes.otherFiles, [.init(path: link, kind: kind)], link)
            }
        }
    }

    // A package in another's test folder is judged by its own folder: the project may build it by a path that the
    // other's manifest computes, which isn't followed.
    func test_theInnermostPackageThatHoldsAFile_decides() {
        let inner = "../Core/IntegrationTests/Net"
        let files = [
            "../Core/Package.swift": "1",
            "../Core/IntegrationTests/CoreTests.swift": "1",
            "\(inner)/Package.swift": "1",
            "\(inner)/Sources/Net.swift": "1",
            "\(inner)/Tests/NetTests.swift": "1",
        ]

        let changes = reuse(from: files, to: files.mapValues { _ in "2" })

        XCTAssertEqual(
            changes.otherFiles.map(\.path),
            ["\(inner)/Package.swift", "\(inner)/Sources/Net.swift", "../Core/Package.swift"]
        )
    }

    // Only one of the two trees has the package's manifest.
    func test_aPackageThatIsGone_orNew_losesOnlyItsOwnTests() {
        let core = ["../Core/Package.swift": "1"]
        for package in [Self.net, "../Core/IntegrationTests/Net"] {
            let files = core.merging([
                "\(package)/Package.swift": "1",
                "\(package)/Sources/Net.swift": "1",
                "\(package)/Tests/NetTests/NetTests.swift": "1",
            ]) { $1 }

            for changes in [reuse(from: files, to: core), reuse(from: core, to: files)] {
                XCTAssertEqual(
                    changes.otherFiles.map(\.path),
                    ["\(package)/Package.swift", "\(package)/Sources/Net.swift"],
                    package
                )
            }
        }
    }

    // An Xcode project is no package: its folder is the package's own test fixture.
    func test_anXcodeProjectAmongAPackagesTests_isLeftOut() {
        let core = ["../Core/Package.swift": "1"]
        let project = "../Core/Tests/CoreTests/Fixtures/App.xcodeproj/project.pbxproj"

        XCTAssertTrue(reuse(from: core.merging([project: "1"]) { $1 }, to: core).isEmpty)
    }

    // One file too many only tests results again; one too few could keep a wrong one. `../CoreNetTests` isn't in
    // `../Core`, though its path starts the same.
    func test_aFileInNoKnownPackage_counts() {
        let core = ["../Core/Package.swift": "1"]
        for path in ["../SharedTests/Net/Sources/Net.swift", "../CoreNetTests/Sources/Net.swift"] {
            let changes = reuse(from: core.merging([path: "1"]) { $1 }, to: core.merging([path: "2"]) { $1 })

            XCTAssertEqual(changes.otherFiles, [.init(path: path, kind: .changed)], path)
        }
    }

    /// The package's manifest, and the file at `path` with `hash`.
    private func with(_ path: String, _ hash: String) -> [String: String] {
        Self.netManifest.merging([path: hash]) { $1 }
    }

    /// The changes between two trees, of files by their hashes, whose every Swift file imports XCTest.
    private func reuse(
        from recorded: [String: String],
        to current: [String: String],
        waiving globs: [String] = []
    ) -> ReuseChanges {
        ReuseChanges(from: tree(recorded), to: tree(current), waiving: globs) { _ in "import XCTest\n" }
    }

    private func tree(_ files: [String: String]) -> ProjectTree {
        ProjectTree(listedBy: .git, files: files, excluded: [], treeSHA256: ProjectTree.treeHash(of: files))
    }
}
