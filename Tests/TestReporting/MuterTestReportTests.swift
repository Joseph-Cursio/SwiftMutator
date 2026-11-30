@testable import muterCore
import XCTest

final class MuterTestReportTests: MuterTestCase {
    // A report saved by `run --mutant -o`, or made by `report` from its results file, is passed around without the
    // console's notice, so it says itself that its score is one mutant's.
    func test_theReportsOfOneMutant_sayItsScoreIsntTheProjects() throws {
        let key = "Sources/Bar.swift:12:9 SwapTernary"
        let sentence = "One mutant chosen with --mutant (Sources/Bar.swift:12:9 SwapTernary): "
            + "its score isn't the project's."
        let outcome = MutationTestOutcome(mutant: key)

        XCTAssertEqual(MuterTestReport(from: outcome).mutant, key)
        let plainText = PlainTextReporter().report(from: outcome)
        XCTAssertTrue(plainText.contains("\n" + sentence + "\n"), plainText)
        let html = HTMLReporter().report(from: outcome)
        XCTAssertTrue(html.contains(sentence), html)
        let json = try XCTUnwrap(
            JSONSerialization.hashableObject(with: Data(JsonReporter().report(from: outcome).utf8)) as? [String: Any]
        )
        XCTAssertEqual(json["mutant"] as? String, key)
    }

    func test_theReportsOfAnyOtherRun_sayNothingOfOneMutant() throws {
        let outcome = MutationTestOutcome()

        XCTAssertNil(MuterTestReport(from: outcome).mutant)
        XCTAssertFalse(PlainTextReporter().report(from: outcome).contains("--mutant"))
        XCTAssertFalse(HTMLReporter().report(from: outcome).contains("--mutant"))
        let json = try XCTUnwrap(
            JSONSerialization.hashableObject(with: Data(JsonReporter().report(from: outcome).utf8)) as? [String: Any]
        )
        XCTAssertNil(json["mutant"])
    }

    func test_calculatingNonEmptyTestOutcomes() {
        let outcome =
            MutationTestOutcome.make(
                mutations:
                exampleMutationTestResults + [
                    MutationTestOutcome.Mutation.make(
                        testSuiteOutcome: .failed,
                        point: MutationPoint(
                            mutationOperatorId: .ror,
                            filePath: "/tmp/a module.swift",
                            position: .firstPosition
                        ),
                        snapshot: .make(
                            before: "==",
                            after: "!=",
                            description: "changed from == to !="
                        )
                    ),
                ]
            )

        let report = MuterTestReport(from: outcome)

        XCTAssertEqual(report.globalMutationScore, 60)
        XCTAssertEqual(report.totalAppliedMutationOperators, 10)
        XCTAssertEqual(report.fileReports.count, 5)
        XCTAssertEqual(report.fileReports, [
            FileReportProvider.expectedFileReport1,
            FileReportProvider.expectedFileReport2,
            FileReportProvider.expectedFileReport3,
            FileReportProvider.expectedFileReport4,
            FileReportProvider.expectedFileReport5,
        ])
    }

    func test_calculatingEmptyTestOutcomes() {
        let report = MuterTestReport(from: .make())

        XCTAssertEqual(report.globalMutationScore, -1)
        XCTAssertEqual(report.totalAppliedMutationOperators, 0)
        XCTAssertTrue(report.fileReports.isEmpty)
    }

    func test_mutationScore() {
        let expectedMutationScores: [String: Int?] = [
            "/tmp/file1.swift": 66,
            "/tmp/file2.swift": 100,
            "/tmp/file3.swift": 33,
            "/tmp/file 4.swift": 0,
        ]

        let report = MuterTestReport(from: .make(mutations: exampleMutationTestResults))
        let actualMutationScores = Dictionary(
            uniqueKeysWithValues: report.fileReports.map { ($0.path, $0.mutationScore) }
        )

        XCTAssertEqual(actualMutationScores, expectedMutationScores)
    }

    // Every mutant of the file was a build error, so none was scored: no score, rather than 0.
    func test_aFileWhoseMutantsWereAllBuildErrors_hasNoScore() throws {
        let buildError = MutationTestOutcome.Mutation.make(
            testSuiteOutcome: .buildError,
            point: MutationPoint(mutationOperatorId: .ror, filePath: "/tmp/Broken.swift", position: .firstPosition)
        )
        let report = MuterTestReport(from: .make(mutations: exampleMutationTestResults + [buildError, buildError]))

        let broken = try XCTUnwrap(report.fileReports.first { $0.path == "/tmp/Broken.swift" })
        XCTAssertNil(broken.mutationScore)
        XCTAssertEqual(broken.scoreCell, "none")
        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(broken)) as? [String: Any]
        )
        XCTAssertNil(json["mutationScore"])
        XCTAssertNil(try JSONDecoder().decode(FileReport.self, from: JSONEncoder().encode(broken)).mutationScore)
    }

    // The headline exactly, which `--fail-under` compares; the reports truncate it.
    func test_exactMutationScore_leavesOutBuildErrors() throws {
        XCTAssertEqual(try XCTUnwrap(exactMutationScore(from: [.failed, .passed, .passed])), 100.0 / 3, accuracy: 1e-12)
        XCTAssertEqual(exactMutationScore(from: [.failed, .runtimeError, .passed, .timeout, .buildError]), 50)
        XCTAssertNil(exactMutationScore(from: []))
        XCTAssertNil(exactMutationScore(from: [.buildError, .buildError]))
        XCTAssertEqual(mutationScore(from: [.buildError, .buildError]), 0)
        XCTAssertEqual(mutationScore(from: []), -1)
    }

    // It multiplies before it divides, so a whole percent isn't shown one lower: 29 / 50 * 100 is 57.99999999999999.
    func test_aScoreThatIsAWholePercent_isShownAsIt() {
        let killed = { (killed: Int, scored: Int) in
            Array(repeating: TestSuiteOutcome.failed, count: killed)
                + Array(repeating: .passed, count: scored - killed)
        }
        XCTAssertEqual(exactMutationScore(from: killed(29, 50)), 58)
        XCTAssertEqual(mutationScore(from: killed(29, 50)), 58)
        XCTAssertEqual(mutationScore(from: killed(29, 100)), 29)
        // Truncated, not rounded, until #89 decides.
        XCTAssertEqual(mutationScore(from: killed(50, 75)), 66)
    }

    func test_aReportWithKillingTests_roundTrips() throws {
        let report = MuterTestReport(from: .make(mutations: [
            .make(
                testSuiteOutcome: .failed,
                point: .make(filePath: "/tmp/Sum.swift", position: 3),
                killingTests: .init(
                    tests: [
                        .init(name: "sum()", location: "SumTests.swift:3:5"),
                        .init(name: "-[Tests.SumTests testTotal]", location: nil),
                    ],
                    count: 2,
                    isComplete: true
                )
            ),
            .make(
                testSuiteOutcome: .timeout,
                point: .make(filePath: "/tmp/Sum.swift", position: 5),
                killingTests: .init(tests: [], count: 0, isComplete: false)
            ),
            .make(testSuiteOutcome: .passed, point: .make(filePath: "/tmp/Sum.swift", position: 7)),
        ]))

        let decoded = try JSONDecoder().decode(MuterTestReport.self, from: JSONEncoder().encode(report))

        XCTAssertEqual(decoded.fileReports.map(\.appliedOperators), report.fileReports.map(\.appliedOperators))
        XCTAssertNotNil(report.killingTestSummary)
        XCTAssertEqual(decoded.killingTestSummary, report.killingTestSummary)
        XCTAssertEqual(
            report.fileReports.flatMap(\.appliedOperators).map(\.killingTests?.count),
            [2, 0, nil]
        )
    }

    /// A JSON report written before reports named killing tests.
    func test_aReportWithoutTheNewKeys_stillDecodes() throws {
        let json = """
        {
          "globalMutationScore" : 50,
          "totalAppliedMutationOperators" : 2,
          "numberOfKilledMutants" : 1,
          "timeElapsed" : "00:01:02.500",
          "fileReports" : [
            {
              "fileName" : "Sum.swift",
              "mutationScore" : 50,
              "appliedOperators" : [
                {
                  "mutationPoint" : {
                    "mutationOperatorId" : "RelationalOperatorReplacement",
                    "filePath" : "/tmp/Sum.swift",
                    "position" : { "utf8Offset" : 30, "line" : 3, "column" : 5 }
                  },
                  "mutationSnapshot" : { "before" : ">", "after" : "<", "description" : "changed > to <" },
                  "testSuiteOutcome" : "failed"
                },
                {
                  "mutationPoint" : {
                    "mutationOperatorId" : "RemoveSideEffects",
                    "filePath" : "/tmp/Sum.swift",
                    "position" : { "utf8Offset" : 70, "line" : 7, "column" : 9 }
                  },
                  "mutationSnapshot" : { "before" : "log()", "after" : "removed line", "description" : "removed line" },
                  "testSuiteOutcome" : "passed"
                }
              ]
            }
          ]
        }
        """

        let report = try JSONDecoder().decode(MuterTestReport.self, from: Data(json.utf8))

        let operators = report.fileReports.flatMap(\.appliedOperators)
        XCTAssertEqual(operators.map(\.testSuiteOutcome), [.failed, .passed])
        XCTAssertEqual(operators.map(\.mutationPoint.position.line), [3, 7])
        XCTAssertEqual(operators.map(\.killingTests), [nil, nil])
        XCTAssertNil(report.killingTestSummary)
        XCTAssertEqual(report.numberOfKilledMutants, 1)
    }
}
