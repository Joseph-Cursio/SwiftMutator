@testable import muterCore
import XCTest

/// How much code a `muter:disable` beside it covers: all of the statement it ends, but not the ones before.
extension DisableTagTests {
    // The terms of `a && b` are a list too, and the climb from the comment to the statement used to stop at it, so the
    // `disable` started at the `b`, after the operator it was meant for.
    func test_aDisableBesideAnExpression_leavesItsOperatorOff() throws {
        let cases: [(line: String, id: MutationOperator.Id)] = [
            ("return a && b", .logicalOperator), ("return a - b", .arithmeticOperator),
            ("return a == b", .ror), ("return a < b", .relationalBoundary),
            ("return a ?? b", .replaceNilCoalescing), ("return a ? b : c", .swapTernary),
            ("return a ? \\.b : \\.c.d", .swapTernary), ("let x = a && b", .logicalOperator),
            ("x = a && b", .logicalOperator), ("a && b", .logicalOperator),
            ("return a[b..<c]", .swapRange),
            ("return a\n        && b", .logicalOperator), ("return a && b is C & D", .logicalOperator),
        ]
        for (line, operatorId) in cases {
            let unmarked = "func f() -> Int {\n    \(line)\n}"
            XCTAssertFalse(try mutants(in: unmarked, by: operatorId).isEmpty, line)

            let code = "func f() -> Int {\n    \(line) // muter:disable\n}"
            XCTAssertEqual(try changes(in: code, by: operatorId), [], line)
        }
    }

    // A `do`'s `catch` clauses, and a call's trailing closures after the first, are lists too.
    func test_aDisableBesideAStatementOfSeveralBlocks_coversAllOfIt() throws {
        for line in [
            "do { g(true) } catch { g(true) }",
            "do { g(true) } catch is E { g(true) } catch { g(true) }",
            "h { g(true) } then: { g(true) }",
            "h { g(true) } then: { g(true) } last: { g(true) }",
            "if a { g(true) } else { g(true) }",
        ] {
            let code = "func f() {\n    g(true)\n    \(line) // muter:disable\n}"
            XCTAssertEqual(try changes(in: code, by: .flipBooleanLiteral), ["2 changed true to false"], line)
        }
    }

    // The `disable` used to count from the statement's start, so the `enable` in it came later and turned on the rest.
    func test_aDisableBesideAStatementThatHoldsAnEnable_coversAllOfIt_andWhatFollows() throws {
        for (opening, closing) in [("if a {", "}"), ("do {", "} catch { g(true) }"), ("work {", "}")] {
            let code = """
            func f() {
                g(true)
                \(opening)
                    // muter:disable
                    g(true)
                    // muter:enable
                    g(true)
                \(closing) // muter:disable
                g(true)
                // muter:enable
                g(true)
            }
            """
            XCTAssertEqual(
                try changes(in: code, by: .flipBooleanLiteral),
                ["11 changed true to false", "2 changed true to false"],
                opening
            )
        }
    }

    func test_aDisableBesideAProperty_coversItsAttributes() throws {
        let code = "func f() {\n    @W(true) var x = true // muter:disable\n}"
        XCTAssertEqual(try changes(in: code, by: .flipBooleanLiteral), [])
    }

    // One value of several is an element of its own, as in an array.
    func test_aDisableBesideTheLastOfSeveralBindings_leavesTheEarlierOnesOn() throws {
        let code = """
        func f() {
            let x = a && b,
                y = a || b // muter:disable
        }
        """
        XCTAssertEqual(try changes(in: code, by: .logicalOperator), ["2 changed && to ||"])
    }
}
