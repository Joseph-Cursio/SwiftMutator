import Foundation
@testable import muterCore

/// The test command of a scenario's run. Each run of a mutant's tests ends as the scenario says, within moments, and so
/// does the baseline. A run's workers use it at the same time, so what it keeps is behind `lock`.
final class ScriptedTestRuns: MutationTestingIODelegate, @unchecked Sendable {
    /// How a test run ends, and whether the mutant's code ran in it.
    struct Ending {
        let outcome: TestSuiteOutcome
        let activated: MutantActivation
    }

    /// The mutant on `line`, and how each of its runs ends, in order. There should be no more of them.
    struct Mutant {
        let line: Int
        let runs: [Ending]
    }

    /// What the run asked for.
    struct Record {
        /// How many runs the mutant on each line had.
        var runs: [Int: Int] = [:]
        /// The lines of the mutants tested again, in the order those runs started.
        var linesTestedAgain: [Int] = []
        /// The most of those that ran at once.
        var mostAtOnce = 0
        /// Whether one started before every mutant's first run had ended.
        var startedTooEarly = false
        /// The time limit of each run with a mutant on, in seconds.
        var timeLimits: [Double?] = []
    }

    private let mutants: [Int: Mutant]
    private let baseline: TestRun
    /// The second worker's, in the first of the copies made for the workers after the first.
    private let baselineInCopy: TestRun
    private let lock = NSLock()
    private var kept = Record()
    private var firstRunsEnded = 0
    private var runningAgain = 0
    /// How many the run says it tests again at once.
    private var expectedAtOnce = 1

    var record: Record { lock.withLock { kept } }
    private var asManyAtOnceAsExpected: Bool { lock.withLock { kept.mostAtOnce >= expectedAtOnce } }

    init(_ mutants: [Mutant], baseline: TestRun, inSecondWorkersCopy baselineInCopy: TestRun) {
        self.baseline = baseline
        self.baselineInCopy = baselineInCopy
        self.mutants = Dictionary(uniqueKeysWithValues: mutants.map { ($0.line, $0) })
    }

    /// The run says it now tests timeouts again, `count` at once. Each of those runs then goes on until that many do,
    /// and a moment more.
    func expect(atOnce count: Int) {
        lock.withLock { expectedAtOnce = count }
    }

    func runTestSuite(
        withSchemata schemata: MutationSchema,
        using configuration: MuterConfiguration,
        savingResultsIntoFileNamed _: String
    ) async -> TestRun {
        let line = schemata.position.line
        let number = start(line, limit: configuration.testSuiteTimeout)
        let isFirst = number == 1
        if isFirst, mutants[line]?.runs.first?.outcome == .timeout {
            // The earlier the mutant, the longer, so that the timeouts of runs at once don't end in the mutants' order.
            let later = mutants.values.count { $0.line > line && $0.runs.first?.outcome == .timeout }
            await Self.wait(milliseconds: 5 * later)
        } else if !isFirst {
            // As long as it takes the others to start, but not for ever, so that a run with too few at once shows it.
            for _ in 0 ..< 500 where !asManyAtOnceAsExpected {
                await Self.wait(milliseconds: 10)
            }
            // Then a moment more, so that a run with too many at once shows it too.
            await Self.wait(milliseconds: 20)
        }
        end(isFirst: isFirst)
        guard let runs = mutants[line]?.runs, let ending = runs.dropFirst(number - 1).first else {
            return TestRun(outcome: .buildError, testLog: "The scenario doesn't say how this run ends.")
        }
        return TestRun(
            outcome: ending.outcome,
            testLog: "",
            ending: ending.outcome == .timeout ? .timedOut : .exited,
            activated: ending.activated
        )
    }

    func runTestSuite(
        withSchemata schemata: MutationSchema,
        using configuration: MuterConfiguration,
        savingResultsIntoFileNamed fileName: String,
        workingDirectory _: URL
    ) async -> TestRun {
        await runTestSuite(withSchemata: schemata, using: configuration, savingResultsIntoFileNamed: fileName)
    }

    func benchmarkTests(using _: MuterConfiguration, savingResultsIntoFileNamed _: String) -> TestRun {
        baseline
    }

    func benchmarkTests(
        using _: MuterConfiguration,
        savingResultsIntoFileNamed _: String,
        workingDirectory: URL
    ) -> TestRun {
        workingDirectory.lastPathComponent.hasSuffix("_worker1.noindex") ? baselineInCopy : Self.passed
    }

    func runTestsWithoutBuilding(
        using _: MuterConfiguration,
        timeLimit _: TimeInterval?,
        savingResultsIntoFileNamed _: String
    ) -> TestRun {
        Self.passed
    }

    func runControlTests(
        using _: MuterConfiguration,
        savingResultsIntoFileNamed _: String,
        workingDirectory _: URL?
    ) -> TestRun {
        Self.passed
    }

    func switchOn(schemata _: MutationSchema, for _: XCTestRun, at _: URL, named _: String) {
        // Only xcodebuild's runs need it.
    }

    /// No run writes a file, so there is none to move.
    func keepOutput(at _: String, as _: String?, heading _: String) -> Bool { false }

    private static func wait(milliseconds: Int) async {
        // It throws only once the run is cancelled, which then waits for nothing.
        try? await Task.sleep(nanoseconds: UInt64(milliseconds) * 1_000_000)
    }

    /// Which run of the mutant on `line` this is, from 1.
    private func start(_ line: Int, limit: Double?) -> Int {
        lock.withLock {
            let number = kept.runs[line, default: 0] + 1
            kept.runs[line] = number
            kept.timeLimits.append(limit)
            guard number > 1 else { return number }
            kept.linesTestedAgain.append(line)
            kept.startedTooEarly = kept.startedTooEarly || firstRunsEnded < mutants.count
            runningAgain += 1
            kept.mostAtOnce = max(kept.mostAtOnce, runningAgain)
            return number
        }
    }

    private func end(isFirst: Bool) {
        lock.withLock {
            if isFirst { firstRunsEnded += 1 } else { runningAgain -= 1 }
        }
    }

    static var passed: TestRun { TestRun(outcome: .passed, testLog: "") }
}
