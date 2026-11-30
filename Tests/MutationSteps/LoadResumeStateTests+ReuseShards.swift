@testable import muterCore
import TestingExtensions
import XCTest

/// `--reuse` given more than once: the results files of a split's shards, checked as `report` checks the shards it
/// merges, and each as a reuse of it alone is, then reused as one file.
extension LoadResumeStateTests {
    /// The results file of shard 2 of 2, in a log folder of its own beside the setup's.
    var secondShardPath: String {
        logs.deletingLastPathComponent + "/Oct 6, 2026 at 9:30 AM/results.jsonl"
    }

    /// Writes `lines` as the results file at `path`, making its folder.
    func writeResults(at path: String, _ lines: any Encodable...) throws {
        try FileManager.default.createDirectory(
            atPath: path.deletingLastPathComponent,
            withIntermediateDirectories: true
        )
        try resultsFileData(lines).write(to: URL(fileURLWithPath: path))
    }

    /// Reuses the results files at `paths`, in that order.
    func reuse(_ paths: [String]) {
        state.runOptions = .make(
            mutationOperatorsList: [.ror],
            skipCoverage: true,
            reuseURLs: paths.map { URL(fileURLWithPath: $0) }
        )
    }

    /// The header of shard `index` of 2, each holding 3 of 6 mutants, with the project as it is now.
    func shardHeader(_ index: Int, logDirectory: String, provenance: Provenance = .fixture) async -> ResultsHeader {
        await ResultsHeader.make(
            project: projectTree(),
            provenance: provenance,
            logDirectory: logDirectory,
            shard: ShardSelection.make(index: index, count: 2)
        )
    }

    // The files are taken by their shards' indices, whatever order they were given in: the lowest shard's stands for
    // them, and its header is the one compared where a reuse compares one. Every session and result is in the
    // combined record, under numbers that run on from one file to the next, with where each was.
    func test_aReuseOfTwoShards_combinesTheirResults_lowestShardFirst() async throws {
        let first = await shardHeader(1, logDirectory: logs)
        let second = await shardHeader(2, logDirectory: secondShardPath.deletingLastPathComponent)
        try writeResults(first, MutantResult.make(path: "Sources/Sum.swift", line: 3), ResultsEnd.make())
        try writeResults(at: secondShardPath, second, MutantResult.make(path: "Sources/Sum.swift", line: 9))
        reuse([secondShardPath, resultsPath])

        state.apply(try await sut.run(with: state))

        let loaded = try XCTUnwrap(state.resumeState)
        XCTAssertTrue(loaded.isReuse)
        XCTAssertEqual(loaded.path, resultsPath)
        XCTAssertEqual(loaded.files.map(\.path), [resultsPath, secondShardPath])
        XCTAssertEqual(loaded.lastHeader, first)
        XCTAssertEqual(loaded.recorded.headers.map(\.session), [1, 2])
        XCTAssertEqual(loaded.recorded.latest.count, 2)
        let nine = try XCTUnwrap(loaded.recorded.latest.values.first { $0.line == 9 })
        XCTAssertEqual(nine.session, 2)
        let origin = loaded.origin(of: nine)
        XCTAssertEqual(origin.path, secondShardPath)
        XCTAssertEqual(origin.result.session, 1, "as its own file records it")
        XCTAssertEqual(origin.headers, [second])
        XCTAssertNotNil(loaded.reusedFolders)
    }

    // The notice before the copy names every shard's file, the lowest shard's first.
    func test_aReuseOfTwoShards_saysItWillReuseBothFiles_lowestShardFirst() async throws {
        let said = Locked<[[String]]>([])
        let subscription = runEvents.observe(.reuseAccepted) { event in
            said.change { $0.append(event.object as? [String] ?? []) }
        }
        defer { subscription.cancel() }
        let first = await shardHeader(1, logDirectory: logs)
        let second = await shardHeader(2, logDirectory: secondShardPath.deletingLastPathComponent)
        try writeResults(first, MutantResult.make(path: "Sources/Sum.swift", line: 3), ResultsEnd.make())
        try writeResults(at: secondShardPath, second, MutantResult.make(path: "Sources/Sum.swift", line: 9))
        reuse([secondShardPath, resultsPath])

        state.apply(try await sut.run(with: state))

        XCTAssertEqual(said.value, [[resultsPath, secondShardPath]])
    }

    // Files that a merge would refuse are refused together, before anything is copied, naming every file.
    func test_aReuseOfAFileThatIsntAShard_withAShardsFile_isRefused() async throws {
        try await writeResults(ResultsHeader.make(project: projectTree()), ResultsEnd.make())
        try await writeResults(at: secondShardPath, shardHeader(2, logDirectory: logs))
        reuse([resultsPath, secondShardPath])

        await assertRefused(ResumeRefused(
            path: resultsPath,
            reasons: [.notShardsOfOneSplit(.notAShard(path: resultsPath))],
            beforeTheCopy: true,
            isReuse: true,
            otherPaths: [secondShardPath]
        ))
    }

    func test_aReuseOfShardsWithAMutantInBoth_isRefused() async throws {
        let mutant = MutantResult.make(path: "Sources/Sum.swift", line: 3)
        try await writeResults(shardHeader(1, logDirectory: logs), mutant)
        try await writeResults(at: secondShardPath, shardHeader(2, logDirectory: logs), mutant)
        reuse([resultsPath, secondShardPath])

        await AssertThrowsError(try await sut.run(with: state)) { error in
            let refused = error as? ResumeRefused
            XCTAssertEqual(refused?.reasons, [.notShardsOfOneSplit(.testedTwice([mutant.key]))])
            let message = refused.map { "\($0)" } ?? ""
            XCTAssertTrue(message.contains("1 mutant has a result in more than one file"), message)
            XCTAssertTrue(message.contains("must each be a shard of one split"), message)
        }
        XCTAssertNil(state.resumeState)
    }

    // Each file is compared with this run as a reuse of it alone would be, and the first that can't be reused is named.
    func test_aReuseOfShards_oneTestedWithAnotherToolchain_isRefusedForThatFile() async throws {
        let other = provenance(toolchain: "Apple Swift version 6.5")
        try await writeResults(shardHeader(1, logDirectory: logs))
        try await writeResults(at: secondShardPath, shardHeader(2, logDirectory: logs, provenance: other))
        reuse([resultsPath, secondShardPath])

        await AssertThrowsError(try await sut.run(with: state)) { error in
            let refused = error as? ResumeRefused
            XCTAssertEqual(refused?.path, secondShardPath)
            XCTAssertEqual(refused?.otherPaths, [])
            XCTAssertEqual(refused?.isReuse, true)
            let message = refused.map { "\($0)" } ?? ""
            XCTAssertTrue(message.contains("--force-reuse reuses the results anyway."), message)
        }
    }

    // --force-reuse lets the difference through for every file, as it does for one.
    func test_aForcedReuseOfShards_letsTheToolchainThrough() async throws {
        let other = provenance(toolchain: "Apple Swift version 6.5")
        try await writeResults(shardHeader(1, logDirectory: logs))
        try await writeResults(at: secondShardPath, shardHeader(2, logDirectory: logs, provenance: other))
        state.runOptions = .make(
            mutationOperatorsList: [.ror],
            skipCoverage: true,
            reuseURLs: [resultsPath, secondShardPath].map { URL(fileURLWithPath: $0) },
            forceResume: true
        )

        state.apply(try await sut.run(with: state))

        XCTAssertEqual(state.resumeState?.files.count, 2)
        XCTAssertEqual(state.resumeState?.forced.isEmpty, false)
    }
}
