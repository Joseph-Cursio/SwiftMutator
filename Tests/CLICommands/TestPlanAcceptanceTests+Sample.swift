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
