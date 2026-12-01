@testable import muterCore
import XCTest

extension FingerprintProjectTreeTests {
    // A run of a plan made again reuses an earlier run of a plan: the two copies are compared. A Package.resolved
    // that the plan's project didn't have is the copy's build's, as for a resume: it is only said, and changes no
    // result. Any other change counts as in a run's reuse.
    func test_onReuseOfAPlansRun_aPackageResolvedTheCopysBuildWrote_isOnlySaid_andOtherChangesCount() async throws {
        let said = recordResolutionChanges()
        let files = ["Package.swift": "// swift-tools-version:6.0", "Sources/Sum.swift": "let sum = a + b"]
        let now = files.merging(["Package.resolved": "{}", "Sources/Sum.swift": "let sum = a - b"]) { $1 }
        try write(now, in: copyPath)
        _ = recordListings(Array(files.keys))
        let plan = "\(project)/muter-mappings.json"
        state.runOptions = .make(testPlanURL: URL(fileURLWithPath: plan), reuseURL: URL(fileURLWithPath: resultsPath))
        state.testPlan = LoadedTestPlan(
            path: plan,
            sha256: "b07",
            formatVersion: TestPlanCoding.formatVersion,
            swiftMutatorVersion: "16",
            scope: nil,
            sources: try projectTree(of: files.merging(["Sources/Sum.swift": "let sum = a - b"]) { $1 }),
            mutatedFiles: nil,
            linkedFiles: nil,
            mutatedPaths: []
        )
        state.resumeState = try ResumeState.make(
            lines: [ResultsHeader.make(project: projectTree(of: files), usingTestPlan: true), ResultsEnd.make()],
            file: nil,
            path: resultsPath
        )

        state.apply(try await sut.run(with: state))

        XCTAssertEqual(said.value, [[.init(path: "Package.resolved", kind: .added)]])
        let changes = try XCTUnwrap(state.reuseChanges?[1])
        XCTAssertEqual(changes.otherFiles, [.init(path: "Sources/Sum.swift", kind: .changed)])
        XCTAssertEqual(state.projectTree?.files["Package.resolved"], sha256("{}"), "the copy is recorded as it is")
    }
}
