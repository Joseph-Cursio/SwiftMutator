import Foundation

/// The xcodebuild workers' runs with no mutant on, one on each worker's simulator, or on each worker on a Mac, which
/// decide whether they test mutants.
extension SimulatorWorkerSetup {
    /// The name of the log of xcodebuild worker `worker`'s run with no mutant on.
    static func checkRunLogName(ofWorker worker: Int) -> String {
        "no-mutant run worker \(worker).log"
    }

    /// A worker's run with no mutant on, the run before it, if the simulator failed to launch that one, how long both
    /// took, and the file it wrote its output to, none if it never ran.
    struct CheckRun {
        let worker: Int
        let outcome: TestSuiteOutcome
        let testLog: String
        /// Whether it was stopped at `buildTimeout`.
        let timedOut: Bool
        let launchFailure: LaunchFailure?
        let seconds: TimeInterval
        let output: String?

        init(_ worker: Int, _ run: TestRun, launchFailure: LaunchFailure?, seconds: TimeInterval, output: String?) {
            self.worker = worker
            outcome = run.outcome
            testLog = run.testLog
            timedOut = run.ending == .timedOut
            self.launchFailure = launchFailure
            self.seconds = seconds
            self.output = output
        }
    }

    /// The workers that test mutants once `xcodeWorkers`, each on a simulator of `simulators` or on this Mac, have run
    /// the tests with no mutant on (`checkRuns(on:configuration:state:testOutput:)`): all of them, with how long the
    /// slowest run took, and the first line a run printed that looks like a failed test or a crash, which makes such
    /// lines unreliable, as the baseline's does; or one worker on the test command's destination, once a run failed
    /// (`fallingBack(after:keptLog:simulators:configuration:)`). Every run's log is kept. The workers are kept in
    /// `context`'s session before their runs start, so their files are removed however mutation testing ends. A stop
    /// meanwhile throws a CancellationError.
    func checked(
        _ xcodeWorkers: [MuterConfiguration.XcodeWorker],
        simulators: Simulators,
        in context: PerformMutationTesting.RunContext,
        testOutput: (String) -> String
    ) async throws -> Workers {
        let (configuration, state) = (context.configuration, context.state)
        context.session.xcodeWorkers = xcodeWorkers
        let runs = await checkRuns(
            on: xcodeWorkers, configuration: configuration, state: state, testOutput: testOutput
        )
        // Stopping the run kills these runs too, which then fail, but that says nothing about the workers.
        try Task.checkCancellation()
        let logs = keepLogs(of: runs, state: state)

        // The lowest-numbered failure, so the same worker is named whichever run finished first.
        if let failed = runs.first(where: { $0.outcome != .passed || $0.timedOut }) {
            return try await fallingBack(
                after: failed,
                keptLog: logs[failed.worker] != nil,
                simulators: simulators,
                configuration: configuration
            )
        }
        // The runs that printed a line shaped like a failed test or a crash, each with the first such line.
        let printingLookalikes = runs.compactMap { run in
            (FailedTestLine.first(inLog: run.testLog) ?? CrashLine.first(inLog: run.testLog)
                ?? TrapLine.first(inLog: run.testLog) ?? XcodebuildRestartLine.first(inLog: run.testLog))
                .map { (line: $0, log: run.testLog) }
        }
        return Workers(
            count: xcodeWorkers.count,
            unavailable: nil,
            configuration: printingLookalikes.isEmpty
                ? configuration : configuration.withUnreliableFailedTestLines(printedIn: printingLookalikes.map(\.log)),
            xcodeWorkers: xcodeWorkers,
            checkRunSeconds: runs.map(\.seconds).max(),
            lookalike: printingLookalikes.first?.line
        )
    }

    /// Runs the tests with no mutant on, on every one of `xcodeWorkers` at once, each from its own `.xctestrun`, and
    /// returns the runs in worker order. A worker whose `.xctestrun` can't be written fails its run. A run the
    /// simulator failed to launch runs once more on its worker, unless the run is stopped, and the second is returned.
    /// While they run, the heartbeat names those still running once nothing has printed for a while.
    func checkRuns(
        on xcodeWorkers: [MuterConfiguration.XcodeWorker],
        configuration: MuterConfiguration,
        state: AnyMutationTestState,
        testOutput: (String) -> String
    ) async -> [CheckRun] {
        let (testRun, mutatedProject) = (state.projectXCTestRun, state.mutatedProjectDirectoryURL)
        let delegate = ioDelegate, clock = instant
        let places = xcodeWorkers.indices.map(Heartbeat.workerCheckRun)
        let runs = await Heartbeat.naming(places, sending: events, sleep: sleep, instant: instant) { heartbeat in
            await withTaskGroup(of: CheckRun.self) { group in
                for (worker, xcodeWorker) in xcodeWorkers.enumerated() {
                    let workerConfiguration = configuration.forXcodeWorker(xcodeWorker)
                    let fileName = testOutput("no-mutant run worker \(worker)")
                    // A worker's run is given the values and the dependency it uses, not the setup or the state.
                    group.addTask { [delegate, clock] in
                        let run = await Self.checkRun(
                            on: (worker, xcodeWorker),
                            using: workerConfiguration,
                            from: (testRun, mutatedProject),
                            writingTo: fileName,
                            with: (delegate, clock)
                        )
                        heartbeat.ended(on: worker)
                        return run
                    }
                }
                return await group.reduce(into: []) { $0.append($1) }
            }
        }
        return runs.sorted { $0.worker < $1.worker }
    }

    /// One worker's run with no mutant on, from its own `.xctestrun`, written first with no mutant switched on: one
    /// that can't be written fails the run. A run the simulator failed to launch runs once more, as `checkRuns` says.
    private static func checkRun(
        on worker: (number: Int, xcodeWorker: MuterConfiguration.XcodeWorker),
        using configuration: MuterConfiguration,
        from project: (testRun: XCTestRun, mutatedProject: URL),
        writingTo fileName: String,
        with dependencies: (delegate: MutationTestingIODelegate, clock: Instant)
    ) async -> CheckRun {
        let (delegate, clock) = dependencies
        do {
            try await delegate.switchOn(
                schemata: .null, for: project.testRun, at: project.mutatedProject, worker: worker.xcodeWorker
            )
        } catch {
            let why = error.localizedDescription
            let log = "SwiftMutator could not write \(worker.xcodeWorker.testRunFile): \(why)"
            let run = TestRun(outcome: .buildError, testLog: log)
            return CheckRun(worker.number, run, launchFailure: nil, seconds: 0, output: nil)
        }
        let start = clock()
        let (run, launchFailure) = await TestRun.launchedOnceMore(ifNeededWith: configuration) {
            await delegate.runTestsWithoutBuilding(
                using: configuration,
                timeLimit: configuration.buildTimeout,
                savingResultsIntoFileNamed: fileName
            )
        }
        let seconds = PerformMutationTesting.seconds(from: start, to: clock())
        return CheckRun(worker.number, run, launchFailure: launchFailure, seconds: seconds, output: fileName)
    }

    /// Keeps each of `runs`' logs, and that of the run before it that the simulator failed to launch, in the run's log
    /// folder, and gives where each run's is, in worker order.
    func keepLogs(of runs: [CheckRun], state: AnyMutationTestState) -> [String?] {
        runs.map { run in
            let logName = Self.checkRunLogName(ofWorker: run.worker)
            if let failure = run.launchFailure {
                fileManager.keepLog(
                    failure.testLog, named: MutationTestLog.launchFailedFileName(for: logName), state: state
                )
            }
            return fileManager.keepLog(run.testLog, writtenTo: run.output, by: ioDelegate, named: logName, state: state)
        }
    }

    /// One worker, on the test command's destination, once `failed`, a worker's run with no mutant on, didn't pass,
    /// with why, which names its log if it `keptLog`, and, if the `simulators` were made anew as their
    /// `baseNotShutDown`, the destination's simulator, wasn't shut down, how the next run can clone it
    /// (`cloningHint(for:simulators:)`). The simulators are deleted first; a stop meanwhile throws. With none made, the
    /// workers tested on this Mac, and the reason says so (`macFallingBack(after:keptLog:configuration:)`).
    func fallingBack(
        after failed: CheckRun,
        keptLog: Bool,
        simulators: Simulators,
        configuration: MuterConfiguration
    ) async throws -> Workers {
        guard !simulators.made.isEmpty else {
            return Self.macFallingBack(after: failed, keptLog: keptLog, configuration: configuration)
        }
        await workerSimulators.removeAll()
        // A stop while they were deleted.
        try Task.checkCancellation()
        let trouble = SimulatorTrouble.first(inLog: failed.testLog)
        let why = trouble.map { ": \($0.line)" } ?? ""
        let log = keptLog ? " (its log is \(Self.checkRunLogName(ofWorker: failed.worker)))" : ""
        let ended = Self.howItEnded(failed, why: why, buildTimeout: configuration.buildTimeout)
        // The simulator, not what it lacked, failed a run whose log shows it gone or twice failing to launch, or one
        // that never started, as its `.xctestrun` couldn't be written.
        let hint = simulators.baseNotShutDown.flatMap { base in
            failed.timedOut || (trouble == nil && failed.output != nil)
                ? ". \(Self.cloningHint(for: base, simulators: simulators.made.count))"
                : nil
        } ?? ""
        let reason = "worker \(failed.worker)'s run with no mutant on, on its simulator, \(ended)\(log)\(hint)"
        return Workers(count: 1, unavailable: reason, configuration: configuration, xcodeWorkers: [])
    }

    /// How a later run's workers can have clones of `base`, the simulator the test command's first `-destination`
    /// names, which wasn't shut down when their `simulators` were made, so that they were made anew, without its
    /// settings and data, which a check run may have needed. Completes a reason, after a sentence of its own, without
    /// its full stop. Its state is said as simctl listed it, and its UDID names it, as its name may not alone. Whether
    /// it is booted once the run has ended depends on the run: one without parallel testing boots it and leaves it
    /// booted, while parallel testing shuts it down to clone it, so it is to be shut down only if it is booted then.
    static func cloningHint(for base: SimctlDevice, simulators: Int) -> String {
        let state = switch base.state {
        case "Booted": "booted"
        case "Booting": "booting"
        case "Shutting Down": "shutting down"
        case "Creating": "still being created"
        default: "in state \(base.state)"
        }
        let made = simulators == 1
            ? "the worker's simulator was made, so that was a new one"
            : "the workers' simulators were made, so they were new ones"
        return "Your \(base.name) was \(state) when \(made), without its settings and data: if it is booted once this "
            + "run has ended, shut it down (`xcrun simctl shutdown \(base.udid)`), and the next run clones it"
    }
}
