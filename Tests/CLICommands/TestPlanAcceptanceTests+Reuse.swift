import Foundation
@testable import muterCore
import XCTest

/// A run of a test plan starts from an earlier run of a plan with `--reuse`, as after the plan is made again of changed
/// sources, and the copies' files decide which results hold. A run of the project doesn't reuse a plan's.
extension TestPlanAcceptanceTests {
    // Bounds.swift changed, so its mutants are tested again; a glob lets its change through for Checks.swift's results,
    // which the earlier copy's tests killed, without it they would be tested again too.
    func test_aPlanMadeAgainOfChangedSources_reusesTheEarlierRun_andTestsOnlyTheChangedFilesMutants() throws {
        try harness.makeThePlan()
        let first = try harness.waitForEnd(of: harness.launch(harness.testPlan))
        XCTAssertEqual(first.status, 0, first.output)
        let earlier = try harness.onlyResultsFile()
        let earlierRecords = try harness.records(in: earlier)
        try harness.write(
            "func isSmall(_ values: [Int]) -> Bool { values.contains { $0 != 12 } }\n"
                + "func isHuge(_ values: [Int]) -> Bool { values.contains { $0 != 100 } }\n",
            to: "Sources/Lib/Bounds.swift"
        )
        try harness.makeThePlan()
        let ranBefore = harness.ranLines()

        let reused = try harness.waitForEnd(
            of: harness.launch(
                harness.testPlan + ["--reuse", earlier.path, "--reuse-ignoring", "Sources/Lib/Bounds.swift"]
            )
        )

        XCTAssertEqual(reused.status, 0, reused.output)
        XCTAssertTrue(reused.output.contains("which still hold is known once the test plan's copy is checked."))
        XCTAssertTrue(reused.output.contains("2 results still hold, so 2 mutants are left to test"), reused.output)
        let tested = Array(harness.ranLines().dropFirst(ranBefore.count))
        XCTAssertEqual(tested.count, 3, "\(tested)")
        XCTAssertTrue(tested.dropFirst().allSatisfy { $0.hasPrefix("Bounds_") }, "\(tested)")
        let files = harness.resultsFiles()
        XCTAssertEqual(files.count, 2, "\(files)")
        XCTAssertEqual(try harness.records(in: earlier).count, earlierRecords.count, "the reuse wrote the earlier file")
        let new = try XCTUnwrap(files.first { $0 != earlier })
        let records = try harness.records(in: new)
        let kept = records.filter { $0["kind"] as? String == "mutant" && $0["reusedFrom"] != nil }
        let keptPaths = kept.compactMap { $0["path"] as? String }
        XCTAssertEqual(keptPaths, ["Sources/Lib/Checks.swift", "Sources/Lib/Checks.swift"])
        XCTAssertEqual(records.first?["mutantsReused"] as? Int, 2)
    }

    // `run` records the project, and a plan's run its copy, rewritten with every mutant's switch.
    func test_runReuse_ofAPlansRun_isRefusedWith5() throws {
        try harness.makeThePlan()
        let first = try harness.waitForEnd(of: harness.launch(harness.testPlan))
        XCTAssertEqual(first.status, 0, first.output)
        let earlier = try harness.onlyResultsFile()

        let refused = try harness.waitForEnd(
            of: harness.launch(["run", "--skip-update-check", "--skip-coverage", "--reuse", earlier.path])
        )

        XCTAssertEqual(refused.status, 5, refused.output)
        XCTAssertTrue(
            refused.output.contains("`swift-mutator run-without-mutating` with a plan and --reuse can."),
            refused.output
        )
    }
}
