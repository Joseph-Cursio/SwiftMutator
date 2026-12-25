import Foundation

/// A test run that a log shows starting but not ending, as when the test process ended first. Code that calls `exit(0)`
/// ends it with a status of 0, which `swift test` takes for a pass, so only this shows that the rest of the process's
/// tests never ran.
///
/// Each test process says when its run starts and ends, with `--quiet` too: XCTest in its outermost suite's lines, and
/// Swift Testing in its run's. A child process that an exit test starts says neither. Two kinds of early exit don't
/// show: under `--parallel`, SwiftPM shows XCTest's lines only if a test fails or with `--verbose`, and a process can
/// end before its run starts, as while Swift Testing works out a test's arguments.
///
/// Both frameworks write these lines to standard error, so a mutant that leaves it redirected or closed hides the end
/// of a run whose tests may all have passed. A log can't tell that from an early exit.
enum UnfinishedTestRun {
    /// How many test runs `log` shows starting but not ending. Each framework's are counted apart, so that a line that
    /// a test printed, shaped like the end of one framework's run, can't end the other's.
    static func count(in log: String) -> Int {
        let text = FailedTestLine.withoutColours(log)
        return frameworks.reduce(0) { unfinished, lines in
            unfinished + max(0, matches(of: lines.start, in: text) - matches(of: lines.end, in: text))
        }
    }

    private static func matches(of regex: NSRegularExpression, in text: String) -> Int {
        regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    /// A line can follow what a test printed without a line break. An end counts by its first words alone: were one
    /// missed, a mutant that survived would be reported as killed.
    private static let frameworks = [
        (
            // `Test Suite 'All tests' started at 2026-12-25 05:26:31.372.`, or with a test filter `Selected tests`.
            start: regex(#"Test Suite '(?:All|Selected) tests' started at [0-9]"#),
            end: regex(#"Test Suite '(?:All|Selected) tests' (?:passed|failed) at "#)
        ),
        (
            // `Test run started.`, then `Test run with 2 tests in 1 suite passed after 0.001 seconds.`
            start: regex(#"Test run started\.$"#),
            end: regex("Test run with [0-9]+ tests? ")
        ),
    ]

    private static func regex(_ pattern: String) -> NSRegularExpression {
        NSRegularExpression.regexWithPattern(pattern, .anchorsMatchLines)
    }
}
