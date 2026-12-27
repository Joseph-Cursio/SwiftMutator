@testable import muterCore
import XCTest

/// Links to and among a package's own tests.
extension OutsidePackageTestsTests {
    // A source file can be a link to a file in a test target's folder, or be in a folder that is one. The link's own
    // entry in the tree doesn't change with the file (#543).
    func test_whatALinkLeadsTo_isNoTest() throws {
        try write([
            "../Core/Package.swift": Self.core,
            "../Core/Sources/Core/Core.swift": "",
            "../Core/Tests/CoreTests/CoreTests.swift": "",
            "../Core/Tests/CoreTests/Folder/InAFolder.swift": "",
            "../Core/Tests/CoreTests/FolderBeside/Beside.swift": "",
            "../Core/Tests/CoreTests/FromCore.swift": "",
            "../Core/Tests/CoreTests/FromTheProject.swift": "",
        ])
        try link("../Core/Sources/Core/FromCore.swift", to: "../../Tests/CoreTests/FromCore.swift")
        try link("../Core/Sources/Core/Folder", to: "../../Tests/CoreTests/Folder")
        try link("Linked.swift", to: "../Core/Tests/CoreTests/FromTheProject.swift")

        XCTAssertEqual(try ownTests(), [
            "../Core/Tests/CoreTests/CoreTests.swift",
            "../Core/Tests/CoreTests/FolderBeside/Beside.swift",
        ])
    }

    // SwiftPM only warns of a link that leads nowhere, and builds without the file.
    func test_whatALinkLedTo_isNoTest_onceItIsGone() throws {
        try write([
            "../Core/Package.swift": Self.core,
            "../Core/Sources/Core/Core.swift": "",
            "../Core/Tests/CoreTests/CoreTests.swift": "",
        ])
        try link("../Core/Sources/Core/Extra.swift", to: "../../Tests/CoreTests/Extra.swift")
        try link("../Core/Sources/Core/More.swift", to: project + "/../Core/Tests/CoreTests/More.swift")
        let more = "../Core/Tests/CoreTests/More.swift"
        let (gone, test) = ("../Core/Tests/CoreTests/Extra.swift", "../Core/Tests/CoreTests/OldTests.swift")
        let manifest = ["../Core/Package.swift": "1"]
        let sut = sut([manifest.merging([gone: "1", more: "1", test: "1"]) { $1 }, manifest])

        XCTAssertFalse(sut.contains(gone))
        XCTAssertFalse(sut.contains(more), "by an absolute path")
        XCTAssertTrue(sut.contains(test))
    }

    // Git doesn't list a link it ignores, so no tree has it, but SwiftPM compiles what it leads to.
    func test_whatALinkInNoTreeLeadsTo_isNoTest() throws {
        try write([
            "../Core/Package.swift": Self.core,
            "../Core/Sources/Core/Core.swift": "",
            "../Core/Tests/CoreTests/Shared/Shared.swift": "",
        ])
        try link("../Core/Sources/Core/Shared", to: "../../Tests/CoreTests/Shared")
        let shared = "../Core/Tests/CoreTests/Shared/Shared.swift"

        XCTAssertFalse(sut([["../Core/Package.swift": "1", shared: "1"]]).contains(shared))
    }

    // No target builds from a link that it excludes, nor from one among build products.
    func test_whatALinkThatNothingBuildsFromLeadsTo_staysATest() throws {
        for (folder, exclude) in [(".build", ""), ("Sources/Core/Old", #", exclude: ["Old"]"#)] {
            try write([
                "../Core/Package.swift": #"[.target(name: "Core"\#(exclude)), .testTarget(name: "CoreTests")]"#,
                "../Core/Sources/Core/Core.swift": "",
                "../Core/Tests/CoreTests/CoreTests.swift": "",
                "../Core/Tests/CoreTests/Net/Package.swift": Self.core,
                "../Core/Tests/CoreTests/Net/Tests/CoreTests/NetTests.swift": "",
                "../Core/\(folder)/file": "",
            ])
            // Only a package's folder, so that the link itself isn't looked at but as one of the target's.
            try link("../Core/\(folder)/Net", to: "\(project)/../Core/Tests/CoreTests/Net")
            let test = "../Core/Tests/CoreTests/Net/Tests/CoreTests/NetTests.swift"
            let tree = [
                "../Core/Package.swift": "1", "../Core/Tests/CoreTests/Net/Package.swift": "1",
                "../Core/\(folder)/Net/Package.swift": "1", test: "1",
            ]

            XCTAssertTrue(sut([tree]).contains(test), folder)
            try FileManager.default.removeItem(atPath: "\(project)/../Core/\(folder)/Net")
        }
    }

    // One can be in the project, or in another package, just as well.
    func test_whatALinkInNoTreeLeadsTo_fromElsewhere_isNoTest() throws {
        for folder in ["Tests/AppTests", "../Net/Sources/Net"] {
            try write([
                "../Core/Package.swift": Self.core,
                "../Core/Tests/CoreTests/CoreTests.swift": "",
                "../Core/Tests/CoreTests/Shared/Shared.swift": "",
                "../Net/Package.swift": #"[.target(name: "Net")]"#,
                "\(folder)/Code.swift": "",
            ])
            let shared = "../Core/Tests/CoreTests/Shared/Shared.swift"
            let test = "../Core/Tests/CoreTests/CoreTests.swift"
            let tree = ["../Core/Package.swift": "1", "../Net/Package.swift": "1", shared: "1", test: "1"]
            XCTAssertTrue(sut([tree]).contains(shared), folder)

            let link = folder + "/Shared"
            try self.link(link, to: project + "/" + shared)

            XCTAssertFalse(sut([tree]).contains(shared), folder)
            XCTAssertTrue(sut([tree]).contains(test), folder)
            try FileManager.default.removeItem(atPath: project + "/" + link)
        }
    }

    // A package can name another by a link in its own folder. The other's manifest says which files are its tests, but
    // not when a target has the link among its sources.
    func test_aLinkThatIsAPackagesFolder_leavesItsTestsTests() throws {
        for (folder, tests) in [("Deps", true), ("Sources/Core", false)] {
            try write([
                "../Core/Package.swift": Self.core,
                "../Core/\(folder)/Code.swift": "",
                "../Net/Package.swift": Self.core,
                "../Net/Tests/CoreTests/NetTests.swift": "",
            ])
            try link("../Core/\(folder)/Net", to: project + "/../Net")
            let test = "../Core/\(folder)/Net/Tests/CoreTests/NetTests.swift"
            let tree = ["../Core/Package.swift": "1", "../Core/\(folder)/Net/Package.swift": "1", test: "1"]

            XCTAssertEqual(sut([tree]).contains(test), tests, folder)
            try FileManager.default.removeItem(atPath: project + "/../Core/\(folder)/Net")
        }
    }

    // The project may name a package by a link to its folder, and a package's fixtures may link to a folder above them.
    // Its manifest still says which files are tests.
    func test_aLinkToThePackageItself_leavesItsTestsTests() throws {
        try write(["../Core/Package.swift": Self.core, "../Core/Tests/CoreTests/CoreTests.swift": ""])
        try link("Core", to: "../Core")
        try link("../Core/Tests/CoreTests/Root", to: "../../..")

        XCTAssertEqual(try ownTests(), ["../Core/Tests/CoreTests/CoreTests.swift"])
    }

    // It may be a package's folder, which leads to another package once it is pointed elsewhere, or isn't there now.
    func test_aLink_isNoTest_inEitherTree() throws {
        try write(["../Core/Package.swift": Self.core, "../Core/Tests/CoreTests/CoreTests.swift": ""])
        let link = "../Core/Tests/CoreTests/Net"
        let (with, without) = (["../Core/Package.swift": "1", link: "link:1"], ["../Core/Package.swift": "1"])

        XCTAssertFalse(sut([with, without]).contains(link))
        XCTAssertFalse(sut([without, with]).contains(link))
    }
}
