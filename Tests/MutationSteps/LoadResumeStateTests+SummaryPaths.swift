@testable import muterCore
import XCTest

extension LoadResumeStateTests {
    private var summaryPath: String {
        "\(logs)/summary.json"
    }

    /// Resumes the run in the results file, asked to save `reportURL`, `reports` and `writeBaseline`.
    private func resumeSaving(reportURL: URL? = nil, reports: [ReportRequest]? = nil, writeBaseline: String? = nil) {
        state.runOptions = .make(
            reportURL: reportURL,
            reports: reports,
            mutationOperatorsList: [.ror],
            skipCoverage: true,
            writeBaseline: writeBaseline,
            resumeURL: URL(fileURLWithPath: resultsPath)
        )
    }

    // The run writes its summary beside the results file once everything else is saved, so each of these would be lost,
    // though the run says it was saved. The key's path is the project's, resolved, and the refusal names what asked.
    func test_anOutputWhereTheSummaryGoes_isRefused() async throws {
        try await writeResults(ResultsHeader.make(project: projectTree()), ResultsEnd.make())
        resumeSaving(reportURL: URL(fileURLWithPath: summaryPath), writeBaseline: summaryPath)
        let fromTheKey = ReportRequest(
            format: .json, path: "../project_muter_logs/Oct 6, 2026 at 9:12 AM/summary.json"
        )
        state.muterConfiguration = configuration.overriding(workers: nil, timeout: nil, reports: [fromTheKey])

        await assertRefused(
            ResumeRefused(
                path: resultsPath,
                reasons: [
                    .summaryWouldReplace(.report(summaryPath)),
                    .summaryWouldReplace(.otherReport(fromTheKey.resolved(in: project), isTheFlags: false)),
                    .summaryWouldReplace(.baselineFile(summaryPath)),
                ],
                beforeTheCopy: true
            )
        )

        let fromTheFlag = ReportRequest(format: .markdown, path: summaryPath)
        resumeSaving(reports: [fromTheFlag])
        state.muterConfiguration = configuration.overriding(workers: nil, timeout: nil, reports: [fromTheFlag])
        await assertRefused(
            ResumeRefused(
                path: resultsPath,
                reasons: [.summaryWouldReplace(.otherReport(fromTheFlag, isTheFlags: true))],
                beforeTheCopy: true
            )
        )
    }

    // A link to the log folder reaches the same file, there yet or not. A link at the output's own path doesn't: saving
    // the report replaces the link, and leaves the summary it led to alone.
    func test_anOutputWhereTheSummaryGoes_isToldThroughALinkedFolder_andNotByALinkToTheSummary() async throws {
        try await writeResults(ResultsHeader.make(project: projectTree()), ResultsEnd.make())
        let latest = logs.deletingLastPathComponent + "/latest"
        try FileManager.default.createSymbolicLink(atPath: latest, withDestinationPath: logs)
        let throughTheLink = "\(latest)/summary.json"

        for isThere in [false, true] {
            if isThere {
                try Data("{}".utf8).write(to: URL(fileURLWithPath: summaryPath))
            }
            resumeSaving(reportURL: URL(fileURLWithPath: throughTheLink))
            await assertRefused(
                ResumeRefused(
                    path: resultsPath,
                    reasons: [.summaryWouldReplace(.report(throughTheLink))],
                    beforeTheCopy: true
                )
            )
        }

        let linkToTheSummary = logs.deletingLastPathComponent + "/report.json"
        try FileManager.default.createSymbolicLink(atPath: linkToTheSummary, withDestinationPath: summaryPath)
        resumeSaving(reportURL: URL(fileURLWithPath: linkToTheSummary))
        let changes = try await sut.run(with: state)
        state.apply(changes)
        XCTAssertNotNil(state.resumeState)
    }

    // A reuse writes its summary in a log folder of its own, so a report saved over the earlier run's is kept.
    func test_aReusesReportWhereTheEarlierRunsSummaryIs_isLeftAlone() async throws {
        try await writeResults(ResultsHeader.make(project: projectTree()), ResultsEnd.make())
        reuse(resultsPath, reportURL: URL(fileURLWithPath: summaryPath))

        let changes = try await sut.run(with: state)
        state.apply(changes)

        XCTAssertNotNil(state.resumeState)
    }
}
