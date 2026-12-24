@testable import muterCore
import XCTest

// A run stopped at the time limit whose log shows a crash, as SwiftPM's signal line, the Swift runtime's trap message
// or xcodebuild's restart line show one, and the lines like a crash's or a failed test's that show nothing.
extension TestSuiteResultParsingTests {
    /// Text that shows a run stopped at the time limit was a kill, of the kinds that can follow a test's own output.
    private static let signs: [String: FailureSign] = [
        "error: Process '/p/CoreTests.xctest' exited with unexpected signal code 11": .signal,
        "error: Exited with signal code 4": .signal,
        "Test Case '-[Sample.Reporter testPrinted]' failed (0.001 seconds).":
            .failedTest(.init(name: "-[Sample.Reporter testPrinted]", file: nil)),
    ]

    // A `precondition` or `assert` traps as `fatalError` does, with its own word for it. Yams under xcodebuild: every
    // test crashed, and xcodebuild relaunched the runner for each until the time limit.
    func test_stoppedRunWhoseLogShowsAPreconditionOrAssertion_isARuntimeError() {
        XCTAssertEqual(
            TestSuiteOutcome.from(
                testLog: loadLogFile(named: "timeout_xcodebuildPreconditionCrash.log"),
                terminationStatus: 9,
                timeoutExecution: .timeout
            ),
            .runtimeError
        )
        // The runtime adds `: message` only when there is one.
        for trap in ["Fatal error", "Precondition failed", "Assertion failed", "Fatal error: Index out of range"] {
            let contents = """
            Test Case '-[ExampleTests.ExampleTests testSum]' started.
            Example/Sum.swift:12: \(trap)
            """
            XCTAssertEqual(
                TestSuiteOutcome.from(testLog: contents, terminationStatus: 9, timeoutExecution: .timeout),
                .runtimeError,
                trap
            )
        }
    }

    // A test's own text that only mentions a trap isn't the runtime's message for one: the word must follow `: ` or
    // start the line, and end it or be followed by `: `.
    func test_stoppedRunWhoseLogOnlyMentionsATrap_isATimeout() {
        let contents = """
        Test Case '-[ExampleTests.ExampleTests testSum]' started.
        checking that a Precondition failed message is shown
        counters: Assertion failedCount is 0
        Fatal errors: 0
        """
        XCTAssertEqual(
            TestSuiteOutcome.from(testLog: contents, terminationStatus: 9, timeoutExecution: .timeout),
            .timeout
        )
    }

    // A test that catches a trap (Nimble's `throwAssertion`) prints the runtime's message and passes, so a passing
    // baseline that printed one leaves it showing nothing, as with a failed-test lookalike.
    func test_stoppedRunWhoseTrapTheBaselinePrintedToo_isATimeout() {
        XCTAssertEqual(
            TestSuiteOutcome.from(
                testLog: loadLogFile(named: "timeout_xcodebuildPreconditionCrash.log"),
                terminationStatus: 9,
                timeoutExecution: .timeout,
                signsPrintedWhilePassing: [.trap]
            ),
            .timeout
        )
    }

    // A test can print SwiftPM's text for a crash or XCTest's for a failed test, as one of a test reporter does, and go
    // on. A passing baseline that printed one shows that it does, wherever in a line it is.
    func test_stoppedRunWhoseSignTheBaselinePrinted_isATimeout() {
        for (line, sign) in Self.signs {
            for printed in [line, "log: \(line)"] {
                XCTAssertEqual(FailureSign.all(in: "\(printed)\n"), [sign], printed)
                XCTAssertEqual(stoppedRun(printing: printed, afterABaselineShowing: [sign]), .timeout, printed)
                for other in Set(Self.signs.values).union([.trap]) where other != sign {
                    XCTAssertEqual(
                        stoppedRun(printing: printed, afterABaselineShowing: [other]),
                        sign.isFailedTest ? .failed : .runtimeError,
                        "\(printed), after \(other)"
                    )
                }
            }
        }
    }

    // The baseline's printed failure says nothing of another test's.
    func test_stoppedRunWhoseFailedTestIsntTheOneTheBaselinePrinted_isAKill() {
        let printed = FailureSign.all(in: "Test Case '-[Sample.Reporter testPrinted]' failed (0.001 seconds).\n")
        for line in [
            "Test Case '-[Sample.SumTests testSum]' failed (0.095 seconds).",
            "..........Test Case '-[Sample.SumTests testSum]' failed (0.095 seconds).",
            "✘ Test testPrinted() recorded an issue at SumTests.swift:3:5: Expectation failed: 1 == 2",
        ] {
            XCTAssertEqual(stoppedRun(printing: line, afterABaselineShowing: printed), .failed, line)
        }
    }

    // Neither XCTest nor SwiftPM starts a new line first, so its text follows what a test left without a line break, or
    // a block of a test's output cut partway through a line, as `print` gives once the output isn't a terminal.
    func test_stoppedRunWhoseFailedTestOrCrashFollowsOutputOnItsLine_isAKill() {
        for (line, sign) in Self.signs {
            for output in ["..........", "line 388 of ordinary outpu"] {
                XCTAssertEqual(
                    stoppedRun(printing: output + line),
                    sign.isFailedTest ? .failed : .runtimeError,
                    output + line
                )
            }
        }
    }

    // Swift Testing prints a parameterized test's arguments inside a line. A baseline that prints one doesn't keep the
    // text from counting, and a mutant's run that does isn't a kill.
    func test_aFailedTestOrCrashQuotedBeforeTheEndOfALine_isNoSign() {
        for line in Self.signs.keys {
            let quoted = "◇ Test case passing 1 argument text → \"\(line)\" to reads(_:) started."
            XCTAssertEqual(FailureSign.all(in: "\(quoted)\n"), [], quoted)
            XCTAssertEqual(stoppedRun(printing: quoted), .timeout, quoted)
        }
        for line in ["Test Case 'a\nb' failed (0.1 seconds).", "log: Test Case 'sum' failed (0.1 seconds) (again)"] {
            XCTAssertEqual(FailureSign.all(in: "log: \(line)\n"), [], line)
        }
    }

    // As each platform and line ending gives them.
    func test_aFailedTestOrCrashAtTheEndOfALine_isASign() {
        for (line, sign) in Self.signs {
            for end in ["\n", "\r\n", "\u{1B}[0m\n"] {
                XCTAssertEqual(FailureSign.all(in: "one\n.....\(line)\(end)"), [sign], line + end)
            }
        }
        XCTAssertEqual(
            FailureSign.all(in: ".....Test Case 'SumTests.testSum' failed (0.001 seconds)\n"),
            [.failedTest(.init(name: "SumTests.testSum", file: nil))]
        )
    }

    // A test that prints such text without a line break, and then hangs, leaves it at the end of the log. In the
    // passing baseline, more follows it on the line, so nothing there shows that the text is the test's own.
    func test_aFailedTestOrCrashLeftWithoutALineBreakWhereTheRunWasStopped_isNoSign() {
        for line in Self.signs.keys {
            let log = "one\nlog: \(line)"
            XCTAssertEqual(FailureSign.all(in: log), [], line)
            let goingOn = "\(log)Test Case '-[Sample.Reporter testLog]' passed (0.1 seconds).\n"
            XCTAssertEqual(FailureSign.all(in: goingOn), [], line)
        }
        XCTAssertEqual(FailureSign.all(in: "one\nerror: Exited with signal code 4"), [])
    }

    private func stoppedRun(
        printing line: String,
        afterABaselineShowing signs: Set<FailureSign> = []
    ) -> TestSuiteOutcome {
        TestSuiteOutcome.from(
            testLog: "one\n\(line)\nTest Case '-[Sample.SumTests testLast]' started.",
            terminationStatus: 9,
            timeoutExecution: .timeout,
            signsPrintedWhilePassing: signs
        )
    }

    // SIGHUP, SIGINT, SIGKILL and SIGTERM stop a process, as SwiftMutator does, rather than crash it (`CrashLine`).
    func test_stoppedRunWhoseTestProcessWasStoppedByASignal_isATimeout() {
        for signal in [1, 2, 9, 15] {
            XCTAssertEqual(
                TestSuiteOutcome.from(
                    testLog: "error: Process '/p/CoreTests.xctest' exited with unexpected signal code \(signal)\n",
                    terminationStatus: 9,
                    timeoutExecution: .timeout
                ),
                .timeout,
                "\(signal)"
            )
        }
    }

    // A crash with no Swift message, such as a bad access, shows only as xcodebuild's restart line. It counts unless a
    // passing baseline printed it too, retrying a failed test.
    func test_stoppedRunWhoseLogShowsXcodebuildsRestart_isARuntimeErrorUnlessTheBaselinePrintedOne() {
        let contents = """
        Test Case '-[ExampleTests.ExampleTests testParse]' started.

        Restarting after unexpected exit, crash, or test timeout; summary will include totals from previous launches.

        Test Suite 'Selected tests' started at 2026-11-17 11:28:56.523.
        Test Case '-[ExampleTests.ExampleTests testPrint]' started.
        """
        XCTAssertEqual(
            TestSuiteOutcome.from(testLog: contents, terminationStatus: 9, timeoutExecution: .timeout),
            .runtimeError
        )
        XCTAssertEqual(
            TestSuiteOutcome.from(
                testLog: contents, terminationStatus: 9, timeoutExecution: .timeout, signsPrintedWhilePassing: [.trap]
            ),
            .timeout
        )
        // Only at the start of a line, as xcodebuild prints it.
        let quoted = "Test Case '-[ExampleTests.ExampleTests testParse]' started.\nlog: Restarting after unexpected "
            + "exit, crash, or test timeout"
        XCTAssertEqual(
            TestSuiteOutcome.from(testLog: quoted, terminationStatus: 9, timeoutExecution: .timeout),
            .timeout
        )
    }
}
