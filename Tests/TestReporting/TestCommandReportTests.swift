@testable import muterCore
import XCTest

final class TestCommandReportTests: XCTestCase {
    /// What each test framework writes when it counts a failed test.
    private static let failures = [
        "\t Executed 1 test, with 1 failure (0 unexpected) in 1.568 (1.569) seconds",
        "\t Executed 85 tests, with 12 failures (3 unexpected) in 0.104 (0.107) seconds",
        "\t Executed 85 tests, with 3 tests skipped and 1 failure (0 unexpected) in 0.104 (0.107) seconds",
        "✘ Test run with 1 test failed after 0.001 seconds with 1 issue.",
        "✘ Test run with 3 tests in 1 suite failed after 0.002 seconds with 4 issues (including 1 known issue).",
        "✘ Test run with 27 tests in 5 suites failed after 0.034 seconds with 12 issues.",
        "✘ Test run with 2 tests failed after 0.001 seconds with 4 issues (including 1 warning and 1 known issue).",
        "✘ Test \"Adds two numbers\" failed after 0.001 seconds with 1 issue.",
        "✘ Test args(_:) with 2 test cases failed after 0.001 seconds with 1 issue.",
        "◇ Suite MathTests failed after 0.003 seconds with 2 issues.",
        // xcbeautify 3.2.1's, from a script that pipes the test command's output through it.
        "Test run with 1 tests failed after 2.136 seconds with 1 issue(s)",
        "Suite MathTests failed after 0.003 seconds with 2 issue(s)",
        "##teamcity[message text='Suite failed' errorDetails='A failed after 0.1 seconds with 1 issue(s)'"
            + " status='ERROR']",
    ]

    /// What `xcodebuild test` and buck print when a test failed. xcodebuild also does when the build failed.
    private static let footers = ["** TEST FAILED **", "TESTS FAILED: 1 FAILURE", "TESTS FAILED: 12 FAILURES"]

    /// What each shows when the build failed.
    private static let buildErrors = [
        "xcodebuild: error: 'BonMot.xcodeproj' does not exist.",
        "\u{274C} \u{1B}[31mxcodebuild: error: 'BonMot.xcodeproj' does not exist.\u{1B}[0m",
        "error: terminated(1): /usr/bin/swift-build-tool -f /p/debug.yaml",
        "[7/88] Liberror: terminated(1): /usr/bin/swift-build-tool -f /p/debug.yaml",
        "\u{274C} \u{1B}[31merror: terminated(1): /usr/bin/swift-build-tool -f /p/debug.yaml\u{1B}[0m",
        "[x] error: terminated(1): /usr/bin/swift-build-tool -f /p/debug.yaml",
        "::error ::error: terminated(1): /usr/bin/swift-build-tool -f /p/debug.yaml",
        "##vso[task.logissue type=error]error: terminated(1): /usr/bin/swift-build-tool -f /p/debug.yaml",
        "##teamcity[message text='Build error' errorDetails='\u{274C} \u{1B}|[31m"
            + "xcodebuild: error: 'B' does not exist.",
        "##teamcity[message text='Build error' errorDetails='|[x|] xcodebuild: error: 'B' does not exist.",
        "\u{274C} \u{1B}[31merror: SwiftCompile normal arm64 failed with a nonzero exit code. Command line: cd /p",
        "error: SwiftCompile normal arm64 /p/Lib.swift failed with a nonzero exit code. Command line:     cd /p",
        "[77\u{2009}/\u{2009}88] Lib-producterror: SwiftDriver Lib failed with a nonzero exit code. Command line: cd",
        "Command PhaseScriptExecution failed with a nonzero exit code",
        "\tCommand PhaseScriptExecution failed with a nonzero exit code",
        "\tTesting cancelled because the build failed.",
        "Command failed with exit code 1.",
    ]

    func test_theTestCommandsOwnText_showsThatTestsFailed() {
        for line in Self.failures + Self.footers {
            for log in [
                line, "one\n\(line)\ntwo", "one\r\n\(line)\r\ntwo", "\u{1B}[31m\(line)\u{1B}[0m\n",
                // After what a test printed without a line break.
                "...\(line)\n",
            ] {
                let counts = Self.failures.contains(line)
                XCTAssertEqual(TestCommandReport.countsAFailure(in: log), counts, log)
                XCTAssertEqual(TestCommandReport.saysTheTestsFailed(in: log), !counts, log)
            }
            XCTAssertFalse(TestCommandReport.showsABuildError(in: line), line)
        }
    }

    func test_textThatOnlyHoldsAFailuresWords_countsNone() {
        for line in [
            "done with 1 failure",
            "closed with 2 issues",
            "2 test(s) failed",
            "Executed 3 tests, with 1 failure",
            "Executed 3 tests, with 0 failures (0 unexpected) in 0.1 (0.1) seconds",
            "Executed 3 tests, with 1 test skipped and 0 failures (0 unexpected) in 0.1 (0.1) seconds",
            "✔ Test \"ends with 1 failure\" passed after 0.001 seconds.",
            "✔ Test run with 6 tests in 1 suite passed after 0.001 seconds with 1 known issue.",
            "log: ** TEST FAILED ** was printed",
            "** TEST EXECUTE FAILED **",
            "◇ Test case passing 1 argument text → \"** TEST FAILED **\" to reads(_:) started.",
            "◇ Test case passing 1 argument text → \"\(Self.failures[0])\" to reads(_:) started.",
            "◇ Test case passing 1 argument text → \"\(Self.failures[3])\" to reads(_:) started.",
        ] {
            XCTAssertFalse(TestCommandReport.countsAFailure(in: "one\n\(line)\ntwo"), line)
            XCTAssertFalse(TestCommandReport.saysTheTestsFailed(in: "one\n\(line)\ntwo"), line)
        }
    }

    func test_aMarkerWhereTheTestCommandWritesIt_showsABuildError() {
        for line in Self.buildErrors {
            for log in [line, "one\n\(line)\ntwo", "one\r\n\(line)\r\ntwo"] {
                XCTAssertTrue(TestCommandReport.showsABuildError(in: log), log)
            }
            XCTAssertFalse(TestCommandReport.countsAFailure(in: line), line)
        }
    }

    // XCTest puts a failed test's message after the test's name. Swift Testing puts it on a line of its own after a
    // symbol, and indents its later lines with spaces.
    func test_aMarkerInAFailedTestsMessage_showsNone() {
        let starts = ["/p/T.swift:5: error: -[LibTests.ATests testA] : failed - ", "↳ ", "\u{100135}  ", "   ", "log: "]
        for marker in Self.buildErrors.map({ $0.trimmingCharacters(in: .whitespaces) }) {
            for start in starts {
                XCTAssertFalse(TestCommandReport.showsABuildError(in: "one\n\(start)\(marker)\ntwo"), start + marker)
            }
        }
    }

    func test_aLineThatOnlyStartsLikeAMarker_showsNone() {
        for line in [
            "Command failed with exit code 1. Trying again",
            "Command failed with exit code 12.",
            "error: no such module",
        ] {
            XCTAssertFalse(TestCommandReport.showsABuildError(in: "one\n\(line)\ntwo"), line)
        }
    }

    // XCTest's later lines of a message have nothing before them, nor do those of an error a Swift Testing test threw.
    func test_aCountedFailure_saysMoreThanAMarkerThatStartsALine() {
        for failure in Self.failures {
            for marker in Self.buildErrors {
                let log = "/p/T.swift:5: error: -[LibTests.ATests testA] : failed - Output:\n\(marker)\n\(failure)\n"
                XCTAssertEqual(TestSuiteOutcome.from(testLog: log, terminationStatus: 1), .failed, log)
            }
        }
    }

    // Each of these took a minute or more when every `Test ` or `error: ` was tried up to the end of its line.
    func test_aLongLineThatHoldsTheirFirstWordsManyTimes_isSearchedQuickly() {
        let start = Date()
        XCTAssertFalse(TestCommandReport.countsAFailure(in: String(repeating: "Test ", count: 60_000)))
        XCTAssertFalse(TestCommandReport.showsABuildError(in: "[1/2] " + String(repeating: "error: x ", count: 30_000)))
        XCTAssertLessThan(Date().timeIntervalSince(start), 20)
    }
}
