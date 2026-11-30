@testable import muterCore
import TestingExtensions
import XCTest

extension JsonReporterTests {
    // Without coverage, every report says why: `--skip-coverage` skipped it, or SwiftMutator failed to gather it.
    func test_aReportWithoutCoverage_saysWhetherItWasSkippedOrFailed() throws {
        let skipped = MutationTestOutcome(mutations: outcomes, coverageSkipped: true)
        let failed = MutationTestOutcome(mutations: outcomes)
        let gathered = MutationTestOutcome(
            mutations: outcomes,
            coverage: Coverage(percent: 81, filesWithoutCoverage: [])
        )

        XCTAssertEqual(try topLevelKeys(of: skipped)["coverageNotGathered"] as? String, "skipped")
        XCTAssertEqual(try topLevelKeys(of: failed)["coverageNotGathered"] as? String, "failed")
        XCTAssertNil(try topLevelKeys(of: gathered)["coverageNotGathered"])
        XCTAssertEqual(try topLevelKeys(of: gathered)["projectCodeCoverage"] as? Int, 81)

        let summary = { (outcome: MutationTestOutcome) in
            try XCTUnwrap(
                JSONSerialization.hashableObject(with: RunSummary(of: outcome, ended: .finished, report: nil).json)
                    as? [String: Any]
            )
        }
        XCTAssertEqual(try summary(skipped)["codeCoverageNotGathered"] as? String, "skipped")
        XCTAssertEqual(try summary(failed)["codeCoverageNotGathered"] as? String, "failed")
        XCTAssertNil(try summary(gathered)["codeCoverageNotGathered"])

        XCTAssertTrue(
            HTMLReporter().report(from: skipped).contains("<p class=\"small\">Code Coverage</p><h1>Skipped</h1>")
        )
        XCTAssertTrue(
            HTMLReporter().report(from: failed).contains("<p class=\"small\">Code Coverage</p><h1>Not gathered</h1>")
        )
        XCTAssertTrue(PlainTextReporter().report(from: skipped).contains("Coverage skipped (--skip-coverage)"))
        XCTAssertTrue(
            PlainTextReporter().report(from: failed)
                .contains("SwiftMutator could not gather coverage data from your project")
        )

        let readBack = try JSONDecoder().decode(
            MuterTestReport.self,
            from: Data(JsonReporter().report(from: skipped).utf8)
        )
        XCTAssertEqual(readBack.coverageNotGathered, .skipped)
    }

    // Each mutant the property tests, or the examples, were run again for shows what that rerun came to, beside the
    // counts the summaries give; one that wasn't run again has none of the keys.
    func test_aMutantsReruns_areInItsEntry_andReadBack() throws {
        let killing = MutationTestOutcome.KillingTests(
            tests: [.init(name: "sortedIsAscending()", location: "SortProperties.swift:9:5")],
            count: 1,
            isComplete: true
        )
        var exampleKill = MutationTestOutcome.Mutation.make(
            testSuiteOutcome: .failed,
            point: .make(filePath: "/tmp/project/Sort.swift", position: 3)
        )
        exampleKill.propertyRerun = .init(outcome: .failed, killingTests: killing)
        var survivor = MutationTestOutcome.Mutation.make(
            testSuiteOutcome: .passed,
            point: .make(filePath: "/tmp/project/Sort.swift", position: 7)
        )
        survivor.propertySurvivorRerun = .init(outcome: .passed, run: 10, runs: 10, killingTests: nil)
        var propertyKill = MutationTestOutcome.Mutation.make(
            testSuiteOutcome: .failed,
            point: .make(filePath: "/tmp/project/Sort.swift", position: 11)
        )
        propertyKill.exampleRerun = .init(outcome: .passed, killingTests: nil)
        let plain = MutationTestOutcome.Mutation.make(
            testSuiteOutcome: .failed,
            point: .make(filePath: "/tmp/project/Sort.swift", position: 15)
        )

        let json = JsonReporter().report(from: .make(mutations: [exampleKill, survivor, propertyKill, plain]))
        let report = try XCTUnwrap(JSONSerialization.hashableObject(with: Data(json.utf8)) as? [String: Any])
        let fileReports = try XCTUnwrap(report["fileReports"] as? [[String: Any]])
        let entries = try XCTUnwrap(fileReports.first?["appliedOperators"] as? [[String: AnyHashable]])
        XCTAssertEqual(entries.count, 4)

        XCTAssertEqual(entries[0]["propertyRerun"], [
            "outcome": "failed",
            "killingTests": [
                "tests": [["name": "sortedIsAscending()", "location": "SortProperties.swift:9:5"]],
                "count": 1,
                "isComplete": true,
            ] as [String: AnyHashable],
        ] as [String: AnyHashable])
        XCTAssertEqual(
            entries[1]["propertySurvivorRerun"],
            ["outcome": "passed", "run": 10, "runs": 10] as [String: AnyHashable]
        )
        XCTAssertEqual(entries[2]["exampleRerun"], ["outcome": "passed"] as [String: AnyHashable])
        for key in ["propertyRerun", "propertySurvivorRerun", "exampleRerun"] {
            XCTAssertNil(entries[3][key], key)
        }

        let readBack = try JSONDecoder().decode(MuterTestReport.self, from: Data(json.utf8))
        let operators = try XCTUnwrap(readBack.fileReports.first?.appliedOperators)
        XCTAssertEqual(operators[0].propertyRerun, exampleKill.propertyRerun)
        XCTAssertEqual(operators[1].propertySurvivorRerun, survivor.propertySurvivorRerun)
        XCTAssertEqual(operators[2].exampleRerun, propertyKill.exampleRerun)
    }
}
