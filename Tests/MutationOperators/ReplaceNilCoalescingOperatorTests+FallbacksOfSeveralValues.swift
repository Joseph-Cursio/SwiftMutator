import XCTest

/// A fallback that holds several values: a ternary, an array or dictionary literal, or a tuple. Which of these compile
/// on their own, and which don't, was checked with Swift 6.4.
extension ReplaceNilCoalescingOperatorTests {
    // `let y = (on ? .zero : .unit)` doesn't compile, and `let y = (on ? 0 : 1)` is an Int, whatever `x` held.
    func test_aTernaryWhoseBranchesAllTakeTheirTypeFromTheirPlace_inAnUnannotatedBinding_isLeftAlone() throws {
        for fallback in [
            "(on ? .zero : .unit)", "(on ? .init(width: 9) : .zero)", "(on ? nil : .zero)", "(on ? 0 : 1)",
            "(on ? [] : [1])", "(on ? .zero : off ? .unit : .one)", "(on ? (off ? .unit : .one) : .zero)",
            "(on ? 0 : 1 + 2)", "(unsafe (on ? .zero : .unit))", "(on ? unsafe .zero : .unit)",
            "(a == b ? .zero : .unit)", "-(on ? 1 : 2)",
        ] {
            let code = "func f() { let y = x ?? \(fallback) }"
            XCTAssertEqual(try values(in: code), [], code)
        }
    }

    // One branch with a type gives it to the others.
    func test_aTernaryWithABranchThatHasAType_isReplaced() throws {
        for fallback in [
            "(on ? .zero : b)", "(on ? b : .zero)", "(on ? 0 : b)", "(on ? .zero : off ? b : .one)",
            "(on ? .zero : off ? .one : b)", "(on ? .zero : b + 1)", "(on ? 0 : 1 as Double)", "(on ? .zero : true)",
        ] {
            XCTAssertEqual(try values(in: "func f() { let y = x ?? \(fallback) }"), ["x ?? \(fallback)"], fallback)
            XCTAssertEqual(try values(in: "func f() { use((x ?? \(fallback)).width) }"), ["x ?? \(fallback)"], fallback)
        }
    }

    // As a member's base, and as what a closure gives, a number or string literal has a type, and `.zero` has none.
    func test_severalValuesWithNoTypeAmongThem_whereOnlyThoseCount_areLeftAlone() throws {
        for fallback in [
            "[.zero]", "[.zero, .unit]", "[[]]", "[nil]", "[[.zero]]", "[{ $0 }]", "[1: .zero]", "[.zero: 1]",
            "[(try? .zero)]", "[on ? .zero : .unit]", "(on ? .zero : .unit)", "(on ? [.zero] : [])", "(on ? nil : nil)",
            "(.zero, 1)", "[(1, .zero)]", "[-.zero]", "(on ? -.infinity : .infinity)",
        ] {
            for code in [
                "func f() { use((x ?? \(fallback)).count) }",
                "func f() { use((x ?? \(fallback))[0]) }",
                "func f() { use(items.map { item in item.x ?? \(fallback) }) }",
                "func f() { use(items.map { item in use(item); return item.x ?? \(fallback) }) }",
            ] {
                XCTAssertEqual(try values(in: code), [], code)
            }
        }
    }

    func test_severalValuesOneOfWhichHasAType_whereOnlyThoseWithNoneCount_areReplaced() throws {
        for fallback in [
            "[1]", "[.zero, b]", "[b, .zero]", "[nil, 1]", "[[], [1]]", "[1: 2]", "[1: .zero, 2: b]",
            "[.zero: 1, b: 2]", "(on ? 0 : 1)", "(on ? nil : 1)", "(on ? [.zero] : [b])", "[on ? .zero : b]",
            "(0, 1)", "[-1]",
        ] {
            for code in [
                "func f() { use((x ?? \(fallback)).count) }",
                "func f() { use(items.map { item in item ?? \(fallback) }) }",
            ] {
                XCTAssertEqual(try values(in: code).map(\.fallback), [fallback], code)
            }
        }
    }

    // `let y = (0, 1)` makes both Ints, as `let y = 0` does.
    func test_aTupleWithAValueThatTakesItsTypeFromItsPlace_inAnUnannotatedBinding_isLeftAlone() throws {
        for fallback in ["(0, 1)", "(.zero, b)", "(b, nil)", "(width: 0, height: b)", "((0, b), b)"] {
            let code = "func f() { let y = x ?? \(fallback) }"
            XCTAssertEqual(try values(in: code), [], code)
        }
        XCTAssertEqual(try values(in: "func f() { let y = x ?? (b, c) }"), ["x ?? (b, c)"])
    }

    // A comparison, `&&` and `||` each give a Bool, whatever is on either side.
    func test_aComparisonOrConnectorOfLiterals_isReplaced() throws {
        for fallback in [
            #"("\(on)" == "ready")"#, "(1 != 2)", "(1 < 2)", "(1 <= 2)", "(1 > 2)", "(0 + 1 >= 2)", "(1 ~= 2)",
            "(nil === nil)", "(nil !== nil)", "(.isOn && .isOff)", "(.isOn || .isOff)", "(on ? 1 < 2 : 3 < 4)",
        ] {
            XCTAssertEqual(try values(in: "func f() { let y = x ?? \(fallback) }"), ["x ?? \(fallback)"], fallback)
        }
        XCTAssertEqual(try values(in: "func f() { let y = x ?? (0 ..< 3) }"), [])
    }
}

private extension String {
    /// What follows the `??` in a mutant's `before`.
    var fallback: String {
        components(separatedBy: " ?? ").dropFirst().joined(separator: " ?? ")
    }
}
