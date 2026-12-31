@testable import muterCore
import XCTest

/// Operators' names after a directive's word make it about their mutants alone.
extension DirectiveTests {
    /// Whether SwapTernary, RemoveSideEffects and FlipBooleanLiteral still mutate what follows `comment`.
    private func operatorsLeft(after comment: String) throws -> [MutationOperator.Id] {
        let code = "func f() {\n    \(comment)\n    g(a ? b : true)\n}"
        return try [.swapTernary, .removeSideEffects, .flipBooleanLiteral].filter { id in
            try !changes(in: code, by: id).isEmpty
        }
    }

    // MARK: - Which operators a directive names

    func test_aDirective_leavesOutTheOperatorsItNamesAlone() throws {
        for word in ["disable", "disable-next-line", "disable-declaration"] {
            XCTAssertEqual(
                try operatorsLeft(after: "// muter:\(word) SwapTernary"),
                [.removeSideEffects, .flipBooleanLiteral],
                word
            )
            XCTAssertEqual(
                try operatorsLeft(after: "// muter:\(word) SwapTernary, RemoveSideEffects"),
                [.flipBooleanLiteral],
                word
            )
            XCTAssertEqual(try operatorsLeft(after: "// muter:\(word)"), [], word)
        }
    }

    func test_theNames_areReadInEveryKindOfComment_howeverTheyAreSeparated() throws {
        for comment in [
            "// muter:disable SwapTernary RemoveSideEffects",
            "// muter:disable SwapTernary,RemoveSideEffects",
            "// muter:disable  SwapTernary ,  RemoveSideEffects",
            "/// muter:disable SwapTernary, RemoveSideEffects",
            "/* muter:disable SwapTernary, RemoveSideEffects */",
            "/*muter:disable SwapTernary,RemoveSideEffects*/",
            "/** muter:disable SwapTernary, RemoveSideEffects */",
        ] {
            XCTAssertEqual(try operatorsLeft(after: comment), [.flipBooleanLiteral], comment)
        }
    }

    func test_theNames_endAtAColon_orAtAWordThatIsNoOperator() throws {
        for reason in [
            ": RemoveSideEffects finds this", ":RemoveSideEffects", " : RemoveSideEffects", " as RemoveSideEffects",
        ] {
            XCTAssertEqual(
                try operatorsLeft(after: "// muter:disable SwapTernary\(reason)"),
                [.removeSideEffects, .flipBooleanLiteral],
                reason
            )
        }
    }

    // As before directives could name operators, a reason alone covers every operator, whatever it mentions.
    func test_aReasonWithNoNameBeforeIt_leavesOutEveryOperator() throws {
        for reason in ["because it's generated", "as SwapTernary finds nothing", ": SwapTernary", "swapTernary"] {
            XCTAssertEqual(try operatorsLeft(after: "// muter:disable \(reason)"), [], reason)
        }
    }

    // MARK: - Turning operators back on

    func test_anEnable_turnsOnTheOperatorsItNamesAlone() throws {
        let code = """
        func f() {
            // muter:disable
            g(a ? b : true)
            // muter:enable SwapTernary
            g(a ? b : true)
            // muter:enable
            g(a ? b : true)
        }
        """
        XCTAssertEqual(try lines(in: code, by: .swapTernary), [5, 7])
        XCTAssertEqual(try lines(in: code, by: .flipBooleanLiteral), [7])
    }

    func test_aPlainEnable_turnsOnAnOperatorADisableNamed() throws {
        let code = """
        func f() {
            // muter:disable FlipBooleanLiteral
            g(true)
            // muter:enable
            g(true)
        }
        """
        XCTAssertEqual(try lines(in: code), [5])
    }

    func test_ofSeveralTogether_theLastAboutAnOperatorDecidesForIt() throws {
        XCTAssertEqual(
            try operatorsLeft(after: "// muter:disable\n    // muter:enable SwapTernary"), [.swapTernary]
        )
        XCTAssertEqual(
            try operatorsLeft(after: "// muter:enable\n    // muter:disable SwapTernary"),
            [.removeSideEffects, .flipBooleanLiteral]
        )
        XCTAssertEqual(
            try operatorsLeft(after: "// muter:disable SwapTernary\n    // muter:disable RemoveSideEffects"),
            [.flipBooleanLiteral]
        )
    }

    func test_aDisableBesideCode_coversTheStatementItEnds_forTheOperatorsItNamesAlone() throws {
        let code = """
        func f() {
            g(a ? b : true) // muter:disable SwapTernary
            g(a ? b : true)
        }
        """
        XCTAssertEqual(try lines(in: code, by: .swapTernary), [])
        XCTAssertEqual(try lines(in: code, by: .flipBooleanLiteral), [2, 3])
    }

    // MARK: - Misspelled names

    func test_aWordCloseToAnOperatorsName_isFound_withItsLine() throws {
        let code = """
        func f() {
            // muter:disable-next-line SwapTernery
            g(true)
            g(true) // muter:disable FlipBooleanLiteral, removeSideEffects.
        }
        """
        XCTAssertEqual(try misspelled(in: code), [
            MisspelledOperator(path: "file", line: 2, written: "SwapTernery", closest: .swapTernary),
            MisspelledOperator(path: "file", line: 4, written: "removeSideEffects.", closest: .removeSideEffects),
        ])
    }

    func test_aReason_isNoMisspelledName() throws {
        for comment in [
            "// muter:disable", "// muter:disable because it's generated", "// muter:disable SwapTernary: slow",
            "// muter:disable Swap", "// muter:disable SwapTernary, RemoveSideEffects",
            "// muter:disable SwapTernary: not SwapTernery", "// see muter:disable SwapTernery",
        ] {
            XCTAssertEqual(try misspelled(in: "\(comment)\nlet a = true"), [], comment)
        }
    }

    private func misspelled(in code: String) throws -> [MisspelledOperator] {
        let source = try sourceCode(code)
        let visitor = MutationOperator.Id.swapTernary.visitor(nil, .init(path: "/path/to/file", code: source), .empty)
        visitor.walk(source)
        return visitor.misspelledOperators
    }
}
