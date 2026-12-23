@testable import muterCore
import XCTest

/// Symbolic links in a local package's folder. SwiftPM and Xcode 27.3 were seen to compile these layouts so.
extension XcodeTargetSourcesTests {
    // SwiftPM compiles what a link in a target's folder leads to, or a link to that folder, with what the links there
    // lead to in turn. It compiles nothing through another link, as one in an example or beside the targets.
    func test_onlyLinksInATargetsFolder_addWhatTheyLeadTo() throws {
        try writeCore(targets: """
        .target(name: "Core", dependencies: [.product(name: "Yams", package: "Yams")]),
        .target(name: "Linked"),
        .target(name: "Elsewhere", path: "Code/Elsewhere"),
        .testTarget(name: "CoreTests", dependencies: ["Core"]),
        .plugin(name: "Generate", capability: .buildTool()),
        """)
        let compiled = [
            "Core/Sources/Core/Extra": "InATarget", "Shared/InATarget/Deeper": "InALinkedFolder",
            "Core/Sources/Linked": "ATarget", "Core/Code/Elsewhere/Extra": "InATargetWithAPath",
            "Core/Tests/CoreTests/Helpers": "InATestTarget",
        ]
        let notCompiled = [
            "Core/Examples": "AtTheTop", "Core/Docs/Example": "InAnotherFolder", "Core/Sources/Unused": "BesideTargets",
            "Core/Code/Other": "BesideATargetWithAPath", "Core/Sources/Core/.hidden": "Hidden",
            "Core/Source/Core": "InAFolderNotLookedIn",
        ]
        for (path, folder) in compiled.merging(notCompiled, uniquingKeysWith: { first, _ in first }) {
            try linkFromAnywhere(path, to: folder)
        }

        let listing = try listing()

        for folder in compiled.values {
            XCTAssertTrue(listing.contains(root + "/Shared/\(folder)/File.swift"), folder)
        }
        for folder in notCompiled.values {
            XCTAssertFalse(listing.contains(root + "/Shared/\(folder)/File.swift"), folder)
        }
        XCTAssertTrue(listing.contains(root + "/Core/Sources/Core/Core.swift"))
    }

    // The only target of its kind can have its files right in `Sources`.
    func test_aLinkInSources_counts_whenATargetHasNoFolderOfItsOwn() throws {
        try writeCore(targets: #".target(name: "Core")"#)
        try linkFromAnywhere("Core/Sources/Extra", to: "InSources")

        XCTAssertTrue(try listing().contains(root + "/Shared/InSources/File.swift"))
    }

    // When the manifest's text doesn't say where a target's folder is, any link in the package may be in one.
    func test_everyLinkInAPackage_counts_whenItsManifestComputesATarget() throws {
        for (number, targets) in [
            #"] + ["Core"].map { .target(name: $0) } + ["#,
            #".target(name: "Core", path: "Code/\(folder)")"#,
            #".target(name: "Core")]); package.targets[0].path = folder; print(["#,
            #".target(name: "Core", path: "Code")]); package.targets[0].path! += "s/Core"; print(["#,
            #".target(name: "Core", path: "Code")]); package.targets[0].path!.append("s/Core"); print(["#,
            // In an extension of `Target`, which can name its own members alone.
            #".core]); extension Target { static var core: Target { target(name: name) } }; print(["#,
            #".target(name: "Core")]); extension Target { func move() { path = folder } }; print(["#,
            #".target(name: "Core", path: "Code")]); extension Target { func move() { path! += folder } }; print(["#,
            #".target(name: "Core", path: "Code")]); extension Target { func move() { path?.append("s") } }; print(["#,
        ].enumerated() {
            try writeCore(targets: targets)
            try linkFromAnywhere("Core/Computed\(number)", to: "Computed\(number)")

            XCTAssertTrue(try listing().contains(root + "/Shared/Computed\(number)/File.swift"), targets)
        }
    }

    /// Writes the package Core, whose targets are `targets`, as Swift code, and a project that references it.
    private func writeCore(targets: String) throws {
        try FileManager.default.createDirectory(atPath: root + "/Core", withIntermediateDirectories: true)
        try #"let package = Package(name: "Core", targets: [\#(targets)])"#
            .write(toFile: root + "/Core/Package.swift", atomically: true, encoding: .utf8)
        try writeProject(objects: [
            "MAIN": group(children: []),
            "CORE": ["isa": "XCLocalSwiftPackageReference", "relativePath": "Core"],
        ])
    }

    /// Makes a link at `path`, relative to the root, to a new folder `folder` in `Shared`.
    private func linkFromAnywhere(_ path: String, to folder: String) throws {
        let destination = root + "/Shared/" + folder
        try FileManager.default.createDirectory(atPath: destination, withIntermediateDirectories: true)
        try link(path, to: destination)
    }
}
