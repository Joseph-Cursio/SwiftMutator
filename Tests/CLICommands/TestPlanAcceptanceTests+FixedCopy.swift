import Foundation
@testable import muterCore
import XCTest

/// A test plan's copy, fixed by hand, survives a run of the project, and making the plan again refuses to remove it
/// unless told to.
extension TestPlanAcceptanceTests {
    // The plan's copy is `project_plan.noindex`, which a run, in `project_mutated.noindex`, never removes.
    func test_aRunOfTheProject_leavesThePlansFixedCopyAlone() throws {
        try harness.makeThePlan()
        let fixed = try harness.fixByHand("Sources/Lib/Bounds.swift")
        let bounds = harness.copy.appendingPathComponent("Sources/Lib/Bounds.swift")

        let run = try harness.waitForEnd(of: harness.launch(["run", "--skip-update-check", "--skip-coverage"]))

        XCTAssertEqual(run.status, 0, run.output)
        XCTAssertEqual(FileDigest.sha256(of: bounds), fixed, "the run removed the plan's fix")
        let parent = harness.root.path
        XCTAssertTrue(FileManager.default.fileExists(atPath: parent + "/project_mutated.noindex"))
        let tested = try harness.waitForEnd(of: harness.launch(harness.testPlan))
        XCTAssertEqual(tested.status, 0, tested.output)
    }

    // The last plan records its files with mutants as it left them, so the fix shows; --discard-fixes lets it go.
    func test_makingThePlanAgain_refusesToRemoveAFix_with7_untilDiscardFixes() throws {
        try harness.makeThePlan()
        let fixed = try harness.fixByHand("Sources/Lib/Bounds.swift")
        let bounds = harness.copy.appendingPathComponent("Sources/Lib/Bounds.swift")
        let planBefore = try Data(contentsOf: harness.plan)

        let refused = try harness.waitForEnd(of: harness.launch(harness.makePlan))

        XCTAssertEqual(refused.status, 7, refused.output)
        XCTAssertTrue(
            refused.output.contains(
                "SwiftMutator won't make the test plan again: its copy, ../project_plan.noindex, holds 1 file with "
                    + "mutants that differs from what `swift-mutator mutate-without-running` wrote"
            ),
            refused.output
        )
        XCTAssertTrue(refused.output.contains("\n  - Sources/Lib/Bounds.swift\n"), refused.output)
        XCTAssertEqual(FileDigest.sha256(of: bounds), fixed, "the refused run removed the fix")
        XCTAssertEqual(try Data(contentsOf: harness.plan), planBefore)

        let discarded = try harness.waitForEnd(of: harness.launch(harness.makePlan + ["--discard-fixes"]))

        XCTAssertEqual(discarded.status, 0, discarded.output)
        XCTAssertNotEqual(FileDigest.sha256(of: bounds), fixed)
        let remade = try harness.waitForEnd(of: harness.launch(harness.makePlan))
        XCTAssertEqual(remade.status, 0, "a copy as the plan left it has no fix: \(remade.output)")
    }
}
