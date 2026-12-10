import Gherkin
import Testing

/// Runs every scenario in Specs/Features against muterCore, each as a test case of its own.
struct FeatureSpecs {
    /// What a scenario's run comes to, worked out apart from recording it, so that it can be tested.
    enum Verdict: Equatable {
        case passed
        /// An issue to record at `line` of the feature file.
        case failed(message: String, line: Int)
        /// A `@wip` scenario that didn't pass, as expected: the issue to record, as a known one, at `line`.
        case expectedFailure(message: String, line: Int)
    }

    /// A file that doesn't parse would otherwise run none of its scenarios, and read as passing.
    @Test
    func everyFeatureFileParses() {
        for error in FeatureFiles.shared.errors {
            Issue.record(
                "\(error.message)",
                sourceLocation: SourceLocation(
                    fileID: "muterSpecs/\(error.filePath.split(separator: "/").last ?? "")",
                    filePath: error.filePath,
                    line: max(error.line, 1),
                    column: 1
                )
            )
        }
        #expect(!FeatureFiles.shared.scenarios.isEmpty, "No scenarios found under \(FeatureFiles.directory.path).")
    }

    /// One scenario. A `@wip` one is expected not to pass yet, and fails once it does, so the tag comes off.
    @Test(arguments: FeatureFiles.shared.scenarios)
    func scenario(_ scenario: FeatureScenario) async throws {
        let runner = ScenarioRunner(registry: try MutatorSteps.registry()) { MutatorWorld() }
        switch Self.verdict(of: await runner.run(scenario.pickle), for: scenario) {
        case .passed:
            break

        case let .failed(message, line):
            Issue.record("\(message)", sourceLocation: scenario.sourceLocation(line: line))

        case let .expectedFailure(message, line):
            let location = scenario.sourceLocation(line: line)
            withKnownIssue("Tagged @wip: not expected to pass yet.", sourceLocation: location) {
                Issue.record("\(message)", sourceLocation: location)
            }
        }
    }

    /// What `result`, the run of `scenario`, comes to. A failure is placed at the line of the step that stopped it,
    /// or at the scenario's own line when it has no steps or is a `@wip` one that passes.
    static func verdict(of result: ScenarioResult, for scenario: FeatureScenario) -> Verdict {
        let problem: (message: String, line: Int)?
        if result.hasNoSteps {
            problem = (
                "This scenario has no steps, so it checks nothing. Is a keyword in lower case, or missing its colon?",
                scenario.pickle.line
            )
        } else if let failure = result.failure {
            let step = failure.step
            problem = (
                "Step: \(step.keyword)\(step.text) (line \(step.line))\n\(explanation(of: failure))",
                step.line
            )
        } else {
            problem = nil
        }
        switch (problem, scenario.isWorkInProgress) {
        case (nil, false):
            return .passed

        case (nil, true):
            return .failed(
                message: "\(scenario.testDescription)\nIt passes now: take @wip off.",
                line: scenario.pickle.line
            )

        case let (problem?, false):
            return .failed(message: "\(scenario.testDescription)\n\(problem.message)", line: problem.line)

        case let (problem?, true):
            return .expectedFailure(message: "\(scenario.testDescription)\n\(problem.message)", line: problem.line)
        }
    }

    private static func explanation(of failure: StepResult) -> String {
        switch failure.status {
        case let .failed(message):
            return message

        case .undefined:
            return "No step definition matches it. Add one to Specs/MutatorSpecs/MutatorSteps.swift, and the phrase "
                + "to Specs/STEPS.md:\n\(StepRegistry<MutatorWorld>.snippet(for: failure.step))"

        case let .ambiguous(candidates):
            return "More than one step definition matches it:\n" + candidates.map { "  " + $0 }.joined(separator: "\n")

        case .passed, .skipped:
            return "It didn't run."
        }
    }
}
