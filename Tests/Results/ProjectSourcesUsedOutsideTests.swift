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
        XCTAssertEqual(places(builtBy: "Kit"), [])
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

    // Of what a target's link leads to, all counts, of any type; one in what no target builds from doesn't.
    func test_places_areWhatTheTargetsLinksLeadToInTheProject() throws {
        for (path, destination, places) in [
            ("Kit/Sources/Kit/Side.swift", "project/Sources/Side/Side.swift", ["Sources/Side/Side.swift"]),
            ("Kit/Sources/Kit/README.md", "project/README.md", ["README.md"]),
            ("Kit/Sources/Kit/Gone.swift", "project/Sources/Side/Gone.swift", ["Sources/Side/Gone.swift"]),
            // A folder, with where the links in it lead in the project.
            ("Kit/Sources/Kit/Side", "project/Sources/Side", ["README.md", "Sources/Side"]),
            // The project itself, or a folder that holds it.
            ("Kit/Sources/Kit/App", "project", [""]),
            ("Kit/Sources/Kit/All", "", [""]),
            // It leads out of the project again, but can be pointed elsewhere there.
            ("Kit/Sources/Kit/Linked.swift", "project/Sources/Side/Linked.swift", ["Sources/Side/Linked.swift"]),
            ("Kit/Sources/Kit/Copied", "project_mutated/Sources", []),
            ("Kit/Sources/Kit/Beside", "project_beside", []),
            ("Kit/Sources/Kit/Old/Side.swift", "project/Sources/Side/Side.swift", []),
            ("Kit/Tests/KitTests/Side.swift", "project/Sources/Side/Side.swift", []),
            ("Kit/Examples", "project/Sources", []),
        ] {
            try link(path, to: destination)
            try link("project/Sources/Side/README.md", to: "project/README.md")

            XCTAssertEqual(self.places(builtBy: "Kit"), places, "\(path) to \(destination)")
            try FileManager.default.removeItem(atPath: root + "/" + path)
            try FileManager.default.removeItem(atPath: root + "/project/Sources/Side/README.md")
        }
        XCTAssertEqual(places(builtBy: "Kit"), [], "without a link")
    }

    func test_places_areThoseOfThePackagesNamedToo_andAPackageInTheProject() throws {
        let manifest = #"[.target(name: "Kit"), .package(path: "../Naming"), .package(path: "../Linking")]"#
        try write(manifest, to: "Kit/Package.swift")
        try write(#"[.target(name: "Base"), .package(path: "../Low")]"#, to: "project/Packages/Base/Package.swift")
        try write(#"[.target(name: "Low")]"#, to: "project/Packages/Low/Package.swift")

        XCTAssertEqual(places(builtBy: "Kit"), ["Packages/Base", "Packages/Low", "Sources/Side/Side.swift"])
    }

    // One reached by a link is listed by the link already, but what its links lead to isn't.
    func test_places_leaveOutAPackageInTheProjectReachedByALink() throws {
        try link("Base", to: "project/Packages/Base")
        try link("project/Packages/Base/Sources/Base/Side.swift", to: "project/Sources/Side/Side.swift")

        XCTAssertEqual(places(builtBy: "Base"), ["Sources/Side/Side.swift"])
    }

    func test_places_areATargetsFolder_andAManifest_inTheProject() throws {
        try write(#"[.target(name: "Kit", path: "App/Sources/Side")]"#, to: "project/Kit.swift")
        try FileManager.default.removeItem(atPath: root + "/Kit/Package.swift")
        try link("Kit/Package.swift", to: "project/Kit.swift")
        try link("Kit/App", to: "project")

        XCTAssertEqual(places(builtBy: "Kit"), ["Kit.swift", "Sources/Side"])
    }

    // A linked folder that holds the link can be anywhere in the packages followed, but no other folder is looked in.
    func test_places_areWhatLinksInALinkedFolderLeadTo() throws {
        try write(#"[.target(name: "Kit"), .package(path: "../Two")]"#, to: "Kit/Package.swift")
        try write(#"[.target(name: "Two")]"#, to: "Two/Package.swift")
        for (folder, places) in [
            ("Kit/Shared", ["Sources/Side/Side.swift"]),
            ("Two/Shared", ["Sources/Side/Side.swift"]),
            ("Elsewhere/Shared", []),
        ] {
            try write("", to: folder + "/Shared.swift")
            try link(folder + "/Side.swift", to: "project/Sources/Side/Side.swift")
            // They go round in a circle.
            try link(folder + "/Back", to: folder)
            try link("Kit/Sources/Kit/Shared", to: folder)

            XCTAssertEqual(self.places(builtBy: "Kit"), places, folder)
            try FileManager.default.removeItem(atPath: root + "/Kit/Sources/Kit/Shared")
        }
    }

    // As `swift build --scratch-path out` makes one in the package: no target builds what it leads to.
    func test_places_leaveOutLinksOutsideTheTargetsOfANamedPackage() throws {
        try write("", to: "project/Packages/Base/out/Products/Debug/Base.o")
        try link("project/Packages/Base/out/debug", to: "project/Packages/Base/out/Products/Debug")

        XCTAssertEqual(places(builtBy: "Naming"), ["Packages/Base"])
    }

    func test_places_nameAFolderALinkReachesByItsParent_byItsOwnPath() throws {
        try link("Kit/Sources/Kit/Side", to: "project/Sources/Side")
        try FileManager.default.createSymbolicLink(
            atPath: root + "/project/Sources/Side/Up",
            withDestinationPath: "../../Packages/Base/.."
        )

        XCTAssertEqual(places(builtBy: "Kit"), ["Packages", "Sources/Side"])
    }

    // The folder that holds the project is a package too, here named by one beside the project.
    func test_places_areTheTargetFoldersOfAPackageAroundTheProject() throws {
        try write(#"[.target(name: "Kit"), .package(path: "..")]"#, to: "Kit/Package.swift")
        for (target, places) in [
            (#".target(name: "Side", path: "project/Sources/Side")"#, ["Sources/Side"]),
            (#".target(name: "All", path: ".", sources: ["project/Sources/Side"])"#, [""]),
            (#".target(name: "All", path: ".", exclude: ["project", "Linking"])"#, []),
            (#".target(name: "Lib")"#, []),
        ] {
            try write("[\(target)]", to: "Package.swift")

            XCTAssertEqual(self.places(builtBy: "Kit"), places, target)
        }
    }

    private func places(builtBy package: String) -> [String] {
        sut.placesInTheProject(builtByPackagesAt: [root + "/" + package])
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
