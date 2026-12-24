import Gherkin
@testable import muterCore
import Testing

/// The steps about how far a run's score may fall below its baseline file's. Each scenario here says something false,
/// or something no run can be, so a check that stopped checking would show.
struct ScoreDropStepTests {
    typealias Case = ThresholdStepTests.Case

    /// One of two mutants killed, against a file that records 3 of 4, with a limit of 2 points.
    static let results = ThresholdStepTests.results
    static let file = "    And the baseline file records 3 of 4 mutants killed\n"
    static let flag = "    And --max-score-drop is 2\n"
    static let finishes = ThresholdStepTests.finishes
    static let below = "\"❌ Mutation score 50.0% is 25.0 points below the baseline file muter.baseline.yml's 75.0%, "
        + "more than the 2 allowed.\""
    static let scoreDrop = "    Then summary.json's scoreDrop is:\n      | key | value |\n"

    static let falseThens: [Case] = [
        Case("    Then the run exits with status 0\n", "exit status"),
        Case("    Then the verdict on the score drop is \"✅ Fine.\"\n", "the printed report: \(below)"),
        Case("    Then the verdict on the score drop is \"✅ Fine.\"\n", "the Markdown report: \(below)"),
        Case("    Then there is no verdict on the score drop\n", "printed: \(below), Markdown: \(below)"),
        // The one on the threshold is another's, which this run has none of.
        Case("    Then the verdict is \"✅ Fine.\"\n", "the Markdown report: none found"),
        Case(scoreDrop + "      | baseline | muter.baseline.yml |\n", "+ | baselineScore | 75                 |"),
        Case("    Then summary.json's gate is:\n      | key | value |\n", "summary.json has no gate"),
    ]

    static let impossible: [Case] = [
        Case(results + flag + "    And --max-score-drop is 3\n", "An earlier step gives --max-score-drop"),
        Case(
            results + "    And maxScoreDrop in muter.conf.yml is 1\n    And maxScoreDrop in muter.conf.yml is 2\n",
            "An earlier step gives maxScoreDrop"
        ),
        Case(results + file + file, "An earlier step gives the baseline file's score"),
        Case(
            results + "    And the baseline file is \"one.yml\"\n    And the baseline file is \"two.yml\"\n",
            "says where the baseline file is"
        ),
        Case(results + "    And the baseline file records 5 of 4 mutants killed\n", "No run kills 5 of 4"),
        Case(results + "    And the baseline file records -5 of 100 mutants killed\n", "No run kills -5 of 100"),
        Case(results + flag + finishes, "must say what the baseline file records"),
        Case(results + file + "    When the reports are made\n", "Only a run that finishes, or is stopped, is checked"),
        Case(
            results + "    When the reports are made\n    Then there is no verdict on the score drop\n",
            "No run has ended"
        ),
        Case(
            results + file + finishes + "    Then the verdict on the score drop is \"\"\n",
            "the printed report: none found"
        ),
        Case("    Then --max-score-drop and maxScoreDrop both take it\n", "Nothing is given for --max-score-drop"),
        Case("    Then --max-score-drop and maxScoreDrop both refuse it\n", "Nothing is given for --max-score-drop"),
        Case(
            "    Then --max-score-drop and maxScoreDrop both need a baseline file\n",
            "Nothing is given for --max-score-drop"
        ),
        Case(
            "    When 80 is given as the threshold\n    Then --max-score-drop and maxScoreDrop both take it\n",
            "Nothing is given for --max-score-drop"
        ),
        Case(given("2") + "    Then --max-score-drop and maxScoreDrop both refuse it\n", "--max-score-drop takes 2"),
        Case(given("101") + "    Then --max-score-drop and maxScoreDrop both take it\n", "0 to 100"),
        Case(given("101") + "    Then --max-score-drop and maxScoreDrop both need a baseline file\n", "0 to 100"),
        Case(results + file + given("2"), "An earlier step is about a run"),
        Case(given("2") + "    Given" + file.dropFirst(7), "An earlier step gives 2 to no run"),
        Case(given("2") + given("-1"), "An earlier step gives 2."),
    ]

    static let givens: [String] = [
        file, flag, "    And maxScoreDrop in muter.conf.yml is 2\n", "    And the baseline file is \"one.yml\"\n",
    ]

    @Test(arguments: falseThens)
    func aFalseThenFails(_ glue: Case) async throws {
        let run = Self.results + Self.file + Self.flag + Self.finishes
        try await ThresholdStepTests.expectFailure(of: run + glue.steps, glue.words)
    }

    @Test(arguments: impossible)
    func whatNoRunCanBeFails(_ glue: Case) async throws {
        try await ThresholdStepTests.expectFailure(of: glue.steps, glue.words)
    }

    // It would change nothing, and a reader would think it had.
    @Test(arguments: givens)
    func aGivenAfterTheWhenFails(_ step: String) async throws {
        let steps = Self.results + Self.finishes + step
        try await ThresholdStepTests.expectFailure(of: steps, "must come before the When step")
    }

    // Its path is in the verdicts, and none of its words decides which verdict one is.
    @Test(arguments: ["ci/muter.baseline.yml", "Mutation score/The score.yml"])
    func theBaselineFileCanBeAnywhere(_ path: String) async throws {
        let steps = Self.results + Self.file + Self.flag + "    And the baseline file is \"\(path)\"\n" + Self.finishes
            + "    Then the verdict on the score drop is "
            + Self.below.replacingOccurrences(of: "muter.baseline.yml", with: path) + "\n    And there is no verdict\n"

        let failure = try await MutatorStepsTests.run(steps).failure

        #expect(failure == nil)
    }

    // A file's name alone would do for a reader in its folder, and a doubled path for none.
    @Test(arguments: ["muter.baseline.yml", "/muterSpecs/project//muterSpecs/project/muter.baseline.yml"])
    func anythingButTheWholePathFails(_ path: String) {
        #expect(throws: StepFailure.self) { try ScenarioReport().shortened("below the baseline file \(path)'s 75.0%") }
    }

    // Otherwise a scenario's exit status could be for its survivors, not for its score.
    @Test
    func noSurvivorIsTooMany() throws {
        var report = ScenarioReport()
        try report.describeResults { try $0.takeOutWithOthers(2) }
        try report.describeCheck { try $0.baseline.setScore(killed: 3, scored: 4) }

        try report.make(checked: true)

        #expect(try report.check.requireChecks().newSurvivors?.result == .passed)
    }

    private static func given(_ value: String) -> String {
        "    When \(value) is given as the limit on the score drop\n"
    }
}
