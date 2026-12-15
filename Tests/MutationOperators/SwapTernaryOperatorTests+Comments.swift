@testable import muterCore
import TestingExtensions
import XCTest

extension SwapTernaryOperatorTests {
    // `before` and `after` held every comment above the ternary's expression, joined to it by a space. That isn't code
    // the mutant changes, and editing the comment stopped a baseline or triage entry from matching the mutant. The
    // mutant itself keeps the comment, and so does the text a comment inside or beside the expression.
    func test_theChangesText_leavesOutTheCommentsAboveIt() throws {
        let code = """
        func pick(_ flag: Bool) {
            // Decide first.
            /* then */
            value = flag /* inside */ ? 1 : 2 // beside
        }
        """
        let schema = try XCTUnwrap(swappedSchemata(of: code).first)

        XCTAssertEqual(schema.snapshot.before, "value = flag /* inside */ ? 1 : 2 // beside")
        XCTAssertEqual(
            collapsingWhitespace(schema.snapshot.after), "value = flag /* inside */ ? 2 : 1 // beside"
        )
        XCTAssertEqual(
            try swappedMutations(of: code),
            ["// Decide first. /* then */ value = flag /* inside */ ? 2 : 1 // beside"]
        )
    }

    func test_aLaterLinksText_leavesOutTheCommentsAboveIt() throws {
        let schemata = try swappedSchemata(of: """
        func pick(_ a: Bool, _ b: Bool) -> Int {
            return a ? 1 :
                // Otherwise by b.
                b ? 2 : 3
        }
        """)

        XCTAssertEqual(
            Set(schemata.map(\.snapshot.before)), ["a ? 1 : // Otherwise by b. b ? 2 : 3", "b ? 2 : 3"]
        )
        XCTAssertEqual(
            Set(schemata.map { collapsingWhitespace($0.snapshot.after) }),
            ["a ? b ? 2 : 3 : 1", "b ? 3 : 2"]
        )
    }

    // The text with the comment was on no line of the file, so the reports couldn't show the line changed.
    func test_aTernaryUnderAComment_isFoundOnItsLine() throws {
        let code = """
        func pick(_ flag: Bool) {
            // Decide.
            value = flag ? 1 : 2
        }
        """
        let schema = try XCTUnwrap(swappedSchemata(of: code).first)
        let change = MutantDiff.change(
            original: code,
            snapshot: schema.snapshot,
            mutationOperatorId: .swapTernary,
            line: schema.position.line,
            column: schema.position.column
        )

        XCTAssertEqual(change?.line, 3)
        XCTAssertEqual(change?.before, "    value = flag ? 1 : 2")
        XCTAssertEqual(change?.after.map(collapsingWhitespace), "value = flag ? 2 : 1")
    }
}
