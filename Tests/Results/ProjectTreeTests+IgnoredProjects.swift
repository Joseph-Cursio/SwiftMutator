@testable import muterCore
import XCTest

/// The packages outside the project of the Xcode projects that git ignores, as those a tool generates (#555), as
/// `xcodebuild -list` was seen to open them.
extension ProjectTreeTests {
    // git lists the project here, and leaves out what `.gitignore` names. The project file itself doesn't count.
    func test_aPackageOfAProjectGitIgnores_counts() async throws {
        let root = moveTheProjectIntoAFolder()
        try write([
            ".gitignore": "*.xcodeproj",
            "App.xcodeproj/project.pbxproj": projectFile(opening: ["../Core"]),
        ])
        try write(["Core/Package.swift": #".package(path: "../Base")"#, "Base/Package.swift": "base"], in: root)
        try git("init", "-q", in: project)

        let tree = await fingerprint(testedBy: xcodebuild())

        XCTAssertEqual(tree.listedBy, .git)
        XCTAssertEqual(
            tree.files.keys.sorted(),
            ["../Base/Package.swift", "../Core/Package.swift", ".gitignore"]
        )
    }

    // `swift test` opens no project, and xcodebuild not one beside the one it is told to. A script may open one.
    func test_aPackageOfAProjectGitIgnores_countsOnlyIfTheTestCommandMayOpenIt() async throws {
        let root = moveTheProjectIntoAFolder()
        try write([
            "App.xcodeproj/project.pbxproj": projectFile(opening: ["../Core"]),
            "Other.xcodeproj/project.pbxproj": projectFile(opening: []),
            "Deep/Demo.xcodeproj/project.pbxproj": projectFile(opening: ["../../Kit"]),
        ])
        try write(["Core/Package.swift": "core", "Kit/Package.swift": "kit"], in: root)
        let configurations: [(MuterConfiguration, [String])] = [
            (MuterConfiguration(executable: "/usr/bin/swift", arguments: ["test"]), []),
            (xcodebuild("-project", "App.xcodeproj"), ["../Core"]),
            (xcodebuild("-workspace", "App.xcodeproj/project.xcworkspace"), ["../Core"]),
            (xcodebuild("-project", "Other.xcodeproj"), []),
            (xcodebuild("-project", "Deep/Demo.xcodeproj"), ["../Kit"]),
            (MuterConfiguration(executable: "./test.sh"), ["../Core"]),
            (MuterConfiguration(executable: "./test.sh", arguments: ["-project", "Deep/Demo.xcodeproj"]), [
                "../Core", "../Kit",
            ]),
        ]

        for (configuration, expected) in configurations {
            let found = await ignoredProjectsPackages(testedBy: configuration)
            XCTAssertEqual(found, expected, "\(configuration.testCommandArguments)")
        }
    }

    // xcodebuild opens the projects a workspace names, those that one has a file reference to, whatever its type, and
    // those in a folder synced with a group, at any depth, and theirs. A project may open itself, or one that isn't
    // there.
    func test_theProjectsAnOpenedOneLeadsTo_areRead() async throws {
        let root = moveTheProjectIntoAFolder()
        let reference = { (path: String, type: String) in
            "F = {isa = PBXFileReference; \(type) path = \"\(path)\"; sourceTree = \"<group>\"; };"
        }
        let synced = #"F = {isa = PBXFileSystemSynchronizedRootGroup; path = Libs; sourceTree = "<group>"; };"#
        try write([
            "Libs/Deep/Kit.xcodeproj/project.pbxproj": projectFile(
                opening: ["../../../Core"],
                with: reference("../../Gone.xcodeproj", "")
            ),
            "Mid/Mid.xcodeproj/project.pbxproj": projectFile(
                opening: ["../../Base"],
                with: reference("../App.xcodeproj", "")
            ),
            "App.xcworkspace/contents.xcworkspacedata":
                #"<Workspace version = "1.0"><FileRef location = "group:App.xcodeproj"/></Workspace>"#,
        ])
        try write(["Core/Package.swift": "core", "Base/Package.swift": "base"], in: root)
        let toMid = ["", "lastKnownFileType = text;", #"explicitFileType = "wrapper.pb-project";"#]
            .map { (reference("Mid/Mid.xcodeproj", $0), ["../Base"]) }

        for (object, expected) in toMid + [(synced, ["../Core"]), (reference("Libs", ""), [])] {
            try write(["App.xcodeproj/project.pbxproj": projectFile(opening: [], with: object)])
            for container in [["-project", "App.xcodeproj"], ["-workspace", "App.xcworkspace"]] {
                let found = await ignoredProjectsPackages(testedBy: xcodebuild(container[0], container[1]))
                XCTAssertEqual(found, expected, "\(object) \(container)")
            }
        }
    }

    // A project's own workspace can name more than the project it is in, from the folder of that one.
    func test_aProjectsOwnWorkspace_opensThatProject_andThoseItNames() async throws {
        let root = moveTheProjectIntoAFolder()
        let own = #"<FileRef location = "self:"/><FileRef location = "container:../Mid/Mid.xcodeproj"/>"#
        try write([
            "App.xcodeproj/project.pbxproj": projectFile(opening: ["../Core"]),
            "App.xcodeproj/project.xcworkspace/contents.xcworkspacedata": "<Workspace>\(own)</Workspace>",
            "Mid/Mid.xcodeproj/project.pbxproj": projectFile(opening: ["../../Base"]),
        ])
        try write(["Core/Package.swift": "core", "Base/Package.swift": "base"], in: root)

        let found = await ignoredProjectsPackages(
            testedBy: xcodebuild("-workspace", "App.xcodeproj/project.xcworkspace")
        )

        XCTAssertEqual(found, ["../Base", "../Core"])
    }

    // A workspace can be a link to a project's own, a project's own among them: Xcode opens the one it leads to.
    func test_aLinkToAProjectsOwnWorkspace_opensThatProject() async throws {
        let root = moveTheProjectIntoAFolder()
        try write([
            "Mid/Mid.xcodeproj/project.pbxproj": projectFile(opening: ["../../Core"]),
            "Mid/Mid.xcodeproj/project.xcworkspace/contents.xcworkspacedata": "<Workspace/>",
            "App.xcodeproj/project.pbxproj": projectFile(opening: []),
        ])
        try write(["Core/Package.swift": "core"], in: root)
        try link("\(project)/App.xcworkspace", to: "Mid/Mid.xcodeproj/project.xcworkspace")
        try link("\(project)/App.xcodeproj/project.xcworkspace", to: "../Mid/Mid.xcodeproj/project.xcworkspace")

        for workspace in ["App.xcworkspace", "App.xcodeproj/project.xcworkspace"] {
            let found = await ignoredProjectsPackages(testedBy: xcodebuild("-workspace", workspace))
            XCTAssertEqual(found, ["../Core"], workspace)
        }
    }

    // A project that a workspace names by a link is read beside the link, so that its paths start from there.
    func test_aProjectNamedByALink_isReadBesideTheLink() async throws {
        let root = moveTheProjectIntoAFolder()
        try write([
            "Deep/Real.xcodeproj/project.pbxproj": projectFile(opening: ["../Core"]),
            "App.xcworkspace/contents.xcworkspacedata":
                #"<Workspace version = "1.0"><FileRef location = "group:Link.xcodeproj"/></Workspace>"#,
        ])
        try write(["Core/Package.swift": "core"], in: root)
        try link("\(project)/Link.xcodeproj", to: "Deep/Real.xcodeproj")

        let found = await ignoredProjectsPackages(testedBy: xcodebuild("-workspace", "App.xcworkspace"))

        XCTAssertEqual(found, ["../Core"])
    }

    // An absolute path in the copy's workspace leads to the project itself, not to the copy.
    func test_aProjectTheCopysWorkspaceNamesByAnAbsolutePath_isRead() async throws {
        let root = moveTheProjectIntoAFolder()
        try write([
            "App_copy/App.xcworkspace/contents.xcworkspacedata":
                "<Workspace><FileRef location = \"absolute:\(root)/App/App.xcodeproj\"/></Workspace>",
            "App/App.xcodeproj/project.pbxproj": projectFile(opening: ["../Core"]),
            "Core/Package.swift": "core",
        ], in: root)

        let tree = await fingerprint(
            hashingIn: "\(root)/App_copy",
            testedBy: xcodebuild("-workspace", "App.xcworkspace")
        ) { [project] in $0.path == project ? [] : nil }

        XCTAssertEqual(tree.files.keys.sorted(), ["../Core/Package.swift"])
    }

    // A run fingerprints the copy, whose workspace names the copy's project.
    func test_aProjectInTheCopy_isRead() async throws {
        let root = moveTheProjectIntoAFolder()
        try write([
            "App_copy/App.xcworkspace/contents.xcworkspacedata":
                #"<Workspace version = "1.0"><FileRef location = "group:App.xcodeproj"/></Workspace>"#,
            "App_copy/App.xcodeproj/project.pbxproj": projectFile(opening: ["../Core"]),
            "Core/Package.swift": "core",
        ], in: root)

        let tree = await fingerprint(
            hashingIn: "\(root)/App_copy",
            testedBy: xcodebuild("-workspace", "App.xcworkspace")
        ) { [project] in $0.path == project ? [] : nil }

        XCTAssertEqual(tree.files.keys.sorted(), ["../Core/Package.swift"])
    }

    // git lists a link by its own path. A script's are read in the copy, which it builds, though the project's leads
    // elsewhere by now, or is gone. When git ignores what one leads to, a script may have generated that in the copy.
    func test_aListedLink_isReadInTheCopy_unlessGitIgnoresWhatItLeadsTo() async throws {
        let root = moveTheProjectIntoAFolder()
        try write([
            "Dev/App.xcodeproj/project.pbxproj": projectFile(opening: ["../Core"]),
            "Dev/App.xcworkspace/contents.xcworkspacedata":
                #"<Workspace version = "1.0"><FileRef location = "group:../Core"/></Workspace>"#,
            "App_copy/Gen/App.xcodeproj/project.pbxproj": projectFile(opening: ["../../Core"]),
            "App/Package.swift": "app",
            "Core/Package.swift": "core",
        ], in: root)
        for (link, destination, arguments, isRead) in [
            ("App.xcodeproj", "../Dev/App.xcodeproj", [], true),
            ("App.xcworkspace", "../Dev/App.xcworkspace", [], true),
            ("Cfg", "../Dev", ["-workspace", "Cfg/App.xcworkspace"], true),
            ("Made.xcodeproj", "Gen/App.xcodeproj", [], false),
        ] {
            let inTheCopy = "\(root)/App_copy/\(link)"
            try self.link(inTheCopy, to: destination)
            defer { try? FileManager.default.removeItem(atPath: inTheCopy) }

            let tree = await fingerprint(
                hashingIn: "\(root)/App_copy",
                testedBy: MuterConfiguration(executable: "./test.sh", arguments: arguments)
            ) { [project] in $0.path == project ? [link] : nil }

            XCTAssertEqual(tree.files.keys.contains("../Core/Package.swift"), isRead, link)
        }
    }

    // `/private/tmp` is `/tmp` once standardized, as the temporary folder's path is.
    func test_aLinkOutOfTheProject_isInIt_howeverTheProjectsPathIsSpelled() throws {
        let link = "Link.xcodeproj"
        try self.link("\(project)/\(link)", to: "../Elsewhere.xcodeproj")
        try write(["../Elsewhere.xcodeproj/project.pbxproj": "elsewhere"])
        defer { try? FileManager.default.removeItem(atPath: "\(project)/../Elsewhere.xcodeproj") }

        for root in [project, project.canonicalPath].map(URL.init(fileURLWithPath:)) {
            let folder = root.appendingPathComponent(link)
            XCTAssertEqual(LocalPackageDependencies.pathInProject(of: folder, at: root), link, root.path)
        }
    }

    // A link among them is listed, and skips nothing after it.
    func test_theProjectsBelowAFolder() throws {
        try write([
            "Libs/B/B.xcodeproj/project.pbxproj": "b",
            "Libs/B/B.xcodeproj/Inner.xcodeproj/project.pbxproj": "inner",
            "Libs/D/D.xcodeproj/project.pbxproj": "d",
        ])
        for name in ["A", "C", "E"] {
            try link("\(project)/Libs/\(name).xcodeproj", to: "B/B.xcodeproj")
        }

        let found = XcodeTargetSources.projects(below: "\(project)/Libs")

        XCTAssertEqual(
            found.map { $0.replacingOccurrences(of: "\(project)/Libs/", with: "") }.sorted(),
            ["A.xcodeproj", "B/B.xcodeproj", "C.xcodeproj", "D/D.xcodeproj", "E.xcodeproj"]
        )
    }

    // One outside the project isn't read, as git's listing doesn't have it either, nor are those it opens, unless the
    // test command opens it itself, as by a link to where a tool puts it. Its paths start from where it is.
    func test_aProjectOutside_isReadOnlyIfTheTestCommandOpensItItself() async throws {
        let root = moveTheProjectIntoAFolder()
        let outside = projectFile(opening: ["../../Core"])
        let reference = "F = {isa = PBXFileReference; path = \"../Made/Deep/Made.xcodeproj\"; "
            + "sourceTree = \"<group>\"; };"
        try write(["Made/Deep/Made.xcodeproj/project.pbxproj": outside, "Core/Package.swift": "core"], in: root)
        try write(["App.xcodeproj/project.pbxproj": projectFile(opening: [], with: reference)])
        try link("\(project)/Link.xcodeproj", to: "../Made/Deep/Made.xcodeproj")

        let throughAReference = await ignoredProjectsPackages(testedBy: xcodebuild("-project", "App.xcodeproj"))
        let itself = await ignoredProjectsPackages(testedBy: xcodebuild("-project", "Link.xcodeproj"))
        let byItsWorkspace = await ignoredProjectsPackages(
            testedBy: xcodebuild("-workspace", "Link.xcodeproj/project.xcworkspace")
        )

        XCTAssertEqual(throughAReference, [])
        XCTAssertEqual(itself, ["../Core"])
        // Xcode makes a project's own workspace, which the project may not have on disk.
        XCTAssertEqual(byItsWorkspace, ["../Core"])
    }

    /// The local packages outside the project, by their paths relative to it, when git ignores all that is in it.
    private func ignoredProjectsPackages(testedBy configuration: MuterConfiguration) async -> [String] {
        await ProjectTree.fingerprinting(
            listingIn: projectURL,
            hashingIn: projectURL,
            excluding: [],
            packagesInUse: { _ in nil },
            list: { [project] in $0.path == project ? [] : nil },
            testedBy: configuration
        )
        .localPackages
        .map(\.relativePath)
    }

    private func xcodebuild(_ arguments: String...) -> MuterConfiguration {
        MuterConfiguration(executable: "/usr/bin/xcodebuild", arguments: arguments + ["test"])
    }

    /// Moves the project to a folder of its own, and gives the folder it is in.
    private func moveTheProjectIntoAFolder() -> String {
        let root = project
        project = "\(root)/App"
        return root
    }

    /// A project file with a local package reference to each of `packages`, and `object`, `F`, in its main group.
    private func projectFile(opening packages: [String], with object: String = "") -> String {
        let references = packages.enumerated().map { index, path in
            "L\(index) = {isa = XCLocalSwiftPackageReference; relativePath = \"\(path)\"; };"
        }
        return """
        {objects = {
        \(references.joined()) \(object)
        M = {isa = PBXGroup; children = (F, ); sourceTree = "<group>"; };
        P = {isa = PBXProject; mainGroup = M; };
        }; rootObject = P; }
        """
    }
}
