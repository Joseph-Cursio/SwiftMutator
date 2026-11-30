import Foundation

/// XCTest's line for each test case that starts or passes: `Test Case '-[Module.Class test]' started.` and
/// `Test Case '-[Module.Class test]' passed (0.001 seconds).`, or on Linux `Test Case 'Class.test' started at …`.
/// `--quiet` drops Swift Testing's lines of that kind, not XCTest's, so a quiet run's log drops these itself
/// (`removed(from:)`). Nothing reads them in a mutant's log: SwiftMutator reads a failed test's line, which says
/// `failed (`, the suites' lines and their `Executed …` counts, and the lines of a crash, all of which stay. A skipped
/// test's line stays too.
enum XCTestProgressLines {
    /// `log` without its XCTest progress lines, or `log` itself when it has none.
    static func removed(from log: String) -> String {
        guard log.contains("Test Case '") else { return log }
        let lines = log.split(separator: "\n", omittingEmptySubsequences: false)
        let kept = lines.filter { !matches($0) }
        return kept.count == lines.count ? log : kept.joined(separator: "\n")
    }

    /// Whether `line` is one: a test case that started or passed.
    static func matches(_ line: some StringProtocol) -> Bool {
        guard line.hasPrefix("Test Case '") else { return false }
        let text = String(line)
        return progressRegEx.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static let progressRegEx =
        NSRegularExpression.regexWithPattern(#"^Test Case '[^']*' (?:started|passed \()"#)
}
