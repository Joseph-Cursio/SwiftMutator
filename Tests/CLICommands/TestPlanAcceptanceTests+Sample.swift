import Foundation
@testable import muterCore
import XCTest

extension TestPlanAcceptanceTests {
    // The plan holds only the sample, and records it, in format 3. Its run records the sample as a run given --sample
    // does, and a resume of it, given no --seed, compares the plan's sample and is accepted.
    func test_aSampledPlan_holdsAndRecordsItsSample_andItsRunResumesWithoutASeed() throws {
        let made = try harness.waitForEnd(of: harness.launch(harness.makePlan + ["--sample", "2", "--seed", "1"]))
        XCTAssertEqual(made.status, 0, made.output)
        let plan = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: harness.plan)) as? [String: Any])
        XCTAssertEqual(plan["formatVersion"] as? Int, TestPlanCoding.selectionFormatVersion)
        let sample = try XCTUnwrap(plan["sample"] as? [String: Any], "\(plan)")
        XCTAssertEqual(sample["seed"] as? Int, 1)
        XCTAssertEqual(sample["mutantsSampledFrom"] as? Int, 4)
        let sampled = try XCTUnwrap(sample["mutantsSampled"] as? Int)
        let mappings = try XCTUnwrap(plan["mappings"] as? [[String: Any]])
        let planned = mappings.reduce(0) { $0 + (($1["mappings"] as? [Any])?.count ?? 0) }
        XCTAssertEqual(planned, sampled)
        XCTAssertLessThan(planned, 4)

        let tested = try harness.waitForEnd(of: harness.launch(harness.testPlan))

        XCTAssertEqual(tested.status, 0, tested.output)
        let resultsFile = try harness.onlyResultsFile()
        let header = try XCTUnwrap(harness.records(in: resultsFile).first)
        XCTAssertEqual((header["sample"] as? [String: Any])?["seed"] as? Int, 1, "\(header)")
        XCTAssertEqual(harness.ranLines().filter { $0 != "baseline" }.count, sampled, "\(harness.ranLines())")

        let resumed = try harness.waitForEnd(of: harness.launch(harness.testPlan + ["--resume", resultsFile.path]))

        XCTAssertEqual(resumed.status, 0, resumed.output)
        XCTAssertEqual(try harness.kinds(in: resultsFile).filter { $0 == "header" }.count, 2)
    }
}

extension TestPlanAcceptanceTests {
    // Every shard tests the one plan, and its copy as it is, each mutant once between them, and `report` merges their
    // results files as a run's shards'. A shard with none of the plan's mutants writes none, and isn't a failure.
    func test_theShardsOfAPlan_testEachMutantOnce_andReportMergesThem() throws {
        try harness.makeThePlan()
        var files: [URL] = []
        for index in 1...2 {
            let tested = try harness.waitForEnd(of: harness.launch(harness.testPlan + ["--shard", "\(index)/2"]))
            XCTAssertEqual(tested.status, 0, tested.output)
            if tested.output.contains("so there is nothing to test") { continue }
            let resultsFile = try harness.onlyResultsFile()
            let header = try XCTUnwrap(harness.records(in: resultsFile).first)
            XCTAssertEqual((header["shard"] as? [String: Any])?["index"] as? Int, index, "\(header)")
            let kept = harness.root.appendingPathComponent("shard\(index).jsonl")
            try FileManager.default.moveItem(at: resultsFile, to: kept)
            files.append(kept)
        }
        XCTAssertEqual(files.count, 2, "both shards hold some of the plan's mutants, so report merges two files")
        let mutants = try files.flatMap { try harness.kinds(in: $0) }.filter { $0 == "mutant" }
        XCTAssertEqual(mutants.count, 4)
        XCTAssertEqual(harness.ranLines().filter { $0 != "baseline" }.count, 4, "\(harness.ranLines())")

        let merged = try harness.waitForEnd(of: harness.launch(["report"] + files.map(\.path)))

        XCTAssertEqual(merged.status, 0, merged.output)
    }
}
