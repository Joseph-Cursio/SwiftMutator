#if os(Linux)
import Glibc
#else
import Darwin.C
#endif
import Foundation

extension MutationTestingDelegate {
    /// Runs `process`, which writes its log to `logFileUrl`, until it exits, its time limit, or, with a `follower` of
    /// that log, its first failed test or crash. `configuration` says how to read its log and its exit status.
    func runTestProcess(
        _ process: Process,
        logFileUrl: URL,
        withTimeout timeout: TimeInterval?,
        following follower: TestLogFollower?,
        using configuration: MuterConfiguration
    ) async throws -> TestRun {
        let ending = TestRunEnding()
        let locker = mutatedProjectLocker
        let run: @Sendable () async throws -> TestingExecutionResult = {
            try await Self.runToExit(process, follower: follower, ending: ending, recordingIn: locker)
            return .success
        }
        if let timeout {
            _ = try await testingTimeOutExecutor().withTimeLimit(timeout, run) {
                // Kill the whole process tree, not just the launched command — see terminateTree(). Only if
                // nothing ended the run first: its process may have just exited, or been stopped at a failed test.
                if ending.recordTimeLimit(of: process) { process.terminateTree() }
                return .timeout
            }
        } else {
            _ = try await run()
        }

        // A signal from outside SwiftMutator (killall, logout, a supervisor stopping the whole tree) can end the test
        // command milliseconds before SwiftMutator's own signal stops mutation testing; the run would be recorded
        // first, as a crash, which counts as killed. Only a run that seems to have died of such a signal waits:
        // SwiftMutator's own kills end a run for another reason. A cancellation in the wait throws, and the run reads
        // as cancelled.
        let exit = ending.exit(of: process)
        if ending.reason == .exited, Self.mayHaveEndedByAnOutsideSignal(exit) {
            try await sleep(Self.outsideSignalWait)
        }

        // withTimeLimit returns whichever of its tasks finishes first, which needn't be what ended the run.
        let executionResult = try ending.executionResult()
        // Decoded leniently: the log is whatever the test command wrote, and a run stopped at the time
        // limit, or a test process that crashed mid-write, can end partway through a character. Strict
        // decoding threw on that, and the run was reported as a build error, outside the score.
        var testExecutionLog = try String(lossyUTF8: Data(contentsOf: logFileUrl))
        // Read back, the file stays: whatever records the run moves it to its log's kept name, or removes it.
        let testResult = TestSuiteOutcome.from(
            testLog: testExecutionLog,
            terminationStatus: exit.status,
            timeoutExecution: executionResult,
            signsPrintedWhilePassing: configuration.signsPrintedWhilePassing,
            buildErrorsPrintedWhilePassing: configuration.buildErrorsPrintedWhilePassing,
            statusIsTheTestCommandsOwn: configuration.exitStatusIsTheTestCommandsOwn,
            unfinishedRunsWhilePassing: configuration.unfinishedRunsWhilePassing,
            checkedSwiftTestingRuns: configuration.directTestRun?.checkedSwiftTestingRuns
        )
        // Nothing else in the log says why a run that exited with 0 is a crash.
        let note = ending.reason == .exited && exit.status == 0 && testResult == .runtimeError
            ? Self.noteForUnfinishedRun(after: testExecutionLog)
            : Self.noteForRunStopped(
                by: ending.reason,
                after: testExecutionLog,
                underXcodebuild: follower?.readsXcodebuildCrashes == true
            )
        if let note {
            testExecutionLog += note
            // The file the log is kept from ends as the log does. The run was killed or has exited: it writes no more.
            Self.append(note, to: logFileUrl)
        }

        let endedBy = TestRun.Ending(ending.reason)
        return TestRun(
            outcome: testResult,
            testLog: testExecutionLog,
            ending: endedBy,
            exitStatus: endedBy == .exited ? exit.status : nil
        )
    }

    /// Launches `process` and waits for it to exit. With a follower, stops it at the first failed test or crash its
    /// log shows. Cancelling the calling task kills the process tree: waiting ignores cancellation, so the
    /// run would otherwise go on until its tests ended. While it runs, it is recorded in the mutated project's
    /// lock, so that if SwiftMutator dies first, killed or crashed, it is killed too (see `MutatedProjectLock`).
    static func runToExit(
        _ process: Process,
        follower: TestLogFollower?,
        ending: TestRunEnding,
        recordingIn locker: MutatedProjectLocking
    ) async throws {
        // Foundation calls this as soon as it reaps the process, which can be before `run()` returns. The exit is
        // recorded first, so neither the follower nor the time limit kills a process that has exited, and reports a
        // run that ended by itself as stopped. Waiting for the handler holds no thread, unlike `waitUntilExit()`, which
        // also notices the exit up to about 60 ms later. On Linux the kernel's report of the exit can come long before.
        let exited = Latch()
        process.terminationHandler = ending.recordingExit(opening: exited)
        try process.runWithNoSignalBlocked()
        process.watchForExit(recordingIn: ending, opening: exited)
        locker.testProcessStarted(process.processIdentifier)
        defer { locker.testProcessEnded(process.processIdentifier) }
        await withTaskCancellationHandler {
            await withTaskGroup(of: Void.self) { group in
                if let follower {
                    group.addTask {
                        guard let stop = await follower.firstStop(), ending.record(stop) else { return }
                        process.terminateTree()
                    }
                }
                await exited.wait()
                // Stops the follower if it is still watching. The group waits for it, so it never outlives the run.
                group.cancelAll()
            }
        } onCancel: {
            if ending.record(.cancelled) {
                process.terminateTreeInBackground()
            }
        }
        // A kill finds its processes by listing the tree, which misses a test process the shell was starting as the
        // stop came, and one whose parent has ended. It would run on until its tests ended, reading later mutants'
        // active-mutant file, or for good if they hang. Each is still in the shell's group, and the shell, now ended,
        // starts no more. Side by side, killing at random moments in a run's first 400 ms, 51 of 34,213 kills left a
        // helper without this, and none of 34,191 with it. A helper of `swift test` leads its own group, so there this
        // finds only what `swift test` itself left.
        if ending.wasKilled { process.killProcessGroup() }
    }

    /// How long a run that may have ended by a signal from outside waits before it is recorded. Measured: a run is
    /// recorded 1–65 ms after its test process dies, and with SwiftMutator signalled 5–50 ms after the test process,
    /// 8 of 15 such runs were recorded as killed.
    static let outsideSignalWait: UInt64 = 250_000_000

    /// Whether a test process that ended as `exit` says may have ended by a stopping signal sent from outside
    /// SwiftMutator: SIGINT, SIGTERM or SIGHUP. An ordinary test failure exits 1, a crash dies of another signal, and
    /// SwiftMutator's own SIGKILL ends a run for another reason, so none of them wait.
    static func mayHaveEndedByAnOutsideSignal(_ exit: ProcessExit) -> Bool {
        switch exit.reason {
        case .uncaughtSignal:
            return [SIGINT, SIGTERM, SIGHUP].contains(exit.status)

        // swiftly's proxy, and shells, pass a child's signal on as its number or 128 + it.
        case .exit:
            return [2, 15, 129, 130, 143].contains(exit.status)

        @unknown default:
            return false
        }
    }

    /// The note that ends the log of a run that `reason` says was stopped at a line of it, nil for any other.
    private static func noteForRunStopped(
        by reason: TestRunEnding.Reason?,
        after log: String,
        underXcodebuild: Bool
    ) -> String? {
        switch reason {
        case let .failedTest(line):
            noteForRunStopped(at: line, after: log)

        case let .crashed(line):
            noteForRunStopped(atCrash: line, after: log, underXcodebuild: underXcodebuild)

        default:
            nil
        }
    }

    /// The note that ends a stopped run's log: why it ends there, and the line that stopped it. Appended after
    /// the run is classified, so it can't change the outcome. Its lines start with `[SwiftMutator]`, so
    /// `FailedTestLine` doesn't match them if the log is read again.
    static func noteForRunStopped(at failedTestLine: String, after log: String) -> String {
        note(
            stopped: "at its first failed test (stopAtFirstFailure); the tests after it",
            at: failedTestLine,
            after: log
        )
    }

    /// The note that ends the log of a run stopped at a crash, as `noteForRunStopped(at:after:)` does. After a crash,
    /// `swift test` goes on to the test bundles after the one that crashed, and xcodebuild to the tests after the one
    /// that did, in a new runner.
    static func noteForRunStopped(
        atCrash crashLine: String,
        after log: String,
        underXcodebuild: Bool = false
    ) -> String {
        let notRun = underXcodebuild ? "the tests after it" : "the test bundles after it"
        return note(stopped: "at a crash (stopAtFirstFailure); \(notRun)", at: crashLine, after: log)
    }

    /// The note that ends the log of a run that exited with 0 though its log shows tests that never ended
    /// (`UnfinishedTestRun`). It says no more than that, as the log can't tell whether the tests ran.
    static func noteForUnfinishedRun(after log: String) -> String {
        lineBreak(after: log) + """

            [SwiftMutator] This test run exited with a status of 0, but its log shows a test process whose tests \
            never ended, as when code calls exit(0).
            [SwiftMutator] The rest of that process's tests may not have run, so this run counts as a crash.

            """
    }

    /// Appends `note` to the file at `url`. One that can't be written to keeps the log it has: the run's `testLog`
    /// still ends with the note.
    static func append(_ note: String, to url: URL) {
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: Data(note.utf8))
    }

    static func note(stopped how: String, at line: String, after log: String) -> String {
        lineBreak(after: log) + """

            [SwiftMutator] Stopped this test run \(how) did not run.
            [SwiftMutator] The line that stopped it: \(line)

            """
    }

    /// What ends `log`'s last line, if anything has to: a run can end partway through one.
    private static func lineBreak(after log: String) -> String {
        log.isEmpty || log.hasSuffix("\n") ? "" : "\n"
    }
}
