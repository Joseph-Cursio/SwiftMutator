@testable import muterCore
import TestingExtensions
import XCTest

final class HTMLReportTests: MuterTestCase {
    private let mutations: [MutationTestOutcome.Mutation] = (0 ... 50).map { index in
        MutationTestOutcome.Mutation.make(
            testSuiteOutcome: nextMutationTestOutcome(index),
            point: .make(
                mutationOperatorId: nextMutationOperator(index),
                filePath: "/root/file\(index).swift",
                position: .init(integerLiteral: index)
            ),
            snapshot: .make(before: "before", after: "after"),
            originalProjectDirectoryUrl: URL(fileURLWithPath: "/root/")
        )
    }

    private lazy var sut = HTMLReporter()

    func test_reportWhenOutcomeHasCoverage() {
        let outcome = MutationTestOutcome.make(
            mutations: mutations,
            coverage: .make(percent: 78)
        )
        let actual = sut.report(from: outcome)

        AssertSnapshot(actual)
    }

    func test_reportWhenOutcomeDoesntHaveCoverage() {
        let outcome = MutationTestOutcome.make(
            mutations: mutations.exclude { $0.testSuiteOutcome == .noCoverage },
            coverage: .null
        )
        let actual = sut.report(from: outcome)

        AssertSnapshot(actual)
    }

    func test_killedByColumn_namesTestsInTextOnly() {
        // A Swift Testing display name, quotes and all, with characters HTML must escape.
        let awkward = FailedTestLine.FailedTest(name: #""sum <of> a & b""#, location: "SumTests.swift:3:5")
        let total = FailedTestLine.FailedTest(name: "total()", location: nil)
        let outcome = MutationTestOutcome.make(mutations: [
            .make(
                testSuiteOutcome: .failed,
                point: .make(filePath: "/root/Sum.swift", position: 3),
                killingTests: .init(tests: [awkward], count: 1, isComplete: true)
            ),
            .make(
                testSuiteOutcome: .failed,
                point: .make(filePath: "/root/Total.swift", position: 4),
                killingTests: .init(tests: [awkward, total], count: 2, isComplete: true)
            ),
            .make(testSuiteOutcome: .passed, point: .make(filePath: "/root/Total.swift", position: 8)),
        ])

        let html = sut.report(from: outcome)

        let escaped = #""sum &lt;of&gt; a &amp; b""#
        XCTAssertTrue(html.contains("<th>Mutation Test Result</th><th>Killed By</th>"))
        XCTAssertTrue(html.contains("<td class=\"left-aligned\">\(escaped)</td>"))
        XCTAssertTrue(html.contains(
            "<td class=\"left-aligned\"><details><summary>\(escaped) (+1)</summary>"
                + "<ul><li>\(escaped) — SumTests.swift:3:5</li><li>total()</li></ul></details></td>"
        ))
        XCTAssertTrue(html.contains("<td class=\"left-aligned\">-</td>"))
        XCTAssertEqual(html.components(separatedBy: "<details>").count - 1, 1)
        // Plot doesn't escape attribute values: the name is never in one, only ever starting a text node.
        XCTAssertFalse(html.contains("<of>"))
        var occurrences = 0
        var searchStart = html.startIndex
        while let found = html.range(of: escaped, range: searchStart ..< html.endIndex) {
            XCTAssertEqual(html[html.index(before: found.lowerBound)], ">")
            occurrences += 1
            searchStart = found.upperBound
        }
        // Three in the Killed By column, one in the Killing Tests table.
        XCTAssertEqual(occurrences, 4)
    }

    func test_reportWithKillingTests() {
        let html = sut.report(from: .withKillingTests)

        XCTAssertTrue(html.contains("<span class=\"divider-content\">Killing Tests</span>"))
        AssertSnapshot(html)
    }

    func test_reportWithoutKillingTests_hasNoKillingTestsSection() {
        let html = sut.report(from: .make(mutations: mutations))

        XCTAssertFalse(html.contains("Killing Tests"))
    }

    func test_reportWithSuspectTests() {
        let html = sut.report(from: .withSuspectTests)

        XCTAssertTrue(html.contains("<p class=\"small\">Without Suspect Tests, at least</p><h1>50%</h1>"))
        XCTAssertTrue(html.contains("<p>⚠️ 2 tests may fail whatever the mutant: they failed for mutants in "))
        XCTAssertTrue(html.contains(
            "<td class=\"left-aligned\"><details><summary>timing() (+1) (suspect only)</summary>"
        ))
        XCTAssertTrue(html.contains("<td class=\"left-aligned\">timing() (suspect only)</td>"))
        AssertSnapshot(html)
    }

    func test_aReusedResult_isMarkedInAReusedColumn() {
        let reused = ReusedFrom(resultsFile: "/logs/results.jsonl", session: 1, despiteChanges: true)
        let html = sut.report(from: .make(mutations: [.make(testSuiteOutcome: .passed, reusedFrom: reused), .make()]))

        XCTAssertTrue(html.contains("<th>Reused</th>"))
        XCTAssertTrue(html.contains("<td>yes, despite changes</td>"))
        XCTAssertTrue(html.contains("<td>-</td>"))
        XCTAssertFalse(sut.report(from: .make(mutations: [.make()])).contains("<th>Reused</th>"))
    }

    func test_withoutSuspectTests_theReportHasNoWarningNorOtherScore() {
        let html = sut.report(from: .withKillingTests)

        XCTAssertFalse(html.contains("Without Suspect Tests"))
        XCTAssertFalse(html.contains("⚠️"))
        XCTAssertFalse(html.contains("suspect only"))
    }

    // Both tables that name every file have them in the order the other reports do, whatever their paths.
    func test_filesNoTestRan_comeAfterThoseWithMutants() {
        let mutant = MutationTestOutcome.Mutation.make(
            testSuiteOutcome: .failed,
            point: .make(filePath: "/p/Sources/Price.swift", position: 3),
            mutatedProjectDirectoryURL: URL(fileURLWithPath: "/p", isDirectory: true)
        )
        let html = HTMLReporter().report(from: MutationTestOutcome(
            mutations: [mutant],
            coverage: .make(percent: 64, filesWithoutCoverage: ["/p/Sources/Tax.swift", "/p/Sources/Cart.swift"]),
            mutatedProjectPath: "/p"
        ))

        for table in ["mutation-operators-per-file", "applied-operators"] {
            let start = html.range(of: "<table id=\"\(table)\">")?.upperBound ?? html.endIndex
            let end = html.range(of: "</table>", range: start ..< html.endIndex)?.lowerBound ?? html.endIndex
            let files = html[start ..< end].matches(of: #/<tr><td class="left-aligned">[^<]*?(\w+\.swift)/#)
            XCTAssertEqual(files.map(\.output.1), ["Price.swift", "Cart.swift", "Tax.swift"], table)
        }
    }

    // Its tests ran, so nothing says it was skipped, and it is listed apart from the survivors.
    func test_aMutantNotCovered_isListedApart_andSaidToBeNotCovered() {
        let notCovered = MutationTestOutcome.Mutation.make(
            testSuiteOutcome: .noCoverage,
            point: MutationPoint(
                mutationOperatorId: .ror,
                filePath: "/project_mutated/Sources/Unreached.swift",
                position: MutationPosition(utf8Offset: 0, line: 7, column: 3)
            ),
            snapshot: .make(before: ">", after: "<", description: "changed > to <"),
            key: MutantKey(path: "Sources/Unreached.swift", mutationOperatorId: .ror, line: 7, column: 3, occurrence: 0)
        )

        let html = HTMLReporter().report(from: .make(mutations: [notCovered]))

        XCTAssertTrue(html.contains(#"<table id="not-covered">"#), html)
        XCTAssertTrue(html.contains("No test reached this mutant"), html)
        XCTAssertTrue(html.contains("<title>not covered</title>"), html)
        XCTAssertFalse(html.contains("skipped (no coverage)"), html)
    }

    // Basket sorts before Price by path, but no test ran it, so it is listed after the files with mutants, as in
    // the plain, Markdown and JSON reports.
    func test_filesWithoutCoverage_areListedAfterTheFilesWithMutants_inHTML() {
        let price = MutationTestOutcome.Mutation.make(
            testSuiteOutcome: .passed,
            point: .make(filePath: "/project_mutated/Sources/Price.swift", position: 3),
            mutatedProjectDirectoryURL: URL(fileURLWithPath: "/project_mutated")
        )
        let outcome = MutationTestOutcome(
            mutations: [price],
            coverage: .make(percent: 50, filesWithoutCoverage: ["/project_mutated/Sources/Basket.swift"]),
            mutatedProjectPath: "/project_mutated"
        )

        let html = sut.report(from: outcome)

        let applied = html.range(of: "<table id=\"applied-operators\">").map { $0.lowerBound ..< html.endIndex }
        let priceRow = "<td class=\"left-aligned\">Sources/Price.swift</td>"
        let basketRow = "<td class=\"left-aligned\">Sources/Basket.swift</td>"
        guard
            let scoredPrice = html.range(of: priceRow)?.lowerBound,
            let scoredBasket = html.range(of: basketRow)?.lowerBound,
            let applied,
            let appliedPrice = html.range(of: "Sources/Price.swift:", range: applied)?.lowerBound,
            let appliedBasket = html.range(of: basketRow, range: applied)?.lowerBound
        else {
            return XCTFail(html)
        }
        XCTAssertLessThan(scoredPrice, scoredBasket, "The scores by file list Basket before Price")
        XCTAssertLessThan(appliedPrice, appliedBasket, "The list of every mutant lists Basket before Price")
    }
}
