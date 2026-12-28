@testable import muterCore
import TestingExtensions
import XCTest

/// The search through packages outside the project, by links in it, with describe's answers made up.
final class SwiftPackageSearchTests: MuterTestCase {
    private var parent = ""
    private var root: FilePath { parent + "/App" }
    /// What describe says each package depends on, by its folder. It fails for any other.
    private var described: [FilePath: [FilePath]] = [:]

    override func setUpWithError() throws {
        try super.setUpWithError()
        parent = try makeTemporaryDirectory().canonicalPath
        process.commandResult = { [self] command in
            guard let path = command.firstIndex(of: "--package-path").map({ command[$0 + 1] }),
                  let dependencies = described[path]
            else {
                return CommandResult(status: 1, endedBySignal: false, output: "", errors: "error: no")
            }
            let named = dependencies.map { #"{"path": "\#($0)"}"# }.joined(separator: ", ")
            let output = #"{"path": "\#(path)", "dependencies": [\#(named)], "targets": []}"#
            return CommandResult(status: 0, endedBySignal: false, output: output, errors: "")
        }
    }

    // Describing a package takes seconds, so one that names no other, or none that can be in the project, isn't.
    func test_anOutsidePackageThatLeadsNowhereInTheProject_isntDescribed() async throws {
        try makePackage("App", naming: ["Packages/Kit"])
        try makePackage("Mid")
        try link("App/Packages/Kit", to: "../../Kit")
        try link("App/Packages/Mid", to: "../../Mid")

        for named in [[], ["../Mid"], ["../Gone"], ["../../../Mid"]] {
            try makePackage("Kit", naming: named)
            let commandsBefore = process.commandsRun.count

            let found = await packages()

            XCTAssertEqual(found, .success([root]), "\(named)")
            XCTAssertEqual(process.commandsRun.count - commandsBefore, 1, "\(named)")
        }
    }

    // SwiftPM loads what the project itself names, but not what only the tests of a package outside do, so a build can
    // work without that.
    func test_aPackageThatCantBeDescribed_failsTheSearch_onlyIfTheProjectNamesIt() async throws {
        try makePackage("App/Packages/Base")
        try link("App/Packages/Kit", to: "../../Kit")
        try makePackage("Kit", naming: ["../Base"])

        for (named, fails) in [
            (["Packages/Kit"], false), (["Packages/Kit", "Packages/Base"], true),
            (["Packages/Base", "Packages/Kit"], true),
        ] {
            try makePackage("App", naming: named)
            described[root + "/Packages/Base"] = nil

            let found = await packages()

            XCTAssertEqual(
                found,
                fails
                    ? .failure(.describeFailed(packagePath: root + "/Packages/Base", error: "error: no"))
                    : .success([root, parent + "/Kit"]),
                "\(named)"
            )
        }
    }

    // Below a package that leads there, one that names no other is left alone too.
    func test_belowAnOutsidePackage_onlyThoseThatNameOthersAreDescribed() async throws {
        try makePackage("App", naming: ["Packages/Kit"])
        try makePackage("App/Packages/Base")
        try makePackage("Kit", naming: ["../Leaf", "../Base"])
        try makePackage("Leaf")
        for name in ["Kit", "Leaf"] {
            try link("App/Packages/\(name)", to: "../../\(name)")
        }

        let found = await packages()

        XCTAssertEqual(found, .success([root, parent + "/Kit", root + "/Packages/Base"]))
    }

    // Each package links to all the later ones in a folder of its own, so the ways to the last double with each. It is
    // followed by the short ones, whichever is named first: what it names is found from its own place, not from there.
    func test_packagesThatLinkToEachOther_areFollowedByTheShortestOfTheirPaths() async throws {
        let count = 24
        for folder in ["App/Packages", ""] {
            let named = folder.isEmpty ? ["Packages/Kit"] : ["Packages/P\(count - 1)", "Packages/P0"]
            try makePackage("App", naming: named)
            try makePackage("App/Packages/Base")
            for index in 0 ..< count {
                let later = (index + 1 ..< count).map { "Deps/P\($0)" }
                let package = [folder, "P\(index)"].filter { !$0.isEmpty }.joined(separator: "/")
                try makePackage(package, naming: later + (index == count - 1 ? ["../Base"] : []))
                for path in later {
                    try link("\(package)/\(path)", to: "../../\(path.lastPathComponent)")
                }
            }

            let found = try await packages().get()

            XCTAssertTrue(found.contains(root + "/Packages/Base"), folder)
            // For the second time round, where a linked Kit uses the others, outside the project.
            if !folder.isEmpty {
                try FileManager.default.removeItem(atPath: root + "/Packages")
                try makePackage("Kit", naming: ["../P\(count - 1)", "../P0"])
                for name in ["Kit", "P0", "P\(count - 1)"] {
                    try link("App/Packages/\(name)", to: "../../\(name)")
                }
            }
        }
    }

    /// The paths of the packages found.
    private func packages() async -> Result<[FilePath], SwiftPackageSources.Failure> {
        var search = SwiftPackageSearch(
            root: root,
            testedBy: MuterConfiguration(executable: "/usr/bin/swift", arguments: ["test"])
        )
        return await search.packages(from: root, followingDependencies: true) { [process] in process }
            .map { $0.map(\.path) }
    }

    /// Makes the package in `folder`, whose manifest names those at the paths `named`, and which describe says depends
    /// on them.
    private func makePackage(_ folder: String, naming named: [FilePath] = []) throws {
        let path = parent + "/" + folder
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        let dependencies = named.map { ".package(path: \"\($0)\")" }.joined(separator: ", ")
        try "[\(dependencies)]".write(toFile: path + "/Package.swift", atomically: true, encoding: .utf8)
        described[path] = named.map { XcodeBuildConditions.lexicallyNormalized(path + "/" + $0) }
    }

    private func link(_ path: String, to destination: String) throws {
        let link = parent + "/" + path
        try FileManager.default.createDirectory(
            atPath: link.deletingLastPathComponent,
            withIntermediateDirectories: true
        )
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: destination)
    }
}
