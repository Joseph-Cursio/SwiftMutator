@testable import muterCore
import XCTest

extension TestSuiteResultParsingTests {
    private static let marker = "Command failed with exit code 1."

    // What an XCTest test printed comes after the summary unless its output is unbuffered, as it is in runs that stop
    // at the first failed test, and Swift Testing's comes before it, so where the marker is doesn't tell whose it is.
    func test_aMarkerInARunWhoseStatusIsTheTestCommandsOwn_isATestsTextIfTheStatusIs0() {
        let passed = "✔ Test run with 6 tests in 1 suite passed after 0.001 seconds."
        for log in ["\(Self.marker)\n\(passed)\n", "\(passed)\n\(Self.marker)\n", "\(Self.marker)\n"] {
            XCTAssertEqual(outcome(of: log, exitStatus: 0, statusIsTheTestCommandsOwn: true), .passed, log)
            XCTAssertEqual(outcome(of: log, exitStatus: 1, statusIsTheTestCommandsOwn: true), .buildError, log)
            XCTAssertEqual(outcome(of: log, exitStatus: 0, statusIsTheTestCommandsOwn: false), .buildError, log)
        }
    }

    // Its tests print the marker whatever the mutant, so it says nothing of a run that a crash ended.
    func test_aMarkerThePassingBaselinePrintedToo_doesNotMakeARunABuildError() {
        let log = "one\n\u{1B}[31m\(Self.marker)\u{1B}[0m\ntwo\n"
        XCTAssertEqual(outcome(of: log, exitStatus: 1, afterABaselineThatLogged: log), .runtimeError)

        let another = "xcodebuild: error: Unable to find a destination"
        XCTAssertEqual(outcome(of: log, exitStatus: 1, afterABaselineThatLogged: another), .buildError)
        XCTAssertEqual(outcome(of: log + another, exitStatus: 1, afterABaselineThatLogged: log), .buildError)
    }

    // A path in a temporary folder, or in a worker's own copy of the project, differs in each run.
    func test_aMarkerThePassingBaselinePrintedToo_isTheSameOneWhateverElseItsLineHolds() {
        for (printed, line) in [
            ("xcodebuild: error: no scheme in /tmp/A1", "xcodebuild: error: no scheme in /tmp/B2"),
            ("error: terminated(1): /tmp/A1", "error: terminated(9): /tmp/B2"),
            ("error: A1 failed with a nonzero exit code", "[7/8] Lib error: B2 failed with a nonzero exit code"),
            ("Command A1 failed with a nonzero exit code", "\tCommand B2 failed with a nonzero exit code"),
            ("Testing cancelled because the build failed. A1", "Testing cancelled because the build failed. B2"),
        ] {
            XCTAssertEqual(outcome(of: line, exitStatus: 1), .buildError, line)
            XCTAssertEqual(outcome(of: line, exitStatus: 1, afterABaselineThatLogged: printed), .runtimeError, line)
        }
    }

    // Under xcodebuild, a line that a test prints can start with one or more of these characters in one run and not in
    // the next. A build that fails does so before any test writes a line, so a marker after one is a test's in any run.
    func test_aMarkerAfterAZeroWidthSpace_isATestsText() {
        let hidden = "\u{200B}\u{200B}\(Self.marker)"

        XCTAssertEqual(outcome(of: hidden, exitStatus: 65), .runtimeError)
        XCTAssertEqual(outcome(of: Self.marker, exitStatus: 65, afterABaselineThatLogged: hidden), .runtimeError)
    }

    // A script passes a baseline that logged a hidden marker, but can build in each run, and drop the build's status.
    func test_aMarkerInAScriptsRun_isABuildErrorWhateverTheBaselinePrinted() {
        for status: Int32 in [0, 65] {
            for baselineLog in [Self.marker, "\u{200B}\(Self.marker)"] {
                let outcome = outcome(
                    of: Self.marker,
                    exitStatus: status,
                    afterABaselineThatLogged: baselineLog,
                    statusIsTheTestCommandsOwn: false
                )
                XCTAssertEqual(outcome, .buildError, "\(status)")
            }
        }
    }

    private func outcome(
        of log: String,
        exitStatus: Int32,
        afterABaselineThatLogged baselineLog: String = "",
        statusIsTheTestCommandsOwn: Bool = true
    ) -> TestSuiteOutcome {
        .from(
            testLog: log,
            terminationStatus: exitStatus,
            buildErrorsPrintedWhilePassing: BuildErrorMarker.printed(inPassingLog: baselineLog),
            statusIsTheTestCommandsOwn: statusIsTheTestCommandsOwn
        )
    }
}
