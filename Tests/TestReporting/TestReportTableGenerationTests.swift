@testable import muterCore
@preconcurrency import Rainbow
import XCTest

final class TestReportTableGenerationTests: MuterTestCase {
    private let fileReports = [
        FileReportProvider.expectedFileReport3,
        FileReportProvider.expectedFileReport4,
        FileReportProvider.expectedFileReport5,
        FileReportProvider.expectedFileReport2,
    ]

    func test_operatorsTable() {
        let expectedCLITable = CLITable(padding: 3, columns: [
            CLITable.Column(title: "File", rows: [
                CLITable.Row(value: "/tmp/file1.swift:0:0"),
                CLITable.Row(value: "/tmp/file1.swift:0:0"),
                CLITable.Row(value: "/tmp/file1.swift:0:0"),
                CLITable.Row(value: "/tmp/file2.swift:0:0"),
                CLITable.Row(value: "/tmp/file2.swift:0:0"),
                CLITable.Row(value: "/tmp/file3.swift:0:0"),
                CLITable.Row(value: "/tmp/file3.swift:0:0"),
                CLITable.Row(value: "/tmp/file3.swift:0:0"),
                CLITable.Row(value: "/tmp/file 4.swift:0:0"),
            ]),
            CLITable.Column(title: "Applied Mutation Operator", rows: [
                CLITable.Row(value: "RelationalOperatorReplacement"),
                CLITable.Row(value: "RelationalOperatorReplacement"),
                CLITable.Row(value: "RelationalOperatorReplacement"),
                CLITable.Row(value: "RemoveSideEffects"),
                CLITable.Row(value: "RemoveSideEffects"),
                CLITable.Row(value: "RelationalOperatorReplacement"),
                CLITable.Row(value: "RelationalOperatorReplacement"),
                CLITable.Row(value: "RelationalOperatorReplacement"),
                CLITable.Row(value: "RelationalOperatorReplacement"),
            ]),
            CLITable.Column(title: "Mutation Test Result", rows: [
                CLITable.Row(value: "mutant killed (test failure)"),
                CLITable.Row(value: "mutant killed (test failure)"),
                CLITable.Row(value: "mutant survived"),
                CLITable.Row(value: "mutant killed (test failure)"),
                CLITable.Row(value: "mutant killed (test failure)"),
                CLITable.Row(value: "mutant killed (test failure)"),
                CLITable.Row(value: "mutant survived"),
                CLITable.Row(value: "mutant survived"),
                CLITable.Row(value: "mutant survived"),
            ]),
        ])

        let generatedCLITable = CLITable.appliedMutationOperators(from: fileReports) { $0 }

        XCTAssertEqual(generatedCLITable, expectedCLITable)
    }

    func test_operatorsTable_withKillingTests_addsAKilledByColumn() {
        let sum = FailedTestLine.FailedTest(name: "sum()", location: "SumTests.swift:3:5")
        let total = FailedTestLine.FailedTest(name: "total()", location: "SumTests.swift:9:5")
        let operators: [AppliedMutationOperator] = [
            .make(testSuiteOutcome: .failed, killingTests: .init(tests: [sum], count: 1, isComplete: true)),
            .make(testSuiteOutcome: .failed, killingTests: .init(tests: [sum, total], count: 3, isComplete: false)),
            .make(testSuiteOutcome: .runtimeError, killingTests: .noneNamed),
            .make(testSuiteOutcome: .passed),
            .make(testSuiteOutcome: .timeout, killingTests: .init(tests: [], count: 0, isComplete: false)),
            .make(testSuiteOutcome: .buildError),
            // A kill whose failed-test lines weren't reliable has none recorded.
            .make(testSuiteOutcome: .failed),
        ]

        let table = operatorsTable(operators)

        XCTAssertEqual(
            table.columns.map(\.title),
            ["File", "Applied Mutation Operator", "Mutation Test Result", "Killed By"]
        )
        XCTAssertEqual(
            table.columns.last?.rows.map(\.value),
            ["sum()", "sum() (+2)", "(none named)", "-", "-", "-", "-"]
        )
    }

    func test_operatorsTable_whenNoKilledMutantRecordedItsTests_hasNoKilledByColumn() {
        // A timeout's run records an empty list, but it isn't a kill.
        let table = operatorsTable([
            .make(testSuiteOutcome: .timeout, killingTests: .init(tests: [], count: 0, isComplete: false)),
            .make(testSuiteOutcome: .failed),
            .make(testSuiteOutcome: .passed),
        ])

        XCTAssertEqual(table.columns.map(\.title), ["File", "Applied Mutation Operator", "Mutation Test Result"])
    }

    func test_aKillOnlySuspectTestsFailedFor_isMarkedSuspectOnly() {
        let timing = FailedTestLine.FailedTest(name: "timing()", location: "TimingTests.swift:9:5")
        let order = FailedTestLine.FailedTest(name: "order()", location: "OrderTests.swift:4:5")

        let cells = operatorsTable([
            .make(
                testSuiteOutcome: .failed,
                killingTests: .init(tests: [timing], count: 1, isComplete: false),
                killedOnlyBySuspectTests: true
            ),
            .make(
                testSuiteOutcome: .failed,
                killingTests: .init(tests: [timing, order], count: 2, isComplete: true),
                killedOnlyBySuspectTests: true
            ),
            .make(testSuiteOutcome: .failed, killingTests: .init(tests: [timing, order], count: 2, isComplete: true)),
        ]).columns.last?.rows.map(\.value)

        XCTAssertEqual(cells, ["timing() (suspect only)", "timing() (+1) (suspect only)", "timing() (+1)"])
    }

    // Only once some result was reused from an earlier run, so a report without any is as it was.
    func test_aReusedResult_isMarkedInAReusedColumn_andOneKeptDespiteChangesSaysSo() {
        let reused = ReusedFrom(resultsFile: "/logs/results.jsonl", session: 1, despiteChanges: false)
        let despite = ReusedFrom(resultsFile: "/logs/results.jsonl", session: 2, despiteChanges: true)

        let table = operatorsTable([
            .make(testSuiteOutcome: .passed, reusedFrom: reused),
            .make(testSuiteOutcome: .passed, reusedFrom: despite),
            .make(testSuiteOutcome: .passed),
        ])

        XCTAssertEqual(table.columns.last?.title, "Reused")
        XCTAssertEqual(table.columns.last?.rows.map(\.value), ["yes", "yes, despite changes", "-"])
        XCTAssertFalse(operatorsTable([.make(testSuiteOutcome: .passed)]).columns.contains { $0.title == "Reused" })
    }

    func test_aLongTestName_isCutTo60Characters() {
        let sixtyCharacters = String(repeating: "a", count: 58) + "()"
        let sixtyOneCharacters = String(repeating: "b", count: 59) + "()"
        let killedBy = { (name: String, count: Int) in
            AppliedMutationOperator.make(
                testSuiteOutcome: .failed,
                killingTests: .init(tests: [.init(name: name, location: nil)], count: count, isComplete: count == 1)
            )
        }

        let cells = operatorsTable([
            killedBy(sixtyCharacters, 1),
            killedBy(sixtyOneCharacters, 1),
            killedBy(sixtyOneCharacters, 2),
        ]).columns.last?.rows.map(\.value)

        let cutName = String(repeating: "b", count: 59) + "…"
        XCTAssertEqual(cells, [sixtyCharacters, cutName, cutName + " (+1)"])
        XCTAssertEqual(cutName.count, 60)
    }

    func test_mutationScoreTable() {
        let expectedCLITable = CLITable(padding: 3, columns: [
            CLITable.Column(title: "File", rows: [
                CLITable.Row(value: "/tmp/file1.swift"),
                CLITable.Row(value: "/tmp/file2.swift"),
                CLITable.Row(value: "/tmp/file3.swift"),
                CLITable.Row(value: "/tmp/file 4.swift"),
            ]),
            CLITable.Column(title: "# of Introduced Mutants", rows: [
                CLITable.Row(value: "3"),
                CLITable.Row(value: "2"),
                CLITable.Row(value: "3"),
                CLITable.Row(value: "1"),
            ]),
            CLITable.Column(title: "Mutation Score", rows: [
                CLITable.Row(value: "66"),
                CLITable.Row(value: "100"),
                CLITable.Row(value: "33"),
                CLITable.Row(value: "0"),
            ]),
        ])

        let generatedCLITable = CLITable.mutationScores(from: fileReports) { $0 }

        XCTAssertEqual(generatedCLITable, expectedCLITable)
    }

    // Only a kill is green. A timeout is a survivor in the score, and a file no test ran has no mutant to color.
    func test_aResultsColor_saysWhetherTheMutantWasKilled() {
        let key = "Sum.swift:3:5 RelationalOperatorReplacement"
        let color = { (outcome: TestSuiteOutcome, key: String?) in
            CLITable.color(ofResult: AppliedMutationOperator.make(testSuiteOutcome: outcome, key: key).outcomeWords)
        }

        XCTAssertEqual(color(.failed, key), .green)
        XCTAssertEqual(color(.runtimeError, key), .green)
        XCTAssertEqual(color(.passed, key), .red)
        XCTAssertEqual(color(.timeout, key), .red)
        XCTAssertEqual(color(.buildError, key), .red)
        XCTAssertEqual(color(.noCoverage, key), .red)
        XCTAssertNil(color(.noCoverage, nil))
    }

    // Rainbow adds no color when standard output isn't a terminal, as in most test runs, so it is told that it is one.
    func test_coloringTestResults() {
        let (outputTarget, enabled) = (Rainbow.outputTarget, Rainbow.enabled)
        Rainbow.outputTarget = .console
        Rainbow.enabled = true
        defer { (Rainbow.outputTarget, Rainbow.enabled) = (outputTarget, enabled) }
        let words = ["mutant killed (test failure)", "time out", "skipped (no coverage)"]

        let coloredRows = CLITable.applyMutationTestResultsColor(to: words.map { CLITable.Row(value: $0) })

        XCTAssertEqual(coloredRows.map(\.value), [
            "\u{1B}[32m\(words[0])\u{1B}[0m",
            "\u{1B}[31m\(words[1])\u{1B}[0m",
            words[2],
        ])
    }

    func test_coloringTestScore() {
        let rows = [
            CLITable.Row(value: "0"),
            CLITable.Row(value: "26"),
            CLITable.Row(value: "51"),
            CLITable.Row(value: "76"),
        ]

        let coloredRows = CLITable.applyMutationScoreColor(to: rows)

        XCTAssertEqual(coloredRows.count, rows.count)
        for (colored, row) in zip(coloredRows, rows) {
            XCTAssertTrue(colored.value.contains(row.value), colored.value)
        }
    }

    private func operatorsTable(_ operators: [AppliedMutationOperator]) -> CLITable {
        CLITable.appliedMutationOperators(
            from: [.make(name: "Sum.swift", path: "/tmp/Sum.swift", mutationScore: 50, appliedOperators: operators)]
        ) { $0 }
    }
}
