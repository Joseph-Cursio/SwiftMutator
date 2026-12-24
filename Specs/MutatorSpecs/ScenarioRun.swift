import Foundation
import Gherkin
@testable import muterCore

/// A run of the mutants a scenario's `Given` steps describe. It is SwiftMutator's own, from the baseline to the report,
/// but for the test command: no process starts, and each test run ends as the scenario says (`ScriptedTestRuns`).
struct ScenarioRun {
    /// The columns `Given the tests end like this for the mutant on each line:` can have.
    private enum Column: String, CaseIterable {
        case line, first = "first run", again = "run again", third = "third run"
        case ranFirst = "code ran first", ranAgain = "code ran again", ranThird = "code ran third"

        /// Each run's column, and the one that says whether the mutant's code ran in it.
        static let runs: [(ends: Self, ran: Self)] = [(.first, .ranFirst), (.again, .ranAgain), (.third, .ranThird)]
    }

    private var mutants: [ScriptedTestRuns.Mutant] = []
    /// The lines of the mutants from a table, each of whose runs must happen.
    private var linesInTables: Set<Int> = []
    private var workers = 1
    private var timeLimit = 20
    private var baseline = ScriptedTestRuns.passed
    private var baselineInCopy: TestRun?
    private var buildTimeout: Int?
    private var measuresCoverage = false
    private(set) var ended: Ended?
    /// Whether a `Given` step said something of the run.
    private var isDescribed = false

    /// `Given mutationTestWorkers is {int}`.
    mutating func setWorkers(_ count: Int) throws {
        try describe()
        workers = count
    }

    /// `Given mutationTestTimeout is {int}`.
    mutating func setTimeLimit(_ seconds: Int) throws {
        try describe()
        timeLimit = seconds
    }

    /// `Given buildTimeout is {int}`.
    mutating func setBuildTimeout(_ seconds: Int) throws {
        try describe()
        buildTimeout = seconds
    }

    /// `Given the run measured coverage`: its mutants are all in code the tests ran.
    mutating func measureCoverage() throws {
        try describe()
        measuresCoverage = true
    }

    /// `Given the baseline run comes to {string}`, and `… in the second worker's copy`.
    mutating func endBaseline(as words: String, inSecondWorkersCopy: Bool = false) throws {
        try describe()
        let outcomes: [String: TestSuiteOutcome] = [
            "a failed test": .failed, "a crash": .runtimeError, "a build error": .buildError, "a time out": .timeout,
        ]
        guard let outcome = outcomes[words] else {
            let known = outcomes.keys.sorted().map { "\"\($0)\"" }.joined(separator: ", ")
            throw StepFailure("The baseline run can come to \(known), not \"\(words)\".")
        }
        try expect(outcome != .timeout || buildTimeout != nil, "Without buildTimeout, no baseline run times out.")
        let run = TestRun(outcome: outcome, testLog: "", ending: outcome == .timeout ? .timedOut : .exited)
        guard inSecondWorkersCopy else {
            baseline = run
            return
        }
        baselineInCopy = run
    }

    /// `Given the tests end like this for the mutant on each line:`.
    mutating func add(_ table: DataTable) throws {
        try describe()
        let unknown = (table.header ?? []).filter { Column(rawValue: $0) == nil }
        let columns = Column.allCases.map(\.rawValue).joined(separator: ", ")
        try expect(
            unknown.isEmpty,
            "The table can have the columns \(columns), not \(unknown.joined(separator: ", "))."
        )
        for row in try table.hashes() {
            guard let line = row[Column.line.rawValue].flatMap(Int.init), line > (mutants.last?.line ?? 0) else {
                throw StepFailure("Each mutant needs a line of its own, after the one before.")
            }
            // A blank cell ends the mutant's runs, but for the first, which it must have.
            let runs = try Column.runs.map { (row[$0.ends.rawValue] ?? "", row[$0.ran.rawValue]) }
                .enumerated()
                .prefix { $0.offset == 0 || !$0.element.0.isEmpty }
                .map { try Self.ending($0.element.0, codeRan: $0.element.1) }
            let named = Column.runs.count { !(row[$0.ends.rawValue] ?? "").isEmpty }
            try expect(named == runs.count, "The mutant on line \(line) has a third run, but no second.")
            for run in Column.runs where (row[run.ends.rawValue] ?? "").isEmpty {
                try expect(
                    (row[run.ran.rawValue] ?? "").isEmpty,
                    "The mutant on line \(line) has a \"\(run.ran.rawValue)\", but no \"\(run.ends.rawValue)\"."
                )
            }
            mutants.append(.init(line: line, runs: runs))
            linesInTables.insert(line)
        }
    }

    /// `Given {int} mutants loop forever`: every run of theirs times out.
    mutating func addEndlessLoops(_ count: Int) throws {
        try describe()
        let timeout = ScriptedTestRuns.Ending(outcome: .timeout, activated: .ran)
        for _ in 0 ..< count {
            mutants.append(.init(line: (mutants.last?.line ?? 0) + 1, runs: [timeout, timeout]))
        }
    }

    /// `Given {int} other mutants survive`.
    mutating func addSurvivors(_ count: Int) throws {
        try describe()
        for _ in 0 ..< count {
            let survivor = ScriptedTestRuns.Ending(outcome: .passed, activated: .ran)
            mutants.append(.init(line: (mutants.last?.line ?? 0) + 1, runs: [survivor]))
        }
    }

    /// `When the mutants are tested`, and `When the run stops itself`, which it must do only then.
    mutating func testMutants(untilItStops: Bool = false) async throws {
        try requireNotRun()
        try expect(!mutants.isEmpty, "There are no mutants: say how the tests end for each.")
        try expect(
            baselineInCopy == nil || min(workers, mutants.count) > 1,
            "No copy is made for a second worker: the run needs two workers, and two mutants."
        )
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("muterSpecs-\(UUID().uuidString)")
        let project = folder.appendingPathComponent("project", isDirectory: true)
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let tests = ScriptedTestRuns(
            mutants,
            baseline: baseline,
            inSecondWorkersCopy: baselineInCopy ?? ScriptedTestRuns.passed
        )
        let printed = PrintedLines()
        let world = Self.world(runningTestsWith: tests, printingTo: printed, in: project)
        let partial = PartialOutcome()
        let watching = world.events.observe { event in
            if case let .timeoutRerunsStarted(reruns) = event { tests.expect(atOnce: reruns.workers) }
            if case let .mutationTestingEndedEarly(early) = event { partial.keep(early.outcome) }
        }
        defer { watching.cancel() }
        do {
            let outcome = try await world.run { [self] in try await run(in: project) }
            try expect(!untilItStops, "The run doesn't stop: it tested every mutant.")
            try expectEveryRun(in: tests.record)
            ended = Ended(outcome: outcome, error: nil, tests: tests.record, printed: printed.lines)
        } catch MuterError.mutationTestingAborted(let reason) where untilItStops {
            let error = MuterError.mutationTestingAborted(reason: reason)
            ended = Ended(outcome: partial.outcome, error: error, tests: tests.record, printed: printed.lines)
        }
    }

    /// `When the run ends because {string}`: with that error, and nothing is run.
    mutating func end(because ending: RunEnding) throws {
        try requireNotRun()
        try expect(!isDescribed, "An earlier step describes the run, but this step runs nothing.")
        ended = Ended(outcome: nil, error: ending.error, tests: nil, printed: [])
    }

    /// Fails if a table says how a run ends that never happened, as a reader would think it had. Only for a run that
    /// finished: one that stops leaves mutants untested, and a step says which it tested.
    private func expectEveryRun(in record: ScriptedTestRuns.Record) throws {
        for mutant in mutants where linesInTables.contains(mutant.line) {
            let (told, had) = (mutant.runs.count, record.runs[mutant.line, default: 0])
            try expect(had >= told, "\(told) runs of the mutant on line \(mutant.line) have an end, but it had \(had).")
        }
    }

    /// What the `When` step did, or a failure saying that none came first.
    func requireEnded() throws -> Ended {
        guard let ended else {
            throw StepFailure("No mutant is tested: a When step must come before this.")
        }
        return ended
    }

    /// The test runs the `When` step's run asked for, or a failure saying that there were none to ask for.
    func requireTests() throws -> ScriptedTestRuns.Record {
        guard let tests = try requireEnded().tests else {
            throw StepFailure("Nothing was run: only the exit status can be asked about.")
        }
        return tests
    }

    /// Tests the mutants as a run does once they are found, with an observer that reports it.
    private func run(in project: URL) async throws -> MutationTestOutcome {
        let state = MutationTestState()
        state.projectDirectoryURL = project
        state.mutatedProjectDirectoryURL = MutatedProjectNames.copy(of: project, kind: .run)
        state.muterConfiguration = MuterConfiguration(
            executable: "/usr/bin/swift",
            arguments: ["test"],
            testSuiteTimeOut: Double(timeLimit),
            mutationTestWorkers: workers,
            buildTimeout: buildTimeout.map(Double.init)
        )
        state.projectCoverage = measuresCoverage ? Coverage(percent: 80, filesWithoutCoverage: []) : .null
        state.mutationMapping = [mapping(in: state.mutatedProjectDirectoryURL)]
        let observer = MutationTestObserver(runOptions: state.runOptions)
        try observer.start()
        state.loggingDirectory = observer.loggingDirectory
        let step = PerformMutationTesting(
            makeWorkerDirectories: { copy, count in
                count > 0 ? (1 ... count).map { MutatedProjectNames.clone($0, of: copy) } : []
            },
            removeWorkerDirectories: { _ in
                // None was made.
            }
        )
        state.apply(try await step.run(with: state))
        return state.mutationTestOutcome
    }

    /// The mutants in one file of `copy`, each a comparison on its line.
    private func mapping(in copy: URL) -> SchemataMutationMapping {
        let path = copy.appendingPathComponent(ScenarioResults.defaultFile).path
        var mapping = SchemataMutationMapping(filePath: path)
        for mutant in mutants {
            let schema = MutationSchema(
                filePath: path,
                mutationOperatorId: .ror,
                syntaxMutation: [],
                position: MutationPosition(utf8Offset: mutant.line, line: mutant.line, column: 1),
                snapshot: MutationOperator.Snapshot(before: "<", after: "<=", description: "changed < to <=")
            )
            mapping.add([], schema)
        }
        return mapping
    }

    /// The real dependencies, but for those that would run a command, print, or depend on the process's current folder.
    private static func world(
        runningTestsWith tests: ScriptedTestRuns,
        printingTo printed: PrintedLines,
        in project: URL
    ) -> World {
        var world = World()
        world.ioDelegate = tests
        world.fileManager = FileManagerOfAScenario(project)
        world.printer = { printed.append($0) }
        world.errorPrinter = { printed.append($0) }
        world.standardOutIsATerminal = false
        world.commandLineArguments = []
        world.directTestRun = { _, _ in .failure(.init(reason: "a scenario has no test bundles")) }
        world.projectInWorkTree = { _ in nil }
        world.provenance = { _ in
            Provenance(
                swiftMutator: .init(version: "", executablePath: nil, executableSHA256: nil),
                toolchain: .init(testCommandVersion: nil, testExecutableSHA256: nil, environment: [:]),
                processIdentifier: 0,
                host: "",
                arguments: []
            )
        }
        return world
    }

    /// A run that ends with the outcome `words` name, in which the mutant's code ran unless `codeRan` says otherwise.
    private static func ending(_ words: String, codeRan: String?) throws -> ScriptedTestRuns.Ending {
        let known = TestSuiteOutcome.allCases.filter { $0 != .noCoverage }
        guard let outcome = known.first(where: { $0.asMutationTestOutcome == words }) else {
            let names = known.map { "\"\($0.asMutationTestOutcome)\"" }.joined(separator: ", ")
            throw StepFailure("No test run is \"\(words)\". It can be \(names).")
        }
        let ran = codeRan ?? "yes"
        guard let activated = ScenarioResults.activations[ran] else {
            throw StepFailure("Whether a mutant's code ran is yes, no or not known, not \"\(ran)\".")
        }
        return .init(outcome: outcome, activated: activated)
    }

    /// A `Given` step about the run begins with this.
    private mutating func describe() throws {
        try requireNotRun()
        isDescribed = true
    }

    /// A step after the `When` would change nothing, and a reader would think it had.
    private func requireNotRun() throws {
        try expect(ended == nil, "The mutants are already tested: this must come before the When step.")
    }
}
