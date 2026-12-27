import Foundation
@testable import muterCore
import XCTest

/// Whether an outside package's links have it compile the project's own source files (#442).
final class ProjectSourcesUsedOutsideTests: MuterTestCase {
    private static let kit = #"[.target(name: "Kit", exclude: ["Old"]), .testTarget(name: "KitTests")]"#
    private var root = ""

    override func setUpWithError() throws {
        try super.setUpWithError()
        root = try makeTemporaryDirectory()
        for (path, contents) in [
            "Kit/Package.swift": Self.kit,
            "Kit/Sources/Kit/Kit.swift": "",
            "Kit/Sources/Kit/Old/Old.swift": "",
            "Kit/Tests/KitTests/KitTests.swift": "",
            "Other/Sources/Other.swift": "",
            "Linking/Package.swift": #"[.target(name: "Linking")]"#,
            "Linking/Sources/Linking/Linking.swift": "",
            "Naming/Package.swift": #"[.target(name: "Naming"), .package(path: "../project/Packages/Base")]"#,
            "Naming/Sources/Naming/Naming.swift": "",
            "Sources/Lib/Lib.swift": "",
            "Sources/Linked/Linked.swift": "",
            "project/README.md": "",
            "project/Packages/Base/Package.swift": #"[.target(name: "Base")]"#,
            "project/Sources/Side/Side.swift": "",
            "project_beside/Sources/Beside.swift": "",
            "project_mutated/Sources/Side/Side.swift": "",
        ] {
            try write(contents, to: path)
        }
        try link("project/Sources/Side/Linked.swift", to: "Other/Sources/Other.swift")
        try link("Linking/Sources/Linking/Side.swift", to: "project/Sources/Side/Side.swift")
    }

    func test_aLinkAmongATargetsFiles_toASourceFileOrAFolder_isOne() throws {
        for (path, destination, isOne) in [
            ("Kit/Sources/Kit/Side.swift", "project/Sources/Side/Side.swift", true),
            ("Kit/Sources/Kit/Side", "project/Sources/Side", true),
            ("Kit/Sources/Kit/Side", "project_mutated/Sources/Side", true),
            ("Kit/Sources/Kit/App", "project", true),
            // It holds the project.
            ("Kit/Sources/Kit/All", "", true),
            // Nothing is built from it now, but the file can have been there when the results were tested.
            ("Kit/Sources/Kit/Gone.swift", "project/Sources/Side/Gone.swift", true),
            // It is a link itself, out of the project, that can be pointed elsewhere.
            ("Kit/Sources/Kit/Linked.swift", "project/Sources/Side/Linked.swift", true),
            // The targets narrow nothing for a change to another kind of file.
            ("Kit/Sources/Kit/README.md", "project/README.md", false),
            ("Kit/Sources/Kit/Other", "Other/Sources", false),
            // Its path starts as the project's does.
            ("Kit/Sources/Kit/Beside", "project_beside", false),
            ("Kit/Sources/Kit/Circle.swift", "Kit/Sources/Kit/Circle.swift", false),
            // No target that the project can build has these.
            ("Kit/Sources/Kit/Old/Side.swift", "project/Sources/Side/Side.swift", false),
            ("Kit/Tests/KitTests/Side.swift", "project/Sources/Side/Side.swift", false),
            ("Kit/Examples", "project/Sources", false),
        ] {
            try link(path, to: destination)

            let found = areThere()
            XCTAssertEqual(found, isOne, "\(path) to \(destination)")
            try FileManager.default.removeItem(atPath: root + "/" + path)
        }
        let without = areThere()
        XCTAssertFalse(without, "without a link")
    }

    // The target's folder has no link in it, but is in the project.
    func test_aTargetWhoseFolderIsReachedThroughALink_isOne() throws {
        try write(#"[.target(name: "Kit", path: "App/Sources/Side")]"#, to: "Kit/Package.swift")
        try link("Kit/App", to: "project")

        let found = areThere()

        XCTAssertTrue(found)
    }

    func test_whenTheManifestDoesntSay_anyLinkInThePackageCounts() throws {
        try write("makeTargets()", to: "Kit/Package.swift")
        let without = areThere()
        try link("Kit/Code", to: "project/Sources")

        let with = areThere()

        XCTAssertFalse(without)
        XCTAssertTrue(with)
    }

    // Only describe names a package by a path that the project's manifest computes, or whose folder holds the project,
    // as an example app's does. Most such packages compile nothing of the project's.
    func test_aPackageThatOnlyDescribeNames_countsAsAnyOther() throws {
        try link("Sources/Linked/Side.swift", to: "project/Sources/Side/Side.swift")
        let excluded = #""project", "project_mutated", "Sources/Linked", "Linking""#
        for (manifest, isOne) in [
            (#"[.target(name: "Lib")]"#, false),
            (#"[.target(name: "Lib", path: ".", exclude: [\#(excluded)])]"#, false),
            (#"[.target(name: "Lib", path: ".")]"#, true),
            (#"[.target(name: "Lib"), .target(name: "Linked")]"#, true),
            (#"[.target(name: "Lib", path: "project/Sources/Side")]"#, true),
            (#"[.target(name: "Lib"), .package(path: "project/Packages/Base")]"#, true),
            (#"[.target(name: "Lib"), .package(path: up + "/Base")]"#, true),
            // The one it names links to a source file, or names a package in the project.
            (#"[.target(name: "Lib"), .package(path: "Linking")]"#, true),
            (#"[.target(name: "Lib"), .package(path: "Naming")]"#, true),
            (#"[.target(name: "Lib"), .package(path: "Kit")]"#, false),
        ] {
            try write(manifest, to: "Package.swift")

            let found = sut.areThere(inPackagesAt: [root])

            XCTAssertEqual(found, isOne, manifest)
        }
    }

    // Kit names the package whose folder holds the project.
    func test_aPackageThatHoldsTheProject_countsWhenAnotherOutsideNamesIt() throws {
        try link("Sources/Linked/Side.swift", to: "project/Sources/Side/Side.swift")
        try write(#"[.target(name: "Kit"), .package(name: "Root", path: "..")]"#, to: "Kit/Package.swift")
        for (manifest, isOne) in [
            (#"[.target(name: "Lib"), .package(path: "Kit")]"#, false),
            (#"[.target(name: "Lib"), .target(name: "Linked")]"#, true),
            (#"[.target(name: "Lib", path: "project/Sources/Side")]"#, true),
        ] {
            try write(manifest, to: "Package.swift")

            XCTAssertEqual(areThere(), isOne, manifest)
        }
    }

    // SwiftPM looks for what a package names from the link that leads to it.
    func test_aPackageThatALinkGivesTwoPaths_isFollowedFromEach() throws {
        try write(#"[.target(name: "Naming"), .package(path: "../Next")]"#, to: "Naming/Package.swift")
        try write(#"[.target(name: "Linking")]"#, to: "Next/Package.swift")
        try link("Nested/Naming", to: "Naming")
        try link("Nested/Next", to: "Linking")

        XCTAssertFalse(sut.areThere(inPackagesAt: [root + "/Naming"]))
        XCTAssertTrue(sut.areThere(inPackagesAt: [root + "/Nested/Naming", root + "/Naming"]))
        XCTAssertTrue(sut.areThere(inPackagesAt: [root + "/Naming", root + "/Nested/Naming"]))
    }

    func test_packagesThatNameEachOtherThroughALink_comeToAnEnd() throws {
        try write(#"[.target(name: "Kit"), .package(path: "Again")]"#, to: "Kit/Package.swift")
        try link("Kit/Again", to: "Kit")

        XCTAssertFalse(areThere())
    }

    // The link outside leads to one in the project that leads out again, each by a relative path.
    func test_aChainOfRelativeLinksThroughTheProject_isOne() throws {
        for (path, destination) in [
            ("project/Sources/Side/Chain.swift", "../../../Other/Sources/Other.swift"),
            ("Kit/Sources/Kit/Chain.swift", "../../../project/Sources/Side/Chain.swift"),
        ] {
            try FileManager.default.createSymbolicLink(atPath: root + "/" + path, withDestinationPath: destination)
        }

        XCTAssertTrue(areThere())
    }

    private var sut: ProjectSourcesUsedOutside {
        ProjectSourcesUsedOutside(
            project: URL(fileURLWithPath: root + "/project"),
            copy: URL(fileURLWithPath: root + "/project_mutated")
        )
    }

    private func areThere() -> Bool {
        sut.areThere(inPackagesAt: [root + "/Kit"])
    }

    private func write(_ contents: String, to path: String) throws {
        let file = URL(fileURLWithPath: root + "/" + path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: file)
    }

    private func link(_ path: String, to destination: String) throws {
        try FileManager.default.createDirectory(
            atPath: (root + "/" + path).deletingLastPathComponent,
            withIntermediateDirectories: true
        )
        try FileManager.default.createSymbolicLink(
            atPath: root + "/" + path,
            withDestinationPath: root + "/" + destination
        )
    }
}
