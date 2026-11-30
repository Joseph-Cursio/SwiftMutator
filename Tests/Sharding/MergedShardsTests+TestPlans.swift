@testable import muterCore
import XCTest

/// Shards of a test plan's run, `run-without-mutating --shard`, merge as a run's shards do when they tested one plan.
extension MergedShardsTests {
    private var plan: TestPlanRecord {
        TestPlanRecord(
            path: "/project/muter-mappings.json",
            sha256: "91a",
            formatVersion: TestPlanCoding.formatVersion,
            swiftMutatorVersion: "0.1.0"
        )
    }

    func test_shardsOfOnePlan_merge() throws {
        let merged = try MergedShards.merge(
            [
                file("/a/results.jsonl", header(1, testPlan: plan), sum9, sum3, end()),
                file("/b/results.jsonl", header(2, mutantsDiscovered: 1, testPlan: plan), alpha5, end()),
            ].map(read),
            forcing: false,
            ignoring: []
        )

        XCTAssertEqual(merged.latest.count, 3)
    }

    // Their mutants, and the copy they were tested in, may not be the same.
    func test_shardsOfAnotherPlan_orOfARunWithoutOne_areRefused() {
        let other = TestPlanRecord(
            path: "/project/muter-mappings.json",
            sha256: "92b",
            formatVersion: TestPlanCoding.formatVersion,
            swiftMutatorVersion: "0.1.0"
        )
        assertRefused(
            [file("/a/results.jsonl", header(1, testPlan: plan)), file("/b/results.jsonl", header(2, testPlan: other))],
            [
                .differs(
                    Shard(index: 2, count: 2),
                    from: Shard(index: 1, count: 2),
                    .testPlanChanged(.init(name: "testPlan.sha256", was: #""92b""#, isNow: #""91a""#))
                ),
            ],
            saying: "Shard 2 of 2 tested another test plan than shard 1 of 2: their plans' SHA-256 differ. Test every "
                + "shard of one plan, made once, or made again of the same sources, which gives the same bytes."
        )
        assertRefused(
            [file("/a/results.jsonl", header(1)), file("/b/results.jsonl", header(2, testPlan: plan))],
            [.differs(Shard(index: 2, count: 2), from: Shard(index: 1, count: 2), .testPlanRun(recordedUsedOne: true))],
            saying: "Shard 2 of 2 tested a test plan, and shard 1 of 2 didn't. The shards must all test one plan, with "
                + "`swift-mutator run-without-mutating --shard`, or none."
        )
        assertRefused(
            [file("/a/results.jsonl", header(1, testPlan: plan)), file("/b/results.jsonl", header(2))],
            [
                .differs(
                    Shard(index: 2, count: 2),
                    from: Shard(index: 1, count: 2),
                    .testPlanRun(recordedUsedOne: false)
                ),
            ],
            saying: "Shard 1 of 2 tested a test plan, and shard 2 of 2 didn't. The shards must all test one plan, with "
                + "`swift-mutator run-without-mutating --shard`, or none."
        )
    }
}
