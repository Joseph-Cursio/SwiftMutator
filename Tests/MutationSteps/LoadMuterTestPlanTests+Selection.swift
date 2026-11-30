import Foundation
@testable import muterCore
import XCTest

extension LoadMuterTestPlanTests {
    // So the results file and the reports say what the plan's mutants were chosen by, and how far a sample's score may
    // be from a whole run's, as a run that chose them says; a run of one mutant is chosen by neither.
    func test_theChangeAndSampleThePlanWasChosenBy_reachTheState_butNotForOneMutant() throws {
        let since = ChangeSelection(
            ref: "main",
            commit: String(repeating: "1", count: 40),
            mergeBase: String(repeating: "2", count: 40),
            changedLines: true,
            files: [ChangedFile(path: "Sources/Check.swift", sha256: "d", lines: [LineRange(first: 2, last: 2)])]
        )
        let sample = SampleSelection(size: 3, seed: 7, mutantsSampledFrom: 11, mutantsSampled: 3)
        let plan = MuterTestPlan.make(
            scope: TestPlanScope(operators: .allOperators, filesToMutate: [], since: since, sample: sample)
        )
        state.runOptions = .make(testPlanURL: URL(fileURLWithPath: testPlanPath))
        state.projectDirectoryURL = project
        fileManager.fileContentsToReturn = plan.toData(under: project)

        state.apply(try sut.run(with: state))

        XCTAssertEqual(state.changeSelection, since)
        XCTAssertEqual(state.sampleSelection, sample)
        XCTAssertEqual(state.testPlan?.formatVersion, TestPlanCoding.selectionFormatVersion)

        let lone = MutationTestState()
        lone.runOptions = .make(
            testPlanURL: URL(fileURLWithPath: testPlanPath),
            mutant: MutantReference(path: "Sources/Check.swift", line: 2, column: nil)
        )
        lone.projectDirectoryURL = project
        fileManager.fileContentsToReturn = plan.toData(under: project)
        lone.apply(try sut.run(with: lone))
        XCTAssertNil(lone.changeSelection)
        XCTAssertNil(lone.sampleSelection)

        let whole = MutationTestState()
        whole.runOptions = state.runOptions
        whole.projectDirectoryURL = project
        fileManager.fileContentsToReturn = MuterTestPlan.make().toData(under: project)
        whole.apply(try sut.run(with: whole))
        XCTAssertNil(whole.changeSelection)
        XCTAssertNil(whole.sampleSelection)
    }
}
