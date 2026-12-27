@testable import muterCore
import XCTest

extension ProjectTreeTests {
    // Each way through the links is a path of its own, and the ways here number some 300,000: following each would
    // take minutes.
    func test_packagesThatReachEachOtherThroughTheirOwnLinks_areEachFollowedOnce() async throws {
        let root = project
        project = "\(root)/App"
        try write(["Package.swift": #".package(path: "../All/Q10")"#])
        let names = (10...37).map { "Q\($0)" }
        for (index, name) in names.enumerated() {
            let next = names[(index + 1)...].prefix(2)
            try write(["All/\(name)/Package.swift": manifest(naming: next.map { "links/\($0)" })], in: root)
            for other in next {
                try link("\(root)/All/\(name)/links/\(other)", to: "../../\(other)")
            }
        }

        let found = await localPackages()

        XCTAssertEqual(found, names.indices.map { "../All/" + names[...$0].joined(separator: "/links/") })
    }

    // What climbs out of a package's folder leads elsewhere from each link to it, however far below it is named.
    func test_whatClimbsOutOfALinkedPackage_isFollowedFromEachLink() async throws {
        let root = project
        project = "\(root)/App"
        try write(["Package.swift": #"[.package(path: "../One/Core"), .package(path: "../Two/Core")]"#])
        try write([
            "Shared/Core/Package.swift": #".package(path: "Inner")"#,
            "Shared/Core/Inner/Package.swift": #".package(path: "../../Base")"#,
            "Two/Base/Package.swift": "base",
        ], in: root)
        try link("\(root)/One/Core", to: "../Shared/Core")
        try link("\(root)/Two/Core", to: "../Shared/Core")

        let found = await localPackages()

        XCTAssertEqual(found, ["../One/Core", "../One/Core/Inner", "../Two/Base"])
    }

    // From One/Core this comes back to that folder, by its name, but from the other link it doesn't.
    func test_whatClimbsOutOfALinkedPackage_andBackByName_isFollowedFromEachLink() async throws {
        let root = project
        project = "\(root)/App"
        try write(["Package.swift": #"[.package(path: "../One/Core"), .package(path: "../Two/deep/Core")]"#])
        try write([
            "Shared/Core/Package.swift": #".package(path: "../../One/Core/Inner")"#,
            "Shared/Core/Inner/Package.swift": "inner",
            "Two/One/Core/Inner/Package.swift": "another",
        ], in: root)
        try link("\(root)/One/Core", to: "../Shared/Core")
        try link("\(root)/Two/deep/Core", to: "../../Shared/Core")

        let found = await localPackages()

        XCTAssertEqual(found, ["../One/Core", "../One/Core/Inner", "../Two/One/Core/Inner"])
    }

    // `Early` names the package, but doesn't use it, so the path from there isn't one the tests build it by.
    func test_aPackageFollowedByOnePath_isntListedByAnotherFromAPackageThatDoesntUseIt() async throws {
        let root = project
        project = "\(root)/App"
        try write(["Package.swift": #"[.package(path: "../Late"), .package(path: "../Early")]"#])
        try write([
            "Early/Package.swift": #".package(path: "links/Core")"#,
            "Late/Package.swift": #".package(path: "links/Core")"#,
            "Core/Package.swift": "core",
        ], in: root)
        for name in ["Early", "Late"] {
            try link("\(root)/\(name)/links/Core", to: "../../Core")
        }
        let early = "\(root)/Early".canonicalPath

        let found = await localPackages { $0.path.canonicalPath == early ? [] : nil }

        XCTAssertEqual(found, ["../Early", "../Late", "../Late/links/Core"])
    }

    // One/N/Inner is known by its path when One/N is followed, which still has to tell that it climbs out.
    func test_whatClimbsOutOfALinkedPackage_belowOneFollowedBefore_isFollowedFromEachLink() async throws {
        let root = project
        project = "\(root)/App"
        try write(["Package.swift": manifest(naming: ["../One/N/Inner", "../One/N", "../Two/N"])])
        try write([
            "Shared/N/Package.swift": #".package(path: "Inner")"#,
            "Shared/N/Inner/Package.swift": #".package(path: "../../Base")"#,
            "Two/Base/Package.swift": "base",
        ], in: root)
        try link("\(root)/One/N", to: "../Shared/N")
        try link("\(root)/Two/N", to: "../Shared/N")

        let found = await localPackages()

        XCTAssertEqual(found, ["../One/N", "../One/N/Inner", "../Two/Base"])
    }

    func test_aPathThatClimbsAfterADot_isFollowedFromEachLink() async throws {
        let root = project
        project = "\(root)/App"
        try write(["Package.swift": #"[.package(path: "../One/N"), .package(path: "../Two/N")]"#])
        try write([
            "Shared/N/Package.swift": #".package(path: "./../Base")"#,
            "Two/Base/Package.swift": "base",
        ], in: root)
        try link("\(root)/One/N", to: "../Shared/N")
        try link("\(root)/Two/N", to: "../Shared/N")

        let found = await localPackages()

        XCTAssertEqual(found, ["../One/N", "../Two/Base"])
    }

    // SwiftPM can say that Core doesn't use Inner, but not of Core reached through a link.
    func test_aPackageFollowedByItsOwnPath_isFollowedAgainThroughALink() async throws {
        let root = project
        project = "\(root)/App"
        try write(["Package.swift": #"[.package(path: "../Core"), .package(path: "../Links/Core")]"#])
        try write([
            "Core/Package.swift": #".package(path: "Inner")"#,
            "Core/Inner/Package.swift": "inner",
        ], in: root)
        try link("\(root)/Links/Core", to: "../Core")
        let core = "\(root)/Core".canonicalPath

        let found = await localPackages { $0.path.canonicalPath == core ? [] : nil }

        XCTAssertEqual(found, ["../Core", "../Links/Core/Inner"])
    }

    // What the link in the project leads to is in the project's listing, but by the one outside it has to be listed.
    func test_aPackageFollowedByALinkInTheProject_isFollowedAgainThroughOneOutside() async throws {
        let root = project
        project = "\(root)/App"
        try write([
            "Package.swift": #"[.package(path: "Links/Core"), .package(path: "../Links/Core")]"#,
            "Packages/Core/Package.swift": #".package(path: "Inner")"#,
            "Packages/Core/Inner/Package.swift": "inner",
        ])
        try link("\(root)/App/Links/Core", to: "../Packages/Core")
        try link("\(root)/Links/Core", to: "../App/Packages/Core")

        let found = await localPackages()

        XCTAssertEqual(found, ["../Links/Core", "../Links/Core/Inner"])
    }

    // The system opens no path with more than 32 links in it on macOS, or 40 on Linux, so the way from Q10 ends before
    // the last packages. The way from Middle gets there, and has to be followed whichever comes first.
    func test_packagesTooDeepToOpenByOnePath_areFoundByAShorterOne() async throws {
        let root = project
        project = "\(root)/App"
        let names = (10...59).map { "Q\($0)" }
        for (name, next) in zip(names, names.dropFirst()) {
            try write(["All/\(name)/Package.swift": ".package(path: \"links/\(next)\")"], in: root)
            try link("\(root)/All/\(name)/links/\(next)", to: "../../\(next)")
        }
        try write([
            "All/Q59/Package.swift": "last",
            "Middle/Package.swift": #".package(path: "links/Q35")"#,
        ], in: root)
        try link("\(root)/Middle/links/Q35", to: "../../All/Q35")
        let everyPackage = Set((names.map { "All/\($0)" } + ["Middle"]).map { "\(root)/\($0)".canonicalPath })

        for paths in [["../All/Q10", "../Middle"], ["../Middle", "../All/Q10"]] {
            try write(["Package.swift": manifest(naming: paths)])

            let found = await localPackages()

            XCTAssertEqual(Set(found.map { "\(project)/\($0)".canonicalPath }), everyPackage, "\(paths)")
        }
    }

    // The first ways followed, those that skip the fewest, are too deep for the last packages, and there are far more
    // of them than the times one package is followed.
    func test_packagesTooDeepToOpenByMostPaths_areAllFound() async throws {
        let root = project
        project = "\(root)/App"
        try write(["Package.swift": #".package(path: "../All/Q10")"#])
        let names = (10...49).map { "Q\($0)" }
        for (index, name) in names.enumerated() {
            let next = names[(index + 1)...].prefix(2)
            try write(["All/\(name)/Package.swift": manifest(naming: next.map { "links/\($0)" })], in: root)
            for other in next {
                try link("\(root)/All/\(name)/links/\(other)", to: "../../\(other)")
            }
        }

        let found = await localPackages()

        XCTAssertEqual(
            Set(found.map { "\(project)/\($0)".canonicalPath }),
            Set(names.map { "\(root)/All/\($0)".canonicalPath })
        )
    }

    // The folder can be listed by the long path, but its manifest, a few bytes more, can't be read.
    func test_aPackageWhoseManifestsPathIsTooLong_isFollowedAgainByAShorterOne() async throws {
        let root = project.canonicalPath
        project = "\(root)/App"
        // The room for a path, with the zero that ends it, is PATH_MAX.
        let length = Int(PATH_MAX) - 12
        var folders = "a"
        while "\(root)/Long/\(folders)/Core".utf8.count < length {
            // No folder's name can be much longer, and none is empty.
            folders += folders.utf8.count % 200 == 199 && "\(root)/Long/\(folders)/Core".utf8.count < length - 1
                ? "/a"
                : "a"
        }
        let long = "../Long/\(folders)/Core"
        try write([
            "Core/Package.swift": manifest(naming: ["Inner"]),
            "Core/Inner/Package.swift": "inner",
            "Long/Package.swift": manifest(naming: ["\(folders)/Core"]),
        ], in: root)
        try link("\(root)/Long/\(folders)/Core", to: "\(root)/Core")
        try link("\(root)/Short/Core", to: "../Core")

        for paths in [["../Long", "../Short/Core"], ["../Short/Core", "../Long"]] {
            try write(["Package.swift": manifest(naming: paths)])

            let found = await localPackages()

            XCTAssertEqual(found, ["../Long", long, "../Short/Core/Inner"], "\(paths)")
        }
    }

    // Its folder can be listed at the end of as many links as the system follows, but its manifest is one more. On
    // macOS the path to the temporary folder holds one of them.
    func test_aPackageWhoseManifestIsOneLinkTooMany_isFollowedAgainByAShorterPath() async throws {
        #if os(macOS)
            let last = "Q\(10 + 32 - 1)"
        #else
            let last = "Q\(10 + 40)"
        #endif
        let root = project.canonicalPath
        project = "\(root)/App"
        var name = "Q10"
        while name != last {
            let next = try "Q\(XCTUnwrap(Int(name.dropFirst())) + 1)"
            try write(["All/\(name)/Package.swift": manifest(naming: ["links/\(next)"])], in: root)
            try link("\(root)/All/\(name)/links/\(next)", to: "../../\(next)")
            name = next
        }
        try write([
            "All/\(last)/Real.swift": manifest(naming: ["Inner"]),
            "All/\(last)/Inner/Package.swift": "inner",
            "Middle/Package.swift": manifest(naming: ["links/\(last)"]),
        ], in: root)
        try link("\(root)/All/\(last)/Package.swift", to: "Real.swift")
        try link("\(root)/Middle/links/\(last)", to: "../../All/\(last)")

        for paths in [["../All/Q10", "../Middle"], ["../Middle", "../All/Q10"]] {
            try write(["Package.swift": manifest(naming: paths)])

            let found = await localPackages()

            XCTAssertTrue(found.contains("../Middle/links/\(last)/Inner"), "\(paths) \(found)")
        }
    }

    // Q0 is followed from B0, which stops at B0 again. That doesn't say what is below Q0 on a way that isn't by B0.
    func test_aPackageFollowedInsideACircle_isFollowedAgainFromOutsideIt() async throws {
        let root = project
        project = "\(root)/App"
        try write([
            "V/A.xcodeproj/project.pbxproj": "isa = XCLocalSwiftPackageReference; relativePath = Q2/links/Q0;",
            "V/Q0/Package.swift": manifest(naming: ["\(root)/All/B0"]),
        ])
        try write(["All/B0/Package.swift": manifest(naming: ["links/Q0"])], in: root)
        try link("\(project)/V/Q2/links/Q0", to: "../../Q0")
        try link("\(root)/All/B0/links/Q0", to: "../../../App/V/Q0")

        let found = await localPackages()

        XCTAssertEqual(found, ["../All/B0", "../All/B0/links/Q0"])
    }

    private func manifest(naming paths: [String]) -> String {
        "[\(paths.map { ".package(path: \"\($0)\")" }.joined(separator: ", "))]"
    }
}
