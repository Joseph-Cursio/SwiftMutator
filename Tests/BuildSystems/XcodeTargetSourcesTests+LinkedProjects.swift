import Foundation
@testable import muterCore
import XCTest

/// Projects reached through a symbolic link or by a path with `..`, which SwiftMutator reads where xcodebuild does.
extension XcodeTargetSourcesTests {
    // xcodebuild reads a project the test command opens itself where its links lead, and one a workspace names from
    // its folder with links resolved, which leaves a project file that is itself a link where the link is. Its paths
    // with `..` go from there.
    func test_aProjectReachedThroughALink_isReadWhereXcodeReadsIt() throws {
        try writeProject(objects: [
            "MAIN": group(children: ["EXTRA"]),
            "EXTRA": fileReference("../Common/Extra.swift"),
            "BASE": ["isa": "XCLocalSwiftPackageReference", "relativePath": "../Base"],
            "APP": target("App", sources: ["EXTRA"]),
        ], at: root + "/far/away/App.xcodeproj")
        try link("linked", to: "far/away")
        try link("work/App.xcodeproj", to: "../far/away/App.xcodeproj")
        for folder in ["far", ""] {
            try writePackage(folder + "/Base")
        }
        try writeWorkspace(["group:work/App.xcodeproj"])

        for arguments in [["-project", "linked/App.xcodeproj", "test"], ["-project", "work/App.xcodeproj", "test"]] {
            let listing = try listing(arguments: arguments)

            XCTAssertEqual(listing.files, [root + "/far/Common/Extra.swift"], "\(arguments)")
            XCTAssertTrue(listing.contains(root + "/far/Base/Sources/Base/Base.swift"), "\(arguments)")
            XCTAssertFalse(listing.contains(root + "/Base/Sources/Base/Base.swift"), "\(arguments)")
        }
        let listing = try listing(arguments: ["-workspace", "App.xcworkspace", "test"])

        XCTAssertEqual(listing.files, [root + "/Common/Extra.swift"])
        XCTAssertTrue(listing.contains(root + "/Base/Sources/Base/Base.swift"))
        XCTAssertFalse(listing.contains(root + "/far/Base/Sources/Base/Base.swift"))
    }

    // A project another project references through a link is read from its folder with links resolved, as one a
    // workspace names.
    func test_aProjectAnotherReferencesThroughALink_isReadFromItsResolvedFolder() throws {
        try writeProject(objects: [
            "MAIN": group(children: ["EXTRA"]),
            "EXTRA": fileReference("../Common/Extra.swift"),
            "APP": target("App", sources: ["EXTRA"]),
        ], at: root + "/far/away/App.xcodeproj")
        try link("linked", to: "far/away")
        try writeProject(objects: [
            "MAIN": group(children: ["APPPROJECT"]),
            "APPPROJECT": [
                "isa": "PBXFileReference", "lastKnownFileType": "wrapper.pb-project", "path": "linked/App.xcodeproj",
                "sourceTree": "<group>",
            ],
        ], at: root + "/Host.xcodeproj")

        XCTAssertEqual(try listing(arguments: ["-project", "Host.xcodeproj", "test"]).files, [
            root + "/far/Common/Extra.swift",
        ])
    }

    // A scheme's paths go from where xcodebuild reads its project: where its links lead when the test command opens
    // it, beside a project file that is itself a link when a workspace names it.
    func test_aSchemesPaths_goFromWhereXcodeReadsItsProject() throws {
        for folder in ["work", "shared"] {
            try writePackage(folder + "/Parsing")
        }
        try writeProject(objects: [
            "MAIN": group(children: ["APPFILE"]),
            "APPFILE": fileReference("App.swift"),
            "PARSING": ["isa": "XCLocalSwiftPackageReference", "relativePath": "../Parsing"],
            "PARSINGPRODUCT": [
                "isa": "XCSwiftPackageProductDependency", "package": "PARSING", "productName": "Parsing",
            ],
            "APP": target("App", sources: ["APPFILE"]),
            "TOOL": target("Tool", type: "com.apple.product-type.tool")
                .merging(["packageProductDependencies": ["PARSINGPRODUCT"]]) { _, new in new },
        ], at: root + "/shared/App/App.xcodeproj")
        try writeWorkspaceScheme(
            containers: ["../Parsing"],
            targets: [("APP", "App.xcodeproj")],
            in: root + "/shared/App/App.xcodeproj"
        )
        try link("linked/App", to: "../shared/App")
        try link("work/App/App.xcodeproj", to: "../../shared/App/App.xcodeproj")
        try writeWorkspace(["group:work/App/App.xcodeproj"])

        for (arguments, built) in [
            (["-project", "linked/App/App.xcodeproj", "-scheme", "App", "test"], "shared"),
            (["-workspace", "App.xcworkspace", "-scheme", "App", "test"], "work"),
        ] {
            let listing = try listing(arguments: arguments)

            for folder in ["work", "shared"] {
                let file = root + "/\(folder)/Parsing/Sources/Parsing/Parser.swift"
                XCTAssertEqual(listing.contains(file), folder == built, "\(arguments)")
            }
        }
    }

    // xcodebuild resolves the links in the workspace's own path before it takes a location's `..`, and takes the
    // `..` in a location before it resolves the links in the rest.
    func test_aWorkspacesLocationsWithDots_goWhereXcodeTakesThem() throws {
        try writeProject(objects: [
            "MAIN": group(children: ["MODEL"]),
            "MODEL": fileReference("Model.swift"),
            "APP": target("App", sources: ["MODEL"]),
        ], at: root + "/App.xcodeproj")
        try writeProject(objects: [
            "MAIN": group(children: ["MODEL"]),
            "MODEL": fileReference("Model.swift"),
            "APP": target("App", sources: ["MODEL"]),
        ], at: root + "/far/App.xcodeproj")
        try link("linked", to: "far/away")
        try writePackage("Kit")
        try writePackage("far/Kit")
        try writeWorkspace(["group:linked/../App.xcodeproj", "group:linked/../Kit"])
        try FileManager.default.createDirectory(atPath: root + "/far/away", withIntermediateDirectories: true)
        try FileManager.default.copyItem(atPath: root + "/App.xcworkspace", toPath: root + "/far/away/W.xcworkspace")
        try #"<?xml version="1.0"?><Workspace version="1.0"><FileRef location="group:../Kit"></FileRef></Workspace>"#
            .write(toFile: root + "/far/away/W.xcworkspace/contents.xcworkspacedata", atomically: true, encoding: .utf8)

        try writeWorkspaceScheme(containers: ["Kit"], targets: [("APP", "App.xcodeproj")])

        let named = try listing(arguments: ["-workspace", "App.xcworkspace", "-scheme", "App", "test"])

        XCTAssertEqual(named.files, [root + "/Model.swift"])
        XCTAssertTrue(named.contains(root + "/Kit/Sources/Kit/Kit.swift"))
        XCTAssertFalse(named.contains(root + "/far/Kit/Sources/Kit/Kit.swift"))

        let throughALink = try listing(arguments: ["-workspace", "linked/W.xcworkspace", "test"])

        XCTAssertTrue(throughALink.contains(root + "/far/Kit/Sources/Kit/Kit.swift"))
        XCTAssertFalse(throughALink.contains(root + "/Kit/Sources/Kit/Kit.swift"))
    }
}
