import Foundation
@testable import muterCore
import XCTest

/// The local packages that a workspace, or a project's folder reference, opens: Xcode 27.3 was seen to build only those
/// that something the scheme builds uses.
extension XcodeTargetSourcesTests {
    private static let workspaceTest = ["-workspace", "App.xcworkspace", "-scheme", "App", "test"]

    // The smallest case: a workspace opens two packages, and the scheme builds and tests one of them.
    func test_aPackageTheWorkspaceOpens_thatTheSchemeDoesntBuild_isLeftOut() throws {
        try writePackages("Core", "Unused")
        try writeWorkspace(["group:Core", "group:Unused"])
        try writeWorkspaceScheme(containers: ["Core"])

        XCTAssertEqual(try packagesListed(), ["Core"])
    }

    // On a disk that ignores case, as macOS's does, a scheme can spell a package's folder in another case than the
    // workspace, as after only the case of its name was changed. Xcode builds it all the same.
    func test_aPackageTheSchemeNamesInAnotherCase_counts() throws {
        try writePackages("Core", "Unused")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: root + "/core"), "This disk tells cases apart.")
        for (opened, named) in [("Core", "core"), ("core", "Core")] {
            try writeWorkspace(["group:" + opened, "group:Unused"])
            try writeWorkspaceScheme(containers: [named])

            XCTAssertEqual(try packagesListed(), [opened])
        }
    }

    // Xcode writes that a scheme lets it make a test plan in every new one, but makes none when the scheme names a
    // target to test, though that is a package's.
    func test_aSchemeThatTestsAPackage_saysWhatItBuilds_thoughItLetsXcodeMakeATestPlan() throws {
        try writePackages("Core", "Unused")
        try writeWorkspace(["group:Core", "group:Unused"])
        let testable = """
        <Testables><TestableReference skipped = "NO"><BuildableReference BlueprintIdentifier = "CoreTests" \
        ReferencedContainer = "container:Core"/></TestableReference></Testables>
        """
        for (testables, packages) in [(testable, ["Core"]), ("", ["Core", "Unused"])] {
            try write(
                #"<Scheme><TestAction shouldAutocreateTestPlan = "YES">\#(testables)</TestAction></Scheme>"#,
                to: "App.xcworkspace/xcshareddata/xcschemes/App.xcscheme"
            )

            XCTAssertEqual(try packagesListed(), packages)
        }
    }

    // Xcode also builds a product, or a target in one, of a package that only another one's manifest leads to, but none
    // of its test targets, nor a package nothing leads to.
    func test_aPackageTheSchemeNames_thatOnlyAnOpenedOneDependsOn_countsUnlessByATestTarget() throws {
        try writePackage("Core", naming: ["../Middle"])
        try writePackage("Middle", naming: ["../Base", "../Core"])
        try writePackage("Base", product: #".library(name: "Kit", targets: ["Low"])], targets: ["#
            + #".target(name: "Low"), .testTarget(name: "BaseTests")"#)
        try writeProject(objects: [
            "MAIN": group(children: []),
            "CORE": ["isa": "XCLocalSwiftPackageReference", "relativePath": "Core"],
            "APP": target("App"),
        ])
        for (name, packages) in [("Kit", ["Base"]), ("Low", ["Base"]), ("BaseTests", [])] {
            for (locations, counted) in [
                (["group:Core", "group:App.xcodeproj"], packages), (["group:App.xcodeproj"], packages),
                (["group:Unused"], []),
            ] {
                try writePackages("Unused")
                try writeWorkspace(locations)
                try writeWorkspaceScheme(targets: [(name, "Base")])

                XCTAssertEqual(try packagesListed(), counted, "\(name), \(locations)")
            }
        }
    }

    // A path that a manifest computes can't be followed, and may lead to the package that the scheme names.
    func test_aPackageTheSchemeNames_counts_whenAnOpenedOneNamesOneByAPathItComputes() throws {
        try writePackages("Base", "Unused")
        try write(
            #"let package = Package(name: "Core", dependencies: [.package(path: up + "/Base")])"#,
            to: "Core/Package.swift"
        )
        try writeWorkspace(["group:Core", "group:Unused"])
        try writeWorkspaceScheme(containers: ["Base"])

        XCTAssertEqual(try packagesListed(), ["Base"])
    }

    // Of a package that a project's reference opens, a product whose name the manifest computes may be the one named.
    func test_aReferencedPackageTheSchemeNames_counts_whenItComputesAProductsName() throws {
        try writePackage("Core", product: #".library(name: prefix + "Kit", targets: ["Kit"])"#)
        try writeProject(objects: [
            "MAIN": group(children: []),
            "CORE": ["isa": "XCLocalSwiftPackageReference", "relativePath": "Core"],
        ])
        try writeWorkspace(["group:App.xcodeproj"])
        try writeWorkspaceScheme(targets: [("BigKit", "Core")])

        XCTAssertEqual(try packagesListed(), ["Core"])
    }

    // A build entry that doesn't say whether it builds for testing, as one a script writes, does.
    func test_aPackageABuildEntryNames_countsUnlessTheEntrySaysItDoesntBuildForTesting() throws {
        try writePackages("Core")
        try writeWorkspace(["group:Core"])
        for (attribute, packages) in [
            ("", ["Core"]), (#"buildForTesting = "YES""#, ["Core"]), (#"buildForTesting = "yes""#, ["Core"]),
            (#"buildForTesting = "NO""#, []),
        ] {
            try write(
                """
                <Scheme><BuildAction><BuildActionEntries><BuildActionEntry \(attribute)><BuildableReference \
                BlueprintIdentifier = "Core" ReferencedContainer = "container:Core"/></BuildActionEntry>\
                </BuildActionEntries></BuildAction></Scheme>
                """,
                to: "App.xcworkspace/xcshareddata/xcschemes/App.xcscheme"
            )

            XCTAssertEqual(try packagesListed(), packages, attribute)
        }
    }

    // The schemes of a package that a workspace opens are in its own folder, shared or the user's, and name it by an
    // empty path. With another of the same name in the workspace, xcodebuild was seen to take either.
    func test_aSchemeAnOpenedPackageHolds_isRead() throws {
        for folder in ["xcshareddata", "xcuserdata/\(NSUserName()).xcuserdatad"] {
            try writePackages("Core", "Unused", "Other")
            try writeWorkspace(["group:Core", "group:Unused", "group:Other"])
            try write(
                """
                <Scheme><TestAction><Testables><TestableReference><BuildableReference \
                BlueprintIdentifier = "CoreTests" ReferencedContainer = "container:"/></TestableReference></Testables>\
                </TestAction></Scheme>
                """,
                to: "Core/.swiftpm/xcode/\(folder)/xcschemes/App.xcscheme"
            )
            XCTAssertEqual(try packagesListed(), ["Core"], folder)

            try writeWorkspaceScheme(containers: ["Other"])
            XCTAssertEqual(try packagesListed(), ["Core", "Other", "Unused"], folder)
            try FileManager.default.removeItem(atPath: root + "/App.xcworkspace/xcshareddata")
            try FileManager.default.removeItem(atPath: root + "/Core")
        }
    }

    // A package's own workspace opens it, however the command spells the path. One spelled with a `.` was once looked
    // for without end.
    func test_aPackagesOwnWorkspace_namedByAPathWithDots_opensThePackage() throws {
        try writePackages("")
        try write(
            """
            <Scheme><TestAction><Testables><TestableReference><BuildableReference BlueprintIdentifier = "CoreTests" \
            ReferencedContainer = "container:"/></TestableReference></Testables></TestAction></Scheme>
            """,
            to: ".swiftpm/xcode/xcshareddata/xcschemes/App.xcscheme"
        )
        let workspace = ".swiftpm/xcode/package.xcworkspace"
        for path in [workspace, "./" + workspace, ".//" + workspace, "../\(root.lastPathComponent)/" + workspace] {
            let listing = try listing(arguments: ["-workspace", path, "-scheme", "App", "test"])

            XCTAssertEqual(listing.packagePaths, [root], path)
        }
    }

    // Xcode writes no package beside a product of one that a workspace or folder opens, and looks for it by its name.
    func test_onlyThePackageWithTheProductATargetUses_counts() throws {
        for (product, packages) in [
            ("Core", ["Computed", "Core"]),
            ("plugin:Lint", ["Computed", "Lint"]),
            // None declares it, so it may be of a package one of them depends on.
            ("Elsewhere", ["Computed", "Core", "Lint", "Tool", "Unused"]),
            ("Tool", ["Computed", "Tool"]),
        ] {
            try writePackages("Core", "Unused")
            try writePackage("Lint", product: #".plugin(name: "Lint", targets: ["Lint"])"#)
            try writePackage("Computed", product: #".library(name: prefix + "Kit", targets: ["Kit"])"#)
            // An executable target is a product without being declared one.
            try writePackage("Tool", product: #"]), print(.executableTarget(name: "Tool")), print(["#)
            try writeApp(using: ["isa": "XCSwiftPackageProductDependency", "productName": product])

            XCTAssertEqual(try packagesListed(), packages, product)
        }
    }

    // A product that moved to another package can still be said to be of the one it was in, or of a remote one. Xcode
    // finds it by its name. One that no local package declares is the package's that it is said to be of.
    func test_aProductSaidToBeOfAPackageThatDoesntHaveIt_countsThePackageThatDoes() throws {
        for (product, package, packages) in [
            ("Core", "UNUSED", ["Core", "Unused"]), ("Core", "REMOTE", ["Core"]), ("Core", "CORE", ["Core"]),
            ("Elsewhere", "UNUSED", ["Unused"]), ("Elsewhere", "REMOTE", []),
        ] {
            try writePackages("Core", "Unused")
            try writeProject(objects: [
                "MAIN": group(children: []),
                "CORE": ["isa": "XCLocalSwiftPackageReference", "relativePath": "Core"],
                "UNUSED": ["isa": "XCLocalSwiftPackageReference", "relativePath": "Unused"],
                "REMOTE": ["isa": "XCRemoteSwiftPackageReference", "repositoryURL": "https://example.com/Remote.git"],
                "PRODUCT": ["isa": "XCSwiftPackageProductDependency", "productName": product, "package": package],
                "TOOLPRODUCT": ["isa": "XCSwiftPackageProductDependency", "productName": "Core", "package": "CORE"],
                "TOOLOTHER": ["isa": "XCSwiftPackageProductDependency", "productName": "Unused", "package": "UNUSED"],
                "APP": target("App").merging(["packageProductDependencies": ["PRODUCT"]]) { _, new in new },
                "TOOL": target("Tool")
                    .merging(["packageProductDependencies": ["TOOLPRODUCT", "TOOLOTHER"]]) { _, new in new },
            ])
            try writeWorkspace(["group:App.xcodeproj"])
            try writeWorkspaceScheme(targets: [("APP", "App.xcodeproj")])

            XCTAssertEqual(try packagesListed(), packages, "\(product) of \(package)")
        }
    }

    // The package that has the product can be one that only another package's manifest leads to.
    func test_aProductSaidToBeOfAPackageThatDoesntHaveIt_isLookedForInWhatTheOpenedPackagesDependOn() throws {
        try writePackages("nested/Core", "Unused")
        try writePackage("nested/Middle", naming: ["../Core"])
        try writeProject(objects: [
            "MAIN": group(children: []),
            "UNUSED": ["isa": "XCLocalSwiftPackageReference", "relativePath": "Unused"],
            "PRODUCT": ["isa": "XCSwiftPackageProductDependency", "productName": "Core", "package": "UNUSED"],
            "APP": target("App").merging(["packageProductDependencies": ["PRODUCT"]]) { _, new in new },
        ])
        try writeWorkspace(["group:App.xcodeproj", "group:nested/Middle"])
        try writeWorkspaceScheme(targets: [("APP", "App.xcodeproj")])
        XCTAssertEqual(try packagesListed(), ["Unused", "nested/Core"])

        // One named by a path that is computed can't be looked in, so it can't be told.
        try write(
            #"let package = Package(name: "Middle", dependencies: [.package(path: "../\(name)")])"#,
            to: "nested/Middle/Package.swift"
        )
        XCTAssertNotNil(try listingFailure(arguments: Self.workspaceTest))
    }

    // A package that something built depends on counts, in place of another folder of its name.
    func test_anOpenedPackageThatOneThatCountsDependsOn_counts() throws {
        try writePackage("Core", naming: ["../elsewhere/base", "../linked/Kit"])
        try writePackage("Base", naming: ["../Deeper"])
        try writePackages("Deeper", "Kit", "Unused", "elsewhere/base")
        try link("linked", to: ".")
        try writeWorkspace(["group:Core", "group:Base", "group:Deeper", "group:Kit", "group:Unused"])
        try writeWorkspaceScheme(containers: ["Core"])

        XCTAssertEqual(try packagesListed(), ["Base", "Core", "Deeper", "Kit", "elsewhere/base"])
    }

    // An opened package stands in for a remote one of its name, which a remote package's own manifest can name, and
    // that isn't here to read.
    func test_everyOpenedPackage_counts_whenARemotePackageIsUsed() throws {
        try writePackages("Unused")
        try write(
            #"let package = Package(name: "Core", dependencies: [.package(url: "https://a.com/R", from: "1.0.0")])"#,
            to: "Core/Package.swift"
        )
        try writeWorkspace(["group:Core", "group:Unused"])
        try writeWorkspaceScheme(containers: ["Core"])
        XCTAssertEqual(try packagesListed(), ["Core", "Unused"])

        try writePackages("Core", "Unused")
        XCTAssertEqual(try packagesListed(), ["Core"])

        try writeApp(using: ["isa": "XCSwiftPackageProductDependency", "productName": "Remote", "package": "REMOTE"])
        XCTAssertEqual(try packagesListed(), ["Core", "Unused"])
    }

    // A project opens a package by a reference to its folder, or below a folder synced with a group.
    func test_aPackageAProjectOpens_thatNothingUses_isLeftOut() throws {
        try writePackages("Unused", "Synced/Unused2")
        try writeProject(objects: [
            "MAIN": group(children: ["UNUSED", "SYNCED", "APPFILE"]),
            "UNUSED": [
                "isa": "PBXFileReference", "lastKnownFileType": "wrapper", "path": "Unused", "sourceTree": "<group>",
            ],
            "SYNCED": ["isa": "PBXFileSystemSynchronizedRootGroup", "path": "Synced", "sourceTree": "<group>"],
            "APPFILE": fileReference("App.swift"),
            "APP": target("App", sources: ["APPFILE"]),
        ])
        try writeWorkspaceScheme(targets: [("APP", "App.xcodeproj")], in: root + "/App.xcodeproj")

        let listing = try listing(arguments: ["-project", "App.xcodeproj", "-scheme", "App", "test"])

        XCTAssertEqual(listing.packagePaths, [])
        XCTAssertEqual(listing.files, [root + "/App.swift"])
    }

    // A package that only a project references, and no target uses, may stand in for one a remote package names. One
    // that only a target the scheme doesn't build uses is left out.
    func test_aReferencedPackageNoTargetUses_counts_whenARemotePackageIsUsed() throws {
        try writePackages("Fork", "ForTheTool")
        for (package, packages) in [("REMOTE", ["Fork"]), ("NONE", [])] {
            try writeProject(objects: [
                "MAIN": group(children: []),
                "FORK": ["isa": "XCLocalSwiftPackageReference", "relativePath": "Fork"],
                "FORTHETOOL": ["isa": "XCLocalSwiftPackageReference", "relativePath": "ForTheTool"],
                "REMOTE": ["isa": "XCRemoteSwiftPackageReference", "repositoryURL": "https://example.com/Remote.git"],
                "PRODUCT": ["isa": "XCSwiftPackageProductDependency", "productName": "Remote", "package": "REMOTE"],
                "TOOLPRODUCT": [
                    "isa": "XCSwiftPackageProductDependency", "productName": "ForTheTool", "package": "FORTHETOOL",
                ],
                "APP": target("App")
                    .merging(["packageProductDependencies": package == "REMOTE" ? ["PRODUCT"] : []]) { _, new in new },
                "TOOL": target("Tool").merging(["packageProductDependencies": ["TOOLPRODUCT"]]) { _, new in new },
            ])
            try writeWorkspace(["group:App.xcodeproj"])
            try writeWorkspaceScheme(targets: [("APP", "App.xcodeproj")])

            XCTAssertEqual(try packagesListed(), packages, package)
        }
    }

    /// The packages that count of a test command that opens App.xcworkspace with the scheme App, by their paths.
    private func packagesListed() throws -> [String] {
        try listing(arguments: Self.workspaceTest).packagePaths
            .map { String($0.dropFirst(root.count + 1)) }
            .filter { !$0.hasPrefix("linked/") }
            .sorted()
    }

    private func writePackages(_ folders: String...) throws {
        for folder in folders {
            try writePackage(folder)
        }
    }

    /// Writes a workspace of App.xcodeproj and every package at the top of the root, whose scheme builds the target
    /// App, which uses the product `product`.
    private func writeApp(using product: [String: Any]) throws {
        try writeProject(objects: [
            "MAIN": group(children: []),
            "REMOTE": ["isa": "XCRemoteSwiftPackageReference", "repositoryURL": "https://example.com/Remote.git"],
            "PRODUCT": product,
            "APP": target("App").merging(["packageProductDependencies": ["PRODUCT"]]) { _, new in new },
        ])
        let packages = try FileManager.default.contentsOfDirectory(atPath: root).filter { name in
            FileManager.default.fileExists(atPath: "\(root)/\(name)/Package.swift")
        }
        try writeWorkspace((packages + ["App.xcodeproj"]).map { "group:" + $0 })
        try writeWorkspaceScheme(targets: [("APP", "App.xcodeproj")])
    }

    private func write(_ text: String, to path: String) throws {
        let file = root + "/" + path
        try FileManager.default.createDirectory(
            atPath: file.deletingLastPathComponent,
            withIntermediateDirectories: true
        )
        try text.write(toFile: file, atomically: true, encoding: .utf8)
    }
}
