@testable import muterCore
import XCTest

/// Under xcodebuild, some of the lines a test process writes start with one or more zero-width spaces (U+200B), which
/// can't be seen in the log. Different lines do in each run. These follow real logs from Xcode 27.3.
extension FailedTestLineTests {
    private var hidden: String { "\u{200B}" }

    func test_swiftTestingIssueLines_afterZeroWidthSpaces_match() {
        assertMatch([
            "\(hidden)✘ Test sum() recorded an issue at A.swift:3:5: Expectation failed: isBig(1)",
            "\(hidden)\(hidden)\(hidden)✘ Test sum() recorded an issue at A.swift:3:5: Expectation failed: isBig(1)",
            "\(hidden)\u{100884} Test sum(of:) recorded an issue with 1 argument of → 5 at A.swift:3:5: x",
            "\(hidden)\(escape)[91m✘\(escape)[0m Test sum() recorded an issue at A.swift:3:5: x",
            "\(escape)[91m\(hidden)✘\(escape)[0m Test sum() recorded an issue at A.swift:3:5: x",
        ])
    }

    // Only at the start of the line: what a test printed without a line break still comes before the symbol here, as it
    // does without the character.
    func test_otherLines_afterZeroWidthSpaces_doNotMatch() {
        assertNoMatch([
            "\(hidden)━ Test sum() recorded a known issue at A.swift:3:5: Expectation failed: isBig(1)",
            "\(hidden)✘ Test sum() failed after 0.004 seconds with 1 issue.",
            "\(hidden)printed: ✘ Test sum() recorded an issue at A.swift:3:5: x",
            "printed\(hidden)✘ Test sum() recorded an issue at A.swift:3:5: x",
        ])
    }

    func test_failedTests_afterZeroWidthSpaces_areNamedWithoutThem() {
        let issue = "✘ Test sum() recorded an issue at SumTests.swift:12:5: Expectation failed: isBig(1)"
        let log = "\(hidden)◇ Test sum() started.\n\(hidden)\(hidden)\(issue)\n\(issue)\n"

        XCTAssertEqual(FailedTestLine.first(inLog: log), issue)
        XCTAssertEqual(
            FailedTestLine.failedTests(inLog: log),
            FailedTests(
                tests: [FailedTest(name: "sum()", location: "SumTests.swift:12:5")],
                total: 1,
                firstLine: issue
            )
        )
    }

    // Inside the line, it is part of a name or a message.
    func test_aZeroWidthSpaceInsideTheLine_isKept() {
        let issue = "✘ Test \"a\(hidden)b\" recorded an issue at SumTests.swift:12:5: Expectation failed: isBig(1)"

        XCTAssertEqual(FailedTestLine.first(inLog: hidden + issue), issue)
    }

    // The search for a location ends at a line that doesn't start with ASCII, which the character isn't.
    func test_failedTests_findsTheLocationAfterArguments_onALineAfterAZeroWidthSpace() {
        let log = """
        ✘ Test check(source:) recorded an issue with 1 argument source → "one
        \(hidden)two" at CheckTests.swift:5:9: Expectation failed: source.isEmpty
        """

        XCTAssertEqual(FailedTestLine.failedTests(inLog: log).tests, [
            FailedTest(name: "check(source:)", location: "CheckTests.swift:5:9"),
        ])
    }

    // A run stopped at the time limit has no summary, so the test's line is all that shows the kill. The passing
    // baseline may have printed the same line without the character.
    func test_aRunStoppedAtTheTimeLimit_isAKillByAFailedTestAfterAZeroWidthSpace() {
        let log = """
        \(hidden)◇ Test sum() started.
        \(hidden)✘ Test sum() recorded an issue at SumTests.swift:12:5: Expectation failed: isBig(1)
        ◇ Test loopsForever() started.
        """
        let outcome = { (printed: Set<FailureSign>) in
            TestSuiteOutcome.from(
                testLog: log,
                terminationStatus: 9,
                timeoutExecution: .timeout,
                signsPrintedWhilePassing: printed
            )
        }

        XCTAssertEqual(outcome([]), .failed)
        XCTAssertEqual(outcome([.failedTest(.init(name: "sum()", file: "SumTests.swift"))]), .timeout)
    }

    // A build that fails does so before any test writes a line, so a build error's marker after one is a test's.
    func test_aBuildErrorsMarkerAfterAZeroWidthSpace_isATestsText() {
        let marker = "Testing cancelled because the build failed"

        XCTAssertEqual(TestSuiteOutcome.from(testLog: marker + "\n", terminationStatus: 65), .buildError)
        XCTAssertEqual(TestSuiteOutcome.from(testLog: hidden + marker + "\n", terminationStatus: 0), .passed)
    }
}
