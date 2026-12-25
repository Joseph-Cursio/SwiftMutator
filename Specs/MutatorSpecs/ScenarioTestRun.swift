import Foundation
import Gherkin
@testable import muterCore

/// A mutant's test run, as a scenario's `Given` steps describe it, and what a run would make of it. Nothing is run: the
/// log is what the test command wrote, and SwiftMutator's own code reads it.
struct ScenarioTestRun {
    /// How the run ends, if nothing in its log stops it first.
    private enum End {
        case exit(status: Int32)
        case timeLimit
    }

    /// What the run came to.
    struct Result {
        let outcome: TestSuiteOutcome
        /// The line of the log SwiftMutator stopped it at, without colour codes, or nil if it went to its end.
        let stoppingLine: String?
    }

    /// The test commands a scenario can name. Each can stop at a failed test: xcodebuild's tests on a simulator.
    static let testCommands: KeyValuePairs = [
        "SwiftPM": MuterConfiguration(executable: "/usr/bin/swift", arguments: ["test"]),
        "xcodebuild": MuterConfiguration(
            executable: "/usr/bin/xcodebuild",
            arguments: ["-destination", "platform=iOS Simulator,name=iPhone 17 Pro"]
        ),
    ]

    /// A script that runs the tests, which SwiftMutator knows nothing of.
    private static let script = MuterConfiguration(executable: "/bin/run-tests.sh", arguments: [])

    private var hasATestCommand = false
    private var log: String?
    private var end: End?
    private var baselineLog: String?
    private var configuration = Self.testCommands[0].value
    private var result: Result?

    /// `Given a mutant's test run logs:`. A doc string ends without a line break, unlike a test command's last line.
    mutating func write(_ text: String) throws {
        try requireNotClassified()
        log = "\(text)\n"
    }

    /// `Given it exits with status {int}`.
    mutating func exit(withStatus status: String) throws {
        guard let code = Int32(status) else {
            throw StepFailure("\(status) is no exit status.")
        }
        try finish(.exit(status: code))
    }

    /// `Given it reaches the time limit`.
    mutating func reachTheTimeLimit() throws {
        try finish(.timeLimit)
    }

    /// `Given the tests run with {word}`.
    mutating func runTests(with name: String) throws {
        try requireNotClassified()
        guard let command = Self.testCommands.first(where: { $0.key == name })?.value else {
            let names = Self.testCommands.map(\.key).joined(separator: " or ")
            throw StepFailure("The tests can run with \(names), not \"\(name)\".")
        }
        try run(command)
    }

    /// `Given a script runs the tests`.
    mutating func runTestsWithAScript() throws {
        try requireNotClassified()
        try run(Self.script)
    }

    private mutating func run(_ command: MuterConfiguration) throws {
        guard !hasATestCommand else {
            throw StepFailure("The tests already run with another command.")
        }
        hasATestCommand = true
        let goesToItsEnd = configuration.stopAtFirstFailure == .disabled
        configuration = goesToItsEnd ? command.withoutStoppingAtFirstFailure() : command
        try requirePassingBaseline()
    }

    /// `Given stopAtFirstFailure is off`.
    mutating func goToTheEnd() throws {
        try requireNotClassified()
        configuration = configuration.withoutStoppingAtFirstFailure()
    }

    /// `Given the passing baseline logs:`.
    mutating func writeBaseline(_ text: String) throws {
        try requireNotClassified()
        baselineLog = "\(text)\n"
        try requirePassingBaseline()
    }

    /// A baseline that didn't pass would have ended mutation testing before any mutant. Whether one does can depend on
    /// the test command, so this is checked again when that changes.
    private func requirePassingBaseline() throws {
        guard let baselineLog else { return }
        let outcome = TestSuiteOutcome.from(
            testLog: baselineLog,
            terminationStatus: 0,
            statusIsTheTestCommandsOwn: configuration.exitStatusIsTheTestCommandsOwn
        )
        guard outcome == .passed else {
            throw StepFailure("A baseline with this log doesn't pass: it is \"\(outcome.asMutationTestOutcome)\".")
        }
    }

    /// `When the run is classified`: follows the log as a run does, unless a mutant's run goes to its end, then judges
    /// how the run ended. A line that stops a run always stops this one. A real run that ends by itself within a
    /// `TestLogFollower.pollInterval` of the line isn't stopped, and is judged by its end.
    mutating func classify() async throws {
        guard let log else {
            throw StepFailure("There is no test run: `Given a mutant's test run logs:` must come first.")
        }
        guard let end else {
            throw StepFailure("The run doesn't end: say what status it exits with, or that it reaches the time limit.")
        }
        var configuration = configuration
        // A run always has a baseline that passed: with no log given, one that printed nothing of note.
        configuration = configuration.withoutCounting(signsPrintedIn: [baselineLog ?? ""])
        if let baselineLog {
            let stoppingLine = FailureLookalike.first(inPassingLog: baselineLog)
            if stoppingLine != nil {
                configuration = configuration.withUnreliableFailedTestLines()
            }
        }
        let ending = TestRunEnding()
        if configuration.stopsAtFirstFailure,
           let stop = try await Self.firstStop(in: log, underXcodebuild: configuration.buildSystem == .xcodebuild) {
            _ = ending.record(stop)
        }
        // SwiftMutator kills a run it stops, which is then its exit status.
        var status = SIGKILL
        switch end {
        case .timeLimit:
            _ = ending.record(.timedOut)

        case let .exit(code):
            if ending.record(.exited) { status = code }
        }
        result = Result(
            outcome: TestSuiteOutcome.from(
                testLog: log,
                terminationStatus: status,
                timeoutExecution: try ending.executionResult(),
                signsPrintedWhilePassing: configuration.signsPrintedWhilePassing,
                buildErrorsPrintedWhilePassing: configuration.buildErrorsPrintedWhilePassing,
                statusIsTheTestCommandsOwn: configuration.exitStatusIsTheTestCommandsOwn,
                unfinishedRunsWhilePassing: configuration.unfinishedRunsWhilePassing
            ),
            stoppingLine: ending.reason.flatMap(Self.line)
        )
    }

    /// What the `When` step made of the run, or a failure saying that none came first.
    func requireResult() throws -> Result {
        guard let result else {
            throw StepFailure("The run isn't classified: a When step must come before this.")
        }
        return result
    }

    /// What stops a run with `log`, as `TestLogFollower` finds it, or nil if nothing does. A follower reads on until it
    /// is cancelled, so the log it is given ends with a failed test of its own, which it reaches if nothing stops it
    /// before.
    private static func firstStop(in log: String, underXcodebuild: Bool) async throws -> TestRunEnding.Reason? {
        let lastLine = "Test Case '-[muterSpecs.\(UUID().uuidString) end]' failed (0.0 seconds)."
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("muterSpecs-\(UUID().uuidString).log")
        try "\(log)\(lastLine)\n".write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        let follower = TestLogFollower(logFileUrl: url, readsXcodebuildCrashes: underXcodebuild)
        guard let stop = await follower.firstStop() else {
            throw StepFailure("The run's log couldn't be followed.")
        }
        return stop == .failedTest(line: lastLine) ? nil : stop
    }

    /// The line that `reason` says a run was stopped at.
    private static func line(of reason: TestRunEnding.Reason) -> String? {
        switch reason {
        case let .failedTest(line), let .crashed(line): line
        case .exited, .timedOut, .cancelled: nil
        }
    }

    private mutating func finish(_ newEnd: End) throws {
        try requireNotClassified()
        guard end == nil else {
            throw StepFailure("The run already ends another way.")
        }
        end = newEnd
    }

    /// A `Given` step after the `When` would change nothing, and a reader would think it had.
    private func requireNotClassified() throws {
        guard result == nil else {
            throw StepFailure("The run is already classified: this must come before the When step.")
        }
    }
}
