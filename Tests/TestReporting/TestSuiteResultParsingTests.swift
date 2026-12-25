@testable import muterCore
import TestingExtensions
import XCTest

final class TestSuiteResultParsingTests: MuterTestCase {
    func test_logWithoutAnyError() {
        var contents = loadLogFile(named: "testRunWithoutFailures_withTestSucceededFooter.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 0), .passed)

        contents = loadLogFile(named: "testRunWithoutFailures_withTestSucceededFooter_buckOutput.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 0), .passed)
    }

    func test_logWithoutFailure() {
        var contents = loadLogFile(named: "testRunWithFailures_withoutTestFailedFooter.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 0), .failed)

        contents = loadLogFile(named: "testRunWithFailures_swift.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 0), .failed)

        contents = loadLogFile(named: "testRunWithFailures_withTestFailedFooter.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 0), .failed)

        contents = loadLogFile(named: "testRunWithFailures_withTestFailedFooter_singleTestFailure.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 0), .failed)

        contents = loadLogFile(named: "testRunWithFailures_withTestFailedFooter_noTestFailureCount.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 0), .failed)

        contents = loadLogFile(named: "testRunWithFailures_withTestFailedFooter_buckOutput.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 0), .failed)
    }

    func test_logWithFatalErrorAndErrorCodeZero() {
        let contents = loadLogFile(named: "runtimeError_fatalError.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 0), .passed)
    }

    func test_logWithFatalErrorAndErrorCodeNotZero() {
        let contents = loadLogFile(named: "runtimeError_fatalError.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: -127), .runtimeError)
    }

    func test_logWithBuildError() {
        var contents = loadLogFile(named: "buildError_missingProjectFile.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 0), .buildError)

        contents = loadLogFile(named: "buildError_runScriptStepFailed.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 0), .buildError)

        contents = loadLogFile(named: "buildError_invalidSwiftCode.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 0), .buildError)

        contents = loadLogFile(named: "buildError_withTestFailedFooter.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 0), .buildError)

        contents = loadLogFile(named: "buildError_buckOutput.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 0), .buildError)
    }

    // The rules for a run that ended by itself, in order, as Docs/results-and-logs.md gives them: a counted failure, a
    // build error's marker, `** TEST FAILED **`, then the exit status, whatever else the log says. A script ran these:
    // see `test_aMarkerInARunWhoseStatusIsTheTestCommandsOwn_isATestsTextIfTheStatusIs0`.
    func test_aFinishedRun_isClassifiedByTheFirstRuleThatApplies() {
        let buildError = "Testing cancelled because the build failed.\n"
        let failure = "Executed 3 tests, with 1 failure (0 unexpected) in 0.1 (0.1) seconds\n"
        let noFailure = "Executed 3 tests, with 0 failures (0 unexpected) in 0.1 (0.1) seconds\n"
        let crash = "Example/Sum.swift:3: Fatal error: Index out of range\n"
        assertOutcome(.failed, of: buildError + failure + "** TEST FAILED **", exitStatus: 65)
        assertOutcome(.buildError, of: buildError + noFailure + "** TEST FAILED **", exitStatus: 65)
        assertOutcome(.failed, of: noFailure + "** TEST FAILED **", exitStatus: 65)
        assertOutcome(.buildError, of: buildError, exitStatus: 0)
        assertOutcome(.failed, of: failure, exitStatus: 1)
        assertOutcome(.failed, of: failure, exitStatus: 0)
        assertOutcome(.failed, of: crash + failure, exitStatus: 1)
        assertOutcome(.runtimeError, of: crash, exitStatus: 1)
        assertOutcome(.runtimeError, of: noFailure, exitStatus: 1)
        assertOutcome(.runtimeError, of: "", exitStatus: 1)
        assertOutcome(.passed, of: crash, exitStatus: 0)
        assertOutcome(.passed, of: noFailure, exitStatus: 0)
        assertOutcome(.passed, of: "", exitStatus: 0)
    }

    private func assertOutcome(
        _ outcome: TestSuiteOutcome,
        of log: String,
        exitStatus: Int32,
        line: UInt = #line
    ) {
        XCTAssertEqual(TestSuiteOutcome.from(testLog: log, terminationStatus: exitStatus), outcome, line: line)
    }

    func loadLogFile(named name: String) -> String {
        guard let data = FileManager.default
            .contents(atPath: "\(fixturesDirectory)/TestLogsForParsing/\(name)"),
            let string = String(data: data, encoding: .utf8)
        else {
            fatalError("Unable to load a log file named \(name) for testing the XCTest result parser")
        }

        return string
    }

    // MARK: - Swift Testing

    func test_logWithSwiftTestingFailure() {
        var contents = loadLogFile(named: "testRunWithFailures_swiftTesting.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 1), .failed)

        contents = loadLogFile(named: "testRunWithFailures_swiftTesting_multipleIssues.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 1), .failed)
    }

    func test_logWithSwiftTestingSuccess() {
        let contents = loadLogFile(named: "testRunWithoutFailures_swiftTesting.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 0), .passed)
    }

    func test_logWithSwiftTestingFailureAndExitCodeZero() {
        // Special case: log says "failed" even if exit code is 0
        let contents = loadLogFile(named: "testRunWithFailures_swiftTesting.log")
        XCTAssertEqual(TestSuiteOutcome.from(testLog: contents, terminationStatus: 0), .failed)
    }

    // MARK: - Runs stopped at the time limit

    func test_stoppedRunWithoutEvidenceOfAKill_isATimeout() {
        var contents = """
        Test Suite 'All tests' started at 2026-10-02 09:55:30.877.
        Test Case '-[ExampleTests.ExampleTests testHangs]' started.
        """
        XCTAssertEqual(
            TestSuiteOutcome.from(testLog: contents, terminationStatus: 9, timeoutExecution: .timeout),
            .timeout
        )

        contents = loadLogFile(named: "testRunWithoutFailures_withTestSucceededFooter.log")
        XCTAssertEqual(
            TestSuiteOutcome.from(testLog: contents, terminationStatus: 9, timeoutExecution: .timeout),
            .timeout
        )

        // Stopping the run kills the test process with SIGKILL first, and `swift test` may report
        // that before it is killed too. That's our own kill, not a crash.
        contents = """
        Test Case '-[ExampleTests.ExampleTests testHangs]' started.
        error: Process '/path/to/xctest /path/to/ExamplePackageTests.xctest' exited with unexpected signal code 9

        """
        XCTAssertEqual(
            TestSuiteOutcome.from(testLog: contents, terminationStatus: 9, timeoutExecution: .timeout),
            .timeout
        )
    }

    func test_stoppedRunWhoseLogShowsACrash_isARuntimeError() {
        // Stopped while xcodebuild was relaunching the runner after the crash.
        var contents = loadLogFile(named: "timeout_xcodebuildCrash.log")
        XCTAssertEqual(
            TestSuiteOutcome.from(testLog: contents, terminationStatus: 9, timeoutExecution: .timeout),
            .runtimeError
        )

        contents = loadLogFile(named: "runtimeError_fatalError.log")
        XCTAssertEqual(
            TestSuiteOutcome.from(testLog: contents, terminationStatus: 9, timeoutExecution: .timeout),
            .runtimeError
        )

        // SwiftPM's report of a test process killed by a signal, with no Swift runtime message.
        contents = """
        Test Case '-[BonMotTests.XMLTagStyleBuilderTests testComposition]' started.
        error: Process '/path/to/xctest /path/to/BonMotPackageTests.xctest' exited with unexpected signal code 11

        """
        XCTAssertEqual(
            TestSuiteOutcome.from(testLog: contents, terminationStatus: 9, timeoutExecution: .timeout),
            .runtimeError
        )
    }

    // Stopped at the crash, before any test failed and before any summary: the crash decides it.
    func test_runStoppedAtACrash_isARuntimeError() {
        let contents = """
        ✔ Test run with 2 tests in 1 suite passed after 0.1 seconds.
        error: Process '/p/CoreTests.xctest' exited with unexpected signal code 5
        """
        XCTAssertEqual(
            TestSuiteOutcome.from(testLog: contents, terminationStatus: 9, timeoutExecution: .stoppedAtCrash),
            .runtimeError
        )
    }

    func test_stoppedRunWhoseLogShowsATestFailure_isFailed() {
        // Stopped after a test failed but before any suite summary was printed.
        var contents = loadLogFile(named: "timeout_xcodebuildFailedTestCase.log")
        XCTAssertEqual(
            TestSuiteOutcome.from(testLog: contents, terminationStatus: 9, timeoutExecution: .timeout),
            .failed
        )

        contents = loadLogFile(named: "testRunWithFailures_swiftTesting.log")
        XCTAssertEqual(
            TestSuiteOutcome.from(testLog: contents, terminationStatus: 9, timeoutExecution: .timeout),
            .failed
        )

        // The end of a run that then hung.
        contents = "Testing started\n** TEST FAILED **\n"
        XCTAssertEqual(
            TestSuiteOutcome.from(testLog: contents, terminationStatus: 9, timeoutExecution: .timeout),
            .failed
        )

        // As for a finished run, a test failure outranks a crash.
        contents = loadLogFile(named: "timeout_xcodebuildFailedTestCase.log")
            + loadLogFile(named: "timeout_xcodebuildCrash.log")
        XCTAssertEqual(
            TestSuiteOutcome.from(testLog: contents, terminationStatus: 9, timeoutExecution: .timeout),
            .failed
        )
    }

    func test_stoppedRunWhoseLogShowsARecordedSwiftTestingIssue_isFailed() {
        // Stopped after Swift Testing recorded an issue but before the test ended, so neither the test's
        // "failed after" line nor the run's summary was printed.
        for issueLine in [
            "✘ Test computeInC() recorded an issue at CTests.swift:28:9: Expectation failed: (compute(5) → 11) == 10",
            "✘ Test sum(of:) recorded an issue with 1 argument of → 5 at A.swift:3:5: Expectation failed",
            "\u{1B}[91m✘\u{1B}[0m Test computeInC() recorded an issue at CTests.swift:28:9: Expectation failed",
        ] {
            let contents = """
            ◇ Test run started.
            ↳ Testing Library Version: 6.3.3 (48d727cc1cf4eda)
            ◇ Test computeInC() started.
            \(issueLine)
            ↳ compute(5) == 10 → false
            """
            XCTAssertEqual(
                TestSuiteOutcome.from(testLog: contents, terminationStatus: 9, timeoutExecution: .timeout),
                .failed,
                issueLine
            )
        }
    }

    func test_stoppedRunWhoseLogShowsOnlyAKnownIssueOrWarning_isATimeout() {
        let contents = """
        ◇ Test run started.
        ↳ Testing Library Version: 6.3.3 (48d727cc1cf4eda)
        ━ Test knownIssueAlways() recorded a known issue at ATests.swift:34:13: Expectation failed: 1 == 2
        ↳ probe: deliberately known
        ⚠︎ Test recordsWarning() recorded a warning at CTests.swift:35:21: Issue recorded
        ◇ Test hangs() started.
        """
        XCTAssertEqual(
            TestSuiteOutcome.from(testLog: contents, terminationStatus: 9, timeoutExecution: .timeout),
            .timeout
        )
    }

    func test_stoppedRunWhoseRecordedIssueLineIsUnreliable_isATimeout() {
        // A passing baseline printed this line, so here too it may come from a test that passed.
        let contents = """
        ◇ Test run started.
        ✘ Test sum() recorded an issue at SumTests.swift:3:5: Expectation failed: 1 == 2
        ✔ Test sum() passed after 0.001 seconds.
        ◇ Test loopsForever() started.
        """
        XCTAssertEqual(
            TestSuiteOutcome.from(
                testLog: contents,
                terminationStatus: 9,
                timeoutExecution: .timeout,
                signsPrintedWhilePassing: [.failedTest(.init(name: "sum()", file: "SumTests.swift"))]
            ),
            .timeout
        )
        XCTAssertEqual(
            TestSuiteOutcome.from(testLog: contents, terminationStatus: 9, timeoutExecution: .timeout),
            .failed
        )
    }

    // MARK: - Runs stopped at their first failed test

    func test_runStoppedAtItsFirstFailure_isFailedWhateverItsLogShows() {
        // The run was killed as soon as its log showed a failed test, so the log may end before that line
        // was written out, and the exit status is the SIGKILL that stopped it.
        for contents in [
            "",
            """
            ◇ Test run started.
            ✔ Test sumOfTwoNumbers() passed after 0.001 seconds.
            ✔ Test sumOfNoNumbers() passed after 0.001 seconds.
            """,
            "error: terminated(9): /usr/bin/swift test",
            "SumTests.swift:12: Fatal error: Index out of range",
        ] {
            XCTAssertEqual(
                TestSuiteOutcome.from(
                    testLog: contents,
                    terminationStatus: 9,
                    timeoutExecution: .stoppedAtFirstFailure
                ),
                .failed,
                contents
            )
        }
    }
}
