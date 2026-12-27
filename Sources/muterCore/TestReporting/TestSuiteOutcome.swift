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
    /// `MuterConfiguration.signsPrintedWhilePassing`. `buildErrorsPrintedWhilePassing` are the
    /// build errors' markers it printed, and `statusIsTheTestCommandsOwn` is whether a status of 0 can only mean that
    /// the build and the tests passed (`MuterConfiguration.exitStatusIsTheTestCommandsOwn`).
    /// `unfinishedRunsWhilePassing` is how many test runs the baseline's log showed starting but not ending, or nil if
    /// that isn't checked (`MuterConfiguration.unfinishedRunsWhilePassing`). `checkedSwiftTestingRuns` is how many
    /// Swift Testing runs a run starts whose reports say whether they ended, or nil if none do
    /// (`DirectTestRun.checkedSwiftTestingRuns`).
    static func from(
        testLog: String,
        terminationStatus: Int32,
        timeoutExecution: TestingExecutionResult? = nil,
        signsPrintedWhilePassing: Set<FailureSign> = [],
        buildErrorsPrintedWhilePassing: Set<BuildErrorMarker> = [],
        statusIsTheTestCommandsOwn: Bool = false,
        unfinishedRunsWhilePassing: Int? = nil,
        checkedSwiftTestingRuns: Int? = nil
    ) -> Self {
        // Stopped because a test failed (stopAtFirstFailure): the mutant is killed, whatever the log shows. The
        // log ends where the run was killed, with no summary to count it, and the exit status is our SIGKILL.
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

        // The baseline passed, so a failed test that is counted is the mutant's, whatever else the log holds. A build
        // that failed never counts one, so it says more than a build error's marker, which a test's message can hold.
        if TestCommandReport.countsAFailure(in: testLog) {
            return .failed
        }
        // A test can print a marker too, on a line that looks just like the test command's own. A script can build in
        // each run, and can drop the status, so there every marker counts.
        let nothingFailedToBuild = statusIsTheTestCommandsOwn && terminationStatusIsSuccess(terminationStatus)
        let printedByTests = statusIsTheTestCommandsOwn ? buildErrorsPrintedWhilePassing : []
        if !nothingFailedToBuild, BuildErrorMarker.isIn(testLog, besides: printedByTests) {
            return .buildError
        }
        if TestCommandReport.saysTheTestsFailed(in: testLog) {
            return .failed
        }
        if !terminationStatusIsSuccess(terminationStatus) {
            return .runtimeError
        }
        // The log shows tests that never ended, so the status doesn't say that the mutant passed them.
        let judgedByLog: [UnfinishedTestRun.Framework] = checkedSwiftTestingRuns == nil
            ? [.xctest, .swiftTesting]
            : [.xctest]
        if let unfinishedRunsWhilePassing,
           UnfinishedTestRun.count(in: testLog, of: judgedByLog) > unfinishedRunsWhilePassing {
            return .runtimeError
        }
        // A mutant can keep a run from finishing its report, as by closing its file, though its tests all ended. The
        // log then shows an end for every run.
        if let checkedSwiftTestingRuns, testLog.contains(DirectTestRun.noReportNotice),
           UnfinishedTestRun.ends(in: testLog, of: .swiftTesting) < checkedSwiftTestingRuns {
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
        if TestCommandReport.countsAFailure(in: testLog) || TestCommandReport.saysTheTestsFailed(in: testLog) {
            return .failed
        }
        let signs = FailureSign.all(in: testLog).subtracting(printed)
        if signs.contains(where: \.isFailedTest) {
            return .failed
        }
        return signs.isEmpty ? .timeout : .runtimeError
    }

    private static func terminationStatusIsSuccess(_ terminationStatus: Int32) -> Bool {
        terminationStatus == 0
    }
}
