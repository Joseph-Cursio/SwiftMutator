@testable import muterCore
import SwiftParser
import TestingExtensions
import XCTest

extension SwapTernaryOperatorTests {
    // In an unfolded expression, a cast in the condition or the second branch is a term beside the `?:`.
    func test_aCastAmongTheTerms_leavesTheTernaryAlone() throws {
        for expression in [
            "flag ? 1 : 2 as Int",
            "flag ? 1 : a as! Int",
            "a as! Bool ? 1 : 2",
            "a as? Bool == true ? 1 : 2",
        ] {
            XCTAssertEqual(try swappedMutations(of: "func pick() -> Any { return \(expression) }"), [], expression)
        }
    }

    func test_aCastInParenthesesOrInTheFirstBranch_doesNotCount() throws {
        for (expression, swapped) in [
            ("flag ? 1 as Int : 2", "flag ? 2 : 1 as Int"),
            ("flag ? 1 : (2 as Int)", "flag ? (2 as Int) : 1"),
            ("(a as! Bool) ? 1 : 2", "(a as! Bool) ? 2 : 1"),
        ] {
            try assertSwaps(expression, to: swapped)
        }
    }

    func test_anIs_isNoCast() throws {
        for (expression, swapped) in [
            ("a is Int ? 1 : 2", "a is Int ? 2 : 1"),
            ("flag ? a is Int : true", "flag ? true : a is Int"),
            ("flag ? true : a is Int", "flag ? a is Int : true"),
        ] {
            try assertSwaps(expression, to: swapped)
        }
    }

    private func assertSwaps(
        _ expression: String,
        to swapped: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let schemata = try swappedSchemata(of: "func pick() -> Any { return \(expression) }")

        XCTAssertEqual(schemata.map(\.snapshot.after), [swapped], expression, file: file, line: line)
        for schema in schemata {
            let mutation = schema.syntaxMutation.description
            XCTAssertFalse(Parser.parse(source: mutation).hasError, mutation, file: file, line: line)
        }
    }
}
