@testable import muterCore
import XCTest

/// Kills by XCTest tests, whose failed-test lines name a class and a method but no file (#285).
final class ReuseChangesXCTestTests: XCTestCase {
    // XCTest's lines name a class and a method, not a file: the file is the only test file that declares both, the
    // class or an extension of it (#285). XCTest on macOS, xcodebuild's parallel testing and Linux name it each way.
    func test_anXCTestKill_holds_whenTheOnlyFileDeclaringItsClassAndMethodIsUnchanged() {
        let changes = xctestChanges(
            changing: "LexerTests.swift",
            to: xctestClass("LexerTests", ["testLexes", "testMore"])
        )

        for name in [
            "-[AppTests.ParserTests testParsesEmptyInput]",
            "ParserTests.testParsesNested()",
            "AppTests.ParserTests.testParsesNested()",
            "ParserTests.testParsesEmptyInput",
        ] {
            XCTAssertTrue(changes.killHolds(kill(by: (name, nil))), name)
        }
        XCTAssertFalse(changes.killHolds(kill(by: ("-[AppTests.LexerTests testLexes]", nil))), "its file changed")
        XCTAssertFalse(changes.killHolds(kill(by: ("-[AppTests.ParserTests testGone]", nil))), "not declared")
        XCTAssertFalse(changes.killHolds(kill(by: ("-[AppTests.ParserTests]", nil))), "not a test's name")
    }

    // Its class's setUp, or an override of it, may be in any file that names the class, and its base class in the file
    // named after it: a change to either can change what the test does.
    func test_anXCTestKill_doesntHold_whenAChangedTestFileNamesItsClass_orItsBaseClassChanged() {
        let setUp = xctestChanges(
            changing: "LexerTests.swift",
            to: xctestClass("LexerTests", ["testLexes"]) + "\nextension ParserTests { override func setUp() {} }"
        )
        let base = xctestChanges(changing: "AppTestCase.swift", to: "import XCTest\nclass AppTestCase: XCTestCase {}")

        XCTAssertFalse(setUp.killHolds(kill(by: ("-[AppTests.ParserTests testParsesEmptyInput]", nil))))
        XCTAssertFalse(base.killHolds(kill(by: ("-[AppTests.ParserTests testParsesEmptyInput]", nil))))
        XCTAssertTrue(base.killHolds(kill(by: ("-[AppTests.LexerTests testLexes]", nil))), "not a subclass")
    }

    // Two targets' classes of one name, each with the method, leave the file unknown.
    func test_anXCTestKill_doesntHold_whenTwoFilesDeclareItsClassAndMethod() {
        let other = "Tests/OtherTests/ParserTests.swift"
        let changes = xctestChanges(
            changing: "LexerTests.swift",
            to: xctestClass("LexerTests", ["testLexes", "testMore"]),
            adding: [other: xctestClass("ParserTests", ["testParsesEmptyInput"])]
        )

        XCTAssertFalse(changes.killHolds(kill(by: ("-[AppTests.ParserTests testParsesEmptyInput]", nil))))
        XCTAssertTrue(changes.killHolds(kill(by: ("-[AppTests.ParserTests testParsesNested]", nil))))
    }

    /// An XCTest class `name`, in a file that imports XCTest, with an empty test method of each of `methods`.
    private func xctestClass(_ name: String, _ methods: [String], base: String = "XCTestCase") -> String {
        "import XCTest\nfinal class \(name): \(base) {\n"
            + methods.map { "    func \($0)() {}\n" }.joined() + "}\n"
    }

    /// The changes of a reuse of an XCTest target, `Tests/AppTests`, whose `ParserTests` subclasses `AppTestCase` and
    /// has a method in an extension's file, after the file named `file` there changed to `text`, with each of `adding`,
    /// unchanged, in both trees.
    private func xctestChanges(
        changing file: String,
        to text: String,
        adding added: [String: String] = [:]
    ) -> ReuseChanges {
        var files = [
            "Tests/AppTests/AppTestCase.swift": "import XCTest\nclass AppTestCase: XCTestCase { var app = 1 }",
            "Tests/AppTests/ParserTests.swift":
                xctestClass("ParserTests", ["testParsesEmptyInput"], base: "AppTestCase"),
            "Tests/AppTests/ParserTests+Nested.swift":
                "import XCTest\nextension ParserTests {\n    func testParsesNested() {}\n}",
            "Tests/AppTests/LexerTests.swift": xctestClass("LexerTests", ["testLexes"]),
        ].merging(added) { $1 }
        var hashes = ["Sources/App/Parser.swift": "ab12"]
        for (index, path) in files.keys.sorted().enumerated() {
            hashes[path] = String(format: "%04d", index)
        }
        let changed = "Tests/AppTests/" + file
        files[changed] = text
        return ReuseChanges(
            from: tree(hashes),
            to: tree(hashes.merging([changed: "ffff"]) { $1 }),
            waiving: []
        ) { files[$0] }
    }

    private func tree(_ files: [String: String]) -> ProjectTree {
        ProjectTree(listedBy: .git, files: files, excluded: [], treeSHA256: ProjectTree.treeHash(of: files))
    }

    /// A kill recorded with the named tests failing, each at its location.
    private func kill(by tests: (name: String, location: String?)...) -> MutantResult {
        MutantResult.make(outcome: .failed, killedBy: tests.map { .init(name: $0.name, location: $0.location) })
    }
}
