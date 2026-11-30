@testable import muterCore
import XCTest

/// A reuse of several shards' results files (`--reuse` given more than once), which `LoadResumeState` combines as one
/// file's: each result it keeps says which shard's file, and which session there, tested it.
extension PerformMutationTestingReuseTests {
    // Shard 1's file has two sessions, a stopped one and its resume; shard 2's has one. The combined record numbers
    // them 1 to 3, but each kept line names the file and session that tested it, and the header names every file.
    func test_aReuseOfTwoShards_keepsEachResult_withTheFileAndSessionThatTestedIt() async throws {
        let firstPath = "/shard-1/results.jsonl"
        let secondPath = "/shard-2/results.jsonl"
        try reuseShards(at: firstPath, secondPath)
        // The baseline's, then Total.swift's, the one mutant left to test.
        ioDelegate.testSuiteOutcomes = [.passed, .failed]

        _ = try await sut.run(with: state)

        XCTAssertEqual(state.resumeState?.recorded.headers.map(\.session), [1, 2, 3])
        let header = try XCTUnwrap(resultsFiles.records(ResultsHeader.self).first)
        XCTAssertEqual(header.reusedFrom, firstPath)
        XCTAssertEqual(header.alsoReusedFrom, [secondPath])
        XCTAssertEqual(header.mutantsReused, 3)
        XCTAssertEqual(header.mutantsToTest, 1)
        let kept = try resultsFiles.records(MutantResult.self).filter { $0.reusedFrom != nil }
        XCTAssertEqual(
            Dictionary(uniqueKeysWithValues: kept.map { ($0.path, $0.reusedFrom) }),
            [
                "Sources/Product.swift": ReusedFrom(resultsFile: firstPath, session: 1, despiteChanges: false),
                "Sources/Sum.swift": ReusedFrom(resultsFile: firstPath, session: 2, despiteChanges: false),
                "Sources/Quotient.swift": ReusedFrom(resultsFile: secondPath, session: 1, despiteChanges: false),
            ]
        )
        XCTAssertEqual(kept.map(\.session), [1, 1, 1], "the reusing session's")
    }

    // A reuse of one file names no other.
    func test_aReuseOfOneFile_namesNoOtherFile() async throws {
        ioDelegate.testSuiteOutcomes = [.passed, .failed, .passed]

        _ = try await sut.run(with: state)

        let header = try XCTUnwrap(resultsFiles.records(ResultsHeader.self).first)
        XCTAssertNil(header.alsoReusedFrom)
    }

    /// Makes the run a reuse of two shards' files, at `firstPath` and `secondPath`, combined as `LoadResumeState`
    /// combines them. Shard 1's holds Product.swift's survivor, then, in a resumed session, Sum.swift's kill; shard 2's
    /// Quotient.swift's survivor. Nothing changed since any of their sessions.
    private func reuseShards(at firstPath: String, _ secondPath: String) throws {
        let first = try RecordedResults.read(resultsFileData([
            ResultsHeader.make(project: tree, logDirectory: "/shard-1"),
            record(of: "Sources/Product.swift", line: 7, .passed, fileSHA256: "77e0"),
            ResultsEnd.make(reason: .interrupted, recorded: 1),
            ResultsHeader.make(
                formatVersion: ResultsCoding.resumedFormatVersion,
                session: 2,
                project: tree,
                logDirectory: "/shard-1 (2)"
            ),
            record(of: "Sources/Sum.swift", line: 3, .failed, fileSHA256: "5a1c", killedBy: [sumTest])
                .inSession(2),
            ResultsEnd.make(session: 2, recorded: 1),
        ]), path: firstPath)
        let second = try RecordedResults.read(resultsFileData([
            ResultsHeader.make(project: tree, logDirectory: "/shard-2"),
            record(of: "Sources/Quotient.swift", line: 4, .passed, fileSHA256: "3c4f"),
            ResultsEnd.make(recorded: 1),
        ]), path: secondPath)
        let combined = RecordedResults.combining([first, second])
        let files = try [(firstPath, first), (secondPath, second)].map { path, recorded in
            ResumeState.StartingFile(path: path, recorded: recorded, lastHeader: try XCTUnwrap(recorded.headers.last))
        }
        state.resumeState = ResumeState(
            path: firstPath,
            file: nil,
            recorded: combined.recorded,
            lastHeader: files[0].lastHeader,
            provenance: .fixture,
            forced: [],
            notices: [],
            files: files,
            origins: combined.origins
        )
        let unchanged = ReuseChanges(from: tree, to: tree, waiving: []) { _ in nil }
        state.reuseChanges = [1: unchanged, 2: unchanged, 3: unchanged]
    }
}

private extension MutantResult {
    /// The same result, recorded in session `session`.
    func inSession(_ session: Int) -> Self {
        var moved = self
        moved.session = session
        return moved
    }
}
