import Foundation

/// What the test command itself says in a run's log: that tests failed, or that the build did. Only text of the shape
/// it writes counts, as a test can print a few of the same words, or a failed test's message can hold them.
enum TestCommandReport {
    /// Whether a test framework counts a failed test or an issue in `log`, which shows that the tests ran. The text
    /// can follow other text on its line, as Swift Testing's does after what a test printed without a line break, but
    /// always ends the line.
    static func countsAFailure(in log: String) -> Bool {
        matches(countRegEx, in: log)
    }

    /// Whether the test command says in `log` that the tests failed, as `xcodebuild test` also does when the build did.
    static func saysTheTestsFailed(in log: String) -> Bool {
        matches(footerRegEx, in: log)
    }

    /// Whether `log` shows a build that failed. The markers start a line, unlike most of the same words in a failed
    /// test's message: XCTest puts the message after the test's name, and Swift Testing after a symbol, with spaces
    /// before its later lines. A later line of XCTest's, or of an error a test threw, has nothing before it, so a count
    /// of failed tests, which a build that failed never gives, says more than a marker.
    static func showsABuildError(in log: String) -> Bool {
        matches(buildErrorRegEx, in: log)
    }

    private static func matches(_ regex: NSRegularExpression, in log: String) -> Bool {
        let text = FailedTestLine.withoutColours(log)
        return regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static var countRegEx: NSRegularExpression {
        regex(endingALine: [
            // XCTest's summary, `Executed 85 tests, with 1 failure (0 unexpected) in 0.1 (0.1) seconds`, which counts
            // the tests it skipped first: `with 3 tests skipped and 1 failure`.
            #"Executed [0-9]+ tests?, with (?:[0-9]+ tests? skipped and )?[1-9][0-9]* failures? "#
                + #"\([0-9]+ unexpected\) in [0-9.]+ \([0-9.]+\) seconds"#,
            // Swift Testing's line for a test, a suite or the run, `Test run with 3 tests in 1 suite failed after 0.1
            // seconds with 4 issues (including 1 known issue).`, which xcbeautify ends in `with 4 issue(s)`, and for
            // TeamCity in a status too. `(?>` keeps the time a long line takes in step with its length: without it,
            // each `Test ` on the line would be tried up to the line's end.
            #"^(?>.*?(?:Test|Suite) ).+ failed after [0-9.]+ seconds "#
                + #"with [1-9][0-9]* issue(?:s|\(s\))?(?: \([^()\r\n]*\))?\.?(?:' status='ERROR'\])?"#,
        ])
    }

    private static var footerRegEx: NSRegularExpression {
        regex(endingALine: [
            // `xcodebuild test`'s. `test-without-building` prints another line, for a crash too.
            #"\*\* TEST FAILED \*\*"#,
            // buck's.
            #"TESTS FAILED: [0-9]+ FAILURES?"#,
        ])
    }

    private static var buildErrorRegEx: NSRegularExpression {
        let shapes = [
            #"xcodebuild: error:"#,
            // SwiftPM's, which can end a line of its progress, `[77 / 88] Lib`, whose spaces are thin ones.
            #"(?:\[[0-9]+\s?/\s?[0-9]+\].*)?error: terminated\("#,
            // `(?>` is for a long line, as above.
            #"(?>(?:\[[0-9]+\s?/\s?[0-9]+\].*?)?error: ).* failed with a nonzero exit code"#,
            // xcodebuild's, which a tab can come before in its list of what failed.
            #"\t?Command .* failed with a nonzero exit code"#,
            #"\t?Testing cancelled because the build failed"#,
            // buck's.
            #"Command failed with exit code 1\.$"#,
        ]
        return NSRegularExpression.regexWithPattern(
            "^(?:\(xcbeautifysErrorPrefixes.joined(separator: "|")))?(?:\(shapes.joined(separator: "|")))",
            .anchorsMatchLines
        )
    }

    /// What xcbeautify, which a script can pipe the test command's output through, puts before an error.
    private static let xcbeautifysErrorPrefixes = [
        // A cross, or without colours `[x]`. For TeamCity either is in a message, with `|` before each bracket.
        #"(?:##teamcity\[message text='Build error' errorDetails=')?(?:\x{274C} |\|?\[x\|?\] )(?:\x{1B}\|\[31m)?"#,
        // For GitHub Actions and for Azure Pipelines.
        "::error ::",
        #"##vso\[task\.logissue type=error\]"#,
    ]

    private static func regex(endingALine shapes: [String]) -> NSRegularExpression {
        NSRegularExpression.regexWithPattern("(?:" + shapes.joined(separator: "|") + ")$", .anchorsMatchLines)
    }
}
