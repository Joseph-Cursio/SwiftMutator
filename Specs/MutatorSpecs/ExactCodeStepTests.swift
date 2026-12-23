import Gherkin
import Testing

/// `Then the mutated code is exactly:`, which sees the layout that `the mutated code is:` collapses.
struct ExactCodeStepTests {
    static let comparisonOnTwoLines = MutatorStepsTests.given(
        "func f() -> Bool {\n    return count // how many\n        < 10\n}"
    )

    @Test
    func theCodeAsItIsLaidOutPasses() async throws {
        let result = try await Self.result(of: "    return count // how many\n        <= 10")

        #expect(result.passed, "\(String(describing: result.failure))")
    }

    @Test(arguments: [
        ("a line break taken out", "    return count // how many <= 10"),
        ("a line indented less", "    return count // how many\n    <= 10"),
        ("a line left out", "    return count // how many"),
        ("a blank line put in", "    return count // how many\n\n        <= 10"),
        ("no code at all", ""),
    ])
    func anotherLayoutFails(_ change: String, _ code: String) async throws {
        let message = try await Self.failure(of: code)

        #expect(message?.contains("The mutated code's lines") == true, "\(change): \(message ?? "it passed")")
    }

    @Test
    func twoMutantsFail() async throws {
        let message = try await Self.failure(
            of: "    return value >= 0 && value <= 10", in: MutatorStepsTests.twoComparisons
        )

        #expect(message?.contains("exactly one mutant, and there are 2") == true, "\(message ?? "it passed")")
    }

    // An empty doc string has no lines, and neither have no mutants.
    @Test
    func noMutantsFail_evenForNoCode() async throws {
        let message = try await Self.failure(of: "", in: MutatorStepsTests.given("func f() { g() }"))

        #expect(message?.contains("exactly one mutant, and there are 0") == true, "\(message ?? "it passed")")
    }

    @Test
    func codeLinesLeaveOutOnlyWhatAReaderCantSee() {
        #expect(MutatorSteps.codeLines("\n  \n  a  \n\n    b \n\n") == ["  a", "", "    b"])
        #expect(MutatorSteps.codeLines("\n \n").isEmpty)
    }

    /// What the step says is wrong, or `nil` if it passes.
    private static func failure(of code: String, in file: String = comparisonOnTwoLines) async throws -> String? {
        guard case let .failed(message) = try await result(of: code, in: file).failure?.status else {
            return nil
        }
        return message
    }

    private static func result(of code: String, in file: String = comparisonOnTwoLines) async throws -> ScenarioResult {
        let lines = code.split(separator: "\n", omittingEmptySubsequences: false).map { "      " + $0 }
        let steps = [
            "    When RelationalBoundary looks for mutants",
            "    Then the mutated code is exactly:",
            "      \"\"\"swift",
        ] + lines + ["      \"\"\"", ""]
        return try await MutatorStepsTests.run(file + steps.joined(separator: "\n"))
    }
}
