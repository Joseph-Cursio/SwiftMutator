import Foundation

/// The baseline, which builds the project, without any mutant that doesn't compile (`CompileRecovery`), and the results
/// of those mutants.
extension PerformMutationTesting {
    /// The baseline's last run, once no mutant that fails its build is left in the code: its outcome and log, the
    /// seconds it took, and the mutants taken out of the build, by switch ID.
    struct BaselineRun {
        let outcome: TestSuiteOutcome
        let testLog: String
        let seconds: TimeInterval
        let leftOut: [String: LeftOutMutant]
    }

    /// The baseline, with any mutant that fails its build taken out of the code, until it no longer fails on one
    /// (`CompileRecovery`): its outcome and log, the seconds it took, and those mutants, with any `BuildForTesting`
    /// took out. Only the last run is timed: it is what a mutant's run costs, with failed builds' costs behind it.
    /// It is timed on the monotonic clock, less any suspension, as a mutant's run is, so a Mac that sleeps through it
    /// doesn't lengthen the default time limit it sets for build systems other than SwiftPM (#181).
    /// xcodebuild's build came first, in `BuildForTesting`: a rewrite here would leave the tests it copied out of date.
    /// A run stopped at `buildTimeout` stops mutation testing: its log, cut short, says nothing about which mutants
    /// don't compile. While it runs, the heartbeat names it once nothing has printed for a while, timed from the
    /// current build's start, both launches included, as `seconds` is: without `buildTimeout`, a baseline that hangs
    /// would be silent. Each run uses `configuration`, `state`'s with the facts that decide whether mutants' runs stop
    /// at their first failed test (`withStopFacts(_:)`, `MuterConfiguration.withMacWorkerFact(given:)`).
    func baselineLeavingOutMutants(
        state: AnyMutationTestState,
        configuration: MuterConfiguration
    ) async throws -> BaselineRun {
        var recovery = state.muterConfiguration.buildSystem == .xcodebuild ? nil : CompileRecovery(of: state)
        var started = instant()
        heartbeat.beginAlone(Heartbeat.baselineRun, at: started)
        let beating = beat()
        defer { beating.cancel() }
        var (outcome, testLog) = try await baseline(state: state, configuration: configuration)
        while outcome != .passed, var trying = recovery {
            let buildLog = MutationTestLog.failedBuildFileName(trying.failedBuilds + 1)
            guard let count = try await trying.takeOutMutants(
                failing: testLog,
                keptAs: buildLog,
                testsMayHaveRun: true
            ) else { break }
            recovery = trying
            fileManager.keepLog(testLog, named: buildLog, state: state)
            if count > 0 { events.send(.buildingAgainWithoutMutants(count: count)) }
            if trying.switchedInAClosure > 0 || trying.switchedInAChain > 0 {
                events.send(.buildingAgainWithSwitchesMoved(
                    inAClosure: trying.switchedInAClosure, inAChain: trying.switchedInAChain
                ))
            }
            started = instant()
            heartbeat.beginAlone(Heartbeat.baselineRun, at: started)
            (outcome, testLog) = try await baseline(state: state, configuration: configuration)
        }
        if outcome != .passed, recovery?.stopsAtTheMostBuilds == true {
            events.send(.stoppedTakingOutMutants(afterBuilds: CompileRecovery.maximumBuilds))
        }
        let seconds = seconds(since: started)
        heartbeat.endAll()
        return BaselineRun(
            outcome: outcome,
            testLog: testLog,
            seconds: seconds,
            leftOut: state.mutantsLeftOut.merging(recovery?.leftOut ?? [:]) { first, _ in first }
        )
    }

    /// The baseline run's outcome and log, which is kept, whatever it comes to. A baseline the simulator failed to
    /// launch says nothing about the tests either, so it runs once more, as a mutant's run does
    /// (`SimulatorTrouble.launch`), and the first run's log is kept and sent, whatever the second comes to. The caller
    /// times both runs: the first paid for the build. A stop throws, and leaves the output where it ran. So does a run
    /// stopped at `buildTimeout`, once its log is kept: it stops mutation testing. It runs with `configuration`.
    private func baseline(
        state: AnyMutationTestState,
        configuration: MuterConfiguration
    ) async throws -> (outcome: TestSuiteOutcome, testLog: String) {
        let output = testOutput(named: "baseline run", state: state)
        let (baseline, launchFailure) = await TestRun.launchedOnceMore(ifNeededWith: configuration) {
            await ioDelegate.benchmarkTests(using: configuration, savingResultsIntoFileNamed: output)
        }
        // Stopping the run kills the baseline run, which then fails, but that says nothing about the project's tests.
        try Task.checkCancellation()
        // Now, so that a stop before the mutants' runs, or a failed baseline's abort, still has it.
        let logPath = fileManager.keepLog(
            baseline.testLog, writtenTo: output, by: ioDelegate, named: MutationTestLog.baselineFileName, state: state
        )
        if let launchFailure {
            let keptFileName = MutationTestLog.launchFailedFileName(for: MutationTestLog.baselineFileName)
            fileManager.keepLog(launchFailure.testLog, named: keptFileName, state: state)
            let log = MutationTestLog(
                mutationPoint: .none,
                testLog: launchFailure.testLog,
                timePerBuildTestCycle: .none,
                remainingMutationPointsCount: .none,
                keptFileName: keptFileName
            )
            events.send(.baselineRepeatedAfterLaunchFailure(line: launchFailure.line, log: log))
        }
        if baseline.ending == .timedOut, let seconds = state.muterConfiguration.buildTimeout {
            throw MuterError.mutationTestingAborted(reason: .buildTimeoutReached(
                step: .baseline, seconds: seconds, output: baseline.testLog, log: logPath
            ))
        }
        return (baseline.outcome, baseline.testLog)
    }

    /// Records as a build error each mutant `plan` was to test that `leftOut` holds, as it wasn't in the build, with
    /// its log, which says why, and says which they were, sending what a tested mutant's result sends but its test log:
    /// no progress bar or lines count it, as they don't a kept result. So a mutant with a kept result keeps it, and has
    /// one result. Never counts toward the build errors in a row that stop mutation testing, which say a mutant's run
    /// failed to build.
    func keepLeftOut(
        _ leftOut: [String: LeftOutMutant],
        testing plan: ResumePlan,
        of jobs: [MutantJob],
        in session: TestingSession,
        state: AnyMutationTestState
    ) {
        session.notInTheBuild = Set(jobs.indices.filter { leftOut[jobs[$0].schema.id] != nil })
        var mutants: [MutantsLeftOut.Mutant] = []
        for index in plan.toRun {
            let job = jobs[index]
            guard let mutant = leftOut[job.schema.id] else { continue }
            let key = session.keys[index]
            let logName = MutationTestLog.keptFileName(for: key)
            var line = MutantResult.leftOutOfTheBuild(
                key: key,
                schema: job.schema,
                recorded: MutantResult.Recording(session: session.number, finishedAt: now()),
                log: logName,
                fileSHA256: state.projectTree?.files[key.path]
            )
            line.leftOutWithOthers = mutant.blame != .itself
            write(line, in: session, isAMutant: true)
            var outcome = Self.outcome(
                .buildError, of: job, key: key, state: state, summary: RunSummary(killingTests: nil, durationSeconds: 0)
            )
            outcome.leftOutWithOthers = mutant.blame != .itself
            session.outcomes[index] = outcome
            session.leftOut += 1
            let logPath = fileManager.keepLog(mutant.log, named: logName, state: state)
            events.send(.newMutationTestOutcomeAvailable(outcome))
            mutants.append(MutantsLeftOut.Mutant(key: key, change: job.schema.snapshot.description, mutant: mutant))
            if state.selectedMutant != nil {
                sendOneMutantLeftOut(job, keyed: key, as: outcome, log: (mutant.log, logPath), state: state)
            }
        }
        // One mutant's run says it in its verdict.
        if !mutants.isEmpty, state.selectedMutant == nil {
            let toTest = plan.leavingOut { leftOut[jobs[$0].schema.id] != nil }.toRun.count
            events.send(.mutantsLeftOutOfTheBuild(MutantsLeftOut(mutants: mutants, toTest: toTest)))
        }
    }

    /// Sends what the end of the run prints of the one mutant `--mutant` tests, `job`'s, keyed `key`, when it was left
    /// out of the build: `outcome`, its build error, and the log that says why, kept at `log.path` if anywhere.
    private func sendOneMutantLeftOut(
        _ job: MutantJob,
        keyed key: MutantKey,
        as outcome: MutationTestOutcome.Mutation,
        log: (text: String, path: String?),
        state: AnyMutationTestState
    ) {
        events.send(
            .oneMutantTested(OneMutantRun(
                key: key,
                switchID: job.schema.id,
                snapshot: job.schema.snapshot,
                change: change(of: job.schema, key: key, in: outcome, state: state),
                outcome: .buildError,
                killingTests: nil,
                seconds: 0,
                timeoutSeconds: nil,
                testLog: log.text,
                logPath: log.path,
                mutatedProject: state.mutatedProjectDirectoryURL.path,
                buildSystem: state.muterConfiguration.buildSystem,
                testCommand: [state.muterConfiguration.testCommandExecutable]
                    + state.muterConfiguration.testCommandArguments,
                leftOutOfTheBuild: true
            ))
        )
    }

    /// What the report shows of a mutant's run beyond its outcome: the tests that killed it, the seconds it took, and,
    /// for a kept result, where it was tested.
    struct RunSummary {
        let killingTests: MutationTestOutcome.KillingTests?
        let durationSeconds: Double
        var reusedFrom: ReusedFrom?
    }

    /// The outcome of `job`'s mutant, keyed `key`, which `testSuiteOutcome` says, given whether its block ran
    /// (`activated`), with what `summary` says of its run, as the report shows it.
    static func outcome(
        _ testSuiteOutcome: TestSuiteOutcome,
        of job: MutantJob,
        key: MutantKey,
        state: AnyMutationTestState,
        summary: RunSummary,
        activated: MutantActivation = .unknown
    ) -> MutationTestOutcome.Mutation {
        var mutation = MutationTestOutcome.Mutation(
            testSuiteOutcome: testSuiteOutcome.judged(activated: activated),
            mutationPoint: MutationPoint(
                mutationOperatorId: job.schema.mutationOperatorId,
                filePath: job.schema.filePath,
                position: job.schema.position
            ),
            mutationSnapshot: job.schema.snapshot,
            originalProjectDirectoryUrl: state.projectDirectoryURL,
            mutatedProjectDirectoryURL: state.mutatedProjectDirectoryURL,
            killingTests: summary.killingTests,
            reusedFrom: summary.reusedFrom,
            key: key,
            durationSeconds: summary.durationSeconds
        )
        mutation.activated = activated
        return mutation
    }

    /// What `schema`'s mutant, keyed `key`, changes, as `MutantDiff` finds it in its original file, `outcome`'s, never
    /// the copy, whose code holds every switch. As its snapshot gives it when the original file can't be read, or can't
    /// be told to be as the mutant was found in it: a test plan's file that changed since the plan was made, let
    /// through by `--plan-ignoring`, and one that a plan doesn't record, as a plan in format 0 records none.
    func change(
        of schema: MutationSchema,
        key: MutantKey,
        in outcome: MutationTestOutcome.Mutation,
        state: AnyMutationTestState
    ) -> [String] {
        let fallback = MutantDiff.fallback(snapshot: schema.snapshot, mutationOperatorId: schema.mutationOperatorId)
        guard let data = fileManager.contents(atPath: outcome.originalProjectPath),
              let original = String(data: data, encoding: .utf8)
        else { return fallback }
        if let plan = state.testPlan {
            // A file with mutants that is a symbolic link is recorded by what its link's file held.
            let planned = plan.linkedFiles?[key.path] ?? plan.sources?.files[key.path]
            guard planned == FileDigest.sha256(of: data) else { return fallback }
        }
        return MutantDiff.lines(
            original: original,
            snapshot: schema.snapshot,
            mutationOperatorId: schema.mutationOperatorId,
            line: key.line,
            column: key.column
        ) ?? fallback
    }
}
