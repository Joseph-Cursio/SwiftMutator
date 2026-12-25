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
