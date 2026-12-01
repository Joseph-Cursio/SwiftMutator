@testable import muterCore
import XCTest

/// Those with a time limit run real processes, and kill every one they start however a test ends.
final class CommandResultTests: XCTestCase {
    private let directory = URL(fileURLWithPath: XCTestCase.unusedTemporaryPath())
    private let launched = Locked<[Foundation.Process]>([])

    override func setUpWithError() throws {
        try super.setUpWithError()

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Runs before tearDownWithError removes the folder.
        addTeardownBlock { [launched] in Self.killEveryLaunchedProcess(launched.value) }
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
        try super.tearDownWithError()
    }

    // Through the protocol, as the coverage step runs it, so `Foundation.Process`'s own is the one run.
    func test_aCommand_givesItsExitStatus_andWhatItWroteToEachStream() async {
        let process: MuterProcess = Foundation.Process()
        let result = await process.runCommand(
            url: "/bin/sh",
            arguments: ["-c", "echo out; echo err >&2; exit 3"]
        )

        XCTAssertEqual(result, CommandResult(status: 3, endedBySignal: false, output: "out\n", errors: "err\n"))
        XCTAssertEqual(result?.succeeded, false)
    }

    // Standard error can't fill a pipe and hold the command up while its standard output is read.
    func test_aCommand_thatWritesMuchToStandardError_stillEnds() async {
        let result = await Foundation.Process().runCommand(
            url: "/bin/sh",
            arguments: ["-c", "head -c 1000000 /dev/zero | tr '\\\\0' x >&2; echo done"]
        )

        XCTAssertEqual(result?.output, "done\n")
        XCTAssertEqual(result?.errors.count, 1_000_000)
        XCTAssertEqual(result?.succeeded, true)
    }

    // Standard output is read while the command runs, so one that writes more than a pipe holds still ends.
    func test_aCommand_thatWritesMuchToStandardOutput_stillEnds() async {
        let process = Foundation.Process()
        launched.change { $0.append(process) }
        let result = await endingWithin(30) {
            await process.runCommand(url: "/usr/bin/head", arguments: ["-c", "1000000", "/dev/zero"])
        }

        XCTAssertEqual(result??.output.utf8.count, 1_000_000)
        XCTAssertEqual(result??.succeeded, true)
    }

    func test_aCommandKilledByASignal_saysSo() async {
        let result = await Foundation.Process().runCommand(url: "/bin/sh", arguments: ["-c", "kill -9 $$"])

        XCTAssertEqual(result?.endedBySignal, true)
        XCTAssertEqual(result?.status, 9)
        XCTAssertEqual(result?.succeeded, false)
    }

    func test_aCommandThatCantBeStarted_givesNil_atOnce() async {
        let result = await Foundation.Process().runCommand(url: "/nonexistent/tool", arguments: [])

        XCTAssertNil(result)
    }

    // It used to read a pipe that stays open at this end, and never returned.
    func test_aProcessThatCantBeStarted_givesNoOutput_atOnce() async {
        let output: Data?? = await endingWithin(10) {
            await Foundation.Process().runProcess(url: "/nonexistent/tool", arguments: [])
        }

        XCTAssertEqual(output, .some(nil))
    }

    func test_aProcess_givesWhatItWroteToStandardOutput_andItsExitStatus() async {
        let process = Foundation.Process()

        let output: String? = await process.runProcess(
            url: "/bin/sh",
            arguments: ["-c", "echo out; echo err >&2; exit 3"]
        )

        XCTAssertEqual(output, "out\n")
        XCTAssertEqual(process.terminationStatus, 3)
    }

    // MARK: - Time limit

    // Killed with every process it started, as `swift test`'s test processes would otherwise go on running. What it
    // printed before is kept. The sleep's odd length makes it easy to find if it's left behind.
    func test_aCommandPastItsTimeLimit_isKilled_withEveryProcessItStarted() async throws {
        let started = Date()
        let result = await runCommand("echo started; /bin/sleep 30.17 & echo $! > sleeper; wait", timeLimit: 0.5)

        XCTAssertLessThan(Date().timeIntervalSince(started), 10)
        XCTAssertEqual(result?.timedOut, true)
        XCTAssertEqual(result?.endedBySignal, true)
        XCTAssertEqual(result?.status, SIGKILL)
        XCTAssertEqual(result?.output, "started\n")
        XCTAssertEqual(result?.succeeded, false)
        let sleeper = try XCTUnwrap(pid(writtenTo: "sleeper"))
        XCTAssertTrue(Self.waitUntil(within: 2) { isGone(sleeper) }, "the command's child is still running")
    }

    func test_aCommandWithinItsTimeLimit_endsAsWithoutOne() async {
        let result = await runCommand("echo out; echo err >&2; exit 3", timeLimit: 30)

        XCTAssertEqual(result, CommandResult(status: 3, endedBySignal: false, output: "out\n", errors: "err\n"))
        XCTAssertEqual(result?.timedOut, false)
    }

    // A process whose parent exited before the kill escapes the tree's kill, which can't list it, as one the shell was
    // starting as the time limit came would. It is still in the command's process group, whose kill finds it.
    func test_aCommandPastItsTimeLimit_killsWhatTheTreesKillCouldntList_inItsProcessGroup() async throws {
        let result = await runCommand(
            "echo started; (/bin/sleep 30.18 & echo $! > escaped); /bin/sleep 30.19",
            timeLimit: 0.5
        )

        XCTAssertEqual(result?.timedOut, true)
        XCTAssertEqual(result?.output, "started\n")
        let escaped = try XCTUnwrap(pid(writtenTo: "escaped"))
        XCTAssertTrue(Self.waitUntil(within: 2) { isGone(escaped) }, "the escaped process is still running")
    }

    // One that escaped both kills, in a group of its own whose parent exited, holds standard output open for as long as
    // it runs. After the kills, the output is waited for only briefly. On Linux it holds back Foundation's notice of
    // the exit too, which the kernel's is not. It writes its ID once it leads its group, and the command waits for
    // that before its last sleep: the time limit leaves it 3 seconds to.
    func test_aCommandPastItsTimeLimit_ends_evenIfAProcessThatEscapedBothKillsHoldsItsOutput() async throws {
        // Not in a launched process's group, which the teardown kills. Registered first, so a failed check below leaves
        // nothing running.
        addTeardownBlock { [directory] in
            let escaped = (try? String(contentsOf: directory.appendingPathComponent("escaped"), encoding: .utf8))
                .flatMap { Int32($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            if let escaped, escaped > 1 { kill(escaped, SIGKILL) }
        }
        let started = Date()
        let result = await runCommand(
            #"echo started; (/usr/bin/perl -e 'setpgrp; open my $f, ">", "escaped.tmp"; print $f $$; close $f; "#
                + #"rename "escaped.tmp", "escaped"; exec @ARGV' /bin/sleep 30.18 &); "#
                + "while [ ! -e escaped ]; do /bin/sleep 0.01; done; /bin/sleep 30.19",
            timeLimit: 3
        )
        let escaped = try XCTUnwrap(pid(writtenTo: "escaped"))

        XCTAssertLessThan(Date().timeIntervalSince(started), 10)
        XCTAssertEqual(result?.timedOut, true)
        XCTAssertEqual(result?.endedBySignal, true)
        XCTAssertEqual(result?.status, SIGKILL)
        XCTAssertEqual(result?.output, "started\n")
        XCTAssertFalse(isGone(escaped), "nothing escaped the kills")
    }

    // Even one that exited just as it was killed.
    func test_aCommandThatTimedOut_didntSucceed() {
        XCTAssertFalse(CommandResult(status: 0, endedBySignal: false, output: "", errors: "", timedOut: true).succeeded)
    }

    // MARK: - Helpers

    /// `script` run by `/bin/sh` in this test's folder, under `timeLimit`, or nil if it didn't end within 10 seconds.
    private func runCommand(_ script: String, timeLimit: TimeInterval) async -> CommandResult? {
        let process = Foundation.Process()
        process.currentDirectoryURL = directory
        launched.change { $0.append(process) }
        let ended = await endingWithin(10) {
            await process.runCommand(url: "/bin/sh", arguments: ["-c", script], timeLimit: timeLimit)
        }
        return ended.flatMap(\.self)
    }

    /// What `work` gives, or nil, and a failure, if it doesn't end within `timeout` seconds. In a task of its own, so a
    /// command that never ends fails the test rather than hanging the suite; the teardown kills it.
    private func endingWithin<Value: Sendable>(
        _ timeout: TimeInterval,
        _ work: @escaping @Sendable () async -> Value
    ) async -> Value? {
        let ended = expectation(description: "the command ended")
        let task = Task {
            defer { ended.fulfill() }
            return await work()
        }
        guard await XCTWaiter().fulfillment(of: [ended], timeout: timeout) == .completed else {
            XCTFail("the command didn't end")
            return nil
        }
        return await task.value
    }

    /// Kills each launched process's process group until no process is left in it. Foundation.Process
    /// starts each launched process in a group of its own, and a shell's background jobs stay in it. A
    /// group found empty is never signalled again: the system may give its ID to another process.
    private static func killEveryLaunchedProcess(_ launched: [Foundation.Process]) {
        var groups = Set(launched.map(\.processIdentifier).filter { $0 > 1 }) // kill(-1) signals everything
        let groupsEmptied = waitUntil(within: 5) {
            groups = groups.filter { kill(-$0, SIGKILL) == 0 || errno != ESRCH }
            return groups.isEmpty
        }
        XCTAssertTrue(groupsEmptied, "processes are left in the process groups \(groups.sorted())")
    }

    private func pid(writtenTo name: String) -> Int32? {
        (try? String(contentsOf: directory.appendingPathComponent(name), encoding: .utf8))
            .flatMap { Int32($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    /// Whether no process has this ID.
    private func isGone(_ pid: Int32) -> Bool {
        kill(pid, 0) == -1 && errno == ESRCH
    }

    /// Polls `condition` until it holds or `timeout` seconds pass, and returns whether it held.
    private static func waitUntil(within timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            guard Date() < deadline else { return false }
            Thread.sleep(forTimeInterval: 0.01)
        }
        return true
    }
}
