import Foundation
import Gherkin
@testable import muterCore

/// A run of the mutants a scenario's `Given` steps describe. It is SwiftMutator's own, from the baseline to the report,
/// but for the test command: no process starts, and each test run ends as the scenario says (`ScriptedTestRuns`).
struct ScenarioRun {
    /// The columns `Given the tests end like this for the mutant on each line:` can have.
    private enum Column: String, CaseIterable {
        case line, first = "first run", again = "run again"
        case ranFirst = "code ran first", ranAgain = "code ran again"
    }

    /// What the run did and said.
    struct Finished {
        let outcome: MutationTestOutcome
        let tests: ScriptedTestRuns.Record
        /// Every line it printed, without colour codes.
        let printed: [String]
    }

    private var mutants: [ScriptedTestRuns.Mutant] = []
    private var workers = 1
    private var timeLimit = 20
    private(set) var finished: Finished?

    /// `Given mutationTestWorkers is {int}`.
    mutating func setWorkers(_ count: Int) throws {
        try requireNotRun()
        workers = count
    }

    /// `Given mutationTestTimeout is {int}`.
    mutating func setTimeLimit(_ seconds: Int) throws {
        try requireNotRun()
        timeLimit = seconds
    }

    /// `Given the tests end like this for the mutant on each line:`.
    mutating func add(_ table: DataTable) throws {
        try requireNotRun()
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
            let again = row[Column.again.rawValue] ?? ""
            mutants.append(.init(
                line: line,
                first: try Self.ending(row[Column.first.rawValue] ?? "", codeRan: row[Column.ranFirst.rawValue]),
                again: again.isEmpty ? nil : try Self.ending(again, codeRan: row[Column.ranAgain.rawValue])
            ))
        }
    }

    /// `Given {int} mutants loop forever`: every run of theirs times out.
    mutating func addEndlessLoops(_ count: Int) throws {
        try requireNotRun()
        let timeout = ScriptedTestRuns.Ending(outcome: .timeout, activated: .ran)
        for _ in 0 ..< count {
            mutants.append(.init(line: (mutants.last?.line ?? 0) + 1, first: timeout, again: timeout))
        }
    }

    /// `Given {int} other mutants survive`.
    mutating func addSurvivors(_ count: Int) throws {
        try requireNotRun()
        for _ in 0 ..< count {
            let survivor = ScriptedTestRuns.Ending(outcome: .passed, activated: .ran)
            mutants.append(.init(line: (mutants.last?.line ?? 0) + 1, first: survivor, again: nil))
        }
    }

    /// `When the mutants are tested`.
    mutating func testMutants() async throws {
        try requireNotRun()
        try expect(!mutants.isEmpty, "There are no mutants: say how the tests end for each.")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("muterSpecs-\(UUID().uuidString)")
        let project = folder.appendingPathComponent("project", isDirectory: true)
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let tests = ScriptedTestRuns(mutants)
        let printed = PrintedLines()
        let world = Self.world(runningTestsWith: tests, printingTo: printed, in: project)
        let watching = world.events.observe { event in
            if case let .timeoutRerunsStarted(reruns) = event { tests.expect(atOnce: reruns.workers) }
        }
        defer { watching.cancel() }
        let outcome = try await world.run { [self] in try await run(in: project) }
        finished = Finished(outcome: outcome, tests: tests.record, printed: printed.lines)
    }

    /// What the `When` step did, or a failure saying that none came first.
    func requireFinished() throws -> Finished {
        guard let finished else {
            throw StepFailure("No mutant is tested: a When step must come before this.")
        }
        return finished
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
            mutationTestWorkers: workers
        )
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

    /// A run that ends with the outcome `words` name, in which the mutant's code ran unless `codeRan` is `no`.
    private static func ending(_ words: String, codeRan: String?) throws -> ScriptedTestRuns.Ending {
        let known = TestSuiteOutcome.allCases.filter { $0 != .noCoverage }
        guard let outcome = known.first(where: { $0.asMutationTestOutcome == words }) else {
            let names = known.map { "\"\($0.asMutationTestOutcome)\"" }.joined(separator: ", ")
            throw StepFailure("No test run is \"\(words)\". It can be \(names).")
        }
        let ran = codeRan ?? "yes"
        try expect(["yes", "no"].contains(ran), "Whether a mutant's code ran is yes or no, not \"\(ran)\".")
        return .init(outcome: outcome, activated: ran == "yes" ? .ran : .didNotRun)
    }

    /// A step after the `When` would change nothing, and a reader would think it had.
    private func requireNotRun() throws {
        try expect(finished == nil, "The mutants are already tested: this must come before the When step.")
    }
}
