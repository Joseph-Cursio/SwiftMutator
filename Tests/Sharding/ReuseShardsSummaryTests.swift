@testable import muterCore
import XCTest

/// What a reuse of several shards' results files says of the mutants they hold: nothing when they are every shard that
/// holds any, as then they are the whole run's, and otherwise which shards they cover.
final class ReuseShardsSummaryTests: XCTestCase {
    func test_aReuseOfSomeShards_saysWhichTheyCover() {
        let earlier = [Shard(index: 1, count: 4), Shard(index: 3, count: 4)]

        XCTAssertEqual(
            ResumeSummary.shardChange(from: earlier, to: nil),
            "Those runs tested only shards 1 and 3 of 4, so this run's other mutants have no earlier result."
        )
        XCTAssertNil(ResumeSummary.shardChange(from: earlier, to: Shard(index: 3, count: 4)))
        XCTAssertEqual(
            ResumeSummary.shardChange(from: earlier, to: Shard(index: 2, count: 4)),
            "Those runs tested shards 1 and 3 of 4, and this one tests shard 2 of 4, which shares no mutant with "
                + "them, so no earlier result is reused."
        )
        XCTAssertEqual(
            ResumeSummary.shardChange(from: earlier, to: Shard(index: 1, count: 3)),
            "Those runs tested shards 1 and 3 of 4, and this one tests shard 1 of 3, so only the mutants in both "
                + "have an earlier result."
        )
        XCTAssertEqual(
            ResumeSummary.selectionChange(
                from: ResumeSummary.Selection(shard: earlier[0], alsoShards: [earlier[1]]),
                to: ResumeSummary.Selection()
            ),
            "Those runs tested only shards 1 and 3 of 4, so this run's other mutants have no earlier result."
        )
    }

    // Every shard that holds a mutant, shard 3 holding none: the whole run's results, so a whole run says nothing.
    func test_aReuseOfEveryShardHoldingMutants_isTheWholeRuns() throws {
        let resume = try reuse(shards: [1, 2], of: 3, mutantsPerShard: [2, 1, 0])

        XCTAssertEqual(ResumeSummary.earlierShards(of: resume), [])
    }

    func test_aReuseOfSomeShards_keepsThem() throws {
        let resume = try reuse(shards: [1, 3], of: 3, mutantsPerShard: [1, 1, 1])

        XCTAssertEqual(ResumeSummary.earlierShards(of: resume), [Shard(index: 1, count: 3), Shard(index: 3, count: 3)])
    }

    /// A reuse of the files of `shards`, of `count`, which hold `mutantsPerShard`.
    private func reuse(shards: [Int], of count: Int, mutantsPerShard: [Int]) throws -> ResumeState {
        let files = try shards.map { index in
            let header = ResultsHeader.make(
                mutantsDiscovered: mutantsPerShard[index - 1],
                shard: ShardSelection.make(
                    index: index,
                    count: count,
                    mutantsInAllShards: mutantsPerShard.reduce(0, +),
                    mutantsPerShard: mutantsPerShard
                )
            )
            let path = "/shard-\(index)/results.jsonl"
            let recorded = try RecordedResults.read(resultsFileData([header]), path: path)
            return ResumeState.StartingFile(path: path, recorded: recorded, lastHeader: header)
        }
        let combined = RecordedResults.combining(files.map(\.recorded))
        return ResumeState(
            path: files[0].path,
            file: nil,
            recorded: combined.recorded,
            lastHeader: files[0].lastHeader,
            provenance: .fixture,
            forced: [],
            notices: [],
            files: files,
            origins: combined.origins
        )
    }
}
