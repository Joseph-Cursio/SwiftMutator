import Gherkin
import Testing

/// The steps about a run that tests mutants. Each scenario here that must fail says something false, or describes a run
/// that can't be, so a check that stopped checking would show.
struct RunStepTests {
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

    static let tested = "    When the mutants are tested\n"
    /// Two workers, and mutants for both: a run with one mutant has one worker, and tests no timeout again.
    static let twoWorkers = "    Given mutationTestWorkers is 2\n    And 2 other mutants survive\n"
    static let run = twoWorkers + ends("4 | time out | mutant survived") + tested

    /// A run whose baseline fails.
    static let stopped = baseline("a crash") + "    And 2 other mutants survive\n    When the run stops itself\n"
    static let baselineFailed = "    When the run ends because \"the baseline failed\"\n"
    static let copyFails = baseline("a crash", " in the second worker's copy")

    static let falseThens: [Case] = [
        Case(testedAgain("5"), "The mutants tested again"),
        Case("    Then no mutant is tested again\n", "but those on lines [4] are"),
        Case("    Then the most mutants tested again at once is 2\n", "Expected 2 at once at most, but there are 1"),
        Case("    Then every test run is stopped after 24 seconds\n", "for each of 4 runs, but some have [\"20.0 s\""),
        Case("    Then the run prints \"🔁 Ran 1 timeout\"\n", "  🔁 Ran 1 timeout again, and 1 changed: 1 survived."),
        Case("    Then nothing the run prints contains \"Ran 1 timeout\"\n", "but the run printed"),
        Case("    Then nothing the run prints contains \"\"\n", "must say what the run doesn't print"),
        Case("    Then the counts by outcome are \"1 timed out\"\n", "\"3 survived\""),
        Case("    Then no mutant is tested\n", "but those on lines [1, 2, 4] are"),
        Case(testedOnly("1", "2"), "The mutants tested"),
        Case("    Then the run exits with status 4\n", "exit status"),
    ]

    /// Of a run whose baseline fails.
    static let falseThensOfAStoppedRun: [Case] = [
        Case(testedOnly("1"), "The mutants tested"),
        Case("    Then the run exits with status 4\n", "exit status"),
        Case("    Then every test run is stopped after 20 seconds\n", "No mutant is tested"),
        Case("    Then the run was stopped because \"5 build errors came in a row\"\n", "is baselineTestFailed"),
        Case("    Then the run was stopped because \"--resume was refused\"\n", "is baselineTestFailed"),
        Case("    Then the run prints \"⏹ Stopped\"\n", "Expected the run to print this once"),
        Case("    Then the counts by outcome are \"1 survived\"\n", "When step"),
    ]

    static let impossibleRuns: [Case] = [
        Case(tested, "There are no mutants"),
        Case("    Then no mutant is tested again\n", "a When step must come before this"),
        Case(ends("4 | passed |"), "No test run is \"passed\""),
        Case(ends("4 | not covered |"), "No test run is \"not covered\""),
        Case(ends("4 | time out | killed"), "No test run is \"killed\""),
        Case(ends("four | time out |"), "needs a line of its own"),
        Case(ends("4 | time out |") + ends("4 | time out |"), "needs a line of its own"),
        Case(step("| line | outcome |"), "not outcome"),
        Case(step("| line | first run | code ran first |", "| 4 | time out | maybe |"), "not \"maybe\""),
        Case(step("| line | first run | third run |", "| 4 | time out | time out |"), "a third run, but no second"),
        Case(
            step("| line | first run | code ran again |", "| 4 | time out | no |"),
            "\"code ran again\", but no \"run again\""
        ),
        Case(
            step("| line | first run | run again | code ran third |", "| 4 | time out | time out | nope |"),
            "\"code ran third\", but no \"third run\""
        ),
        Case(
            ends("4 | mutant survived | time out") + tested,
            "2 runs of the mutant on line 4 have an end, but it had 1"
        ),
        Case(
            twoWorkers + step("| line | first run | run again | third run |", "| 4 | time out | time out | time out |")
                + tested,
            "3 runs of the mutant on line 4 have an end, but it had 2"
        ),
        Case(run + "    And the reports are made\n", "There are no results"),
        Case("    Given no mutant has a result\n" + run, "this run has its own"),
        Case(twoWorkers + "    When the run stops itself\n", "The run doesn't stop"),
        Case(baseline("a time out"), "Without buildTimeout"),
        Case(baseline("a survivor"), "not \"a survivor\""),
        Case(copyFails + "    And 2 other mutants survive\n" + tested, "No copy is made"),
        Case(
            "    Given mutationTestWorkers is 2\n" + copyFails + "    And 1 other mutants survive\n" + tested,
            "No copy is made"
        ),
        Case(twoWorkers + baselineFailed, "An earlier step describes the run"),
        Case("    Given --fail-under is 90\n" + baselineFailed, "this run has its own"),
        Case("    Given --fail-under is 90\n" + stopped, "this run has its own"),
        Case(baselineFailed + "    Then no mutant is tested\n", "Nothing was run"),
        Case("    When the run ends because \"of rain\"\n", "No run ends because of rain"),
    ]

    static let givens: [String] = [
        "    Given mutationTestWorkers is 4\n", "    Given mutationTestTimeout is 24\n",
        "    Given 2 mutants loop forever\n", "    Given 2 other mutants survive\n", ends("9 | time out |"), tested,
        "    Given buildTimeout is 600\n", "    Given the run measured coverage\n", baseline("a crash"),
        "    When the run stops itself\n", "    When the run ends because \"the baseline failed\"\n",
    ]

    @Test(arguments: falseThens)
    func aFalseThenFails(_ glue: Case) async throws {
        try await expectFailure(of: Self.run + glue.steps, glue.words)
    }

    @Test(arguments: falseThensOfAStoppedRun)
    func aFalseThenOfAStoppedRunFails(_ glue: Case) async throws {
        try await expectFailure(of: Self.stopped + glue.steps, glue.words)
    }

    // Only the step that says it stops lets it: a run that stops where none should fails its scenario.
    @Test
    func aRunThatStopsWhenItShouldNotFails() async throws {
        let steps = Self.baseline("a crash") + "    And 2 other mutants survive\n" + Self.tested
        try await expectFailure(of: steps, "It threw SwiftMutator noticed that your test suite initially failed")
    }

    @Test(arguments: impossibleRuns)
    func aRunThatCannotBeFails(_ glue: Case) async throws {
        try await expectFailure(of: glue.steps, glue.words)
    }

    // It would change nothing, and a reader would think it had.
    @Test(arguments: givens)
    func aStepAboutTheRunAfterTheWhenFails(_ step: String) async throws {
        try await expectFailure(of: Self.run + step, "must come before the When step")
    }

    // A blank cell says that the mutant isn't tested again. If it is, that run is a build error, as nothing says how it
    // ends, and the step on what is tested again names it.
    @Test
    func aMutantTestedAgainThatShouldNotBeIsNamed() async throws {
        let steps = Self.twoWorkers + Self.ends("4 | time out |") + Self.tested

        try await expectFailure(of: steps + "    Then no mutant is tested again\n", "those on lines [4] are")
        try await expectFailure(
            of: steps + "    Then the counts by outcome are \"\"\n",
            "\"2 survived, 1 build error\""
        )
    }

    // As above, for the third run a kill can have.
    @Test
    func aMutantTestedAThirdTimeThatShouldNotBeIsABuildError() async throws {
        let ends = Self.step(
            "| line | first run | code ran first | run again | code ran again |",
            "| 4 | time out | no | mutant killed (test failure) | no |"
        )

        try await expectFailure(
            of: Self.twoWorkers + ends + Self.tested + "    Then the counts by outcome are \"\"\n",
            "\"2 survived, 1 build error\""
        )
    }

    private static func testedAgain(_ line: String) -> String {
        "    Then once every mutant is tested, those on these lines are tested again, in order:\n      | \(line) |\n"
    }

    private static func testedOnly(_ lines: String...) -> String {
        "    Then only the mutants on these lines are tested:\n" + lines.map { "      | \($0) |\n" }.joined()
    }

    private static func baseline(_ words: String, _ place: String = "") -> String {
        "    Given the baseline run comes to \"\(words)\"\(place)\n"
    }

    /// The step for one mutant, with `row` as its line, its first run and the next.
    private static func ends(_ row: String) -> String {
        step("| line | first run | run again |", "| \(row) |")
    }

    private static func step(_ rows: String...) -> String {
        (["    Given the tests end like this for the mutant on each line:"] + rows.map { "      " + $0 } + [""])
            .joined(separator: "\n")
    }

    private func expectFailure(of steps: String, _ message: String) async throws {
        let failure = try #require(try await MutatorStepsTests.run(steps).failure, "It passed.")
        guard case let .failed(text) = failure.status else {
            Issue.record("Expected a step to fail, but it is \(failure.status).")
            return
        }
        #expect(text.contains(message), "\(text)")
    }
}
