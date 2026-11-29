import Foundation

/// Which tests failed in a coverage run that failed, and whether its coverage can still be used.
extension XcodeBuildCoverage {
    /// The tests that failed in a coverage run that failed, when the coverage in its result bundle can still be used:
    /// Xcode keeps what every test process counted, a failed test's too. Not when a test process crashed, or was
    /// stopped past its time allowance: Xcode keeps what it counted, but relaunches it without finishing the tests it
    /// was running, which for Swift Testing's parallel tests can be many, so the code they would have run would read as
    /// never run. And only when a failed test is named: a run that fails to build names none. With parallel testing,
    /// xcodebuild's lines, `Test case '…' failed on '…'`, read the same for a crash, so the result bundle says which.
    func failedTestsToKeep(
        in testRun: CommandResult,
        log: String
    ) async -> Result<FailedTestLine.FailedTests, CoverageError> {
        guard !testRun.endedBySignal else {
            return .failure(.endedBySignal(testRun.status))
        }
        let failedTests = FailedTestLine.failedTests(inLog: log)
        if let relaunched = Self.unfinishedTestProcess(inLog: log) {
            return .failure(.testProcessRelaunched(relaunched, failedTests: failedTests))
        }
        guard failedTests.total > 0 else {
            return await failedTestsInParallelToKeep(in: testRun, log: log)
                ?? .failure(.runFailed(status: testRun.status, error: Self.firstError(in: log)))
        }

        return .success(failedTests)
    }

    /// The tests that failed in a coverage run with parallel testing, as its `Test case '…' failed on '…'` lines name
    /// them, when its result bundle shows that none of them crashed or was stopped past its time allowance, nor did a
    /// test process crash. With parallel testing, Xcode relaunches a test process that crashed to finish its XCTest
    /// tests, but the crashed test, and the Swift Testing tests the process was running, never finish, and xcodebuild
    /// can blame a Swift Testing crash on another test. nil when the run names no such failed test, or its result
    /// bundle can't be read, as with an Xcode older than 16, whose xcresulttool has no `test-results`.
    private func failedTestsInParallelToKeep(
        in testRun: CommandResult,
        log: String
    ) async -> Result<FailedTestLine.FailedTests, CoverageError>? {
        let failedTests = FailedTestLine.failedTestsInParallel(inLog: log)
        guard failedTests.total > 0,
              let resultBundle = resultBundle(printedBy: testRun),
              let tests = await testResults(in: resultBundle),
              tests.hasAFailedTest
        else {
            return nil
        }
        if let stopped = tests.stoppedTest {
            return .failure(.testStoppedInParallel(stopped, failedTests: failedTests))
        }

        return .success(failedTests)
    }

    /// The tests in `resultBundle` and their results, from xcresulttool, or nil if it can't give them.
    private func testResults(in resultBundle: String) async -> ResultBundleTests? {
        // xcodebuild runs only on macOS, where xcrun runs the selected Xcode's xcresulttool.
        await process().runProcess(
            url: "/usr/bin/xcrun",
            arguments: ["xcresulttool", "get", "test-results", "tests", "--path", resultBundle]
        )
        .flatMap(ResultBundleTests.init(json:))
    }
}
