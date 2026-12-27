import Foundation
@testable import muterCore
import XCTest

/// The rarer ways a workspace names what it opens, each resolved as `xcodebuild -list` was seen to. Real folders: a
/// project, `App`, beside the packages its workspace names.
final class WorkspaceLocationsTests: XCTestCase {
    private let root = XCTestCase.unusedTemporaryPath()
    private let workspace = "App/App.xcworkspace/contents.xcworkspacedata"

    override func setUpWithError() throws {
        try super.setUpWithError()
        try FileManager.default.createDirectory(atPath: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(atPath: root)
        try super.tearDownWithError()
    }

    // An absolute path is one of its own after any kind, and so is one from `~`.
    func test_anAbsolutePath_isTakenAsItIs_whateverItsKind() throws {
        let home = "~".expandingTildeInPath
        let fromHome = "~" + String(repeating: "/..", count: home.split(separator: "/").count) + root
        try assertOpened(["../A", "../B", "../C", "../D", "../Libs/E", "../Libs/F"], by: """
        <FileRef location = "group:\(root)/A"/>
        <FileRef location = "container:\(fromHome)/B"/>
        <FileRef location = "self:\(root)/C"/>
        <FileRef location = "developer:\(root)/D"/>
        <Group location = "group:\(root)/Libs"><FileRef location = "group:E"/></Group>
        <Group location = "absolute:\(fromHome)/Libs"><FileRef location = "group:F"/></Group>
        """)
    }

    // The copy's workspace names the project's own code by such a path too, which is then built unmutated.
    func test_anAbsolutePathIntoTheProject_isNamedAsOne_whateverItsKind() throws {
        try write([
            "App/One/Package.swift": "",
            "App/Libs/Two/Package.swift": "",
            workspace: """
            <Workspace><FileRef location = "group:\(root)/App/One"/>
            <Group location = "container:\(root)/App/Libs"><FileRef location = "group:Two"/></Group></Workspace>
            """,
        ])

        XCTAssertEqual(
            OutsideProjectCode.namedByAbsolutePath(
                in: URL(fileURLWithPath: "\(root)/App"),
                listed: ["App.xcworkspace/contents.xcworkspacedata"]
            ),
            ["Libs/Two", "One"]
        )
    }

    // Whatever group it is in, a group starts from the workspace's folder when it has no location, one that names no
    // folder, or one where there is no folder, as when git kept none for a group that is empty.
    func test_aGroupThatLeadsNowhere_startsFromTheWorkspacesFolder() throws {
        let leadingNowhere = [
            "", "self:", "self:Sources", "Sources", "developer:Sources", "group:Gone", "absolute:Gone",
        ]
        let groups = ["<Group name = \"Only a name\">"] + leadingNowhere.map { "<Group location = \"\($0)\">" }
        for group in groups {
            try assertOpened(["../A"], by: """
            <Group location = "group:Sources">\(group)
              <FileRef location = "group:../A"/><FileRef location = "group:../../B"/>
            </Group></Group>
            """, group)
        }
    }

    // An `absolute:` path that isn't one starts from the workspace's folder too. After `self:`, or no kind, a relative
    // path opens nothing.
    func test_aRelativePath_startsFromTheWorkspacesFolder_afterAbsolute() throws {
        try assertOpened(["../A", "../Libs/E"], by: """
        <Group location = "group:Sources"><FileRef location = "absolute:../A"/></Group>
        <Group location = "absolute:../Libs"><FileRef location = "group:E"/></Group>
        <FileRef location = "self:../B"/>
        <FileRef location = "../C"/>
        """)
    }

    // The reader that finds the build files goes by the same rule.
    func test_theBuildFilesReader_startsAGroupWithoutALocationFromTheWorkspacesFolder() {
        let references = #"<Group location = "group:Sources"><Group name = "b"><FileRef location = "group:A"/></Group>"#
        let file = XcodeBuildConditions.BuildFile(
            name: "contents.xcworkspacedata",
            text: "<Workspace>\(references)</Group></Workspace>",
            path: "/src/App.xcworkspace/contents.xcworkspacedata"
        )

        XCTAssertEqual(XcodeBuildConditions.locations(inWorkspace: file), ["/src/A"])
    }

    /// Checks which packages outside the project a workspace with `locations` opens: there is one in each folder named.
    /// The project has a folder `Sources`.
    private func assertOpened(
        _ expected: [String],
        by locations: String,
        _ message: String = "",
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let packages = ["A", "B", "C", "D", "Libs/E", "Libs/F"].map { ("\($0)/Package.swift", "") }
        try write(Dictionary(uniqueKeysWithValues: packages))
        try write([
            "App/Sources/App.swift": "",
            workspace: "<Workspace version = \"1.0\">\(locations)</Workspace>",
        ])

        let references = OutsideProjectCode.workspaceReferences(
            outside: URL(fileURLWithPath: "\(root)/App"),
            workspaces: ["App.xcworkspace/contents.xcworkspacedata"]
        )

        XCTAssertEqual(references.map(\.relativePath).sorted(), expected, message, file: file, line: line)
    }

    private func write(_ files: [String: String]) throws {
        for (path, contents) in files {
            let url = URL(fileURLWithPath: "\(root)/\(path)")
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(contents.utf8).write(to: url)
        }
    }
}
