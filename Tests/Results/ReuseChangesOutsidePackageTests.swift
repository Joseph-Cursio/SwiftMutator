@testable import muterCore
import XCTest

/// What a reuse makes of changes to the local packages outside the project. Which of their files are their own tests,
/// `OutsidePackageTests` tells.
final class ReuseChangesOutsidePackageTests: XCTestCase {
    private static let mock = "../Core/Sources/CoreTesting/Mock.swift"

    // Not even a glob that lets everything through has them said.
    func test_aPackagesOwnTests_areLeftOut() {
        let test = "../Core/Tests/CoreTests/CoreTests.swift"

        let changes = reuse(from: [test: "1", Self.mock: "1"], to: [test: "2", Self.mock: "2"], tests: [test])

        XCTAssertEqual(changes.otherFiles, [.init(path: Self.mock, kind: .changed)])
        XCTAssertEqual(changes.testFiles, [])
        XCTAssertTrue(reuse(from: [test: "1"], to: [test: "2"], tests: [test], waiving: ["*"]).isEmpty)
    }

    // The project's tests are in the project. As a test file, one outside would have only some results tested again,
    // and no glob would let it through, though the code under test may use it.
    func test_aFileOutsideThatImportsXCTest_isNoTestFile() {
        for path in [
            Self.mock,
            "../Core/Tests/CoreTestSupport/Samples.swift",
            "../Core/Sources/Core/SharedTests.swift",
        ] {
            let changed = reuse(from: [path: "1"], to: [path: "2"])
            let waived = reuse(from: [path: "1"], to: [path: "2"], waiving: ["../Core/*"])
            let removed = reuse(from: [path: "1"], to: [:], waiving: ["../Core/*"])

            XCTAssertEqual(changed.otherFiles, [.init(path: path, kind: .changed)], path)
            XCTAssertEqual(changed.testFiles, [], path)
            XCTAssertEqual(waived.waived, [path], path)
            XCTAssertEqual(removed.waived, [path], path)
        }
    }

    // Only a changed test file has the others read, to see which kills still hold.
    func test_theTestSources_leaveOutAFileOutside() {
        let test = "Tests/AppTests/AppTests.swift"
        let outside = "../Core/Tests/CoreTestSupport/Samples.swift"

        let changes = reuse(from: [outside: "1", test: "1"], to: [outside: "1", test: "2"])

        XCTAssertEqual(Set(changes.testSources.keys), [test])
    }

    /// The changes between two trees, of files by their hashes, whose every Swift file imports XCTest. `tests` are the
    /// outside packages' own.
    private func reuse(
        from recorded: [String: String],
        to current: [String: String],
        tests: Set<String> = [],
        waiving globs: [String] = []
    ) -> ReuseChanges {
        ReuseChanges(from: tree(recorded), to: tree(current), waiving: globs, isOutsideTest: tests.contains) { _ in
            "import XCTest\n"
        }
    }

    private func tree(_ files: [String: String]) -> ProjectTree {
        ProjectTree(listedBy: .git, files: files, excluded: [], treeSHA256: ProjectTree.treeHash(of: files))
    }
}
