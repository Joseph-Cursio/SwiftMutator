@testable import muterCore
import XCTest

extension TestSuiteResultParsingTests {
    private static let unfinished = "◇ Test run started.\n"

    func test_aRunThatExitsWith0AndLeavesMoreUndoneThanTheBaselineDid_isACrash() {
        XCTAssertEqual(outcome(of: Self.unfinished, baselineLeft: 0), .runtimeError)
        XCTAssertEqual(outcome(of: Self.unfinished, baselineLeft: 1), .passed)
        XCTAssertEqual(outcome(of: Self.unfinished + Self.unfinished, baselineLeft: 1), .runtimeError)
        XCTAssertEqual(outcome(of: "", baselineLeft: 1), .passed)
    }

    // The baseline itself, whose tests may print such text, and an xcodebuild run.
    func test_aRunThatLeavesTestsUndone_passes_whereThatIsNotChecked() {
        XCTAssertEqual(outcome(of: Self.unfinished, baselineLeft: nil), .passed)
    }

    // Swift Testing's runs go by their reports there, and XCTest's still by the log.
    func test_whereReportsAreChecked_onlyXCTestsRunsGoByTheirStart() {
        let xctest = "Test Suite 'All tests' started at 2026-12-25 05:26:31.372.\n"
        for (log, expected) in [(Self.unfinished, TestSuiteOutcome.passed), (xctest, .runtimeError)] {
            XCTAssertEqual(
                .from(testLog: log, terminationStatus: 0, unfinishedRunsWhilePassing: 0, checkedSwiftTestingRuns: 1),
                expected
            )
        }
    }

    // Each says more of the mutant than that its tests ended early does.
    func test_aCountedFailureOrABuildError_outranksTestsLeftUndone() {
        let failure = "Executed 3 tests, with 1 failure (0 unexpected) in 0.095 (0.096) seconds"
        XCTAssertEqual(outcome(of: Self.unfinished + failure, baselineLeft: 0), .failed)
        XCTAssertEqual(outcome(of: Self.unfinished + "TESTS FAILED: 1 FAILURES", baselineLeft: 0), .failed)
        let marker = "Testing cancelled because the build failed"
        XCTAssertEqual(outcome(of: Self.unfinished + marker, baselineLeft: 0), .buildError)
    }

    func test_aTimeoutThatLeavesTestsUndone_isStillATimeout() {
        XCTAssertEqual(
            .from(
                testLog: Self.unfinished,
                terminationStatus: 9,
                timeoutExecution: .timeout,
                unfinishedRunsWhilePassing: 0
            ),
            TestSuiteOutcome.timeout
        )
    }

    private func outcome(of log: String, baselineLeft unfinishedRuns: Int?) -> TestSuiteOutcome {
        .from(testLog: log, terminationStatus: 0, unfinishedRunsWhilePassing: unfinishedRuns)
    }
}
