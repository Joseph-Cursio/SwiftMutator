import Foundation
@testable import muterCore
import XCTest

/// Whether the targets of a SwiftPM package narrow what a reuse tests again.
extension FingerprintProjectTreeTests {
    // The packages in the copy are described, but not every one outside. When one of those leads back into the project,
    // by its manifest or as a link, a target can reach code there that the described packages don't say it does, so a
    // result that a change there made wrong was kept.
    func test_onReuse_theTargetsNarrowNothing_whenAPackageOutsideLeadsBackIntoTheProject() async throws {
        let root = project.deletingLastPathComponent
        for (name, path) in [("Shared", "project/Packages/Base"), ("Link", "project/Packages/Base")] {
            try FileManager.default.createSymbolicLink(atPath: "\(root)/\(name)", withDestinationPath: path)
        }
        try write(["Base/Package.swift": "", "Other/Package.swift": #".package(path: "../Base")"#], in: root)
        for (outside, manifest, narrows) in [
            ("Kit", "", true),
            // A neighbour outside the project too.
            ("Kit", #".package(path: "../Base")"#, true),
            ("Kit", #".package(path: "../project/Packages/Base")"#, false),
            ("Kit", #".package(path: "../Shared")"#, false),
            ("Kit", #".package(path: up + "/Base")"#, false),
            ("Link", "", false),
        ] {
            try write(["Kit/Package.swift": manifest], in: root)
            let targets = try await targetsOfAReuse(ofAPackageNaming: "../\(outside)")

            XCTAssertEqual(targets != nil, narrows, "\(outside): \(manifest)")
        }
    }

    // One that a link in the project leads to is described too, but its files aren't seen.
    func test_onReuse_theTargetsNarrowNothing_whenALinkedPackageOutsideNamesOneInTheProject() async throws {
        try write(["Kit/Package.swift": #".package(path: "../Base")"#], in: project.deletingLastPathComponent)
        for folder in [project, copyPath] {
            try FileManager.default.createDirectory(atPath: folder + "/Packages", withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(
                atPath: folder + "/Packages/Kit",
                withDestinationPath: "../../Kit"
            )
        }

        let targets = try await targetsOfAReuse(ofAPackageNaming: "Packages/Kit", at: copyPath + "/Packages/Kit")

        XCTAssertNil(targets)
    }

    // The project's own targets don't say that a target of the other package compiles this file too, so results that a
    // change to it made wrong were kept (#442).
    func test_onReuse_theTargetsNarrowNothing_whenAPackageOutsideLinksToASourceFile() async throws {
        let root = project.deletingLastPathComponent
        try write(["Kit/Package.swift": #"[.target(name: "Kit")]"#, "Kit/Sources/Kit/Kit.swift": ""], in: root)
        let without = try await targetsOfAReuse(ofAPackageNaming: "../Kit")
        XCTAssertNotNil(without)
        let link = "\(root)/Kit/Sources/Kit/App.swift"
        for folder in ["../../../project", copyPath] {
            try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: folder + "/Sources/App.swift")

            let named = try await targetsOfAReuse(ofAPackageNaming: "../Kit")
            // Only describe says where this one is.
            let computed = try await targetsOfAReuse(ofAPackageNaming: "../Kit", by: #"root + "/../Kit""#)

            XCTAssertNil(named, folder)
            XCTAssertNil(computed, folder)
            try FileManager.default.removeItem(atPath: link)
        }
    }

    /// The targets a reuse is handed after a change to a source file of a package that depends on the one at `path`,
    /// which its manifest gives by `expression`, or else as a literal, and describe as `described`, or else beside the
    /// project.
    private func targetsOfAReuse(
        ofAPackageNaming path: String,
        by expression: String? = nil,
        at described: String? = nil
    ) async throws -> TargetGraph? {
        let process = ProcessSpy()
        let dependency = described ?? project.deletingLastPathComponent + "/" + path.lastPathComponent
        current.process = { process }
        process.commandResult = { command in
            guard let package = command.firstIndex(of: "--package-path").map({ command[$0 + 1] }) else { return nil }
            let output = """
            {"path": "\(package)", "dependencies": [{"path": "\(dependency)"}], "targets": [{"name": "App",
            "type": "library", "path": "Sources", "sources": ["App.swift"]}]}
            """
            return CommandResult(status: 0, endedBySignal: false, output: output, errors: "")
        }
        let files = [
            "Package.swift": ".package(path: \(expression ?? "\"\(path)\""))",
            "Packages/Base/Package.swift": "base",
            "Sources/App.swift": "app",
        ]
        try write(files, in: project)
        try write(files, in: copyPath)
        current.listProjectFiles = { _ in nil }
        state.muterConfiguration = MuterConfiguration(executable: "/usr/bin/swift", arguments: ["test"])
        state.runOptions = .make(reuseURL: URL(fileURLWithPath: resultsPath))
        let earlier = files.merging(["Sources/App.swift": "as it was"]) { $1 }
        state.resumeState = try ResumeState.make(
            lines: [ResultsHeader.make(project: projectTree(of: earlier))],
            file: nil,
            path: resultsPath
        )

        state.apply(try await sut.run(with: state))

        return try XCTUnwrap(state.reuseChanges?[1]).targets
    }
}
