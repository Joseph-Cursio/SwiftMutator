@testable import muterCore
import XCTest

extension LoadResumeStateTests {
    // The manifest names a package outside the project in a branch that isn't taken, so no result depends on it, and
    // a change to it doesn't refuse the resume. The project is asked before anything is copied.
    func test_aChangeToALocalPackageThatIsntInUse_doesNotRefuseTheResume() async throws {
        try write(["Package.swift": #"if useLocal { dependencies += [.package(path: "../Core")] }"#], in: project)
        let core = project.deletingLastPathComponent + "/Core"
        try write(["Package.swift": "core"], in: core)
        process.commandResult = { [project] _ in .describing(project) }
        let recorded = await ProjectTree.fingerprint(
            listingIn: URL(fileURLWithPath: project),
            hashingIn: URL(fileURLWithPath: project),
            excluding: [],
            packagesInUse: { _ in [] },
            list: { _ in nil }
        )
        try writeResults(ResultsHeader.make(project: recorded), ResultsEnd.make())
        try write(["Package.swift": "changed"], in: core)

        let changes = try await sut.run(with: state)

        guard case .resumeStateLoaded? = changes.first else {
            XCTFail("Expected the resume to be loaded, got \(changes)")
            return
        }
        XCTAssertEqual(listed.value.map(\.path), [project], "the package outside the project was listed")
    }
}
