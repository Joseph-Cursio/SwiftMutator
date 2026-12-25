@testable import muterCore
import XCTest

/// The comparison and logical operators' swaps, which are placed before any line break and comment ahead of their
/// operator: at the end of the line above for one that starts a line.
extension MutantDiffTests {
    private struct Swap {
        let id: MutationOperator.Id
        let before: String
        let after: String
    }

    private static let swaps = [
        Swap(id: .logicalOperator, before: "&&", after: "||"),
        Swap(id: .relationalBoundary, before: "<", after: "<="),
        Swap(id: .ror, before: "<", after: "!="),
    ]

    /// Asserts that each operator's swaps in `code`, where `OP` is the operator, show `diffs`, where `NEW` is what
    /// takes its place.
    private func assertDiffs(
        of code: String,
        are diffs: [[String]],
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for swap in Self.swaps {
            let source = code.replacingOccurrences(of: "OP", with: swap.before)
            let found = schemata(swap.id.visitor, in: source).filter { $0.snapshot.after == swap.after }
            let expected = diffs.map { lines in
                lines.map {
                    $0.replacingOccurrences(of: "OP", with: swap.before)
                        .replacingOccurrences(of: "NEW", with: swap.after)
                }
            }
            XCTAssertEqual(found.map { diff(of: $0, in: source) }, expected, "\(swap.id)", file: file, line: line)
        }
    }

    // The line above holds the same operator once, and the second is placed at its end.
    func test_anOperatorThatStartsALine_isntTakenForTheOneAbove() {
        assertDiffs(of: "let c = a OP x\n    OP b\n", are: [
            ["-1: let c = a OP x", "+1: let c = a NEW x"],
            ["-2:     OP b", "+2:     NEW b"],
        ])
        assertDiffs(of: "let c = g(p OP q)\n    OP b\n", are: [
            ["-1: let c = g(p OP q)", "+1: let c = g(p NEW q)"],
            ["-2:     OP b", "+2:     NEW b"],
        ])
    }

    func test_eachOperatorOfAVerticalChain_givesItsOwnLine() {
        assertDiffs(of: "let c = a\n    OP b\n    OP d\n    OP e\n", are: [
            ["-2:     OP b", "+2:     NEW b"],
            ["-3:     OP d", "+3:     NEW d"],
            ["-4:     OP e", "+4:     NEW e"],
        ])
    }

    // Past a comment at the end of the line above, a blank line and a comment on its own line, with `\r\n` too.
    func test_anOperatorBelowComments_givesItsLine() {
        let code = "let c = a // OP\n\n    // OP, why\n    /* é */ OP b\n"
        let diffs = [["-4:     /* é */ OP b", "+4:     /* é */ NEW b"]]

        assertDiffs(of: code, are: diffs)
        assertDiffs(of: code.replacingOccurrences(of: "\n", with: "\r\n"), are: diffs)
    }

    // The mutant changes the operator alone, though its snapshot's `before` holds the comment beside it.
    func test_aCommentBesideAnOperator_staysInTheChangedLine() {
        assertDiffs(of: "let c = a OP /* edge */ b\n", are: [
            ["-1: let c = a OP /* edge */ b", "+1: let c = a NEW /* edge */ b"],
        ])
    }

    // With two operators on the line above, only the place tells whose change it is.
    func test_anOperatorBelowALineWithTwo_givesItsLine() {
        assertDiffs(of: "let c = f(a OP b, d OP e)\n    OP g\n", are: [
            ["-1: let c = f(a OP b, d OP e)", "+1: let c = f(a NEW b, d OP e)"],
            ["-1: let c = f(a OP b, d OP e)", "+1: let c = f(a OP b, d NEW e)"],
            ["-2:     OP g", "+2:     NEW g"],
        ])
    }

    // In a file changed since: code between the place and the operator, a place short of it on its line, and one past
    // its line's end.
    func test_anOperatorNotAtItsPlace_fallsBack() {
        let snapshot = MutationOperator.Snapshot(before: "&&", after: "||", description: "")
        let original = "let c = a && x\n    && b\n"
        for (line, column) in [(1, 9), (1, 10), (1, 20), (2, 1), (2, 7), (3, 1), (9, 1), (0, 1), (1, 0)] {
            XCTAssertNil(
                MutantDiff.lines(
                    original: original,
                    snapshot: snapshot,
                    mutationOperatorId: .logicalOperator,
                    line: line,
                    column: column
                ),
                "\(line):\(column)"
            )
        }
    }

    // No operator's, but a results file can hold anything.
    func test_codeOverTwoLines_fallsBack() {
        XCTAssertNil(MutantDiff.lines(
            original: "foo(\n    a)\n",
            snapshot: MutationOperator.Snapshot(before: "foo( a)", after: "x", description: ""),
            mutationOperatorId: .ror,
            line: 1,
            column: 1
        ))
    }

    // A swapped range is placed at its operator, so the same operator on a line above is another range's.
    func test_aSwappedRangeNotFoundAtItsPlace_isntTakenForOneAbove() {
        let snapshot = MutationOperator.Snapshot(before: "..<", after: "...", description: "")
        let lines = { (line: Int, column: Int) in
            MutantDiff.lines(
                original: "use(items[0..<3])\nuse(items[0...3])\n",
                snapshot: snapshot,
                mutationOperatorId: .swapRange,
                line: line,
                column: column
            )
        }

        XCTAssertEqual(lines(1, 12), ["-1: use(items[0..<3])", "+1: use(items[0...3])"])
        XCTAssertNil(lines(2, 12))
    }
}
