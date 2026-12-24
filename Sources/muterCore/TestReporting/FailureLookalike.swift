/// A line of a passing run that is shaped like a failed test's or a crash's, as a test gives that prints such text or
/// catches a trap. A passing run can't show either, so once one has printed such a line, a mutant's run that prints one
/// shows nothing by it (`MuterConfiguration.failedTestLinesAreReliable`).
enum FailureLookalike {
    /// The first such line in `log`, a passing run's: one shaped like a failed test's, or if none is, like a crash's.
    static func first(inPassingLog log: String) -> String? {
        FailedTestLine.first(inLog: log) ?? CrashLine.first(inLog: log)
            ?? TrapLine.first(inLog: log) ?? XcodebuildRestartLine.first(inLog: log)
    }
}
