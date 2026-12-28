import Foundation
@testable import muterCore
import XCTest

/// The project's files that a local package outside it builds from there, in the tree of a test plan's copy (#548).
extension ProjectTreeTests {
    // As through a link among its target's: they are hashed as the project holds them, by its path from the copy.
    func test_theProjectsFilesThatAnOutsidePackageBuilds_countInAKeptCopy() async throws {
        let root = project
        project = "\(root)/App"
        let copy = "\(root)/App_mutated"
        let files = [
            "Package.swift": #".package(path: "../Kit")"#,
            "Modules/Side/Package.swift": #".target(name: "Side")"#,
            "Sources/All/One.swift": "one",
            "Sources/All/report.txt": "written by the run",
            "Sources/Up.swift": "up",
        ]
        try write(files)
        try write(files, in: copy)
        try write(["Sources/Up.swift": "now"])
        try write([
            "Package.swift": #"[.package(path: "../App/Modules/Side"), .target(name: "Kit")]"#,
        ], in: "\(root)/Kit")
        try FileManager.default.createDirectory(atPath: "\(root)/Kit/Sources/Kit", withIntermediateDirectories: true)
        try link("\(root)/Kit/Sources/Kit/All", to: "../../../App/Sources/All")
        try link("\(root)/Kit/Sources/Kit/Up.swift", to: "../../../App/Sources/Up.swift")
        let report = ["Sources/All/report.txt"]

        let ordinary = await fingerprint(hashingIn: copy, excluding: report) { _ in nil }
        let kept = await ProjectTree.fingerprint(
            listingIn: projectURL,
            hashingIn: URL(fileURLWithPath: copy),
            excluding: report,
            packagesInUse: { _ in nil },
            list: { _ in nil },
            comparingAKeptCopy: true
        )

        XCTAssertEqual(
            Set(kept.files.keys).subtracting(ordinary.files.keys),
            ["../App/Modules/Side/Package.swift", "../App/Sources/All/One.swift", "../App/Sources/Up.swift"]
        )
        XCTAssertEqual(Set(ordinary.files.keys).subtracting(kept.files.keys), [])
        XCTAssertEqual(kept.files["../App/Sources/Up.swift"], sha256("now"))
        XCTAssertEqual(kept.files["Sources/Up.swift"], sha256("up"))
    }

    // What a build writes there says nothing about what is tested, and SwiftPM's pins are the copy's.
    func test_theProjectsFilesBuiltOutside_leaveOutBuildFolders_andPins() async throws {
        let (copy, kit) = try writeProjectWithKit()
        try write([
            ".build/Gen.swift": "gen", "Derived/Gen.swift": "gen", "Sources/Up/Package.resolved": "{}",
            "Sources/Up/Up.swift": "up",
        ])
        for path in [".build/Gen.swift", "Derived/Gen.swift", "Sources/Up"] {
            try link("\(kit)/Sources/Kit/\(path.replacingOccurrences(of: "/", with: "-"))", to: project + "/" + path)
        }

        let tree = await keptCopy(at: copy, pruning: ["Derived"])

        XCTAssertEqual(tree.files.keys.filter { $0.hasPrefix("../App/") }, ["../App/Sources/Up/Up.swift"])
    }

    // A link to the project itself. The copy's files are those the plan recorded, but the package builds one added to
    // the project since.
    func test_theWholeProjectBuiltOutside_isListedAsItIsNow() async throws {
        let (copy, kit) = try writeProjectWithKit()
        try write(["Sources/C/new.c": "int new;"])
        try link("\(kit)/Sources/Kit/App", to: project)

        let tree = await keptCopy(at: copy, holding: ["Package.swift"])

        XCTAssertEqual(
            tree.files.keys.filter { !$0.hasPrefix("../Kit/") }.sorted(),
            ["../App/Package.swift", "../App/Sources/C/new.c", "Package.swift"]
        )
    }

    // The earlier session had no `-o`, so it recorded the report by both paths.
    func test_aReportLeftOutSince_isNoChange_whereAPackageBuildsTheProject() async throws {
        let (copy, kit) = try writeProjectWithKit()
        try write(["report.json": "{}"])
        try write(["report.json": "{}"], in: copy)
        try link("\(kit)/Sources/Kit/App", to: project)
        let earlier = await keptCopy(at: copy)
        XCTAssertNotNil(earlier.files["../App/report.json"])

        let tree = await keptCopy(at: copy, excluding: ["report.json"])

        XCTAssertEqual(tree.changes(since: earlier), [])
        let again = await keptCopy(at: copy, excluding: tree.excluded)
        XCTAssertEqual(again, tree, "the last session's are left out again")
    }

    /// A project in `App`, its copy, and a package outside, `Kit`, that the project uses.
    private func writeProjectWithKit() throws -> (copy: String, kit: String) {
        let root = project
        project = "\(root)/App"
        let copy = "\(root)/App_mutated"
        for folder in [project, copy] {
            try write(["Package.swift": #".package(path: "../Kit")"#], in: folder)
        }
        let kit = "\(root)/Kit"
        try write(["Package.swift": #".target(name: "Kit")"#, "Sources/Kit/Kit.swift": "kit"], in: kit)
        return (copy, kit)
    }

    /// The tree of the plan's copy at `copy`, which holds the files `held`, or those the project has.
    private func keptCopy(
        at copy: String,
        excluding excluded: [String] = [],
        pruning prunedFolders: Set<String> = [],
        holding held: [String]? = nil
    ) async -> ProjectTree {
        await ProjectTree.fingerprinting(
            listingIn: projectURL,
            hashingIn: URL(fileURLWithPath: copy),
            excluding: excluded,
            packagesInUse: { _ in nil },
            list: { _ in nil },
            pruning: prunedFolders,
            comparingAKeptCopy: true,
            holding: held
        ).tree
    }
}
