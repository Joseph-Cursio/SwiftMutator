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

    // A link outside the project leads to a package in it. A glob for the file's path in the project lets its change
    // through, and a report the run saves in the package, which it leaves out, doesn't refuse the resume.
    func test_aPackageInTheProject_reachedByALinkOutside_takesOneGlob_andHoldsTheReport() async throws {
        let root = project.deletingLastPathComponent
        try write([
            "Package.swift": #".package(path: "../Link")"#,
            "Packages/Core/Package.swift": "core",
            "Packages/Core/README.md": "readme",
        ], in: project)
        try FileManager.default.createSymbolicLink(atPath: "\(root)/Link", withDestinationPath: "project/Packages/Core")
        try await writeResults(ResultsHeader.make(project: projectTree()), ResultsEnd.make())
        try write(["Packages/Core/README.md": "changed", "Packages/Core/report.txt": "a report"], in: project)

        let report = URL(fileURLWithPath: "\(project)/Packages/Core/report.txt")
        resume(resultsPath, reportURL: report)
        await assertRefused(
            ResumeRefused(
                path: resultsPath,
                reasons: [.filesChanged([.init(path: "Packages/Core/README.md", kind: .changed)])],
                beforeTheCopy: true
            )
        )
        resume(resultsPath, ignoring: ["Packages/Core/*.md"], reportURL: report)

        let changes = try await sut.run(with: state)

        guard case .resumeStateLoaded? = changes.first else {
            XCTFail("Expected the resume to be loaded, got \(changes)")
            return
        }
    }

    // Only the workspace xcodebuild opens names the package, so nothing in the project says that its tests build it
    // (#547). The project is checked before anything is copied.
    func test_aChangeToAPackageOnlyTheWorkspaceNames_refusesTheResume() async throws {
        let workspace = #"<Workspace version = "1.0"><FileRef location = "group:../Core"/></Workspace>"#
        try write(["App.xcworkspace/contents.xcworkspacedata": workspace], in: project)
        let core = project.deletingLastPathComponent + "/Core"
        try write(["Package.swift": "core"], in: core)
        state.muterConfiguration = MuterConfiguration(
            executable: "/usr/bin/xcodebuild",
            arguments: ["-workspace", "App.xcworkspace", "test"]
        )
        try await writeResults(
            ResultsHeader.make(project: projectTree(), configuration: state.muterConfiguration),
            ResultsEnd.make()
        )
        try write(["Package.swift": "changed"], in: core)

        await assertRefused(
            ResumeRefused(
                path: resultsPath,
                reasons: [.filesChanged([.init(path: "../Core/Package.swift", kind: .changed)])],
                beforeTheCopy: true
            )
        )
    }

    // An Xcode project may have the package only as a folder, which was once dragged into it (#553).
    func test_aChangeToAPackageAProjectHasAsAFolder_refusesTheResume() async throws {
        try write([
            "App.xcodeproj/project.pbxproj": """
            {objects = {
            F = {isa = PBXFileReference; lastKnownFileType = folder; path = "../Core"; sourceTree = "<group>"; };
            M = {isa = PBXGroup; children = (F, ); sourceTree = "<group>"; };
            P = {isa = PBXProject; mainGroup = M; };
            }; rootObject = P; }
            """,
        ], in: project)
        let core = project.deletingLastPathComponent + "/Core"
        try write(["Package.swift": "core"], in: core)
        try await writeResults(ResultsHeader.make(project: projectTree()), ResultsEnd.make())
        try write(["Package.swift": "changed"], in: core)

        await assertRefused(
            ResumeRefused(
                path: resultsPath,
                reasons: [.filesChanged([.init(path: "../Core/Package.swift", kind: .changed)])],
                beforeTheCopy: true
            )
        )
    }

    // git may ignore the project, as one that a tool generates, so that the project's listing doesn't have it (#555).
    func test_aChangeToAPackageOfAProjectGitIgnores_refusesTheResume() async throws {
        try write(["App.xcodeproj/project.pbxproj": .projectOpeningCore], in: project)
        let core = project.deletingLastPathComponent + "/Core"
        try write(["Package.swift": "core"], in: core)
        // As git lists the project, without what it ignores.
        let list: ProjectFileListing = { [folder = project] in $0.path == folder ? ["README.md"] : nil }
        current.listProjectFiles = list
        state.muterConfiguration = MuterConfiguration(executable: "/usr/bin/xcodebuild", arguments: ["test"])
        try await writeResults(
            ResultsHeader.make(project: projectTree(list: list), configuration: state.muterConfiguration),
            ResultsEnd.make()
        )
        try write(["Package.swift": "changed"], in: core)

        await assertRefused(
            ResumeRefused(
                path: resultsPath,
                reasons: [.filesChanged([.init(path: "../Core/Package.swift", kind: .changed)])],
                beforeTheCopy: true
            )
        )
    }
}
