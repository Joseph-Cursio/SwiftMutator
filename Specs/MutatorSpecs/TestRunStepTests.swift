import Gherkin
import Testing

/// The steps about a mutant's test run. Each scenario here that must fail says something false, or leaves out what a
/// run needs, so a check that stopped checking would show.
struct TestRunStepTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let steps: String
        /// Words the failure must hold, or for the scenarios that pass, what the run does.
        let words: String

        var testDescription: String { words }

        init(_ steps: String, _ words: String) {
            self.steps = steps
            self.words = words
        }
    }

    static let failedTest = "Test Case '-[LibTests.LibTests testSum]' failed (0.095 seconds)."
    static let crash = "error: Process 'LibTests.xctest' exited with unexpected signal code 5"
    static let marker = "Command failed with exit code 1."
    static let run = logs([failedTest])
    static let exits = "    And it exits with status 1\n"
    static let classified = "    When the run is classified\n"

    static let falseThens: [Case] = [
        Case("    Then the outcome is \"mutant survived\"\n", "but it is \"mutant killed (test failure)\""),
        Case("    Then the outcome is \"killed\"\n", "No outcome is \"killed\""),
        Case("    Then the run goes to its end\n", "but it stops at \"\(failedTest)\""),
        Case("    Then the run stops at \"\(crash)\"\n", "but it stops at \"\(failedTest)\""),
    ]

    static let impossibleRuns: [Case] = [
        Case(exits + classified, "There is no test run"),
        Case(run + classified, "The run doesn't end"),
        Case(run + exits + "    And it reaches the time limit\n", "already ends another way"),
        Case(run + "    And it exits with status 5000000000\n", "is no exit status"),
        Case("    Given the tests run with buck\n", "SwiftPM or xcodebuild, not \"buck\""),
        Case(run + exits + "    Then the outcome is \"mutant survived\"\n", "a When step must come before this"),
        Case(baseline("Executed 3 tests, with 1 failure (0 unexpected) in 0.1 (0.1) seconds"), "doesn't pass"),
        Case("    Given a script runs the tests\n" + baseline(marker), "doesn't pass"),
        Case(baseline(marker) + "    And a script runs the tests\n", "doesn't pass"),
        Case(
            "    Given a script runs the tests\n    And the tests run with SwiftPM\n",
            "already run with another command"
        ),
    ]

    static let givens: [String] = [
        run, exits, "    And it reaches the time limit\n", "    And the tests run with xcodebuild\n",
        "    And a script runs the tests\n",
        "    And stopAtFirstFailure is off\n", baseline("Fatal error"),
    ]

    static let stops: [Case] = [
        Case("", "stops at \"\(crash)\""),
        Case("    Given stopAtFirstFailure is off\n    And the tests run with xcodebuild\n", "goes to its end"),
        Case("    Given the tests run with xcodebuild\n    And stopAtFirstFailure is off\n", "goes to its end"),
        Case("    Given a script runs the tests\n", "goes to its end"),
        Case(baseline("Fatal error"), "goes to its end"),
        Case(baseline("all passed"), "stops at \"\(crash)\""),
    ]

    @Test(arguments: falseThens)
    func aFalseThenFails(_ glue: Case) async throws {
        try await expectFailure(of: Self.run + Self.exits + Self.classified + glue.steps, glue.words)
    }

    @Test
    func aRunThatGoesToItsEndStopsAtNoLine() async throws {
        try await expectFailure(
            of: Self.logs(["all passed"]) + Self.exits + Self.classified + "    Then the run stops at \"all passed\"\n",
            "but it goes to its end"
        )
    }

    @Test(arguments: impossibleRuns)
    func aRunThatCannotBeFails(_ glue: Case) async throws {
        try await expectFailure(of: glue.steps, glue.words)
    }

    // It would change nothing, and a reader would think it had.
    @Test(arguments: givens)
    func aGivenAfterTheWhenFails(_ step: String) async throws {
        try await expectFailure(of: Self.run + Self.exits + Self.classified + step, "must come before the When step")
    }

    // Each `Given` that changes how a run is followed does so, whatever the order they come in.
    @Test(arguments: stops)
    func theGivensDecideWhetherARunStops(_ glue: Case) async throws {
        let result = try await MutatorStepsTests.run(
            glue.steps + Self.logs([Self.crash]) + Self.exits + Self.classified + "    Then the run \(glue.words)\n"
        )

        #expect(result.passed, "\(String(describing: result.failure))")
    }

    private static func logs(_ lines: [String]) -> String {
        step("a mutant's test run logs:", lines)
    }

    private static func baseline(_ line: String) -> String {
        step("the passing baseline logs:", [line])
    }

    private static func step(_ text: String, _ lines: [String]) -> String {
        (["    Given \(text)", "      \"\"\""] + lines.map { "      " + $0 } + ["      \"\"\"", ""])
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
