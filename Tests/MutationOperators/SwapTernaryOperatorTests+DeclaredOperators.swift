@testable import muterCore
import TestingExtensions
import XCTest

extension SwapTernaryOperatorTests {
    // `|>` may take the whole ternary or only `2`, and the tree doesn't say which. Negating the condition chooses the
    // other branch either way, where moving the wrong terms wouldn't compile.
    func test_anOperatorTheProjectDeclares_afterATernary_getsItsConditionNegated() throws {
        for (code, mutant) in [
            ("a ? 1 : 2 |> f", "!(a) ? 1 : 2 |> f"),
            ("n > 1 ? 1 : 2 |> f", "!(n > 1) ? 1 : 2 |> f"),
            ("x = a ? 1 : 2 |> f", "x = !(a) ? 1 : 2 |> f"),
            ("a ? 1 |> g : 2 |> f", "!(a) ? 1 |> g : 2 |> f"),
        ] {
            XCTAssertEqual(try swappedMutations(of: "func pick() { \(code) }"), [mutant], code)
        }
    }

    func test_anOperatorTheProjectDeclares_afterAChain_getsEachLinksConditionNegated() throws {
        let mutations = try swappedMutations(of: "func pick() { a ? 1 : b ? 2 : 3 |> f }")

        XCTAssertEqual(Set(mutations), ["!(a) ? 1 : b ? 2 : 3 |> f", "a ? 1 : !(b) ? 2 : 3 |> f"])
    }

    // At the end of the list the then-expression has no `:` to end it, so `|>` could take the whole ternary.
    func test_aThenBranchWithAnOperatorTheProjectDeclares_isParenthesized() throws {
        let mutations = try swappedMutations(of: "func pick() { a ? 1 |> f : x }")

        XCTAssertEqual(mutations, ["a ? x : (1 |> f)"])
    }

    // Only a comment may follow an `#endif` on its line, so the `)` starts a new one.
    func test_aParenthesizedThenBranchThatEndsInAnEndif_isClosedOnTheNextLine() throws {
        for operation in ["1 **", "x ="] {
            let texts = try swappedMutationTexts(of: """
            func pick() {
                a ? \(operation) y
                    #if DEBUG
                    .next
                    #endif
                    : z
            }
            """)

            XCTAssertEqual(texts.count, 1, operation)
            XCTAssertTrue(texts.allSatisfy { $0.contains("#endif\n        )") }, "\(texts)")
        }
    }

    // Such an operator before the condition may take it, or the whole ternary, and a `)` can't follow an `#endif`.
    func test_aConditionThatCantBeNegated_beforeAnOperatorTheProjectDeclares_isLeftAlone() throws {
        for code in ["x |> a ? 1 : 2 |> f", "x <== a ? 1 : 2 |> f", "a\n#if DEBUG\n.b\n#endif\n? 1 : 2 |> f"] {
            XCTAssertEqual(try swappedMutations(of: "func pick() { \(code) }"), [], code)
        }
    }

    // A `try` covers the branches too, so it stays outside the parentheses, though it holds only the first term.
    func test_aConditionAfterATry_isNegatedInsideIt() throws {
        for (code, mutant) in [
            ("try a() ? 1 : 2 |> f", "try !(a()) ? 1 : 2 |> f"),
            ("x = try? a() > b ? 1 : 2 |> f", "x = try? !(a() > b) ? 1 : 2 |> f"),
            ("try(a()) ? 1 : 2 |> f", "try !((a())) ? 1 : 2 |> f"),
            ("try await a() ? 1 : 2 |> f", "try await !(a()) ? 1 : 2 |> f"),
            ("unsafe a() ? 1 : 2 |> f", "unsafe !(a()) ? 1 : 2 |> f"),
        ] {
            XCTAssertEqual(try swappedMutations(of: "func pick() { \(code) }"), [mutant], code)
        }
    }

    // `**` may be part of the second branch, which then isn't the first one's `x`.
    func test_aSecondBranchThatStartsLikeTheFirst_beforeAnOperatorTheProjectDeclares_getsAMutant() throws {
        XCTAssertEqual(try swappedMutations(of: "func pick() { a ? x : x ** 2 }"), ["!(a) ? x : x ** 2"])
    }

    // `<==` ends in `=` and assigns nothing, so what follows it is still the second branch.
    func test_aDeclaredOperatorThatEndsInAnEqualsSign_isNoAssignment() throws {
        XCTAssertEqual(try swappedMutations(of: "func pick() { a ? b : c <== 0 }"), ["!(a) ? b : c <== 0"])
    }

    // `x=!(a)` holds the operator `=!`, and `x= !(a)` has a space on only one side of the `=`.
    func test_aNegatedConditionTouchingAnAssignment_isParenthesized() throws {
        for (code, mutant) in [
            ("let x=a ? 1 : 2 ** 3", "let x=(!(a)) ? 1 : 2 ** 3"),
            ("x=a ? 1 : 2 ** 3", "x=(!(a)) ? 1 : 2 ** 3"),
            ("x+=a > b ? 1 : 2 ** 3", "x+=(!(a > b)) ? 1 : 2 ** 3"),
        ] {
            let texts = try swappedMutationTexts(of: "func pick() { \(code) }")

            XCTAssertEqual(texts.count, 1, code)
            XCTAssertTrue(texts.allSatisfy { $0.contains(mutant) }, "\(texts)")
        }
    }

    // `return(a)` has nothing between the keyword and the condition, and `return!(a)` doesn't parse.
    func test_aNegatedConditionTouchingTheTokenBeforeIt_isSetApart() throws {
        let texts = try swappedMutationTexts(of: "func pick() -> Int { return(a) ? 1 : 2 |> f }")

        XCTAssertEqual(texts.count, 1)
        XCTAssertTrue(texts.allSatisfy { $0.contains("return !((a)) ? 1 : 2 |> f") }, "\(texts)")
    }
}
