@testable import muterCore
import XCTest

final class XCTestProgressLinesTests: XCTestCase {
    // Only the lines nothing reads go: every line fail-fast, the killing tests, scoring and the crash checks read
    // stays, as do the tests' own output and a skipped test's line.
    func test_removed_dropsTheLinesOfTestsThatStartOrPass_andKeepsEveryOther() {
        let log = """
        Test Suite 'All tests' started at 2026-11-29 10:00:00.000.
        Test Suite 'SumTests' started at 2026-11-29 10:00:00.000.
        Test Case '-[SumTests.SumTests test_adds]' started.
        printed by the test
        Test Case '-[SumTests.SumTests test_adds]' passed (0.001 seconds).
        Test Case 'SumTests.test_linux' started at 2026-11-29 10:00:00.001
        Test Case 'SumTests.test_linux' passed (0.001 seconds)
        Test Case '-[SumTests.SumTests test_skipped]' started.
        Test Case '-[SumTests.SumTests test_skipped]' skipped (0.000 seconds).
        Test Case '-[SumTests.SumTests test_subtracts]' started.
        /tmp/SumTests.swift:9: error: -[SumTests.SumTests test_subtracts] : XCTAssertEqual failed
        Test Case '-[SumTests.SumTests test_subtracts]' failed (0.002 seconds).
        Test Suite 'SumTests' failed at 2026-11-29 10:00:00.003.
        \t Executed 4 tests, with 1 failure (0 unexpected) in 0.003 (0.003) seconds
        ✘ Test fails() recorded an issue at T.swift:6:55: Expectation failed
        error: Process 'xctest' exited with unexpected signal code 5

        """

        XCTAssertEqual(XCTestProgressLines.removed(from: log), """
        Test Suite 'All tests' started at 2026-11-29 10:00:00.000.
        Test Suite 'SumTests' started at 2026-11-29 10:00:00.000.
        printed by the test
        Test Case '-[SumTests.SumTests test_skipped]' skipped (0.000 seconds).
        /tmp/SumTests.swift:9: error: -[SumTests.SumTests test_subtracts] : XCTAssertEqual failed
        Test Case '-[SumTests.SumTests test_subtracts]' failed (0.002 seconds).
        Test Suite 'SumTests' failed at 2026-11-29 10:00:00.003.
        \t Executed 4 tests, with 1 failure (0 unexpected) in 0.003 (0.003) seconds
        ✘ Test fails() recorded an issue at T.swift:6:55: Expectation failed
        error: Process 'xctest' exited with unexpected signal code 5

        """)
    }

    func test_removed_leavesALogWithoutThemAsItIs() {
        let log = "✔ Test run with 112 tests in 9 suites passed after 0.5 seconds.\n"

        XCTAssertEqual(XCTestProgressLines.removed(from: log), log)
    }

    // A test's own output that runs into the line, with no line break before it, keeps it: it isn't one of XCTest's.
    func test_matches_onlyALineThatStartsWithIt() {
        XCTAssertTrue(XCTestProgressLines.matches("Test Case '-[A.B test]' passed (0.1 seconds)."))
        XCTAssertFalse(XCTestProgressLines.matches("no newlineTest Case '-[A.B test]' passed (0.1 seconds)."))
        XCTAssertFalse(XCTestProgressLines.matches("Test Case '-[A.B test]' failed (0.1 seconds)."))
    }
}
