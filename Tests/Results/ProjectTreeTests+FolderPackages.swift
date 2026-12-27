@testable import muterCore
import XCTest

/// The packages outside the project that an Xcode project has only as folders (#553), as `xcodebuild -list` was seen
/// to open them.
extension ProjectTreeTests {
    // Its files count, and those of the packages it names in turn.
    func test_aPackageAnXcodeProjectHasAsAFolder_counts() async throws {
        let root = moveTheProjectIntoAFolder()
        try write(["App.xcodeproj/project.pbxproj": projectFile(fileReference(to: "../Core"))])
        try write([
            "Core/Package.swift": #".package(path: "../Base")"#,
            "Core/Sources/Core.swift": "core",
            "Base/Package.swift": "base",
        ], in: root)

        let tree = await fingerprint { _ in nil }

        XCTAssertEqual(tree.files.keys.sorted(), [
            "../Base/Package.swift",
            "../Core/Package.swift",
            "../Core/Sources/Core.swift",
            "App.xcodeproj/project.pbxproj",
        ])
    }

    // The type Xcode last knew the folder by doesn't matter, but one set explicitly opens no package. Nor does a plain
    // folder, a file, or a reference that starts from a folder of the build's.
    func test_whichFileReferencesOpenAPackage() async throws {
        let root = moveTheProjectIntoAFolder()
        try write(["Core/Package.swift": "core", "Notes/Core/Package.swift": "nested"], in: root)
        let opening = ["folder", "wrapper", "text", "wrapper.pb-project"]
            .map { fileReference(to: "../Core", "lastKnownFileType = \"\($0)\";") }
            + [fileReference(to: "../Core", ""), fileReference(to: "$(SRCROOT)/../../Core")]
            + [#"F = {isa = PBXFileReference; name = "../Core"; sourceTree = "<group>"; };"#]
        let others = [
            fileReference(to: "../Core", "explicitFileType = folder;"),
            fileReference(to: "../Core", in: "SDKROOT"),
            fileReference(to: "../Core/Package.swift"),
            fileReference(to: "../Notes"),
        ]

        for (references, expected) in [(opening, ["../Core"]), (others, [])] {
            for reference in references {
                try write(["App.xcodeproj/project.pbxproj": projectFile(reference)])
                let found = await localPackages()
                XCTAssertEqual(found, expected, reference)
            }
        }
    }

    // A reference starts from its group, the project's folder or the root of the disk, and that folder can be moved,
    // for a local package reference too.
    func test_whereAReferenceStartsFrom() async throws {
        let root = moveTheProjectIntoAFolder()
        try write(["Libs/Core/Package.swift": "core"], in: root)
        let group = group("G", at: "../Libs", holding: "F")
        let deeperGroup = self.group("G", at: "../Else/Deep", holding: "F")
        let localReference = "L = {isa = XCLocalSwiftPackageReference; relativePath = Core; };"
        let files = [
            projectFile(group + fileReference(to: "Core"), mainGroup: "G"),
            projectFile(deeperGroup + fileReference(to: "../Libs/Core", in: "SOURCE_ROOT"), mainGroup: "G"),
            projectFile(deeperGroup + fileReference(to: "../Libs/Core", in: "<absolute>"), mainGroup: "G"),
            projectFile(fileReference(to: "\(root)/Libs/Core", in: "<absolute>")),
            projectFile(fileReference(to: "\(root)/Libs/Core")),
            projectFile(fileReference(to: "Core"), startingFrom: "../Libs"),
            projectFile(fileReference(to: "Core"), startingFrom: "\(root)/Libs"),
            projectFile(localReference, startingFrom: "../Libs"),
            projectFile(fileReference(to: "../../Libs/Core"), startingFrom: "$(SRCROOT)"),
        ]

        for file in files {
            try write(["App.xcodeproj/project.pbxproj": file])
            let found = await localPackages()
            XCTAssertEqual(found, ["../Libs/Core"], file)
        }
    }

    // A folder synced with a group opens the packages at any depth below it, but neither itself nor one in another. One
    // that a link there leads to is opened too, by some links, but nothing in a linked folder is.
    func test_aFolderSyncedWithAGroup_opensThePackagesBelowIt() async throws {
        let root = moveTheProjectIntoAFolder()
        let folder = #"F = {isa = PBXFileSystemSynchronizedRootGroup; path = "../Kits"; sourceTree = "<group>"; };"#
        try write(["App.xcodeproj/project.pbxproj": projectFile(folder)])
        try write([
            "Kits/Package.swift": "not opened",
            "Kits/One/Package.swift": "one",
            "Kits/One/Inner/Package.swift": "not opened itself",
            "Kits/Deep/Er/Two/Package.swift": "two",
            "Away/Three/Package.swift": "three",
            "Away/Four/Package.swift": "not opened",
        ], in: root)
        try link("\(root)/Kits/Three", to: "../Away/Three")
        try link("\(root)/Kits/Away", to: "../Away")

        let found = await localPackages()

        XCTAssertEqual(found, ["../Kits/Deep/Er/Two", "../Kits/One", "../Kits/Three"])
    }

    // Xcode opens a package by a reference that is a link itself, if the folder it runs in has what the link names.
    func test_aPackageThatAProjectHasByALink_counts() async throws {
        let root = moveTheProjectIntoAFolder()
        try write(["App.xcodeproj/project.pbxproj": projectFile(fileReference(to: "../Link"))])
        try write(["Core/Package.swift": "core"], in: root)
        try link("\(root)/Link", to: "\(root)/Core")

        let found = await localPackages()

        XCTAssertEqual(found, ["../Link"])
    }

    // Xcode reads what the project's object leads to, and no more: a leftover group doesn't move what it holds, and a
    // file only a target has starts from the project's folder. Groups that hold each other once overflowed the stack.
    func test_onlyWhatTheProjectLeadsTo_opensPackages() async throws {
        let root = moveTheProjectIntoAFolder()
        try write(["Core/Package.swift": "core", "Libs/Core/Package.swift": "in Libs"], in: root)
        let leftover = group("G", at: "../Libs", holding: "F")
        let circle = group("G", at: "../Libs", holding: "H, F") + group("H", at: "../Core", holding: "G")
        let others = (0..<3_000).map { "N\($0) = {isa = PBXFileReference; path = n; sourceTree = SDKROOT; };" }.joined()
        let target = "T = {isa = PBXNativeTarget; buildPhases = (S, ); }; S = {files = (B, ); }; B = {fileRef = F; };"
        let files = [
            (projectFile(leftover + fileReference(to: "../Core")), ["../Core"]),
            (projectFile(leftover + fileReference(to: "Core"), mainGroup: "G"), ["../Libs/Core"]),
            (projectFile(leftover + fileReference(to: "Core"), mainGroup: ""), []),
            (projectFile(circle + others + fileReference(to: "Core"), mainGroup: ""), []),
            (projectFile(circle + others + fileReference(to: "Core"), mainGroup: "G"), []),
            (projectFile(leftover + target + fileReference(to: "../Core"), mainGroup: "", targets: "T"), ["../Core"]),
        ]

        for (file, expected) in files {
            try write(["App.xcodeproj/project.pbxproj": file])
            let found = await localPackages()
            XCTAssertEqual(found, expected, String(file.prefix(400)))
        }
    }

    // Xcode opens a project file that is JSON, too.
    func test_aProjectFileInJSON_isRead() async throws {
        let root = moveTheProjectIntoAFolder()
        try write(["Core/Package.swift": "core", "Kit/Package.swift": "kit"], in: root)
        let file = """
        {"rootObject": "P", "objects": {
            "P": {"isa": "PBXProject", "mainGroup": "M", "packageReferences": ["L"]},
            "L": {"isa": "XCLocalSwiftPackageReference", "relativePath": "../Kit"},
            "M": {"isa": "PBXGroup", "children": ["F"], "sourceTree": "<group>"},
            "F": {"isa": "PBXFileReference", "path": "../Core", "sourceTree": "<group>"}
        }}
        """
        try write(["App.xcodeproj/project.pbxproj": file])

        let found = await localPackages()

        XCTAssertEqual(found, ["../Core", "../Kit"])
    }

    // A synced folder can hold the project, and so the copies SwiftMutator makes beside it, with the project's packages
    // in them, which would refuse a resume of the run that made them. One with only a name is its group's folder.
    func test_aSyncedFolderThatHoldsTheProject_leavesOutItsCopies() async throws {
        let root = moveTheProjectIntoAFolder()
        try write([
            "App/Own/Package.swift": "the project's own",
            "App_mutated.noindex/Own/Package.swift": "the copy's",
            "App_mutated_worker1.noindex/Own/Package.swift": "a clone's",
            "App_mutated.DerivedData.noindex/checkouts/Kit/Package.swift": "a build's",
            "App_plan/Package.swift": "a package of the user's",
            "Core/Package.swift": "core",
            "Away/Notes.md": "",
        ], in: root)
        try link("\(root)/Away/Link", to: root)
        let folder = #"F = {isa = PBXFileSystemSynchronizedRootGroup; name = "App"; sourceTree = "<group>"; };"#

        for (start, expected) in [
            ("..", ["../App_plan", "../Core"]),
            // Through a link outside it, the project's own package is built from there, as one the link leads to is.
            ("../Away/Link", ["../Away/Link/App/Own", "../Away/Link/App_plan", "../Away/Link/Core"]),
        ] {
            try write(["App.xcodeproj/project.pbxproj": projectFile(folder, startingFrom: start)])
            let found = await localPackages()
            XCTAssertEqual(found, expected)
        }
    }

    // Such a package in the project is built from there, not from the copy, which is said.
    func test_aFolderInTheProjectNamedByAnAbsolutePath_isFound() throws {
        let root = moveTheProjectIntoAFolder()
        try write(["Kits/Core/Package.swift": "core"])
        let kits = group("G", at: "\(project)/Kits", holding: "F")
        let synced = "F = {isa = PBXFileSystemSynchronizedRootGroup; path = \"\(project)/Kits\"; "
            + "sourceTree = \"<group>\"; };"
        let localReference = "L = {isa = XCLocalSwiftPackageReference; relativePath = Core; };"
        let files = [
            (projectFile(fileReference(to: "\(project)/Kits/Core")), ["Kits/Core"]),
            (projectFile(kits + fileReference(to: "Core"), mainGroup: "G"), ["Kits/Core"]),
            (projectFile(synced), ["Kits/Core"]),
            (projectFile(fileReference(to: "Core"), startingFrom: "\(root)/App/Kits"), ["Kits/Core"]),
            (projectFile(localReference, startingFrom: "\(root)/App/Kits"), ["Kits/Core"]),
            (projectFile(fileReference(to: "Kits/Core")), []),
            (projectFile(localReference, startingFrom: "Kits"), []),
        ]

        for (file, expected) in files {
            try write(["App.xcodeproj/project.pbxproj": file])
            let found = LocalPackageDependencies.namedByAbsolutePath(
                inside: URL(fileURLWithPath: project),
                manifests: ["App.xcodeproj/project.pbxproj"]
            )
            XCTAssertEqual(found, expected, file)
        }
    }

    /// Moves the project to a folder of its own, and gives the folder it is in.
    private func moveTheProjectIntoAFolder() -> String {
        let root = project
        project = "\(root)/App"
        return root
    }

    /// A file reference, `F`, to `path`.
    private func fileReference(
        to path: String,
        in tree: String = "<group>",
        _ type: String = "lastKnownFileType = folder;"
    ) -> String {
        "F = {isa = PBXFileReference; \(type) path = \"\(path)\"; sourceTree = \"\(tree)\"; };"
    }

    private func fileReference(to path: String, _ type: String) -> String {
        fileReference(to: path, in: "<group>", type)
    }

    private func group(_ id: String, at path: String, holding children: String) -> String {
        "\(id) = {isa = PBXGroup; children = (\(children), ); path = \"\(path)\"; sourceTree = \"<group>\"; };"
    }

    /// A project file with `objects`, whose main group holds the one named `mainGroup`, if any, and whose paths start
    /// from `folder`, relative to the one that holds the project.
    private func projectFile(
        _ objects: String,
        mainGroup: String = "F",
        targets: String = "",
        startingFrom folder: String = ""
    ) -> String {
        """
        // !$*UTF8*$!
        {objects = {
        \(objects)
        M = {isa = PBXGroup; children = (\(mainGroup)); sourceTree = "<group>"; };
        P = {isa = PBXProject; mainGroup = M; targets = (\(targets)); projectDirPath = "\(folder)"; };
        }; rootObject = P; }
        """
    }
}
