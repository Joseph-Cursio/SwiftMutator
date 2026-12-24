import Gherkin
import Testing

/// The steps about the threshold for a run's score. Each scenario here says something false, or something no run can
/// be, so a check that stopped checking would show.
struct ThresholdStepTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let steps: String
        /// Words the failure must hold.
        let words: String

        var testDescription: String { words }

        init(_ steps: String, _ words: String) {
            self.steps = steps
            self.words = words
        }
    }

    /// One of two mutants killed, against a threshold of 80.
    static let results = """
        Given mutants with these results:
          | outcome                      |
          | mutant killed (test failure) |
          | mutant survived              |

    """
    static let flag = "    And --fail-under is 80\n"
    static let finishes = "    When the run finishes\n"
    static let stops = "    When the run is stopped before it finishes\n"
    static let below = "\"❌ Mutation score 50.0% is below the required 80%.\""
    static let gate = "    Then summary.json's gate is:\n      | key | value |\n"

    static let falseThens: [Case] = [
        Case("    Then the run exits with status 0\n", "exit status"),
        Case("    Then the verdict is \"✅ Fine.\"\n", "the printed report: \(below)"),
        Case("    Then the verdict is \"✅ Fine.\"\n", "the Markdown report: \(below)"),
        Case("    Then there is no verdict\n", "printed: \(below), Markdown: \(below)"),
        Case(gate + "      | failUnder | 80 |\n      | passed | false |\n", "+ | score     | 50    |"),
        Case(
            gate + "      | failUnder | 80 |\n      | passed | true |\n      | score | 50 |\n",
            "+ | passed    | false |"
        ),
        Case("    Then summary.json's gate is:\n      | value | key |\n", "needs the columns key, value"),
    ]

    static let impossible: [Case] = [
        Case(results + flag + "    And --fail-under is 70\n", "An earlier step gives --fail-under"),
        Case(
            results + "    And failUnder in muter.conf.yml is 1\n    And failUnder in muter.conf.yml is 2\n",
            "An earlier step gives failUnder"
        ),
        Case(results + "    And the run was given --verbose\n", "can be given --mutant, --shard, --sample, --since"),
        Case(
            results + "    And the run was given --shard\n    And the run was given --mutant\n",
            "says which part of a run it is"
        ),
        Case(results + flag + "    When the reports are made\n", "Only a run that finishes, or is stopped, is checked"),
        Case(results + "    When the reports are made\n    Then there is no verdict\n", "No run has ended"),
        Case(results + "    When the reports are made\n    Then the run exits with status 0\n", "No run has ended"),
        Case(results + "    When the reports are made\n" + gate, "No run has ended"),
        Case(results + finishes + gate, "summary.json has no gate"),
        Case(results + finishes + "    Then summary.json's gait is:\n      | key | value |\n", "has no gait"),
        Case(results + finishes + "    Then the verdict is \"\"\n", "the printed report: none found"),
        Case(results + flag + stops + "    Then the run exits with status 0\n", "exits for that, not for its score"),
        Case(flag + finishes, "There are no results"),
        Case(
            "    Given 1 more mutants were taken out of the build with others\n",
            "there must be 2 or more"
        ),
        Case(
            "    Given no mutant has a result\n    And 2 more mutants were taken out of the build with others\n",
            "says that no mutant has a result"
        ),
        Case("    Then --fail-under and failUnder both take it\n", "Nothing is given for --fail-under"),
        Case("    Then --fail-under and failUnder both refuse it\n", "Nothing is given for --fail-under"),
        Case(given("80") + "    Then --fail-under and failUnder both refuse it\n", "--fail-under takes 80"),
        Case(flag + given("80"), "An earlier step is about a run"),
        Case(results + "    And the run was given --mutant\n" + finishes, "tests one mutant, not 2"),
        Case(results + "    And no other shard holds a mutant\n", "must give the run --shard"),
        Case(results + "    And the sample holds every mutant\n", "must give the run --sample"),
        Case("    Given no mutant has a result\n" + finishes, "A run with nothing to test ends before this"),
        Case(results + finishes + stops, "a run ends once"),
    ]

    static let givens: [String] = [
        flag, "    And failUnder in muter.conf.yml is 80\n", "    And the run was given --shard\n",
        "    And 2 more mutants were taken out of the build with others\n",
    ]

    @Test(arguments: falseThens)
    func aFalseThenFails(_ glue: Case) async throws {
        try await Self.expectFailure(of: Self.results + Self.flag + Self.finishes + glue.steps, glue.words)
    }

    @Test(arguments: impossible)
    func whatNoRunCanBeFails(_ glue: Case) async throws {
        try await Self.expectFailure(of: glue.steps, glue.words)
    }

    // It would change nothing, and a reader would think it had.
    @Test(arguments: givens)
    func aGivenAfterTheWhenFails(_ step: String) async throws {
        try await Self.expectFailure(of: Self.results + Self.finishes + step, "must come before the When step")
    }

    // The verdict is the same as a whole run's, so only what the report says of the part shows that it is one.
    @Test(arguments: [
        ("--sample", "Only a sample of 2 of the 4 mutants"),
        ("--since", "Only the files changed since"),
    ])
    func aPartOfARunIsSaidInItsReport(_ option: String, _ words: String) throws {
        var report = ScenarioReport()
        try report.describeResults { try $0.takeOutWithOthers(2) }
        try report.describeCheck { try $0.setPart(option) }

        try report.make(checked: true)

        let plain = try report.requireReports().plain
        #expect(plain.contains(words), "\(plain)")
    }

    // Neither the flag nor the key takes it.
    @Test(arguments: ["eighty", "101"])
    func takingWhatIsRefusedFails(_ value: String) async throws {
        let steps = Self.given(value) + "    Then --fail-under and failUnder both take it\n"
        try await Self.expectFailure(of: steps, "0 to 100")
    }

    private static func given(_ value: String) -> String {
        "    When \(value) is given as the threshold\n"
    }

    static func expectFailure(of steps: String, _ message: String) async throws {
        let failure = try #require(try await MutatorStepsTests.run(steps).failure, "It passed.")
        guard case let .failed(text) = failure.status else {
            Issue.record("Expected a step to fail, but it is \(failure.status).")
            return
        }
        #expect(text.contains(message), "\(text)")
    }
}
