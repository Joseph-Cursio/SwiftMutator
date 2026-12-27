import Foundation
@testable import muterCore
import XCTest

/// Which changes to a local package outside the project a reuse is handed.
extension FingerprintProjectTreeTests {
    // The package's manifest is read where it is, beside the project, as no copy is made of it. Its changes were once
    // taken for its tests' by the names of folders alone, so wrong results were kept (#441, #543).
    func test_onReuse_onlyTheOwnTestsOfAPackageOutside_areLeftOut() async throws {
        let projectFiles = ["Package.swift": #".package(path: "../SharedTests/Net")"#]
        let package = [
            "../SharedTests/Net/Package.swift": """
            [.target(name: "Net"), .target(name: "Support", path: "Tests/Support"), .testTarget(name: "NetTests")]
            """,
            "../SharedTests/Net/Sources/Net/Net.swift": "import XCTest // now",
            "../SharedTests/Net/Tests/NetTests/NetTests.swift": "import XCTest // now",
            "../SharedTests/Net/Tests/Support/Support.swift": "import XCTest // now",
            // Only this run has the first of these packages among the tests, and only the earlier one the second.
            "../SharedTests/Net/Tests/NetTests/New/Package.swift": #"[.target(name: "New")]"#,
            "../SharedTests/Net/Tests/NetTests/New/Sources/New/New.swift": "new",
        ]
        let gone = [
            "../SharedTests/Net/Tests/NetTests/Old/Package.swift": "old",
            "../SharedTests/Net/Tests/NetTests/Old/Sources/Old.swift": "old",
        ]
        for root in [project, copyPath] {
            try write(projectFiles, in: root)
        }
        try write(package, in: project)
        current.listProjectFiles = { _ in nil }
        state.muterConfiguration = MuterConfiguration(executable: "/usr/bin/swift", arguments: ["test"])
        state.runOptions = .make(reuseURL: URL(fileURLWithPath: resultsPath))
        let kept = package.filter { !$0.key.contains("/New/") }
        let earlier = projectFiles.merging(kept) { $1 }.merging(gone) { $1 }.merging([
            "../SharedTests/Net/Sources/Net/Net.swift": "as it was",
            "../SharedTests/Net/Tests/NetTests/NetTests.swift": "as it was",
            "../SharedTests/Net/Tests/Support/Support.swift": "as it was",
        ]) { $1 }
        state.resumeState = try ResumeState.make(
            lines: [ResultsHeader.make(project: projectTree(of: earlier))],
            file: nil,
            path: resultsPath
        )

        state.apply(try await sut.run(with: state))

        let changes = try XCTUnwrap(state.reuseChanges?[1])
        XCTAssertEqual(changes.otherFiles, [
            .init(path: "../SharedTests/Net/Sources/Net/Net.swift", kind: .changed),
            .init(path: "../SharedTests/Net/Tests/NetTests/New/Package.swift", kind: .added),
            .init(path: "../SharedTests/Net/Tests/NetTests/New/Sources/New/New.swift", kind: .added),
            .init(path: "../SharedTests/Net/Tests/NetTests/Old/Package.swift", kind: .removed),
            .init(path: "../SharedTests/Net/Tests/NetTests/Old/Sources/Old.swift", kind: .removed),
            .init(path: "../SharedTests/Net/Tests/Support/Support.swift", kind: .changed),
        ])
        XCTAssertEqual(changes.testFiles, [])
        XCTAssertEqual(changes.waived, [])
    }

    // Nothing but the workspace xcodebuild opens names the package, so a change to it was once missed, and results
    // it made wrong were kept (#547).
    func test_onReuse_aChangeToAPackageOnlyTheWorkspaceNames_counts() async throws {
        let files = [
            "App.xcworkspace/contents.xcworkspacedata":
                #"<Workspace version = "1.0"><FileRef location = "group:../Core"/></Workspace>"#,
        ]
        for root in [project, copyPath] {
            try write(files, in: root)
        }
        try write(["../Core/Package.swift": "core", "../Core/Sources/Core.swift": "now"], in: project)
        current.listProjectFiles = { _ in nil }
        state.muterConfiguration = MuterConfiguration(
            executable: "/usr/bin/xcodebuild",
            arguments: ["-workspace", "App.xcworkspace", "test"]
        )
        state.runOptions = .make(reuseURL: URL(fileURLWithPath: resultsPath))
        let earlier = files.merging(["../Core/Package.swift": "core", "../Core/Sources/Core.swift": "then"]) { $1 }
        state.resumeState = try ResumeState.make(
            lines: [ResultsHeader.make(project: projectTree(of: earlier))],
            file: nil,
            path: resultsPath
        )

        state.apply(try await sut.run(with: state))

        XCTAssertEqual(state.reuseChanges?[1]?.otherFiles, [.init(path: "../Core/Sources/Core.swift", kind: .changed)])
    }

    // Nor was one to a package that an Xcode project has only as a folder, which the notice of code outside the
    // project didn't name either (#553).
    func test_onReuse_aChangeToAPackageAProjectHasAsAFolder_counts_andThePackageIsSaid() async throws {
        let files = [
            "App.xcodeproj/project.pbxproj": """
            {objects = {
            F = {isa = PBXFileReference; lastKnownFileType = folder; path = "../Core"; sourceTree = "<group>"; };
            M = {isa = PBXGroup; children = (F, ); sourceTree = "<group>"; };
            P = {isa = PBXProject; mainGroup = M; };
            }; rootObject = P; }
            """,
        ]
        for root in [project, copyPath] {
            try write(files, in: root)
        }
        try write(["../Core/Package.swift": "core", "../Core/Sources/Core.swift": "now"], in: project)
        current.listProjectFiles = { _ in nil }
        let said = recordPaths(of: .codeOutsideTheProjectBuilt)
        state.muterConfiguration = MuterConfiguration(
            executable: "/usr/bin/xcodebuild",
            arguments: ["-project", "App.xcodeproj", "test"]
        )
        state.runOptions = .make(reuseURL: URL(fileURLWithPath: resultsPath))
        let earlier = files.merging(["../Core/Package.swift": "core", "../Core/Sources/Core.swift": "then"]) { $1 }
        state.resumeState = try ResumeState.make(
            lines: [ResultsHeader.make(project: projectTree(of: earlier))],
            file: nil,
            path: resultsPath
        )

        state.apply(try await sut.run(with: state))

        XCTAssertEqual(state.reuseChanges?[1]?.otherFiles, [.init(path: "../Core/Sources/Core.swift", kind: .changed)])
        XCTAssertEqual(said.value, [["../Core"]])
    }

    // Nor one to a package of an Xcode project that git ignores, as one that a tool generates (#555). The project file
    // itself doesn't count. `swift test` opens no Xcode project.
    func test_onReuse_aChangeToAPackageOfAProjectGitIgnores_counts_andThePackageIsSaid() async throws {
        for root in [project, copyPath] {
            try write(["App.xcodeproj/project.pbxproj": .projectOpeningCore, "App.swift": "app"], in: root)
        }
        try write(["../Core/Package.swift": "core", "../Core/Sources/Core.swift": "now"], in: project)
        current.listProjectFiles = { [folder = project] in $0.path == folder ? ["App.swift"] : nil }
        let said = recordPaths(of: .codeOutsideTheProjectBuilt)
        state.runOptions = .make(reuseURL: URL(fileURLWithPath: resultsPath))
        let core = ["../Core/Package.swift": "core", "../Core/Sources/Core.swift": "then"]
        let changed = ProjectTree.FileChange(path: "../Core/Sources/Core.swift", kind: .changed)

        for (executable, earlier, expected) in [
            ("/usr/bin/swift", [:], []),
            ("/usr/bin/xcodebuild", core, [changed]),
        ] {
            state.muterConfiguration = MuterConfiguration(executable: executable, arguments: ["test"])
            state.resumeState = try ResumeState.make(
                lines: [ResultsHeader.make(project: projectTree(of: ["App.swift": "app"].merging(earlier) { $1 }))],
                file: nil,
                path: resultsPath
            )

            state.apply(try await sut.run(with: state))

            XCTAssertEqual(state.reuseChanges?[1]?.otherFiles, expected, executable)
        }
        XCTAssertEqual(said.value, [["../Core"]])
    }
}
