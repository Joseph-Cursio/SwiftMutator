import ArgumentParser
@testable import muterCore
import Rainbow
import SnapshotTesting
import XCTest

/// The texts `swift-mutator help` and `swift-mutator operator all` print, against the acceptance tests' snapshots of
/// them. Those tests need a simulator and nothing runs them by itself, so a changed text went unnoticed there (#516).
final class SavedHelpTextTests: MuterTestCase {
    func test_operatorAll_isAsSaved() throws {
        var command = try XCTUnwrap(try MuterCommand.parseAsRoot(["operator", "all"]) as? Operator)
        try command.run()

        assertSaved(try XCTUnwrap(printer.linesPassed.first), as: "test_all_operatos")
    }

    func test_eachHelpText_isAsSaved() {
        assertSaved(MuterCommand.helpMessage(columns: 80), as: "test_helpCommand")
        assertSaved(MuterCommand.helpMessage(for: Init.self, columns: 80), as: "test_helpCommandInit")
        assertSaved(MuterCommand.helpMessage(for: Run.self, columns: 80), as: "test_helpCommandRun")
        assertSaved(MuterCommand.helpMessage(for: Operator.self, columns: 80), as: "test_helpCommandOperator")
        assertSaved(MuterCommand.helpMessage(for: Report.self, columns: 80), as: "test_helpCommandReport")
    }

    /// Without colour codes, as the acceptance tests save what a command writes to a file.
    private func assertSaved(_ text: String, as name: String, file: StaticString = #filePath, line: UInt = #line) {
        let snapshots = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // CLICommands
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent()
            .appendingPathComponent("AcceptanceTests/__Snapshots__/AcceptanceTests")
        let failure = verifySnapshot(
            of: text.raw + "\n",
            as: .lines,
            snapshotDirectory: snapshots.path,
            testName: name
        )
        if let failure {
            XCTFail(failure, file: file, line: line)
        }
    }
}
