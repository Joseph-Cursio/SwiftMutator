import Foundation
@testable import muterCore
import Rainbow
import XCTest

/// What the reports say of mutants that weren't tested, as they were build errors.
final class ReportsOfMutantsNotTestedTests: MuterTestCase {
    private let error = CompilerError(filePath: "/A.swift", line: 1, column: 1, message: "no such operator")

    func test_theWarning_saysHowManyWentWithOthers_whateverTheListLeavesOut() throws {
        let sut = Logger()
        let mutants = (1 ... MutantsLeftOut.namedAtMost + 2).map { line in
            MutantsLeftOut.Mutant(
                key: MutantKey(path: "A.swift", mutationOperatorId: .ror, line: line, column: 3, occurrence: 0),
                change: "",
                mutant: LeftOutMutant(
                    blame: line > MutantsLeftOut.namedAtMost ? .itsFile : .itself,
                    errors: [error],
                    buildLog: "log"
                )
            )
        }

        sut.mutantsLeftOutOfTheBuild(MutantsLeftOut(mutants: mutants, toTest: 1))

        let said = try XCTUnwrap(printer.linesPassed.last)
        XCTAssertTrue(said.hasPrefix("⚠️ SwiftMutator took 12 mutants out of the build"), said)
        XCTAssertTrue(said.contains("pinned on 10, and 2 went with others"), said)
        XCTAssertFalse(said.contains("12 mutants don't compile"), said)
    }

    func test_stoppingAtTheMostBuilds_saysTheErrorsMayStillBeMutants() {
        Logger().stoppedTakingOutMutants(afterBuilds: 20)

        XCTAssertTrue(printer.linesPassed.last?.contains("after at most 20 failed builds") ?? false)
        XCTAssertTrue(printer.linesPassed.last?.contains("may still be mutants'") ?? false)
    }

    func test_theXcodeFormat_listsTheirWarningAsAnIssue() {
        let report = XcodeReporter().report(
            from: MutationTestOutcome(mutations: [.make(testSuiteOutcome: .buildError)])
        )

        XCTAssertTrue(
            report.hasSuffix("\nwarning: SwiftMutator: 1 mutant was a build error, so it wasn't tested, and the score "
                + "leaves it out."),
            report
        )
    }

    // Nothing was measured, which isn't tests that killed nothing: no report gives a score, whether every result was a
    // build error or there was none.
    func test_everyReport_saysThereIsNoScore_whenNoMutantWasScored() throws {
        let buildError = MutationTestOutcome.Mutation.make(testSuiteOutcome: .buildError)
        for mutations in [[buildError, buildError], []] {
            let outcome = MutationTestOutcome(mutations: mutations)

            let plain = PlainTextReporter().report(from: outcome)
            XCTAssertTrue(plain.contains("\n\("Mutation Score of Test Suite: ".bold)none\n"), plain)
            let html = HTMLReporter().report(from: outcome)
            XCTAssertTrue(html.contains(
                "style=\"background-color: #7f8c8d\"><p class=\"small\">Mutation Score</p><h1>none</h1>"
            ))
            let xcode = XcodeReporter().report(from: outcome)
            XCTAssertTrue(xcode.hasPrefix("Mutation score: none\n"), xcode)
            let json = try XCTUnwrap(
                JSONSerialization.jsonObject(with: Data(JsonReporter().report(from: outcome).utf8)) as? [String: Any]
            )
            XCTAssertNil(json["globalMutationScore"])
            XCTAssertNil(RunSummary(of: outcome, ended: .finished, report: nil).mutationScore)
        }
    }

    // Tests that killed nothing do have a score, which stays 0.
    func test_everyReport_givesAScoreOf0_whenNoMutantScoredWasKilled() throws {
        let outcome = MutationTestOutcome(
            mutations: [.make(testSuiteOutcome: .passed), .make(testSuiteOutcome: .buildError)]
        )

        let plain = PlainTextReporter().report(from: outcome)
        XCTAssertTrue(plain.contains("\n\("Mutation Score of Test Suite: ".bold)\("0%".red)\n"), plain)
        let html = HTMLReporter().report(from: outcome)
        XCTAssertTrue(html.contains("<p class=\"small\">Mutation Score</p><h1>0%</h1>"))
        XCTAssertTrue(XcodeReporter().report(from: outcome).hasPrefix("Mutation score: 0\n"))
        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(JsonReporter().report(from: outcome).utf8)) as? [String: Any]
        )
        XCTAssertEqual(json["globalMutationScore"] as? Int, 0)
        XCTAssertEqual(RunSummary(of: outcome, ended: .finished, report: nil).mutationScore, 0)
        XCTAssertEqual(MuterTestReport.scoreLine(of: outcome), "Mutation score: 0% (1 survived, 1 build error)")
    }

    // The score line is the Markdown report's headline too, and says why there is no score.
    func test_theScoreLine_saysThereIsNoScore_whenEveryMutantWasABuildError() {
        let buildError = MutationTestOutcome.Mutation.make(testSuiteOutcome: .buildError)
        let outcome = MutationTestOutcome(mutations: [buildError, buildError])
        let line = "Mutation score: none, as no mutant was scored (2 build errors)"

        XCTAssertEqual(MuterTestReport.scoreLine(of: outcome), line)
        let markdown = MarkdownReporter().report(from: outcome)
        XCTAssertTrue(markdown.contains("\n**\(line)**\n"), markdown)
    }

    // A run stops after 5 build errors in a row, which can be its first 5.
    func test_aRunStoppedWithOnlyBuildErrors_hasNoScoreSoFar() {
        Logger().mutationTestingEndedEarly(
            .make(
                reason: .aborted,
                detail: "tooManyBuildErrors",
                tested: Array(repeating: .buildError, count: 5),
                discovered: 9
            ),
            partialReports: [],
            resultsFile: nil,
            continueCommand: nil
        )

        XCTAssertEqual(standardError.linesPassed, [
            "⏹ Stopped by the error below after testing 5 of 9 mutants. Mutation score so far: none, as no mutant was "
                + "scored.",
        ])
    }

    // Coverage says no test ran the file, so no mutant was made in it: its row counts none, has no score and names no
    // mutant, in every report, as the headline and the counts leave it out.
    func test_theRowOfAFileNoTestRan_countsNoMutant_andHasNoScore() throws {
        let killed = MutationTestOutcome.Mutation.make(
            testSuiteOutcome: .failed,
            point: .make(filePath: "/p/Sources/Rules.swift", position: 3),
            key: MutantKey(path: "Sources/Rules.swift", mutationOperatorId: .ror, line: 3, column: 3, occurrence: 0)
        )
        let outcome = MutationTestOutcome(
            mutations: [killed],
            coverage: .make(percent: 64, filesWithoutCoverage: ["/p/Sources/Unused.swift"]),
            mutatedProjectPath: "/p"
        )

        let plain = PlainTextReporter().report(from: outcome)
        XCTAssertTrue(plain.contains("SwiftMutator introduced 1 mutants in 1 files."), plain)
        let rows = plain.split(separator: "\n")
            .filter { $0.hasPrefix("Sources/Unused.swift") }
            .map { $0.split(separator: " ").joined(separator: " ") }
        XCTAssertEqual(rows, [
            "Sources/Unused.swift - \("skipped (no coverage)".green)",
            "Sources/Unused.swift 0 skipped (no coverage)",
        ])

        let html = HTMLReporter().report(from: outcome)
        XCTAssertTrue(html.contains(
            "<td class=\"left-aligned\">Sources/Unused.swift</td><td class=\"right-aligned\">0</td>"
                + "<td class=\"right-aligned\" style=\"color: #7f8c8d\">skipped (no coverage)</td>"
        ))
        XCTAssertFalse(html.contains("Sources/Unused.swift:0:0"))
        XCTAssertTrue(html.contains("<span class=\"strong\">1</span> files."))

        let markdown = MarkdownReporter().report(from: outcome)
        XCTAssertTrue(markdown.contains("\n| `Sources/Unused.swift` | 0 | skipped (no coverage) |\n"), markdown)

        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(JsonReporter().report(from: outcome).utf8)) as? [String: Any]
        )
        let files = try XCTUnwrap(json["fileReports"] as? [[String: Any]])
        XCTAssertEqual(files.map { $0["fileName"] as? String }, ["Rules.swift", "Unused.swift"])
        XCTAssertEqual(files.map { $0["mutationScore"] as? Int }, [100, nil])
        XCTAssertEqual(json["globalMutationScore"] as? Int, 100)
    }

    func test_aSampleWithNothingScored_hasNoInterval_andSaysSo() throws {
        let selection = SampleSelection(size: 1, seed: 3, mutantsSampledFrom: 4, mutantsSampled: 1)

        let scope = try XCTUnwrap(SampleScope(selection, killed: 0, scored: 0, tested: 1, cutShort: false))

        XCTAssertNil(scope.scoreInterval)
        XCTAssertTrue(scope.sentence.contains("every one with a result was a build error"), scope.sentence)
        XCTAssertFalse(scope.sentence.contains("at 95% confidence"), scope.sentence)
    }

    func test_aMergedReportsDetails_comeFromTheFirstShardThatTestedAny() throws {
        let details = try XCTUnwrap(RunDetails(of: [
            ("/a.jsonl", [.make(workers: 0, timeoutSeconds: nil)]),
            ("/b.jsonl", [.make(workers: 4, timeoutSeconds: 24)]),
        ]))

        XCTAssertEqual(details.workers, 4)
        XCTAssertEqual(details.timeoutSeconds, 24)
    }
}
