@testable import muterCore
import XCTest

extension MutationTestingDelegateTests {
    // Only a script can end with 0 after a build that failed.
    func test_aRunThatPrintsABuildErrorsMarkerAndExitsWith0_survivedUnlessAScriptRanIt() async throws {
        for (executable, outcome) in ["/tmp/swift": TestSuiteOutcome.passed, "/tmp/run-tests.sh": .buildError] {
            let result = try await runMutantsTests(
                on: ScriptedProcessSpy([.write("Command failed with exit code 1.\n", after: 0)]),
                using: MuterConfiguration(executable: executable, arguments: ["test"], buildSystem: .swift)
            )

            XCTAssertEqual(result.outcome, outcome, executable)
        }
    }

    func test_aRunThatDiesAfterAMarkerThePassingBaselinePrinted_isACrash() async throws {
        let configuration = MuterConfiguration(executable: "/tmp/swift", arguments: ["test"])
        let marker = "Command failed with exit code 1.\n"
        for (printed, outcome) in [marker: TestSuiteOutcome.runtimeError, "nothing\n": .buildError] {
            let testProcess = ScriptedProcessSpy([.write(marker, after: 0), .dieOf(signal: SIGILL, after: 0)])
            let result = try await runMutantsTests(
                on: testProcess, using: configuration.withoutCounting(signsPrintedIn: [printed])
            )

            XCTAssertEqual(result.outcome, outcome, printed)
        }
    }
}
