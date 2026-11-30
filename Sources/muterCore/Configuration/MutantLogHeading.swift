import Foundation

/// The lines a mutant's kept log starts with, before its test command's output, so the log says what it is a run of:
///
/// ```
/// Mutant:    Sources/Lint/Rules.swift:42:17
/// Operator:  RelationalOperatorReplacement
/// Change:    count < limit → count >= limit
/// Run:       property tests alone
/// Outcome:   mutant killed (test failure)
/// Duration:  4.21 s
/// ────────────────────────────────────────
/// ```
///
/// The place is the original file's, under the project's folder, as the results file's key gives it, with `(#2)` after
/// it for a mutant repeated there. The outcome is what this run came to, which a later run can change, such as a kill
/// tested again alone. Written once the run is recorded, so nothing reads it as test output.
enum MutantLogHeading {
    /// What the run was, for its `Run:` line.
    enum Run {
        /// The mutant's first run in the session.
        case first
        /// Run again, as its results line's `rerun.because` says why (`MutantResult.Rerun`).
        case again(because: String)
        /// Only the property tests (`PropertyReruns`).
        case propertyTests
        /// Every test but the property tests (`ExampleReruns`).
        case exampleTests
        /// Run `run` of `runs` of the property tests alone, for a survivor (`PropertySurvivorReruns`).
        case propertyTestsAgain(run: Int, runs: Int)

        var description: String {
            switch self {
            case .first: "first"

            case .again(because: MutantResult.Rerun.timeout): "again, after timing out"

            case .again(because: MutantResult.Rerun.codeNotShownRunning): "again, as its code wasn't shown to run"

            case .again(because: MutantResult.Rerun.onlySuspectTestsFailed):
                "again, alone, to check the tests that killed it"

            case let .again(because): "again (\(because))"

            case .propertyTests: "property tests alone"

            case .exampleTests: "every test but the property tests"

            case let .propertyTestsAgain(run, runs): "property tests alone, run \(run) of \(runs)"
            }
        }
    }

    /// The longest `before` or `after` the `Change:` line shows, in characters, before it ends it with "…".
    static let longestCode = 120

    /// The heading for the run of `key`'s mutant, which `snapshot` describes, if known, that came to `outcome` in
    /// `seconds`.
    static func text(
        key: MutantKey,
        snapshot: MutationOperator.Snapshot?,
        run: Run,
        outcome: TestSuiteOutcome,
        seconds: TimeInterval
    ) -> String {
        let place = "\(key.path):\(key.line):\(key.column)" + (key.occurrence > 0 ? " (#\(key.occurrence + 1))" : "")
        var lines = [
            "Mutant:    \(place)",
            "Operator:  \(key.mutationOperatorId.rawValue)",
        ]
        if let snapshot {
            lines.append("Change:    \(code(snapshot.before)) → \(code(snapshot.after))")
        }
        lines += [
            "Run:       \(run.description)",
            "Outcome:   \(outcome.asMutationTestOutcome)",
            "Duration:  " + String(format: "%.2f s", seconds),
            String(repeating: "─", count: 40),
            "",
        ]
        return lines.joined(separator: "\n")
    }

    /// `text` on one line, its runs of white space each one space, at most `longestCode` characters; `(nothing)` if
    /// empty, as a removed line's `after` is.
    private static func code(_ text: String) -> String {
        let oneLine = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !oneLine.isEmpty else { return "(nothing)" }
        return oneLine.count > longestCode ? oneLine.prefix(longestCode - 1) + "…" : oneLine
    }
}
