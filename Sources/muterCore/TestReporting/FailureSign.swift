import Foundation

/// Text in a test run's log that shows its mutant was killed, when the run was stopped at the time limit and has
/// neither an exit status nor a summary to show it. A passing run can't show any, so what a passing baseline printed is
/// its tests' own text, or a trap one of them caught, and shows nothing in a mutant's run either
/// (`MuterConfiguration.signsPrintedWhilePassing`). A failed test is told from the baseline's by its name. Text for a
/// crash names no test, so only its kind can be compared.
///
/// Unlike the lines that stop a run (`FailedTestLine`, `CrashLine`), XCTest's and SwiftPM's text also counts after
/// other text: neither starts a new line first, so either can follow what a test printed without a line break, or a
/// block of its output that was cut partway through a line. Both end the line they are on, so text quoted before the
/// end of one, as in a parameterized test's arguments, isn't taken for them, nor is text that a test left without a
/// line break when its run was stopped. The baseline is searched the same way.
enum FailureSign: Hashable {
    /// XCTest's text for a failed test, or Swift Testing's line for an issue as it is recorded, and the test it names.
    case failedTest(FailedTestLine.TestIdentity)
    /// SwiftPM's report of a test process ended by a signal, which `DirectTestRun`'s script prints too: a crash.
    case signal
    /// The Swift runtime's message for a trap (`TrapLine`), or xcodebuild's restart line (`XcodebuildRestartLine`),
    /// which also follows a crash with no message, such as a bad access.
    case trap

    /// Every sign in `log`.
    static func all(in log: String) -> Set<Self> {
        let named = FailedTestLine.failedTestIdentities(inLog: log)
            .union(matches(of: xctestFailureRegEx, in: log).compactMap(FailedTestLine.failedTest).map { .init($0) })
        var signs = Set(named.map(Self.failedTest))
        if !matches(of: signalRegEx, in: log).isEmpty {
            signs.insert(.signal)
        }
        let trapLine = TrapLine.first(inLog: log) ?? XcodebuildRestartLine.first(inLog: log)
        if trapLine != nil {
            signs.insert(.trap)
        }
        return signs
    }

    var isFailedTest: Bool {
        if case .failedTest = self { true } else { false }
    }

    private static func matches(of regex: NSRegularExpression, in log: String) -> [String] {
        regex.matches(in: log, range: NSRange(log.startIndex..., in: log))
            .compactMap { Range($0.range, in: log) }
            .map { String(log[$0]) }
    }

    /// `Test Case '-[Module.Class test]' failed (0.095 seconds).`, which has no full stop on Linux.
    private static var xctestFailureRegEx: NSRegularExpression {
        NSRegularExpression.regexWithPattern(#"Test Case '[^'\r\n]*' failed \([^()\r\n]*\)\.?"# + endOfLine)
    }

    /// `exited with unexpected signal code 5`, or from older versions, `Exited with signal code 4`. Not the signals
    /// that stop a process rather than crash it, which `CrashLine` leaves out too: stopping a run sends SIGKILL to the
    /// test processes before `swift test` itself, which can report that.
    private static var signalRegEx: NSRegularExpression {
        NSRegularExpression.regexWithPattern(
            #"[Ee]xited with (?:unexpected )?signal code (?!(?:1|2|9|15)\b)[0-9]+"# + endOfLine
        )
    }

    /// The line break after either, which a colour code that ends the colour can come before.
    private static let endOfLine = #"(?:\x{1B}\[[0-9;]*m)*(?=[\r\n])"#
}
