@testable import muterCore
import TestingExtensions
import XCTest

extension PerformMutationTestingTests {
    func test_whenThePassingBaselinePrintsAFailureLikeLine_thenMutantsRunWithStoppingOff() async throws {
        let lookalike = "✘ Test sum() recorded an issue at SumTests.swift:3:5: Expectation failed: 1 == 2"
        state.muterConfiguration = MuterConfiguration(
            executable: "/usr/bin/swift", arguments: ["test"], stopAtFirstFailure: .enabled
        )
        // A test of a test reporter that prints a sample of its output, and passes.
        ioDelegate.baselineTestLog = """
        ◇ Test run started.
        \(lookalike)
        ✔ Test run with 1 test in 0 suites passed after 0.001 seconds.
        """
        ioDelegate.testSuiteOutcomes = [.passed, .failed, .failed]
        let sent = recordEvents(named: [.stopAtFirstFailureTurnedOff, .newTestLogAvailable])

        _ = try await sut.run(with: state)

        XCTAssertEqual(ioDelegate.configurations.map(\.stopsAtFirstFailure), [false, false])
        XCTAssertEqual(ioDelegate.configurations.map(\.failedTestLinesAreReliable), [false, false])
        let notices = sent().filter { $0.name == .stopAtFirstFailureTurnedOff }
        XCTAssertEqual(notices.count, 1)
        let reason = try XCTUnwrap(notices.first?.object as? String)
        XCTAssertTrue(reason.hasSuffix("\n  \(lookalike)"), reason)
        // Before the baseline's log, which starts the progress bar.
        XCTAssertEqual(sent().first?.name, .stopAtFirstFailureTurnedOff)
    }

    // A run also stops at a crash's line, so one a passing baseline prints turns stopping off too.
    func test_whenThePassingBaselinePrintsACrashLikeLine_thenMutantsRunWithStoppingOff() async throws {
        let lookalike = "error: Process '/p/Tests.xctest' exited with unexpected signal code 5"
        state.muterConfiguration = MuterConfiguration(
            executable: "/usr/bin/swift", arguments: ["test"], stopAtFirstFailure: .enabled
        )
        ioDelegate.baselineTestLog = """
        ◇ Test run started.
        \(lookalike)
        ✔ Test run with 1 test in 0 suites passed after 0.001 seconds.
        """
        ioDelegate.testSuiteOutcomes = [.passed, .failed, .failed]
        let sent = recordEvents(named: [.stopAtFirstFailureTurnedOff])

        _ = try await sut.run(with: state)

        XCTAssertEqual(ioDelegate.configurations.map(\.stopsAtFirstFailure), [false, false])
        // Only a crash's text stops showing a kill: a failed test still shows one in a run stopped at the time limit.
        XCTAssertEqual(ioDelegate.configurations.map(\.signsPrintedWhilePassing), [[.signal], [.signal]])
        let reason = try XCTUnwrap(sent().first?.object as? String)
        XCTAssertTrue(reason.hasSuffix("looks like a failed test or a crash:\n  \(lookalike)"), reason)
    }

    // Quoted inside a line, the text can't stop a run, but it would count one stopped at the time limit killed.
    func test_whenThePassingBaselineQuotesAFailedTestInALine_thenItDoesNotCount_andRunsStillStop() async throws {
        state.muterConfiguration = MuterConfiguration(
            executable: "/usr/bin/swift", arguments: ["test"], stopAtFirstFailure: .enabled
        )
        ioDelegate.baselineTestLog = """
        log: Test Case '-[Sample.Reporter testPrinted]' failed (0.001 seconds).
        ✔ Test run with 1 test in 0 suites passed after 0.001 seconds.
        """
        ioDelegate.testSuiteOutcomes = [.passed, .failed, .failed]
        let sent = recordEvents(named: [.stopAtFirstFailureTurnedOff])

        _ = try await sut.run(with: state)

        XCTAssertEqual(ioDelegate.configurations.map(\.stopsAtFirstFailure), [true, true])
        let printed: Set<FailureSign> = [.failedTest(.init(name: "-[Sample.Reporter testPrinted]", file: nil))]
        XCTAssertEqual(ioDelegate.configurations.map(\.signsPrintedWhilePassing), [printed, printed])
        XCTAssertEqual(sent().count, 0)
    }

    // The line would also count a mutant whose run reaches the time limit after printing it as killed.
    func test_whenThePassingBaselinePrintsAFailureLikeLineWithoutStopping_thenItStillDoesNotCount() async throws {
        state.muterConfiguration = MuterConfiguration(
            executable: "/usr/bin/swift", arguments: ["test"], stopAtFirstFailure: .disabled
        )
        ioDelegate.baselineTestLog = """
        ◇ Test run started.
        ✘ Test sum() recorded an issue at SumTests.swift:3:5: Expectation failed: 1 == 2
        ✔ Test run with 1 test in 0 suites passed after 0.001 seconds.
        """
        ioDelegate.testSuiteOutcomes = [.passed, .failed, .failed]
        let sent = recordEvents(named: [.stopAtFirstFailureTurnedOff])

        _ = try await sut.run(with: state)

        XCTAssertEqual(ioDelegate.configurations.map(\.failedTestLinesAreReliable), [false, false])
        // Runs weren't going to stop at a failed test, so nothing changed that is worth a notice.
        XCTAssertEqual(sent().count, 0)
    }

    // A test plan that retries failed tests can pass after xcodebuild relaunched a crashed runner, so its restart line
    // would count a mutant's timed-out run killed though every test passed.
    func test_whenThePassingBaselinePrintsXcodebuildsRestartLine_thenItDoesNotCount() async throws {
        try await assertMutantsRunWithUnreliableLines(afterAPassingBaselinePrinting: """
        Test Case '-[ExampleTests.ExampleTests testParse]' started.

        Restarting after unexpected exit, crash, or test timeout; summary will include totals from previous launches.

        Test Case '-[ExampleTests.ExampleTests testParse]' passed (0.001 seconds).
        ** TEST SUCCEEDED **
        """)
    }

    // A test that catches a trap (Nimble's `throwAssertion`) prints the runtime's message, and passes.
    func test_whenThePassingBaselinePrintsATrapMessage_thenItDoesNotCount() async throws {
        try await assertMutantsRunWithUnreliableLines(afterAPassingBaselinePrinting: """
        Test Case '-[ExampleTests.ExampleTests testEmptyInput]' started.
        Example/Parser.swift:10: Precondition failed: empty input
        Test Case '-[ExampleTests.ExampleTests testEmptyInput]' passed (0.001 seconds).
        ** TEST SUCCEEDED **
        """)
    }

    private func assertMutantsRunWithUnreliableLines(
        afterAPassingBaselinePrinting log: String,
        line: UInt = #line
    ) async throws {
        state.muterConfiguration = MuterConfiguration(
            executable: "/usr/bin/swift", arguments: ["test"], stopAtFirstFailure: .disabled
        )
        ioDelegate.baselineTestLog = log
        ioDelegate.testSuiteOutcomes = [.passed, .failed, .failed]

        _ = try await sut.run(with: state)

        XCTAssertEqual(ioDelegate.configurations.map(\.failedTestLinesAreReliable), [false, false], line: line)
    }

    // With the key unset: stopping at the first failed test is the default.
    func test_whenThePassingBaselineHasNoFailureLikeLine_thenMutantsStopAtTheirFirstFailure() async throws {
        state.muterConfiguration = MuterConfiguration(executable: "/usr/bin/swift", arguments: ["test"])
        ioDelegate.baselineTestLog = """
        ◇ Test run started.
        ✔ Test sum() passed after 0.001 seconds.
        ✔ Test run with 1 test in 0 suites passed after 0.001 seconds.
        """
        ioDelegate.testSuiteOutcomes = [.passed, .failed, .failed]
        let sent = recordEvents(named: [.stopAtFirstFailureTurnedOff])

        _ = try await sut.run(with: state)

        XCTAssertEqual(ioDelegate.configurations.map(\.stopsAtFirstFailure), [true, true])
        XCTAssertEqual(ioDelegate.configurations.map(\.failedTestLinesAreReliable), [true, true])
        XCTAssertEqual(sent().count, 0)
    }

    func test_whenStopAtFirstFailureIsSetForXcodebuildWithNoDestination_thenANoticeSaysItIsOff() async throws {
        let configuration = MuterConfiguration(
            executable: "/usr/bin/xcodebuild", arguments: ["test"], stopAtFirstFailure: .enabled
        )
        state.muterConfiguration = configuration
        ioDelegate.testSuiteOutcomes = [.passed, .failed, .failed]
        let sent = recordEvents(
            named: [.mutationTestingStarted, .stopAtFirstFailureTurnedOff, .newTestLogAvailable]
        )

        _ = try await sut.run(with: state)

        let names = sent().map(\.name)
        XCTAssertEqual(names.filter { $0 == .stopAtFirstFailureTurnedOff }.count, 1)
        // With the start of mutation testing, before the baseline's log starts the progress bar.
        XCTAssertEqual(
            Array(names.prefix(3)),
            [.mutationTestingStarted, .stopAtFirstFailureTurnedOff, .newTestLogAvailable]
        )
        let reason = try XCTUnwrap(configuration.stopAtFirstFailureUnsupportedReason)
        let notice = sent().first { $0.name == .stopAtFirstFailureTurnedOff }
        XCTAssertEqual(notice?.object as? String, reason)
        XCTAssertEqual(ioDelegate.configurations.map(\.stopsAtFirstFailure), [false, false])
    }

    func test_whenStopAtFirstFailureIsSetWithRepeatUntil_thenANoticeSaysItIsOff() async throws {
        let configuration = MuterConfiguration(
            executable: "/usr/bin/swift",
            arguments: ["test", "--repeat-until", "pass"],
            stopAtFirstFailure: .enabled
        )
        state.muterConfiguration = configuration
        ioDelegate.testSuiteOutcomes = [.passed, .failed, .failed]
        let sent = recordEvents(named: [.stopAtFirstFailureTurnedOff])

        _ = try await sut.run(with: state)

        XCTAssertEqual(sent().count, 1)
        let reason = try XCTUnwrap(sent().first?.object as? String)
        XCTAssertEqual(reason, configuration.stopAtFirstFailureUnsupportedReason)
        XCTAssertTrue(reason.contains("--repeat-until"), reason)
        XCTAssertEqual(ioDelegate.configurations.map(\.stopsAtFirstFailure), [false, false])
    }

    func test_whenStopAtFirstFailureIsUnset_thenNoNoticeIsSent() async throws {
        let sent = recordEvents(named: [.stopAtFirstFailureTurnedOff])

        // Only an explicit `true` asks for it, so a test command that can't use it is worth a notice only then.
        let configurations = [
            MuterConfiguration(executable: "/usr/bin/xcodebuild", arguments: ["test"]),
            MuterConfiguration(executable: "/usr/bin/xcodebuild", arguments: ["test"], stopAtFirstFailure: .disabled),
        ]
        for configuration in configurations {
            state.muterConfiguration = configuration
            ioDelegate.testSuiteOutcomes = [.passed, .failed, .failed]

            _ = try await sut.run(with: state)
        }

        XCTAssertEqual(sent().count, 0)
    }
}
