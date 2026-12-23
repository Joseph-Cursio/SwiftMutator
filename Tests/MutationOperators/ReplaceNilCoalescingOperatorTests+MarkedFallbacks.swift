import XCTest

// A `try`, `try?` or `unsafe` on the fallback, which has to be in parentheses there, doesn't change what the mutant
// needs to build.
extension ReplaceNilCoalescingOperatorTests {
    // `let y = (try? .load())` can't tell whose `load()` it is.
    func test_aMarkedFallbackThatTakesItsTypeFromItsPlace_inAnUnannotatedBinding_isLeftAlone() throws {
        let fallbacks = [
            "(unsafe nil)", "(unsafe [])", "(unsafe 0)", "(try 0)", "(unsafe -1)", "-(unsafe 1)", "(try! .zero)",
            "(try .load())", "(try? .load())", "(try? (unsafe .load()))", "(unsafe 0 + 1)", "((unsafe 0) + 1)",
        ]
        for fallback in fallbacks {
            let code = "func f() throws { let y = x ?? \(fallback) }"
            XCTAssertEqual(try values(in: code), [], code)
        }
    }

    func test_aMarkedFallbackWithNoTypeOfItsOwn_asAMembersBaseOrWhatAClosureGives_isLeftAlone() throws {
        for code in [
            "func f() { use((x ?? (unsafe [])).sorted()) }",
            "func f() { use((x ?? (try! .load())).name) }",
            "func f() { use(items.map { item in item.names ?? (unsafe [:]) }) }",
            "func f() { use(items.map { item in return item.kind ?? (try! .load()) }) }",
        ] {
            XCTAssertEqual(try values(in: code), [], code)
        }
    }

    func test_aMarkedFallbackThatIsWhatTheExpressionIsAssignedTo_isLeftAlone() throws {
        for code in [
            "func f() { one = other.one ?? (unsafe one) }",
            "func f() { self.one = other.one ?? (unsafe self.one) }",
            "func f() throws { one = other.one ?? (try one) }",
            "func f() { one = (other.one ?? (try! (one))) }",
        ] {
            XCTAssertEqual(try values(in: code), [], code)
        }
    }

    func test_aMarkedFallback_isReplaced_whereItsMutantBuilds() throws {
        let table: [(code: String, mutant: String)] = [
            ("func f() { let y = x ?? (unsafe p.pointee) }", "let y = (unsafe p.pointee)"),
            ("func f() { let y = x ?? (try? load()) }", "let y = (try? load())"),
            ("func f() { let y = x ?? (unsafe true) }", "let y = (unsafe true)"),
            ("func f() { let y: Double = x ?? (unsafe 0) }", "let y: Double = (unsafe 0)"),
            ("func f() { let y: Config? = x ?? (try? .load()) }", "let y: Config? = (try? .load())"),
            ("func f() { use((x ?? (unsafe \"\")).isEmpty) }", "use(((unsafe \"\")).isEmpty)"),
            // `try?` makes another value of it, so this isn't a variable assigned to itself.
            ("func f() { one = other.one ?? (try? one) }", "one = (try? one)"),
        ]
        for (code, mutant) in table {
            XCTAssertEqual(try mutants(of: code), [mutant], code)
        }
    }
}
