import Foundation
@testable import muterCore
import XCTest

/// Packages and projects reached through a symbolic link, which SwiftMutator has to look for where Xcode does.
extension XcodeTargetSourcesTests {
    // Xcode, as SwiftPM does, looks for what a package reached through a link names from the link, not from the folder
    // it points to: Core is in `shared`, but the Base it builds is the one beside the link.
    func test_whatALinkedPackageNames_isLookedForFromTheLink() throws {
        try writePackage("shared/Core", naming: ["../Base"])
        try link("work/Core", to: "../shared/Core")
        try writePackage("work/Base")
        try writePackage("shared/Base")
        try writePackage("work/App", naming: ["../Core"])

        // A project's package reference to the link, and a workspace's package that names it.
        try writeProject(objects: [
            "MAIN": group(children: []),
            "CORE": ["isa": "XCLocalSwiftPackageReference", "relativePath": "Core"],
        ], at: root + "/work/App.xcodeproj")
        try writeWorkspace(["group:work/App"])

        for arguments in [["-project", "work/App.xcodeproj", "test"], ["-workspace", "App.xcworkspace", "test"]] {
            let listing = try listing(arguments: arguments)

            XCTAssertTrue(listing.contains(root + "/shared/Core/Sources/Core/Core.swift"), "\(arguments)")
            XCTAssertTrue(listing.contains(root + "/work/Base/Sources/Base/Base.swift"), "\(arguments)")
            XCTAssertFalse(listing.contains(root + "/shared/Base/Sources/Base/Base.swift"), "\(arguments)")
        }
    }

    // A package in a folder reached through a link names its dependencies from the link too.
    func test_aPackageInALinkedFolder_namesItsDependenciesFromTheLink() throws {
        try writePackage("far/away/App", naming: ["../../Base"])
        try link("linked", to: "far/away")
        try writePackage("Base")
        try writePackage("far/Base")
        try writeWorkspace(["group:linked/App"])

        let listing = try listing(arguments: ["-workspace", "App.xcworkspace", "test"])

        XCTAssertTrue(listing.contains(root + "/Base/Sources/Base/Base.swift"))
        XCTAssertFalse(listing.contains(root + "/far/Base/Sources/Base/Base.swift"))
    }

    // A scheme that names a package the workspace opens, by another path, builds it as the workspace opened it, so
    // its dependencies are looked for from there alone.
    func test_aPackageTheSchemeNamesByAnotherPath_isFollowedAsTheWorkspaceOpenedIt() throws {
        try writePackage("far/away/App", naming: ["../../Base"])
        try link("linked", to: "far/away")
        try writePackage("Base")
        try writePackage("far/Base")
        try writeWorkspace(["group:far/away/App"])
        try writeWorkspaceScheme(containers: ["linked/App"])

        let listing = try listing(arguments: ["-workspace", "App.xcworkspace", "-scheme", "App", "test"])

        XCTAssertTrue(listing.contains(root + "/far/Base/Sources/Base/Base.swift"))
        XCTAssertFalse(listing.contains(root + "/Base/Sources/Base/Base.swift"))
    }

    // Xcode builds a package the scheme names only if the workspace or a project opens it: here a project's reference
    // that no target the scheme builds uses, which counts as that reference names it. One nothing opens isn't built.
    func test_aPackageTheSchemeNames_countsOnlyAsAProjectOrTheWorkspaceOpensIt() throws {
        try writePackage("far/away/Parsing", naming: ["../../Base"])
        try link("linked", to: "far/away")
        try writePackage("Base")
        try writePackage("far/Base")
        try writePackage("Unopened")
        try writeProject(objects: [
            "MAIN": group(children: ["APPFILE"]),
            "APPFILE": fileReference("App.swift"),
            "PARSING": ["isa": "XCLocalSwiftPackageReference", "relativePath": "far/away/Parsing"],
            "PARSINGPRODUCT": [
                "isa": "XCSwiftPackageProductDependency", "package": "PARSING", "productName": "Parsing",
            ],
            "APP": target("App", sources: ["APPFILE"]),
            "TOOL": target("Tool", type: "com.apple.product-type.tool")
                .merging(["packageProductDependencies": ["PARSINGPRODUCT"]]) { _, new in new },
        ])
        try writeWorkspaceScheme(
            containers: ["linked/Parsing", "Unopened"],
            targets: [("APP", "App.xcodeproj")],
            in: root + "/App.xcodeproj"
        )

        let listing = try listing(arguments: ["-project", "App.xcodeproj", "-scheme", "App", "test"])

        XCTAssertTrue(listing.contains(root + "/far/away/Parsing/Sources/Parsing/Parser.swift"))
        XCTAssertTrue(listing.contains(root + "/far/Base/Sources/Base/Base.swift"))
        XCTAssertFalse(listing.contains(root + "/Base/Sources/Base/Base.swift"))
        XCTAssertFalse(listing.contains(root + "/Unopened/Sources/Unopened/Unopened.swift"))
    }

    // A package the workspace opens is a root package, which Xcode builds in place of any other path to its folder:
    // here a project's reference through a link, from which its dependencies would be looked for elsewhere.
    func test_aPackageTheWorkspaceOpens_isFollowedFromThereAlone() throws {
        try writePackage("shared/Core", naming: ["../Base"])
        try link("work/Core", to: "../shared/Core")
        try writePackage("work/Base")
        try writePackage("shared/Base")
        try writeProject(objects: [
            "MAIN": group(children: []),
            "CORE": ["isa": "XCLocalSwiftPackageReference", "relativePath": "Core"],
        ], at: root + "/work/App.xcodeproj")
        try writeWorkspace(["group:work/App.xcodeproj", "group:shared/Core"])

        let listing = try listing(arguments: ["-workspace", "App.xcworkspace", "test"])

        XCTAssertTrue(listing.contains(root + "/shared/Base/Sources/Base/Base.swift"))
        XCTAssertFalse(listing.contains(root + "/work/Base/Sources/Base/Base.swift"))
    }

    // The same holds when a package the workspace opens is reached through another's manifest by a link.
    func test_aPackageTheWorkspaceOpens_isFollowedFromThereAlone_thoughAManifestNamesItByALink() throws {
        try writePackage("shared/Core", naming: ["../Base"])
        try link("work/Core", to: "../shared/Core")
        try writePackage("work/App", naming: ["../Core"])
        try writePackage("work/Base")
        try writePackage("shared/Base")
        try writeWorkspace(["group:shared/Core", "group:work/App"])

        let listing = try listing(arguments: ["-workspace", "App.xcworkspace", "test"])

        XCTAssertTrue(listing.contains(root + "/shared/Base/Sources/Base/Base.swift"))
        XCTAssertFalse(listing.contains(root + "/work/Base/Sources/Base/Base.swift"))
    }

    // Xcode takes a scheme's package for one a project opens when their paths match with the links in their folders
    // resolved: through a linked folder, but not by a path that is itself a link to it, unless the project names it
    // by that link too, and then its dependencies are looked for from the link.
    func test_aPackageTheSchemeNames_isTheOneAProjectOpensWhenTheirPathsMatchWithTheirFoldersResolved() throws {
        try writePackage("shared/Parsing", naming: ["../Base"])
        try link("work/Parsing", to: "../shared/Parsing")
        try link("linked", to: "shared")
        try writePackage("work/Base")
        try writePackage("shared/Base")
        let parser = root + "/shared/Parsing/Sources/Parsing/Parser.swift"

        for (reference, container, base) in [
            ("shared/Parsing", "work/Parsing", nil),
            ("shared/Parsing", "linked/Parsing", "shared"),
            ("work/Parsing", "work/Parsing", "work"),
        ] {
            try writeProject(objects: [
                "MAIN": group(children: ["APPFILE"]),
                "APPFILE": fileReference("App.swift"),
                "PARSING": ["isa": "XCLocalSwiftPackageReference", "relativePath": reference],
                "PARSINGPRODUCT": [
                    "isa": "XCSwiftPackageProductDependency", "package": "PARSING", "productName": "Parsing",
                ],
                "APP": target("App", sources: ["APPFILE"]),
                "TOOL": target("Tool", type: "com.apple.product-type.tool")
                    .merging(["packageProductDependencies": ["PARSINGPRODUCT"]]) { _, new in new },
            ])
            try writeWorkspaceScheme(
                containers: [container],
                targets: [("APP", "App.xcodeproj")],
                in: root + "/App.xcodeproj"
            )

            let listing = try listing(arguments: ["-project", "App.xcodeproj", "-scheme", "App", "test"])

            let label = "\(reference), \(container)"
            XCTAssertEqual(listing.contains(parser), base != nil, label)
            for folder in ["work", "shared"] {
                let file = root + "/\(folder)/Base/Sources/Base/Base.swift"
                XCTAssertEqual(listing.contains(file), folder == base, label)
            }
        }
    }

    // xcodebuild takes a workspace location's `..` off before it follows the links in it, so a package there is
    // looked for lexically, though nothing is where the link's `..` leads.
    func test_aWorkspaceLocationWithDotsAfterALink_isLookedForLexically() throws {
        try writePackage("Kit")
        try link("linked", to: "far/away")
        try FileManager.default.createDirectory(atPath: root + "/far/away", withIntermediateDirectories: true)
        try writeWorkspace(["group:linked/../Kit"])

        let listing = try listing(arguments: ["-workspace", "App.xcworkspace", "test"])

        XCTAssertTrue(listing.contains(root + "/Kit/Sources/Kit/Kit.swift"))
    }

    // Xcode doesn't open a package through a workspace entry, or a project's folder reference, that is itself a link
    // to it, though it does when the package is named another way too, as by a manifest.
    func test_aPackageAWorkspaceOrProjectNamesByALinkItself_isLeftOut() throws {
        try writePackage("shared/Core")
        try writePackage("shared/Kit")
        try link("work/Core", to: "../shared/Core")
        try link("work/Kit", to: "../shared/Kit")
        try writePackage("work/App", naming: ["../Kit"])
        try writeProject(objects: [
            "MAIN": group(children: ["CORE"]),
            "CORE": [
                "isa": "PBXFileReference", "lastKnownFileType": "wrapper", "path": "Core", "sourceTree": "<group>",
            ],
        ], at: root + "/work/App.xcodeproj")
        try writeWorkspace(["group:work/App.xcodeproj", "group:work/App", "group:work/Core", "group:work/Kit"])

        let listing = try listing(arguments: ["-workspace", "App.xcworkspace", "test"])

        XCTAssertFalse(listing.contains(root + "/shared/Core/Sources/Core/Core.swift"))
        XCTAssertTrue(listing.contains(root + "/shared/Kit/Sources/Kit/Kit.swift"))
    }

    // A workspace entry that is itself a link to a package is left out with a slash at its end too.
    func test_aWorkspaceEntryThatIsALinkWithASlash_isLeftOut() throws {
        try writePackage("shared/Core")
        try writePackage("shared/Kit")
        try link("work/Core", to: "../shared/Core")
        try writeWorkspace(["group:work/Core/", "group:shared/Kit"])

        let listing = try listing(arguments: ["-workspace", "App.xcworkspace", "test"])

        XCTAssertFalse(listing.contains(root + "/shared/Core/Sources/Core/Core.swift"))
        XCTAssertTrue(listing.contains(root + "/shared/Kit/Sources/Kit/Kit.swift"))
    }

    // A synced folder that holds a manifest counts for its own files: Xcode compiles them into the target, and builds
    // none of the packages the manifest names.
    func test_aSyncedFolderWithAManifest_countsForItsFilesAlone() throws {
        try writePackage("Lib", naming: ["../Base"])
        try writePackage("Base")
        try writeProject(objects: [
            "MAIN": group(children: ["LIBFOLDER"]),
            "LIBFOLDER": ["isa": "PBXFileSystemSynchronizedRootGroup", "path": "Lib", "sourceTree": "<group>"],
            "APP": target("App", folders: ["LIBFOLDER"]),
        ])

        let listing = try listing()

        XCTAssertTrue(listing.contains(root + "/Lib/Sources/Lib/Lib.swift"))
        XCTAssertFalse(listing.contains(root + "/Base/Sources/Base/Base.swift"))
    }

    // Xcode opens the packages below a synced folder, at any depth, as it does one a folder reference names, whether a
    // target owns the folder or not. Not one inside another package.
    func test_thePackagesBelowASyncedFolder_count() throws {
        try writePackage("Packages/Core")
        try writePackage("Packages/More/Deeper/Kit", naming: ["../../../../Base"])
        try writePackage("Packages/Core/Examples/Demo", naming: ["../../../../Unused"])
        try writePackage("Base")
        try writePackage("Unused")
        try writeProject(objects: [
            "MAIN": group(children: ["PACKAGES"]),
            "PACKAGES": ["isa": "PBXFileSystemSynchronizedRootGroup", "path": "Packages", "sourceTree": "<group>"],
        ])

        let listing = try listing()

        XCTAssertTrue(listing.contains(root + "/Packages/Core/Sources/Core/Core.swift"))
        XCTAssertTrue(listing.contains(root + "/Packages/More/Deeper/Kit/Sources/Kit/Kit.swift"))
        XCTAssertTrue(listing.contains(root + "/Base/Sources/Base/Base.swift"))
        XCTAssertFalse(listing.contains(root + "/Unused/Sources/Unused/Unused.swift"))
    }

    // Through a link back to a folder above, each time round a circle is a new path, so the search stops at a package
    // it has already come through. xcodebuild refuses such a circle unless it is in a branch that isn't taken.
    func test_aCircleThroughALink_ends() throws {
        try writePackage("Base", naming: ["next/Core"])
        try link("Base/next", to: "..")
        try writePackage("Core", naming: ["../Base"])
        try writeProject(objects: [
            "MAIN": group(children: []),
            "BASE": ["isa": "XCLocalSwiftPackageReference", "relativePath": "Base"],
        ])

        // Base, and Core by `next/Core`; without the check, as many as the paths are long enough for.
        XCTAssertEqual(try listing().packagePaths.count, 2)
    }

    // On the way through Core, the search stops at the Core that Kit names by another link, as it came through it. On
    // the way through Middle it goes on there, to the Base beside that link, whichever way comes first.
    func test_aPackageACircleStoppedTheSearchAt_isFollowedOnAWayWithoutIt() throws {
        try writePackage("shared/Core", naming: ["../Base", "../../Kit"])
        try link("one/Core", to: "../shared/Core")
        try link("two/Core", to: "../shared/Core")
        try writePackage("one/Base")
        try writePackage("two/Base")
        try writePackage("Kit", naming: ["../two/Core"])

        // The packages a project references are followed in the order of their paths.
        for middle in ["first/Middle", "way/Middle"] {
            try writePackage(middle, naming: ["../../Kit"])
            try writeProject(objects: [
                "MAIN": group(children: []),
                "CORE": ["isa": "XCLocalSwiftPackageReference", "relativePath": "one/Core"],
                "MIDDLE": ["isa": "XCLocalSwiftPackageReference", "relativePath": middle],
            ])

            let listing = try listing()

            XCTAssertTrue(listing.contains(root + "/one/Base/Sources/Base/Base.swift"), middle)
            XCTAssertTrue(listing.contains(root + "/two/Base/Sources/Base/Base.swift"), middle)
        }
    }

    // Xcode takes a local package for a remote one of the same name by the name of the link it is reached by, not the
    // name of the folder the link points to.
    func test_aLinkedPackageStandingInForARemoteOne_goesByTheLinksName() throws {
        try writePackage("Forks/yams-fork")
        try link("Vendor/Yams", to: "../Forks/yams-fork")
        try writeProject(objects: [
            "MAIN": group(children: ["APPFILE"]),
            "APPFILE": fileReference("App.swift"),
            "YAMS": ["isa": "XCLocalSwiftPackageReference", "relativePath": "Vendor/Yams"],
            "YAMSREMOTE": [
                "isa": "XCRemoteSwiftPackageReference", "repositoryURL": "https://example.com/jpsim/Yams.git",
            ],
            "YAMSPRODUCT": ["isa": "XCSwiftPackageProductDependency", "package": "YAMS", "productName": "Yams"],
            "APP": target("App", sources: ["APPFILE"]),
            "TOOL": target("Tool", type: "com.apple.product-type.tool")
                .merging(["packageProductDependencies": ["YAMSPRODUCT"]]) { _, new in new },
        ])
        try writeWorkspaceScheme(targets: [("APP", "App.xcodeproj")], in: root + "/App.xcodeproj")

        let listing = try listing(arguments: ["-project", "App.xcodeproj", "-scheme", "App", "test"])

        XCTAssertTrue(listing.contains(root + "/Forks/yams-fork/Sources/Yams/Yams.swift"))
    }

    /// Writes a package manifest in `folder`, relative to the root, that depends on the local packages at `paths` and
    /// declares one product, `product` as Swift code, or else a library named after the folder.
    func writePackage(_ folder: String, naming paths: [String] = [], product: String? = nil) throws {
        let path = root + (folder.hasPrefix("/") ? "" : "/") + folder
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        let dependencies = paths.map { #".package(path: "\#($0)")"# }.joined(separator: ", ")
        let name = path.lastPathComponent
        let declared = product ?? #".library(name: "\#(name)", targets: ["\#(name)"])"#
        try #"let package = Package(name: "\#(name)", products: [\#(declared)], dependencies: [\#(dependencies)])"#
            .write(toFile: path + "/Package.swift", atomically: true, encoding: .utf8)
    }

    /// Makes a symbolic link at `path`, relative to the root, to `destination`, relative to the link's folder.
    func link(_ path: String, to destination: String) throws {
        let folder = (root + "/" + path).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: root + "/" + path, withDestinationPath: destination)
    }

    /// Writes the shared scheme App of `container`, App.xcworkspace by default, whose build action builds for testing
    /// the packages in `containers`, relative to the folder that holds it, by the products of their folders' names, and
    /// the targets `targets`, by ID and
    /// container.
    func writeWorkspaceScheme(
        containers: [String] = [],
        targets: [(id: String, container: String)] = [],
        in container: String? = nil
    ) throws {
        let entries = containers.map { ($0.lastPathComponent, $0) } + targets
        let references = entries.map { entry in
            #"<BuildActionEntry buildForTesting = "YES"><BuildableReference BlueprintIdentifier = "\#(entry.0)" "#
                + #"ReferencedContainer = "container:\#(entry.1)"/></BuildActionEntry>"#
        }
        let scheme = """
        <?xml version="1.0" encoding="UTF-8"?>
        <Scheme><BuildAction><BuildActionEntries>\(references.joined())</BuildActionEntries></BuildAction></Scheme>
        """
        let folder = (container ?? root + "/App.xcworkspace") + "/xcshareddata/xcschemes"
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try scheme.write(toFile: folder + "/App.xcscheme", atomically: true, encoding: .utf8)
    }
}
