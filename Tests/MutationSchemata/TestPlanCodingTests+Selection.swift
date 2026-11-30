@testable import muterCore
import XCTest

extension TestPlanCodingTests {
    private var copyPath: String { "/path/to/project_mutated" }

    // An older SwiftMutator would test such a plan as a whole run's mutants, so only these plans are format 3.
    func test_aPlanChosenBySinceOrSample_isFormat3_andReadsBackWithThem() throws {
        let since = ChangeSelection(
            ref: "main",
            commit: String(repeating: "1", count: 40),
            mergeBase: String(repeating: "2", count: 40),
            changedLines: true,
            files: [ChangedFile(path: "Sources/Sum.swift", sha256: "d", lines: [LineRange(first: 3, last: 4)])]
        )
        let sample = SampleSelection(size: 5, seed: 1_234, mutantsSampledFrom: 40, mutantsSampled: 5)
        let scopes = [
            TestPlanScope(operators: [.ror], filesToMutate: [], since: since),
            TestPlanScope(operators: [.ror], filesToMutate: [], sample: sample),
            TestPlanScope(operators: [.ror], filesToMutate: [], since: since, sample: sample),
        ]
        for scope in scopes {
            let plan = MuterTestPlan.make(mutatedProjectPath: copyPath, scope: scope)
            let text = try TestPlanCoding.encode(plan, under: project)

            XCTAssertTrue(text.contains("\n  \"formatVersion\" : 3,\n"), text)
            XCTAssertEqual(text.contains("\n  \"since\" : {"), scope.since != nil, text)
            XCTAssertEqual(text.contains("\n  \"sample\" : {"), scope.sample != nil, text)
            XCTAssertFalse(text.contains(project.path), text)
            let read = try read(text)
            XCTAssertEqual(read.formatVersion, 3)
            XCTAssertEqual(read.scope, scope)
            XCTAssertEqual(try TestPlanCoding.encode(read, under: project), text)
        }
        let plain = try TestPlanCoding.encode(MuterTestPlan.make(mutatedProjectPath: copyPath), under: project)
        XCTAssertTrue(plain.contains("\n  \"formatVersion\" : 2,\n"), plain)
        XCTAssertFalse(plain.contains("\"since\""), plain)
        XCTAssertFalse(plain.contains("\"sample\""), plain)
    }
}
