import Foundation
@testable import muterCore
import XCTest

/// Which workspaces and projects the test command may build with, in a real folder.
final class ContainersOpenedTests: XCTestCase {
    private let project = XCTestCase.unusedTemporaryPath()
    private let listed = [
        "App.xcodeproj/project.pbxproj",
        "App.xcodeproj/project.xcworkspace/contents.xcworkspacedata",
        "App.xcworkspace/contents.xcworkspacedata",
        "Demo/Demo.xcworkspace/contents.xcworkspacedata",
        "Sources/App.swift",
    ]

    override func setUpWithError() throws {
        try super.setUpWithError()
        try FileManager.default.createDirectory(atPath: project, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(atPath: project)
        try super.tearDownWithError()
    }

    func test_swiftOpensNone() {
        XCTAssertEqual(opened(by: "/usr/bin/swift", ["test"]), [])
    }

    // Whether or not the listing holds it, as git may ignore one that a tool generates.
    func test_xcodebuildOpensTheOneItNames() {
        XCTAssertEqual(
            opened(by: "/usr/bin/xcodebuild", ["-workspace", "Demo/Demo.xcworkspace", "test"]),
            ["Demo/Demo.xcworkspace"]
        )
        XCTAssertEqual(
            opened(by: "/usr/bin/xcodebuild", ["-workspace", "\(project)/Ignored.xcworkspace", "test"]),
            ["Ignored.xcworkspace"]
        )
        XCTAssertEqual(opened(by: "/usr/bin/xcodebuild", ["-project", "App.xcodeproj", "test"]), ["App.xcodeproj"])
        XCTAssertEqual(
            opened(by: "/usr/bin/xcodebuild", ["-project", "Ignored.xcodeproj", "test"]),
            ["Ignored.xcodeproj"]
        )
    }

    // With neither named, xcodebuild takes the one project at the top of the folder, or else the one workspace.
    func test_xcodebuildOpensTheOneItPicks() throws {
        try makeFolder("App.xcworkspace")
        XCTAssertEqual(opened(by: "/usr/bin/xcodebuild", ["test"]), ["App.xcworkspace"])

        try makeFolder("App.xcodeproj")
        XCTAssertEqual(opened(by: "/usr/bin/xcodebuild", ["test"]), ["App.xcodeproj"])
    }

    // With neither at the top of the folder, xcodebuild opens the Swift package there, not a demo's workspace in it.
    // It refuses to pick one of several.
    func test_xcodebuildOpensNone_whenThereIsNoneAtTheTop_orItRefusesToPick() throws {
        XCTAssertEqual(opened(by: "/usr/bin/xcodebuild", ["-scheme", "Kit", "test"]), [])

        try makeFolder("App.xcworkspace")
        try makeFolder("Other.xcworkspace")
        XCTAssertEqual(opened(by: "/usr/bin/xcodebuild", ["test"]), [])
    }

    // `buildSystem` says what a script runs, but not with which arguments.
    func test_aScriptMayOpenEachListedOne_andTheOneItsArgumentsName() {
        let listedOnes = ["App.xcodeproj", "App.xcworkspace", "Demo/Demo.xcworkspace"]
        XCTAssertEqual(opened(by: "./test.sh", []), listedOnes)
        XCTAssertEqual(
            opened(by: "./test.sh", ["-workspace", "Ignored.xcworkspace"], buildSystem: .xcodebuild),
            listedOnes + ["Ignored.xcworkspace"]
        )
        for arguments in [
            ["-project", "Deep/Ignored.xcodeproj"], ["Deep/Ignored.xcodeproj/", "test"],
            ["--project=./Deep/Ignored.xcodeproj"], ["PROJECT=\(project)/Deep/Ignored.xcodeproj"],
        ] {
            let found = opened(by: "./test.sh", arguments)
            XCTAssertTrue(found.contains("Deep/Ignored.xcodeproj"), "\(arguments): \(found)")
        }
        XCTAssertEqual(
            opened(by: "./test.sh", ["-project", "A.xcodeproj", "-project", "B.xcodeproj"]),
            ["A.xcodeproj", "App.xcodeproj", "App.xcworkspace", "B.xcodeproj", "Demo/Demo.xcworkspace"]
        )
    }

    // xcodebuild follows a link before a `..` after it, and other tools may take the `..` off first.
    func test_aPathThatLeavesALinkedFolder_isTakenBothWays() throws {
        try makeFolder("Deep/Folder")
        try makeFolder("Deep/Ignored.xcodeproj")
        try FileManager.default.createSymbolicLink(atPath: "\(project)/Link", withDestinationPath: "Deep/Folder")

        let found = MuterConfiguration(executable: "./test.sh", arguments: ["Link/../Ignored.xcodeproj"])
            .containersOpened(in: URL(fileURLWithPath: project), listed: [])
            .map(\.path)

        XCTAssertEqual(Set(found), ["\(project)/Ignored.xcodeproj", "\(project)/Deep/Ignored.xcodeproj".canonicalPath])
    }

    // It runs `swift test`, which opens none.
    func test_aScriptThatRunsSwift_opensNone() throws {
        try makeFolder("App.xcodeproj")

        XCTAssertEqual(opened(by: "./test.sh", ["-project", "App.xcodeproj"], buildSystem: .swift), [])
    }

    // A tool generates them there, and git may ignore them, so nothing else tells that a script opens one.
    func test_aScriptMayOpenEachAtTheTopOfTheFolder() throws {
        for path in ["App.xcodeproj", "Generated.xcodeproj", "Generated.xcworkspace", "Deep/Ignored.xcodeproj"] {
            try makeFolder(path)
        }

        XCTAssertEqual(opened(by: "./test.sh", []), [
            "App.xcodeproj", "App.xcworkspace", "Demo/Demo.xcworkspace", "Generated.xcodeproj", "Generated.xcworkspace",
        ])
        XCTAssertEqual(opened(by: "/usr/bin/swift", ["test"]), [])
    }

    /// The workspaces and projects opened, by their paths relative to the project.
    private func opened(
        by executable: String,
        _ arguments: [String],
        buildSystem: BuildSystem? = nil
    ) -> [String] {
        MuterConfiguration(executable: executable, arguments: arguments, buildSystem: buildSystem)
            .containersOpened(in: URL(fileURLWithPath: project), listed: listed)
            .map { container in
                XCTAssertEqual(container.isWorkspace, container.path.hasSuffix(".xcworkspace"))
                return container.path.replacingOccurrences(of: project + "/", with: "")
            }
    }

    private func makeFolder(_ path: String) throws {
        try FileManager.default.createDirectory(atPath: "\(project)/\(path)", withIntermediateDirectories: true)
    }
}
