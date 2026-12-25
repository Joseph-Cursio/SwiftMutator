import Foundation

/// The text that a line starts with when the test command says the build failed. It starts the line, unlike most of
/// the same words in a failed test's message: XCTest puts the message after the test's name, and Swift Testing after a
/// symbol, with spaces before its later lines. A later line of XCTest's, or of an error a test threw, has nothing
/// before it, and neither does a line a test prints, which can't be told from the test command's own.
enum BuildErrorMarker: CaseIterable {
    /// `xcodebuild: error: …`.
    case xcodebuildsError
    /// `error: terminated(1): …`, SwiftPM's.
    case swiftPMsTermination
    /// `error: … failed with a nonzero exit code`, SwiftPM's.
    case swiftPMsFailedCommand
    /// `Command … failed with a nonzero exit code`, xcodebuild's.
    case xcodebuildsFailedCommand
    /// `Testing cancelled because the build failed`, xcodebuild's.
    case cancelledTesting
    /// `Command failed with exit code 1.`, buck's.
    case bucksFailedCommand

    /// The markers that `log`, a passing run's, holds, which its tests printed. A test's line can start with zero-width
    /// spaces under xcodebuild, different lines in each run, so they are ignored here. In a mutant's run a marker after
    /// one doesn't count: a build that fails does so before any test writes a line.
    static func printed(inPassingLog log: String) -> Set<Self> {
        let text = FailedTestLine.withoutColours(log).replacingOccurrences(of: "\u{200B}", with: "")
        return Set(allCases.filter { $0.starts(aLineOf: text) })
    }

    /// Whether `log` holds a marker other than those `printed`.
    static func isIn(_ log: String, besides printed: Set<Self> = []) -> Bool {
        let text = FailedTestLine.withoutColours(log)
        return allCases.contains { !printed.contains($0) && $0.starts(aLineOf: text) }
    }

    private func starts(aLineOf text: String) -> Bool {
        let prefixes = Self.xcbeautifysErrorPrefixes.joined(separator: "|")
        return NSRegularExpression.regexWithPattern("^(?:\(prefixes))?(?:\(shape))", .anchorsMatchLines)
            .firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private var shape: String {
        switch self {
        case .xcodebuildsError:
            #"xcodebuild: error:"#

        // It can end a line of SwiftPM's progress, `[77 / 88] Lib`, whose spaces are thin ones.
        case .swiftPMsTermination:
            #"(?:\[[0-9]+\s?/\s?[0-9]+\].*)?error: terminated\("#

        // `(?>` keeps the time a long line takes in step with its length: without it, each `error: ` on the line would
        // be tried up to the line's end.
        case .swiftPMsFailedCommand:
            #"(?>(?:\[[0-9]+\s?/\s?[0-9]+\].*?)?error: ).* failed with a nonzero exit code"#

        // A tab can come before this one and the next in xcodebuild's list of what failed.
        case .xcodebuildsFailedCommand:
            #"\t?Command .* failed with a nonzero exit code"#

        case .cancelledTesting:
            #"\t?Testing cancelled because the build failed"#

        case .bucksFailedCommand:
            #"Command failed with exit code 1\.$"#
        }
    }

    /// What xcbeautify, which a script can pipe the test command's output through, puts before an error.
    private static let xcbeautifysErrorPrefixes = [
        // A cross, or without colours `[x]`. For TeamCity either is in a message, with `|` before each bracket.
        #"(?:##teamcity\[message text='Build error' errorDetails=')?(?:\x{274C} |\|?\[x\|?\] )(?:\x{1B}\|\[31m)?"#,
        // For GitHub Actions and for Azure Pipelines.
        "::error ::",
        #"##vso\[task\.logissue type=error\]"#,
    ]
}
