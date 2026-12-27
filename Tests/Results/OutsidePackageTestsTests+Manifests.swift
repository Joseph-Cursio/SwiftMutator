@testable import muterCore
import XCTest

/// What a manifest says of its targets, and what it leaves unsaid.
extension OutsidePackageTestsTests {
    // An Xcode scheme can run an outside package's tests, which test the project's code if their package depends on one
    // in the project. Without a package there, they can't.
    func test_whatAnotherBuildSystemMayRun_isNoTest() throws {
        let test = "../Core/Tests/CoreTests/CoreTests.swift"
        try write(["../Core/Package.swift": Self.core, test: ""])
        let outside = ["../Core/Package.swift": "1", test: "1"]
        let withAPackage = outside.merging(["Model/Package.swift": "1"]) { $1 }

        for (trees, buildSystem, isATest) in [
            ([withAPackage, withAPackage], BuildSystem.swift, true),
            ([outside, outside], .xcodebuild, true),
            ([withAPackage, outside], .xcodebuild, false),
            ([outside, withAPackage], .xcodebuild, false),
            ([withAPackage, withAPackage], .unknown, false),
        ] {
            XCTAssertEqual(sut(trees, testedBy: buildSystem).contains(test), isATest, "\(buildSystem) \(trees)")
        }
    }

    // Swift may use the manifest that doesn't say, or that can't be read.
    func test_whenOneOfTheManifestsDoesntSay_nothingIsATest() throws {
        let other = "../Core/Package@swift-6.0.swift"
        try write(["../Core/Package.swift": Self.core, "../Core/Tests/CoreTests/CoreTests.swift": ""])
        XCTAssertEqual(try ownTests(), ["../Core/Tests/CoreTests/CoreTests.swift"])
        for manifest in ["makeTargets()", #"[.target(name: name), .testTarget(name: "CoreTests")]"#] {
            try write([other: manifest])

            XCTAssertEqual(try ownTests(), [], manifest)
        }

        try Data([0x2F, 0x2F, 0xFF, 0xFE, 0x0A]).write(to: URL(fileURLWithPath: project + "/" + other))

        XCTAssertEqual(try ownTests(), [], "not UTF-8")
    }

    // The targets are in an argument of the package, and only `dependencies:` holds dependencies.
    func test_aWholeManifest_declaresItsTargets() throws {
        try write([
            "../Core/Package.swift": """
            let package = Package(name: "Core", targets: [
                .target(name: "Core", exclude: ["Tests"]),
                .target(name: "Core", path: "Sources/Core/Tests/Support"),
                .testTarget(name: "CoreTests", dependencies: [.target(name: "Core")], path: "Sources/Core/Tests"),
            ])
            """,
            "../Core/Sources/Core/Core.swift": "",
            "../Core/Sources/Core/Tests/CoreTests.swift": "",
            "../Core/Sources/Core/Tests/Support/Support.swift": "",
        ])

        XCTAssertEqual(try ownTests(), ["../Core/Sources/Core/Tests/CoreTests.swift"])
    }

    // What a target excludes can be changed once it is made, so the literals don't say.
    func test_whenTheManifestMayChangeTheExclusions_noneCounts() throws {
        for change in [
            #"core.exclude = ["Tests/Old"]"#,
            "core.exclude.removeAll()",
            "package.targets[0].resources = resources",
            #"core[keyPath: \.exclude] = []"#,
            "extension Target { func all() { exclude = [] } }",
            "extension Target { func all() { exclude.removeAll() } }",
        ] {
            try write([
                "../Core/Package.swift": """
                let core = Target.target(name: "Core", path: ".", exclude: ["Tests"])
                let targets = [core, .testTarget(name: "CoreTests")]
                \(change)
                """,
                "../Core/Tests/CoreTests/CoreTests.swift": "",
            ])

            XCTAssertEqual(try ownTests(), [], change)
        }
    }

    // The dependency has neither the path nor the exclusions of the target it names, which the manifest declares too.
    func test_aTargetNamedAsADependency_isNoOtherTarget() throws {
        for (target, tests) in [
            (#".target(name: "Core", exclude: ["Tests"])"#, ["../Core/Sources/Core/Tests/CoreTests.swift"]),
            (#".target(name: "Core", path: "Sources/Core/Code")"#, ["../Core/Sources/Core/Tests/CoreTests.swift"]),
            // Nothing else says where this one is.
            (#".target(name: "Kit", path: "Kit")"#, []),
        ] {
            try write([
                "../Core/Package.swift": """
                [\(target),
                 .testTarget(name: "CoreTests", dependencies: [.target(name: "Core")], path: "Sources/Core/Tests")]
                """,
                "../Core/Sources/Core/Code/Core.swift": "",
                "../Core/Sources/Core/Tests/CoreTests.swift": "",
            ])

            XCTAssertEqual(try ownTests(), tests, target)
        }
    }

    // It says what the libraries are built from.
    func test_aManifest_isNoTest_evenInATestTargetsFolder() throws {
        try write([
            "../Core/Package.swift": """
            [.target(name: "Core", path: "Sources"), .testTarget(name: "CoreTests", path: ".", exclude: ["Sources"])]
            """,
            "../Core/Package@swift-6.0.swift": Self.core,
            "../Core/CoreTests.swift": "",
            "../Core/Sources/Core/Core.swift": "",
        ])

        XCTAssertEqual(try ownTests(), ["../Core/CoreTests.swift"])
    }

    // Even on a disk that ignores the case, SwiftPM takes `Kit` for no folder of the target `kit`, and gives a
    // manifest's one target all of `Sources`.
    func test_aTargetWhoseFolderIsInAnotherCase_hasTheFolderAroundIt() throws {
        for (name, tests) in [("Kit", ["../Core/Sources/KitTests/KitTests.swift"]), ("kit", [])] {
            try write([
                "../Core/Package.swift": """
                [.target(name: "\(name)"), .testTarget(name: "KitTests", path: "Sources/KitTests")]
                """,
                "../Core/Sources/Kit/Kit.swift": "",
                "../Core/Sources/KitTests/KitTests.swift": "",
            ])

            XCTAssertEqual(try ownTests(), tests, name)
        }
    }
}
