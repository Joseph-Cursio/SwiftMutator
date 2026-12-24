import Gherkin
@testable import muterCore

extension ScenarioResults {
    /// The words that say whether a mutant's code ran, in this table and in those of a run's (`ScenarioRun`).
    static let activations: [String: MutantActivation] = [
        "yes": .ran, "no": .didNotRun, "not known": .unknown,
    ]

    /// What the run of a mutant that came to `outcome` recorded, from its `row`. What no run records of such a mutant
    /// fails.
    static func evidence(in row: [String: String], of outcome: TestSuiteOutcome) throws -> Evidence {
        let failed = row[Column.failedTests.rawValue]
        let names = (failed ?? "").split(separator: ",").map { MutatorSteps.collapsingWhitespace(String($0)) }
        let isAKill = [.failed, .runtimeError].contains(outcome)
        try expect(names.isEmpty || isAKill, "Only a killed mutant can have failed tests here.")
        var evidence = Evidence()
        if isAKill, failed != nil {
            let tests = names.map { FailedTestLine.FailedTest(name: $0, location: nil) }
            evidence.killingTests = .init(tests: tests, count: tests.count, isComplete: true)
        }
        evidence.activated = try activation(row[Column.codeRan.rawValue] ?? "not known", of: outcome)
        let column = Column.testedAlone.rawValue
        let testedAlone = row[column] ?? "no"
        try expect(["yes", "no"].contains(testedAlone), "\"\(testedAlone)\" can't be in the column \(column).")
        guard testedAlone == "yes" else { return evidence }
        let isPossible = outcome == .failed && !names.isEmpty && evidence.activated != .didNotRun
        try expect(isPossible, "Only a kill whose failed tests are named, and whose code ran, is tested alone here.")
        evidence.rerun = MutantResult.Rerun(
            because: MutantResult.Rerun.onlySuspectTestsFailed,
            workers: 1,
            alone: names.map { .init(name: $0, file: nil, result: MutantResult.TestAlone.failedAgain) }
        )
        return evidence
    }

    private static func activation(_ words: String, of outcome: TestSuiteOutcome) throws -> MutantActivation {
        guard let activation = activations[words] else {
            throw StepFailure("\"\(words)\" can't be in the column \(Column.codeRan.rawValue).")
        }
        // A run calls a survivor whose code never ran not covered, and nothing else, and never runs a build error.
        let isPossible = switch outcome {
        case .passed: activation != .didNotRun
        case .noCoverage: activation != .ran
        case .buildError: activation == .unknown
        default: true
        }
        let name = outcome == .noCoverage ? "not covered" : outcome.asMutationTestOutcome
        try expect(isPossible, "The code of a mutant that is \"\(name)\" can't have run: \(words).")
        return activation
    }
}
