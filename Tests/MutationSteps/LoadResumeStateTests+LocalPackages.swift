@testable import muterCore
import XCTest

extension LoadResumeStateTests {
    // The manifest names a package outside the project in a branch that isn't taken, so no result depends on it, and
    // a change to it doesn't refuse the resume. The project is asked before anything is copied.
    func test_aChangeToALocalPackageThatIsntInUse_doesNotRefuseTheResume() async throws {
        try write(["Package.swift": #"if useLocal { dependencies += [.package(path: "../Core")] }"#], in: project)
        let core = project.deletingLastPathComponent + "/Core"
        try write(["Package.swift": "core"], in: core)
        process.commandResult = { [self] _ in .describing(project) }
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

    // Core is reached through a link, and names Base relative to it, so the Base beside the link is the one built: a
    // change to it refuses the resume, and one to the Base beside the folder the link points to doesn't count.
    func test_aChangeToAPackageThatASymlinkedOneNames_refusesTheResume() async throws {
        let root = project.deletingLastPathComponent
        try write(["Package.swift": #".package(path: "../Core")"#], in: project)
        try write([
            "Base/Package.swift": "built",
            "shared/Core/Package.swift": #".package(path: "../Base")"#,
            "shared/Base/Package.swift": "not built",
        ], in: root)
        try FileManager.default.createSymbolicLink(atPath: "\(root)/Core", withDestinationPath: "shared/Core")
        try await writeResults(ResultsHeader.make(project: projectTree()), ResultsEnd.make())
        try write(["Base/Package.swift": "changed", "shared/Base/Package.swift": "changed"], in: root)

        await assertRefused(
            ResumeRefused(
                path: resultsPath,
                reasons: [.filesChanged([.init(path: "../Base/Package.swift", kind: .changed)])],
                beforeTheCopy: true
            )
        )
    }
}
