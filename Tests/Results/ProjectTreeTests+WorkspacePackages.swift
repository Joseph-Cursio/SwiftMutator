@testable import muterCore
import XCTest

/// The packages outside the project that only the workspace the tests are built with names (#547).
extension ProjectTreeTests {
    // Xcode finds a product for a target that doesn't say which package it is from, among those the workspace opens.
    // What such a package names in turn is built too. The project the workspace opens there isn't fingerprinted, nor
    // is a folder with no package. A package it names by a link is, as Xcode opens some of those.
    func test_aPackageTheWorkspaceOpens_counts_withThoseItNames() async throws {
        let root = try projectWithAWorkspace(naming: [
            "group:../Core", "group:../Other/Other.xcodeproj", "group:../Notes", "group:../Link", "group:../Gone",
            "group:Packages/Inside",
        ])
        try write([
            "Core/Package.swift": #".package(path: "../Base")"#,
            "Core/Sources/Core.swift": "core",
            "Base/Package.swift": "base",
            "Linked/Package.swift": "linked",
            "Notes/notes.md": "notes",
            "Other/Other.xcodeproj/project.pbxproj": "other",
        ], in: root)
        try link("\(root)/Link", to: "Linked")
        try write(["Packages/Inside/Package.swift": "inside"])

        let tree = await fingerprint(testedBy: opening("App.xcworkspace")) { _ in nil }

        XCTAssertEqual(tree.files.keys.sorted(), [
            "../Base/Package.swift",
            "../Core/Package.swift",
            "../Core/Sources/Core.swift",
            "../Link/Package.swift",
            "App.xcworkspace/contents.xcworkspacedata",
            "Packages/Inside/Package.swift",
        ])
    }

    // `swift test` opens no workspace, and `xcodebuild -project` not this one. A script may.
    func test_aPackageAWorkspaceNames_countsOnlyIfTheTestCommandMayOpenIt() async throws {
        let root = try projectWithAWorkspace(naming: ["group:../Core"])
        try write(["Core/Package.swift": "core"], in: root)
        let xcodebuild = ["-project", "App.xcodeproj", "test"]
        let counts: [(MuterConfiguration, Bool)] = [
            (MuterConfiguration(executable: "/usr/bin/swift", arguments: ["test"]), false),
            (MuterConfiguration(executable: "/usr/bin/xcodebuild", arguments: xcodebuild), false),
            (MuterConfiguration(executable: "./test.sh"), true),
        ]

        for (configuration, isCounted) in counts {
            let tree = await fingerprint(testedBy: configuration) { _ in nil }

            XCTAssertEqual(
                tree.files["../Core/Package.swift"] != nil,
                isCounted,
                configuration.testCommandExecutable
            )
        }
    }

    // A tool may generate the workspace, and git ignore it: xcodebuild opens it all the same.
    func test_aPackageThatAWorkspaceGitIgnoresNames_counts() async throws {
        let root = try projectWithAWorkspace(naming: ["group:../Core"])
        try write(["Core/Package.swift": "core"], in: root)

        let tree = await fingerprint(testedBy: opening("App.xcworkspace")) { [project] directory in
            directory.path == project ? [] : nil
        }

        XCTAssertEqual(tree.files.keys.sorted(), ["../Core/Package.swift"])
    }

    // xcodebuild takes the workspace's references from where the workspace's own path leads.
    func test_aWorkspaceReachedByALink_namesItsPackagesFromWhereItIs() async throws {
        let root = try projectWithAWorkspace(naming: ["group:../../../Core"], at: "Shared/Deep/App.xcworkspace")
        try write(["Core/Package.swift": "core"], in: root)
        try link("\(project)/App.xcworkspace", to: "Shared/Deep/App.xcworkspace")

        let tree = await fingerprint(testedBy: opening("App.xcworkspace")) { _ in nil }

        XCTAssertNotNil(tree.files["../Core/Package.swift"])
    }

    // Named by a manifest too, it is listed once.
    func test_aPackageThatAManifestNamesToo_isListedOnce() async throws {
        let root = try projectWithAWorkspace(naming: ["group:../Core", "container:../Core"])
        try write(["Core/Package.swift": "core"], in: root)
        try write(["Package.swift": #".package(path: "../Core")"#])

        let packages = await ProjectTree.fingerprinting(
            listingIn: projectURL,
            hashingIn: projectURL,
            excluding: [],
            packagesInUse: { _ in nil },
            list: { _ in nil },
            testedBy: opening("App.xcworkspace")
        ).localPackages

        XCTAssertEqual(packages.map(\.relativePath), ["../Core"])
    }

    private func opening(_ workspace: String) -> MuterConfiguration {
        MuterConfiguration(executable: "/usr/bin/xcodebuild", arguments: ["-workspace", workspace, "test"])
    }

    /// Moves the project to a folder of its own, with a workspace at `path` that has `locations`, and gives the folder
    /// it is in.
    private func projectWithAWorkspace(
        naming locations: [String],
        at path: String = "App.xcworkspace"
    ) throws -> String {
        let root = project
        project = "\(root)/App"
        let references = locations.map { "<FileRef location = \"\($0)\"/>" }.joined()
        try write(["\(path)/contents.xcworkspacedata": "<Workspace version = \"1.0\">\(references)</Workspace>"])
        return root
    }
}
