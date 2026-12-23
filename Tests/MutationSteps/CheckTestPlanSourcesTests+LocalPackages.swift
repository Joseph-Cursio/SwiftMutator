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
}
