@testable import muterCore
import XCTest

final class UnfinishedTestRunTests: XCTestCase {
    private static let xctestStart = "Test Suite 'All tests' started at 2026-12-25 05:26:31.372."
    private static let xctestEnd = "Test Suite 'All tests' passed at 2026-12-25 05:26:31.374."
    private static let swiftTestingStart = "◇ Test run started."
    private static let swiftTestingEnd = "✔ Test run with 2 tests in 1 suite passed after 0.001 seconds."

    func test_aFinishedRunsLog_holdsNone() {
        assertCount(0, of: [Self.xctestStart, Self.xctestEnd, Self.swiftTestingStart, Self.swiftTestingEnd])
        assertCount(0, of: [])
    }

    func test_aLogsUnfinishedRuns_areCounted_whateverRunsAfterThem() {
        assertCount(1, of: [Self.xctestStart, Self.swiftTestingStart, Self.swiftTestingEnd])
        assertCount(1, of: [Self.swiftTestingStart, Self.swiftTestingStart, Self.swiftTestingEnd])
        assertCount(2, of: [Self.xctestStart, Self.swiftTestingStart])
    }

    // A test can print a line shaped like the end of a run, which must not end the other framework's.
    func test_oneFrameworksEnd_doesNotEndTheOthersRun() {
        assertCount(1, of: [Self.xctestStart, Self.swiftTestingEnd])
        assertCount(1, of: [Self.swiftTestingStart, Self.xctestEnd])
    }

    func test_eachWayARunEnds_endsIt() {
        for (start, end) in [
            (Self.xctestStart, "Test Suite 'All tests' failed at 2026-12-25 05:26:31.374."),
            (
                "Test Suite 'Selected tests' started at 2026-12-25 05:26:31.372",
                "Test Suite 'Selected tests' passed at 2026-12-25 05:26:31.374"
            ),
            (Self.swiftTestingStart, "✘ Test run with 1 test in 1 suite failed after 0.001 seconds with 1 issue."),
            (Self.swiftTestingStart, "✔ Test run with 6 tests passed after 0.001 seconds."),
            (Self.swiftTestingStart, "✔ Test run with 128 tests in 12 suites passed after 0.001 seconds."),
            ("\u{1B}[90m◇\u{1B}[0m Test run started.\u{1B}[0m", "\u{1B}[92m✔\u{1B}[0m Test run with 0 tests passed"),
            ("printed\(Self.swiftTestingStart)", "printed\(Self.swiftTestingEnd)printed"),
            ("printed\(Self.xctestStart)", "printed\(Self.xctestEnd)printed"),
        ] {
            assertCount(1, of: [start])
            assertCount(0, of: [start, end])
        }
    }

    // A suite inside the outermost one ends before it, and a test's own words aren't a run's.
    func test_otherLinesThatSaySomethingStarted_startNoRun() {
        assertCount(0, of: [
            "Test Suite 'All tests' started",
            "Test Suite 'LibTests.xctest' started at 2026-12-25 05:26:31.372.",
            "Test Case '-[LibTests.LibTests testSum]' started.",
            "◇ Suite OtherTests started.",
            "◇ Test sum() started.",
            "Test run started. Waiting",
        ])
    }

    private func assertCount(_ count: Int, of lines: [String], line: UInt = #line) {
        let log = lines.map { "\($0)\n" }.joined()
        XCTAssertEqual(UnfinishedTestRun.count(in: log), count, log, line: line)
    }
}
