import Foundation
@testable import muterCore
import XCTest

/// Which workspaces the test command may build with, in a real folder.
final class WorkspacesOpenedTests: XCTestCase {
    private let project = XCTestCase.unusedTemporaryPath()
    private let listed = [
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

    // Whether or not the listing holds it, as git may ignore a workspace that a tool generates.
    func test_xcodebuildOpensTheOneItNames() {
        XCTAssertEqual(
            opened(by: "/usr/bin/xcodebuild", ["-workspace", "Demo/Demo.xcworkspace", "test"]),
            ["Demo/Demo.xcworkspace"]
        )
        XCTAssertEqual(
            opened(by: "/usr/bin/xcodebuild", ["-workspace", "\(project)/Ignored.xcworkspace", "test"]),
            ["Ignored.xcworkspace"]
        )
        XCTAssertEqual(opened(by: "/usr/bin/xcodebuild", ["-project", "App.xcodeproj", "test"]), [])
    }

    // With neither named, xcodebuild takes the one project at the top of the folder, or else the one workspace.
    func test_xcodebuildOpensTheOneItPicks() throws {
        try makeFolder("App.xcworkspace")
        XCTAssertEqual(opened(by: "/usr/bin/xcodebuild", ["test"]), ["App.xcworkspace"])

        try makeFolder("App.xcodeproj")
        XCTAssertEqual(opened(by: "/usr/bin/xcodebuild", ["test"]), [])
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
        XCTAssertEqual(opened(by: "./test.sh", []), ["App.xcworkspace", "Demo/Demo.xcworkspace"])
        XCTAssertEqual(
            opened(by: "./test.sh", ["-workspace", "Ignored.xcworkspace"], buildSystem: .xcodebuild),
            ["App.xcworkspace", "Demo/Demo.xcworkspace", "Ignored.xcworkspace"]
        )
        XCTAssertEqual(
            opened(by: "./test.sh", ["-project", "App.xcodeproj"]),
            ["App.xcworkspace", "Demo/Demo.xcworkspace"]
        )
    }

    /// The workspaces opened, by their paths relative to the project.
    private func opened(
        by executable: String,
        _ arguments: [String],
        buildSystem: BuildSystem? = nil
    ) -> [String] {
        MuterConfiguration(executable: executable, arguments: arguments, buildSystem: buildSystem)
            .workspacesOpened(in: URL(fileURLWithPath: project), listed: listed)
            .map { $0.replacingOccurrences(of: project + "/", with: "") }
    }

    private func makeFolder(_ path: String) throws {
        try FileManager.default.createDirectory(atPath: "\(project)/\(path)", withIntermediateDirectories: true)
    }
}
