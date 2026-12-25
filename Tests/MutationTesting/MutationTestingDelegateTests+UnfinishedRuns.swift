@testable import muterCore
import XCTest

extension MutationTestingDelegateTests {
    private static let note = "[SwiftMutator] This test run exited with a status of 0, but its log shows"

    // Code that calls exit(0) ends its tests this way.
    func test_aRunThatExitsWith0BeforeItsTestsAreDone_isACrash_andItsLogSaysWhy() async throws {
        let configuration = MuterConfiguration(executable: "/tmp/swift", arguments: ["test"])
        for (printed, outcome) in ["": TestSuiteOutcome.runtimeError, "◇ Test run started.\n": .passed] {
            let result = try await runMutantsTests(
                on: ScriptedProcessSpy([.write("◇ Test run started.\n◇ Test sum() started.", after: 0)]),
                using: configuration.withoutCounting(signsPrintedIn: [printed])
            )

            XCTAssertEqual(result.outcome, outcome, printed)
            XCTAssertEqual(result.exitStatus, 0, printed)
            let hasTheNote = result.testLog.contains("started.\n\n\(Self.note)")
            XCTAssertEqual(hasTheNote, outcome == .runtimeError, result.testLog)
        }
    }

    // The note is set apart by one blank line, whether the run ended after a whole line or partway through one.
    func test_theNoteOnAnUnfinishedRun_endsBothItsLogAndTheKeptFile() async throws {
        let configuration = MuterConfiguration(executable: "/tmp/swift", arguments: ["test"])
            .withoutCounting(signsPrintedIn: [""])
        for (output, lineBreak) in ["◇ Test run started.\n": "", "◇ Test run started.\n◇ Test sum()": "\n"] {
            let result = try await runMutantsTests(
                on: ScriptedProcessSpy([.write(output, after: 0)]),
                using: configuration
            )

            XCTAssertEqual(result.testLog, output + lineBreak + """

                [SwiftMutator] This test run exited with a status of 0, but its log shows a test process whose tests \
                never ended, as when code calls exit(0).
                [SwiftMutator] The rest of that process's tests may not have run, so this run counts as a crash.

                """)
            let keptFile = outputFolderURL.appendingPathComponent("logFileName")
            XCTAssertEqual(try String(contentsOf: keptFile, encoding: .utf8), result.testLog)
        }
    }

    // Its own log says why.
    func test_aRunThatCrashes_hasNoNoteOnItsUnfinishedTests() async throws {
        let configuration = MuterConfiguration(executable: "/tmp/swift", arguments: ["test"])
        let result = try await runMutantsTests(
            on: ScriptedProcessSpy([.write("◇ Test run started.\n", after: 0), .dieOf(signal: SIGILL, after: 0)]),
            using: configuration.withoutCounting(signsPrintedIn: [""])
        )

        XCTAssertEqual(result.outcome, .runtimeError)
        XCTAssertFalse(result.testLog.contains(Self.note), result.testLog)
    }
}
