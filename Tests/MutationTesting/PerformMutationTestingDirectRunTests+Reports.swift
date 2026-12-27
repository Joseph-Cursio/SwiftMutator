@testable import muterCore
import XCTest

extension PerformMutationTestingDirectRunTests {
    // Its own tests end their process, or its reports can't be written, whatever the mutant.
    func test_aRunThatDoesntFinishAReport_runsTheBundlesDirectly_butJudgesNoMutantByReports() async throws {
        ioDelegate.testRunsWithoutBuilding = [
            (
                .passed,
                "✔ Test run with 12 tests in 3 suites passed after 0.4 seconds.\n\(DirectTestRun.noReportNotice)\n"
            ),
        ]

        _ = try await sut.run(with: state)

        XCTAssertEqual(ioDelegate.configurations.map(\.directTestRun), [direct])
    }

    /// `run` as mutants run it once the check run has finished its reports.
    func checked(_ run: DirectTestRun) -> DirectTestRun {
        run.checkingReports(ifFinishedIn: "")
    }
}
