import Foundation

private enum TestingBuildSystem {
    case xcodebuild
    case buck
    case swift
}

enum TestSuiteOutcome: String, Codable, CaseIterable {
    /// Mutant survived
    case passed
    /// Mutant killed
    case failed
    case buildError
    case runtimeError
    case noCoverage
    case timeout

    var asMutationTestOutcome: String {
        switch self {
        case .passed:
            return "mutant survived"

        case .failed:
            return "mutant killed (test failure)"

        case .buildError:
            return "build error"

        case .runtimeError:
            return "mutant killed (runtime error)"

        case .noCoverage:
            return "skipped (no coverage)"

        case .timeout:
            return "time out"
        }
    }

    /// This run's verdict, given whether its mutant's block ran (`TestRun.activated`): a survivor whose block didn't is
    /// not covered, as no test reached it. A results line records the run's own outcome and `activated`, so that it
    /// still reads as a survivor to anything older. Both count alike in the score.
    func judged(activated: MutantActivation) -> Self {
        self == .passed && activated == .didNotRun ? .noCoverage : self
    }

    /// `signsPrintedWhilePassing` are the signs of a kill that a passing baseline printed though no test failed; see
    /// `MuterConfiguration.signsPrintedWhilePassing`.
    static func from(
        testLog: String,
        terminationStatus: Int32,
        timeoutExecution: TestingExecutionResult? = nil,
        signsPrintedWhilePassing: Set<FailureSign> = []
    ) -> Self {
        // Stopped because a test failed (stopAtFirstFailure): the mutant is killed, whatever the log shows. The
        // log ends where the run was killed, with no summary for testFailureRegEx, and the exit status is our SIGKILL.
        if timeoutExecution == .stoppedAtFirstFailure {
            return .failed
        }
        // Stopped at a test process's crash (stopAtFirstFailure), before any failed test: as a finished run with that
        // crash and no failed test would be. Only a test process that died of a crash's signal stops a run
        // (`CrashLine`), and under xcodebuild the lines a stopped run's crash shows below too (`TrapLine`,
        // `XcodebuildRestartLine`), while failed-test lines are reliable.
        if timeoutExecution == .stoppedAtCrash {
            return .runtimeError
        }

        if timeoutExecution == .timeout {
            return outcomeOfStoppedRun(testLog, ignoring: signsPrintedWhilePassing)
        }

        if logContainsBuildError(testLog) {
            return .buildError
        }
        if logContainsTestFailure(testLog) {
            return .failed
        }
        if !terminationStatusIsSuccess(terminationStatus) {
            return .runtimeError
        }

        return .passed
    }

    /// A run stopped at the time limit has no exit status of its own, so only what its log already shows can say the
    /// mutant was killed: a summary that counts a failure, or for a run stopped before that, a sign of a failed test or
    /// of a crash (`FailureSign`), but for those the passing baseline printed too. A crash is common here:
    /// after one, xcodebuild collects diagnostics and relaunches the runner for each remaining test, which can take
    /// several times as long as the baseline run the limit is derived from.
    private static func outcomeOfStoppedRun(_ testLog: String, ignoring printed: Set<FailureSign>) -> Self {
        if logContainsTestFailure(testLog) {
            return .failed
        }
        let signs = FailureSign.all(in: testLog).subtracting(printed)
        if signs.contains(where: \.isFailedTest) {
            return .failed
        }
        return signs.isEmpty ? .timeout : .runtimeError
    }

    private static func logContainsTestFailure(_ testLog: String) -> Bool {
        let entireTestLog = NSRange(testLog.startIndex..., in: testLog)
        let numberOfFailureMessages = testFailureRegEx.numberOfMatches(in: testLog, options: [], range: entireTestLog)
        return numberOfFailureMessages > 0 ||
            testLog.contains(testFailedMessage(from: .xcodebuild)) ||
            testLog.contains(testFailedMessage(from: .buck))
    }

    private static func testFailedMessage(from testingBuildSystem: TestingBuildSystem) -> String {
        switch testingBuildSystem {
        case .xcodebuild: return "** TEST FAILED **"
        case .buck: return "TESTS FAILED: "
        case .swift: return " failures "
        }
    }

    /// A summary that counts a failure. XCTest's names its skipped tests first, as `Executed 85 tests, with 3 tests
    /// skipped and 1 failure (0 unexpected)`, so its failures can follow `and` as well as `with`.
    private static var testFailureRegEx: NSRegularExpression {
        NSRegularExpression.regexWithPattern(
            #"test\(s\)? failed|with ([1-9][0-9]*) (failure|issue)|with ([1-9][0-9]*) tests? failed"#
                + #"|skipped and ([1-9][0-9]*) failure"#
        )
    }

    private static func terminationStatusIsSuccess(_ terminationStatus: Int32) -> Bool {
        terminationStatus == 0
    }

    private static func logContainsBuildError(_ testLog: String) -> Bool {
        testLog.contains("xcodebuild: error:") ||
            testLog.contains("error: terminated") ||
            testLog.contains("failed with a nonzero exit code") ||
            testLog.contains("Testing cancelled because the build failed") ||
            testLog.contains("Command failed with exit code 1.")
    }
}
