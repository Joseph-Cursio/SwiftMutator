@testable import muterCore
import XCTest

/// What a run finds in code whose `muter:` comments name operators.
extension DiscoverMutationPointsTests {
    // RelationalOperatorReplacement's mutants stand for these operators' only where it makes them.
    func test_aDirectiveThatNamesTheOperatorStandingForAnother_bringsTheOthersMutantsBack() async throws {
        let name = "RelationalOperatorReplacement"
        for comment in ["// muter:disable \(name)", "// muter:disable-next-line \(name)"] {
            let condition = "func f(a: Int, b: Int) {\n    \(comment)\n    if a == b { save(a) }\n}\n"
            let found = try await operators(discoveredIn: condition, by: .allOperators)
            XCTAssertEqual(Set(found), [.negateConditional, .removeSideEffects], comment)

            let value = "func f(a: Int, b: Int) -> Bool {\n    \(comment)\n    return a == b\n}\n"
            let others = try await operators(discoveredIn: value, by: .allOperators)
            XCTAssertEqual(others, [.replaceBooleanValue, .replaceBooleanValue], comment)
        }
    }

    func test_aDirectiveThatNamesReplaceNilCoalescing_bringsBackTheMutantItStandsFor() async throws {
        let code = "func f(a: Bool?) -> Bool {\n    // muter:disable ReplaceNilCoalescing\n    return a ?? false\n}\n"
        let list: MutationOperatorList = [.replaceNilCoalescing, .replaceBooleanValue]

        let found = try await operators(discoveredIn: code, by: list)

        XCTAssertEqual(found, [.replaceBooleanValue, .replaceBooleanValue])
    }

    // The other operator's mutants stay out: those that stand for them are still there.
    func test_aDirectiveThatNamesTheOperatorLeftOutAnyway_changesNothing() async throws {
        let code = "func f(a: Int, b: Int) {\n    // muter:disable NegateConditional\n    if a == b { save(a) }\n}\n"

        let found = try await operators(discoveredIn: code, by: .allOperators)

        XCTAssertEqual(Set(found), [.ror, .removeSideEffects])
    }

    // Once for the file, whichever operators look for mutants, and even when the comment leaves none.
    func test_misspelledOperators_areSentOnce() async throws {
        let sent = Locked<[[MisspelledOperator]]>([])
        let observer = runEvents.observe(.operatorsMisspelled) { event in
            (event.object as? [MisspelledOperator]).map { words in sent.change { $0.append(words) } }
        }
        defer { observer.cancel() }

        let code = "// muter:disable SwapTernery\nfunc f(a: Bool) -> Bool { return !a }\n"
        _ = try? await operators(discoveredIn: code, by: .allOperators)

        XCTAssertEqual(sent.value.count, 1)
        XCTAssertEqual(sent.value.first?.map(\.line), [1])
        XCTAssertEqual(sent.value.first?.map(\.written), ["SwapTernery"])
        XCTAssertEqual(sent.value.first?.map(\.closest), [.swapTernary])
    }

    func test_withNoMisspelledOperator_noneIsSent() async throws {
        let sent = Locked(0)
        let observer = runEvents.observe(.operatorsMisspelled) { _ in sent.change { $0 += 1 } }
        defer { observer.cancel() }

        let code = "// muter:disable SwapTernary: slow\nfunc f(a: Bool) -> Bool { return !a }\n"
        _ = try await operators(discoveredIn: code, by: .allOperators)

        XCTAssertEqual(sent.value, 0)
    }
}
