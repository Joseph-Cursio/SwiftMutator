@testable import muterCore
import XCTest

/// Where each operator that changes one token places its mutant, and what it names as the change. The older three keep
/// the place and the text that recorded results, baselines and triage entries name their mutants by. The constants of
/// RelationalOperatorReplacement have places of their own, so only its swap is here.
final class TokenAwareVisitorTests: MuterTestCase {
    private struct Change {
        let id: MutationOperator.Id
        let before: String
        let after: String
    }

    private let older = [
        Change(id: .logicalOperator, before: "&&", after: "||"),
        Change(id: .relationalBoundary, before: "<", after: "<="),
        Change(id: .ror, before: "<", after: "!="),
    ]
    private let arithmetic = [Change(id: .arithmeticOperator, before: "-", after: "+")]

    func test_anOperatorAfterItsLeftOperandOnItsLine_isPlacedAtItself() throws {
        for code in ["a OP b", "a OP\n    b", "a /* x */ OP b"] {
            let column = try XCTUnwrap(code.range(of: "OP")).lowerBound.utf16Offset(in: code) + 1
            try assertMutants(of: older + arithmetic, in: code, areAt: (2, column), naming: "OP")
        }
    }

    func test_anOperatorThatStartsALine_isPlacedAtTheEndOfTheLineAbove_butForArithmetic() throws {
        let code = """
        a // why
            OP b
        """
        try assertMutants(of: older, in: code, areAt: (2, 9), naming: "OP")
        try assertMutants(of: arithmetic, in: code, areAt: (3, 5), naming: "OP")
    }

    func test_aCommentAfterTheOperator_isPartOfTheChange_butForArithmetic() throws {
        for comment in ["/* why */ b", "// why\n    b"] {
            let code = "a OP \(comment)"
            let named = comment.hasPrefix("//") ? "OP // why" : "OP /* why */"
            try assertMutants(of: older, in: code, areAt: (2, 3), naming: named)
            try assertMutants(of: arithmetic, in: code, areAt: (2, 3), naming: "OP")
        }
    }

    func test_aCommentThatStartsTheOperatorsLine_isPartOfTheChange_butForArithmetic() throws {
        let code = "a\n    /* why */ OP b"
        try assertMutants(of: older, in: code, areAt: (2, 2), naming: "/* why */ OP")
        try assertMutants(of: arithmetic, in: code, areAt: (3, 15), naming: "OP")
    }

    // Past the blank line too, at the end of the last line of code.
    func test_aCommentOnALineAboveTheOperator_isPartOfTheChange_withItsLineBreak_butForArithmetic() throws {
        let code = """
        a

            // why
            OP b
        """
        try assertMutants(of: older, in: code, areAt: (2, 2), naming: "// why\n    OP")
        try assertMutants(of: arithmetic, in: code, areAt: (5, 5), naming: "OP")
    }

    /// Each operator's mutant of `code`, whose `OP` stands for the operator and which starts on line 2 of a function.
    private func assertMutants(
        of operators: [Change],
        in code: String,
        areAt place: (line: Int, column: Int),
        naming named: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        for change in operators {
            let text = "func f() {\n" + code.replacingOccurrences(of: "OP", with: change.before) + "\n}"
            let source = try sourceCode(text)
            let visitor = change.id.visitor(MuterConfiguration(), .init(path: "/path/to/file", code: source), .empty)
            visitor.walk(source)
            let swaps = visitor.schemataMappings.mutationSchemata.filter { $0.snapshot.after == change.after }
            let before = named.replacingOccurrences(of: "OP", with: change.before)
            let message = "\(change.id) in \(text)"

            XCTAssertEqual(swaps.map(\.position.line), [place.line], message, file: file, line: line)
            XCTAssertEqual(swaps.map(\.position.column), [place.column], message, file: file, line: line)
            XCTAssertEqual(
                swaps.map(\.snapshot),
                [.init(before: before, after: change.after, description: "changed \(before) to \(change.after)")],
                message,
                file: file,
                line: line
            )
        }
    }
}
