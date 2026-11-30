@testable import muterCore
import XCTest

final class MutantLogHeadingTests: XCTestCase {
    private func key(occurrence: Int = 0) -> MutantKey {
        MutantKey(
            path: "Sources/Lint/Rules.swift", mutationOperatorId: .ror, line: 42, column: 17, occurrence: occurrence
        )
    }

    func test_text_saysWhereTheMutantIs_whatItChanged_andWhatItsRunCameTo() {
        let text = MutantLogHeading.text(
            key: key(),
            snapshot: .init(before: "count < limit", after: "count >= limit", description: "changed < to >="),
            run: .first,
            outcome: .failed,
            seconds: 4.214
        )

        XCTAssertEqual(text, """
        Mutant:    Sources/Lint/Rules.swift:42:17
        Operator:  RelationalOperatorReplacement
        Change:    count < limit → count >= limit
        Run:       first
        Outcome:   mutant killed (test failure)
        Duration:  4.21 s
        ────────────────────────────────────────

        """)
    }

    func test_text_ofARepeatedMutant_numbersIt_andWithoutASnapshot_hasNoChangeLine() {
        let text = MutantLogHeading.text(
            key: key(occurrence: 1), snapshot: nil, run: .first, outcome: .passed, seconds: 1
        )

        XCTAssertTrue(text.hasPrefix("Mutant:    Sources/Lint/Rules.swift:42:17 (#2)\nOperator:"), text)
        XCTAssertFalse(text.contains("Change:"), text)
        XCTAssertTrue(text.contains("\nOutcome:   mutant survived\n"), text)
    }

    // The change is on one line, however the code was laid out, and a removed line's empty `after` shows as such.
    func test_change_isOneLine_capped_andSaysWhenNothingReplacedTheCode() {
        let long = String(repeating: "x", count: 200)
        let text = MutantLogHeading.text(
            key: key(),
            snapshot: .init(before: "sum(\n    a,\n    b\n)", after: "", description: "removed line"),
            run: .first,
            outcome: .failed,
            seconds: 1
        )
        let capped = MutantLogHeading.text(
            key: key(),
            snapshot: .init(before: long, after: "y", description: ""),
            run: .first,
            outcome: .failed,
            seconds: 1
        )

        XCTAssertTrue(text.contains("\nChange:    sum( a, b ) → (nothing)\n"), text)
        let codeShown = String(repeating: "x", count: MutantLogHeading.longestCode - 1) + "…"
        XCTAssertTrue(capped.contains("\nChange:    \(codeShown) → y\n"), capped)
    }

    func test_run_saysWhichRunItWas() {
        let runs: [(MutantLogHeading.Run, String)] = [
            (.first, "first"),
            (.again(because: MutantResult.Rerun.timeout), "again, after timing out"),
            (.again(because: MutantResult.Rerun.codeNotShownRunning), "again, as its code wasn't shown to run"),
            (
                .again(because: MutantResult.Rerun.onlySuspectTestsFailed),
                "again, alone, to check the tests that killed it"
            ),
            (.again(because: "laterReason"), "again (laterReason)"),
            (.propertyTests, "property tests alone"),
            (.exampleTests, "every test but the property tests"),
            (.propertyTestsAgain(run: 3, runs: 10), "property tests alone, run 3 of 10"),
        ]

        for (run, description) in runs {
            XCTAssertEqual(run.description, description)
        }
    }

    func test_withoutHeading_givesTheOutputAfterIt() {
        let heading = MutantLogHeading.text(key: key(), snapshot: nil, run: .first, outcome: .failed, seconds: 1)

        XCTAssertEqual(
            MutantLogHeading.withoutHeading(heading + "Test Case 'x' failed (0.1 seconds).\n"),
            "Test Case 'x' failed (0.1 seconds).\n"
        )
        XCTAssertEqual(MutantLogHeading.withoutHeading("no heading"), "no heading")
    }
}

extension MutantLogHeading {
    /// `log` after its heading, or all of it if it has none.
    static func withoutHeading(_ log: String) -> String {
        let rule = String(repeating: "─", count: 40) + "\n"
        guard log.hasPrefix("Mutant:    "), let end = log.range(of: rule) else { return log }
        return String(log[end.upperBound...])
    }

    /// The test command's output in the kept log `data`, after its heading.
    static func output(of data: Data?) -> String? {
        data.flatMap { String(bytes: $0, encoding: .utf8) }.map(withoutHeading)
    }
}
