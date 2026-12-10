import Gherkin
import Testing

/// How a scenario's run is reported, and which tags the coverage test reads.
struct FeatureSpecsTests {
    private static func scenario(_ source: String) throws -> FeatureScenario {
        let pickle = try #require(PickleCompiler.compile(GherkinParser.parse(source, uri: "v.feature")).first)
        return FeatureScenario(pickle: pickle, filePath: "/specs/v.feature")
    }

    /// A result in which each of `scenario`'s steps went as `statuses` say.
    private static func result(of scenario: FeatureScenario, _ statuses: [StepStatus]) -> ScenarioResult {
        ScenarioResult(
            pickle: scenario.pickle,
            steps: zip(scenario.pickle.steps, statuses).map { StepResult(step: $0, status: $1) }
        )
    }

    @Test
    func aPassingScenarioPasses() throws {
        let scenario = try Self.scenario("Feature: F\n  Scenario: S\n    Given a\n")
        #expect(FeatureSpecs.verdict(of: Self.result(of: scenario, [.passed]), for: scenario) == .passed)
    }

    @Test
    func aFailingStepIsReportedAtItsLine() throws {
        let scenario = try Self.scenario("Feature: F\n  Scenario: S\n    Given a\n    Then b\n")
        let verdict = FeatureSpecs.verdict(of: Self.result(of: scenario, [.passed, .failed("No.")]), for: scenario)
        #expect(verdict == .failed(message: "v.feature:2 S\nStep: Then b (line 4)\nNo.", line: 4))
    }

    /// Read as passing, it would check nothing: its keywords were most likely mistyped.
    @Test
    func aScenarioWithNoStepsFailsAtItsLine() throws {
        let scenario = try Self.scenario("Feature: F\n  Background:\n    Given bg\n  Scenario: S\n")
        guard case let .failed(message, line) = FeatureSpecs.verdict(of: Self.result(of: scenario, []), for: scenario)
        else {
            Issue.record("Expected a failure.")
            return
        }
        #expect(line == 4)
        #expect(message.contains("This scenario has no steps, so it checks nothing."))
    }

    @Test
    func aWorkInProgressThatFailsIsAnExpectedFailure() throws {
        let scenario = try Self.scenario("Feature: F\n  @wip\n  Scenario: S\n    Given a\n")
        let verdict = FeatureSpecs.verdict(of: Self.result(of: scenario, [.undefined]), for: scenario)
        guard case let .expectedFailure(_, line) = verdict else {
            Issue.record("Expected an expected failure: \(verdict)")
            return
        }
        #expect(line == 4)
    }

    /// At the scenario's line in its feature, saying what to do, rather than in FeatureSpecs.swift.
    @Test
    func aWorkInProgressThatPassesFailsAtItsLineSayingToTakeTheTagOff() throws {
        let scenario = try Self.scenario("Feature: F\n  @wip\n  Scenario: S\n    Given a\n")
        let verdict = FeatureSpecs.verdict(of: Self.result(of: scenario, [.passed]), for: scenario)
        #expect(verdict == .failed(message: "v.feature:3 S\nIt passes now: take @wip off.", line: 3))
        #expect(scenario.sourceLocation(line: 3).fileID == "muterSpecs/v.feature")
    }

    @Test
    func anOperatorTagCountsOnlyOnTheFeature() throws {
        let document = try GherkinParser.parse(
            """
            @operator:OnTheFeature
            Feature: F
              @operator:OnARule
              Rule: R
                @operator:OnAScenario @other
                Scenario Outline: S
                  Given <a>

                  @operator:OnExamples
                  Examples:
                    | a |
                    | 1 |
            """,
            uri: "t.feature"
        )
        let misplaced = OperatorCoverageTests.misplacedOperatorTags(in: document)
        #expect(misplaced.map(\.name) == ["@operator:OnARule", "@operator:OnAScenario", "@operator:OnExamples"])
        #expect(misplaced.map(\.line) == [3, 5, 9])
    }
}
