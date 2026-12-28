@testable import muterCore
import XCTest

extension CheckTestPlanSourcesTests {
    // The plan recorded the project's files without those of a package its manifest names in a branch that isn't
    // taken, so the check leaves them out too, rather than say they were added.
    func test_aLocalPackageThatIsntInUse_isNotSaidToBeAdded() async throws {
        var files = recorded
        files["Package.swift"] = #"if useLocal { dependencies += [.package(path: "../Core")] }"#
        try write(files, in: project)
        try write(files, in: copyPath)
        try write(["Core/Package.swift": "core"], in: project.deletingLastPathComponent)
        state.muterConfiguration = MuterConfiguration(executable: "/usr/bin/swift", arguments: ["test"])
        process.commandResult = { [self] _ in .describing(copyPath) }
        plan(mutating: ["Sources/Sum.swift"], recorded: files)

        _ = try await sut.run(with: state)

        XCTAssertEqual(said.value.map(\.name), [])
        XCTAssertEqual(listed.value.map(\.path), [project], "the package outside the project was listed")
    }

    // The project's manifest no longer uses the package, but the copy, where the plan's tests are built, has the one
    // the plan was made with: a change to the package is said, and nothing is said to be removed.
    func test_aLocalPackageOnlyTheCopyUses_isCompared() async throws {
        var files = recorded
        files["Package.swift"] = #"let dependencies = [.package(path: "../Core")]"#
        try write(files, in: copyPath)
        try write(recorded, in: project)
        let core = ["Package.swift": "core", "Core.swift": "changed"]
        try write(core, in: project.deletingLastPathComponent + "/Core")
        files["../Core/Package.swift"] = "core"
        files["../Core/Core.swift"] = "core"
        plan(mutating: ["Sources/Sum.swift"], recorded: files)

        _ = try await sut.run(with: state)

        XCTAssertEqual(said.value.map(\.name), [.testPlanSourcesDiffer])
        XCTAssertEqual(said.value.first?.object as? [ProjectTree.FileChange], [
            .init(path: "../Core/Core.swift", kind: .changed),
            .init(path: "Package.swift", kind: .changed),
        ])
    }

    // An earlier SwiftMutator recorded the files of a package that isn't in use. They're still there, so not removed.
    func test_anUnusedPackagesFilesThatThePlanRecorded_arentSaidToBeRemoved_unlessTheyAre() async throws {
        try write(recorded, in: project)
        try write(["Core/Package.swift": "core"], in: project.deletingLastPathComponent)
        let files = recorded.merging(["../Core/Package.swift": "core", "../Core/Gone.swift": "gone"]) { $1 }
        plan(mutating: ["Sources/Sum.swift"], recorded: files)

        _ = try await sut.run(with: state)

        XCTAssertEqual(
            said.value.first?.object as? [ProjectTree.FileChange],
            [.init(path: "../Core/Gone.swift", kind: .removed)]
        )
    }

    // The package builds it from the project, so to say that it is tested as the copy holds it would be wrong.
    func test_aChangedFileThatAnOutsidePackageBuilds_isSaidApart() async throws {
        let root = project.deletingLastPathComponent
        var files = recorded
        files["Package.swift"] = #"[.package(path: "../Kit"), .package(path: "../Link")]"#
        files["Sources/Side.swift"] = "side"
        files["Sources/Other.swift"] = "other"
        files["Modules/Low/Package.swift"] = "low"
        try write(files, in: copyPath)
        let changed = ["Sources/Side.swift", "Sources/Other.swift", "Modules/Low/Package.swift"]
        try write(files.merging(changed.map { ($0, "now") }) { $1 }, in: project)
        try write(["Kit/Package.swift": #".target(name: "Kit")"#, "Kit/Sources/Kit/Kit.swift": "kit"], in: root)
        for (link, destination) in [("Kit/Sources/Kit/Side.swift", "Sources/Side.swift"), ("Link", "Modules/Low")] {
            try FileManager.default.createSymbolicLink(
                atPath: "\(root)/\(link)",
                withDestinationPath: "\(project)/\(destination)"
            )
        }
        plan(mutating: ["Sources/Sum.swift"], recorded: files)

        _ = try await sut.run(with: state)

        XCTAssertEqual(said.value.map(\.name), [.testPlanSourcesDiffer, .testPlanFilesBuiltOutsideDiffer])
        XCTAssertEqual(
            (said.value.last?.object as? [ProjectTree.FileChange])?.map(\.path),
            ["Modules/Low/Package.swift", "Sources/Side.swift"]
        )
        let others = said.value.first?.object as? [ProjectTree.FileChange]
        XCTAssertEqual(others?.map(\.path).filter { !$0.hasPrefix("../") }, ["Sources/Other.swift"])
    }

    // A link to the project itself. The copy's Package.resolved is the one the build uses.
    func test_changesWhereAPackageBuildsTheWholeProject_areSaidApart_butItsPins_andLetThrough() async throws {
        var files = recorded
        files["Package.swift"] = #".package(path: "../Kit")"#
        files["Package.resolved"] = "{}"
        try write(files, in: copyPath)
        let now = files.merging(["Sources/Sum.swift": "now", "Package.resolved": "now"]) { $1 }
        try write(now, in: project)
        let kit = project.deletingLastPathComponent + "/Kit"
        try write(["Package.swift": #".target(name: "Kit")"#, "Sources/Kit/Kit.swift": "kit"], in: kit)
        try FileManager.default.createSymbolicLink(atPath: kit + "/Sources/Kit/App", withDestinationPath: project)
        plan(mutating: ["Sources/Sum.swift"], recorded: files)
        state.runOptions = .make(testPlanURL: URL(fileURLWithPath: planPath), planIgnoring: ["Sources/Sum.swift"])

        _ = try await sut.run(with: state)

        XCTAssertEqual(
            said.value.map(\.name),
            [.testPlanSourcesDiffer, .testPlanFilesBuiltOutsideDiffer, .testPlanChangesWaived]
        )
        let changes = said.value.prefix(2).map { ($0.object as? [ProjectTree.FileChange])?.map(\.path) }
        XCTAssertEqual(changes.first??.filter { !$0.hasPrefix("../") }, ["Package.resolved"])
        XCTAssertEqual(changes.last, ["Sources/Sum.swift"])
    }

    // A workspace that xcodebuild opens is read in the copy too, where the plan's tests are built.
    func test_aPackageOnlyTheCopysWorkspaceNames_isCompared() async throws {
        var files = recorded
        files["App.xcworkspace/contents.xcworkspacedata"] =
            #"<Workspace version = "1.0"><FileRef location = "group:../Core"/></Workspace>"#
        try write(files, in: copyPath)
        try write(files.merging(["App.xcworkspace/contents.xcworkspacedata": "<Workspace/>"]) { $1 }, in: project)
        try write(["Core/Package.swift": "changed"], in: project.deletingLastPathComponent)
        files["../Core/Package.swift"] = "core"
        state.muterConfiguration = MuterConfiguration(
            executable: "/usr/bin/xcodebuild",
            arguments: ["-workspace", "App.xcworkspace", "test"]
        )
        plan(mutating: ["Sources/Sum.swift"], recorded: files)

        _ = try await sut.run(with: state)

        XCTAssertEqual(said.value.first?.object as? [ProjectTree.FileChange], [
            .init(path: "../Core/Package.swift", kind: .changed),
            .init(path: "App.xcworkspace/contents.xcworkspacedata", kind: .changed),
        ])
    }

    // The script generates the Xcode project, which git ignores, in the copy: the plan was made without its packages,
    // but nothing was added since (#555). When the project's own folder has it, its packages are compared.
    func test_aPackageOfAProjectGeneratedInTheCopy_isComparedOnlyIfTheProjectHasItToo() async throws {
        try write(recorded, in: project)
        listOnlyWhatIsRecorded()
        try write(recorded.merging(["App.xcodeproj/project.pbxproj": .projectOpeningCore]) { $1 }, in: copyPath)
        try write(["Core/Package.swift": "changed"], in: project.deletingLastPathComponent)
        state.muterConfiguration = MuterConfiguration(executable: "./test.sh")

        plan(mutating: ["Sources/Sum.swift"], recorded: recorded)
        _ = try await sut.run(with: state)
        XCTAssertEqual(said.value.map(\.name), [])

        try write(["App.xcodeproj/project.pbxproj": .projectOpeningCore], in: project)
        plan(mutating: ["Sources/Sum.swift"], recorded: recorded.merging(["../Core/Package.swift": "core"]) { $1 })
        _ = try await sut.run(with: state)
        XCTAssertEqual(said.value.first?.object as? [ProjectTree.FileChange], [
            .init(path: "../Core/Package.swift", kind: .changed),
        ])
    }

    /// As git lists the project, without what it ignores.
    private func listOnlyWhatIsRecorded() {
        current.listProjectFiles = { [folder = project, recorded] in $0.path == folder ? Array(recorded.keys) : nil }
    }
}
