@testable import muterCore
import XCTest

extension ProjectTreeTests {
    // SwiftPM takes what a package reached through a link names from the link, not from where the link points, so that
    // is where each folder is looked for, whether or not there is one by the same name beside the linked package.
    func test_whatASymlinkedPackageNames_isTakenFromTheLink() async throws {
        let root = project
        project = "\(root)/work/App"
        try write([
            "shared/Core/Package.swift": #".package(path: "../Base")"#,
            "work/Base/Package.swift": "base",
        ], in: root)
        try link("\(root)/work/Core", to: "../shared/Core")
        let named = ["../Core", "\(root)/work/Core", "\(root)/work/App/../Core"]

        for isBesideIt in [false, true] {
            if isBesideIt {
                try write(["shared/Base/Package.swift": "not built"], in: root)
            }
            for path in named {
                try write(["Package.swift": ".package(path: \"\(path)\")"])

                let tree = await fingerprint { _ in nil }

                XCTAssertEqual(
                    tree.files.keys.sorted(),
                    ["../Base/Package.swift", "../Core/Package.swift", "Package.swift"],
                    "\(path), another Base beside the linked Core: \(isBesideIt)"
                )
                XCTAssertEqual(tree.files["../Base/Package.swift"], sha256("base"), path)
            }
        }
    }

    // The folder that holds the project holds SwiftMutator's copy and logs too, so recording it would mean that no
    // result ever held. A link to it, to one further up or to the project itself is no different, whether the
    // manifests are read in the copy, as a run does, or in the project, as a resume does.
    func test_aLinkToTheProject_orToAFolderThatHoldsIt_isLeftOut() async throws {
        let root = project
        project = "\(root)/work/App"
        try write([
            "Package.swift": """
            [.package(path: "../Around"), .package(path: "../../Above"), .package(path: "../Core")]
            """,
            "Example/Package.swift": #".package(path: "../../Itself")"#,
        ])
        try write([
            "Package.swift": "above",
            "work/Package.swift": "around",
            "work/Core/Package.swift": "core",
        ], in: root)
        try link("\(root)/work/Around", to: ".")
        try link("\(root)/Above", to: ".")
        try link("\(root)/work/Itself", to: "App")
        let copy = "\(project)_mutated"
        try FileManager.default.copyItem(atPath: project, toPath: copy)

        for folder in [project, copy] {
            let tree = await fingerprint(hashingIn: folder) { _ in nil }

            XCTAssertEqual(
                tree.files.keys.sorted(),
                ["../Core/Package.swift", "Example/Package.swift", "Package.swift"],
                folder
            )
        }
    }

    // The project's listing has a link in it by where it points, not by what is there, so a package a link in the
    // project leads to is listed where it is when that is outside, and left to the project's listing otherwise. What
    // it names is taken from the link either way.
    func test_aLinkInTheProject_isFollowed_andListedByTheFolderItLeadsToOutside() async throws {
        let root = project
        project = "\(root)/App"
        try write([
            "Package.swift": #"[.package(path: "Packages/Core"), .package(path: "Packages/Kit")]"#,
            "Packages/Kit/Package.swift": #"[.package(path: "../Linked"), .package(path: "../Inner")]"#,
            "Vendor/deep/Inner/Package.swift": #".package(path: "../../../Beside")"#,
        ])
        try write([
            "shared/Core/Package.swift": #"[.package(path: "../Linked"), .package(path: "../../../Base")]"#,
            "shared/Linked/Package.swift": "linked",
            "Base/Package.swift": "base",
            "Beside/Package.swift": "beside",
        ], in: root)
        try link("\(project)/Packages/Core", to: "../../shared/Core")
        try link("\(project)/Packages/Linked", to: "../../shared/Linked")
        try link("\(project)/Packages/Inner", to: "../Vendor/deep/Inner")

        let found = await localPackages()

        XCTAssertEqual(found, ["../Base", "../Beside", "../shared/Core", "../shared/Linked"])
    }

    // The copy's manifests name the same link, so it builds the package from the project, unmutated.
    func test_aLinkOutsideTheProject_toAPackageInIt_isListed() async throws {
        let root = project
        project = "\(root)/App"
        try write([
            "Package.swift": #".package(path: "../Link")"#,
            "Packages/Core/Package.swift": #".package(path: "../Base")"#,
        ])
        try write(["Base/Package.swift": "base"], in: root)
        try link("\(root)/Link", to: "App/Packages/Core")

        let found = await localPackages()

        XCTAssertEqual(found, ["../Base", "../Link"])
    }

    // The project's files are the same when such a link is pointed at another package there, but the build isn't.
    func test_aLinkOutsideTheProject_pointedAtAnotherPackageInIt_isAChange() async throws {
        let root = project
        project = "\(root)/App"
        try write([
            "Package.swift": #".package(path: "../Core")"#,
            "Packages/v1/Core/Package.swift": "core",
            "Packages/v2/Core/Package.swift": "core",
        ])
        try link("\(root)/Core", to: "App/Packages/v1/Core")
        let earlier = await fingerprint { _ in nil }

        try FileManager.default.removeItem(atPath: "\(root)/Core")
        try link("\(root)/Core", to: "App/Packages/v2/Core")
        let changes = await fingerprint { _ in nil }.changes(since: earlier)

        XCTAssertEqual(changes, [.init(path: "../Core", kind: .changed)])
    }

    // The files of such a package are the project's own, so they count once, by their paths in the project, and one
    // left out there, as the run's own report, is left out. A test plan's copy isn't the project, though: the build
    // takes the package from the project, so what is there counts too, by the link.
    func test_theFilesOfAPackageInTheProject_reachedByALinkOutside_countOnce_butForAKeptCopy() async throws {
        let root = project
        project = "\(root)/App"
        let files = [
            "Package.swift": #".package(path: "../Link")"#,
            "Packages/Core/Package.swift": "core",
            "Packages/Core/Core.swift": "let sum = a + b",
            "Packages/Core/report.txt": "written by the run",
        ]
        try write(files)
        try link("\(root)/Link", to: "App/Packages/Core")
        let copy = "\(root)/App_mutated"
        try write(files, in: copy)
        let inTheProject = ["../Link", "Package.swift", "Packages/Core/Core.swift", "Packages/Core/Package.swift"]
        let report = ["Packages/Core/report.txt"]

        for folder in [project, copy] {
            let tree = await fingerprint(hashingIn: folder, excluding: report) { _ in nil }

            XCTAssertEqual(tree.files.keys.sorted(), inTheProject, folder)
        }

        try write(["Packages/Core/Core.swift": "let sum = a - b"], in: copy)
        let kept = await ProjectTree.fingerprint(
            listingIn: projectURL,
            hashingIn: URL(fileURLWithPath: copy),
            excluding: report,
            packagesInUse: { _ in nil },
            list: { _ in nil },
            comparingAKeptCopy: true
        )

        XCTAssertEqual(Set(kept.files.keys), Set(["../Link/Core.swift", "../Link/Package.swift"] + inTheProject))
        XCTAssertEqual(kept.files["../Link/Core.swift"], sha256("let sum = a + b"))
        XCTAssertEqual(kept.files["Packages/Core/Core.swift"], sha256("let sum = a - b"))
    }

    // Each link has neighbours of its own, so both are followed, though the package is listed once.
    func test_aPackageReachedByTwoLinks_isFollowedFromEach() async throws {
        let root = project
        project = "\(root)/App"
        try write(["Package.swift": #"[.package(path: "../one/Core"), .package(path: "../Kit")]"#])
        try write([
            "Kit/Package.swift": #".package(path: "../two/Core")"#,
            "shared/Core/Package.swift": #".package(path: "../Base")"#,
            "one/Base/Package.swift": "one",
            "two/Base/Package.swift": "two",
        ], in: root)
        try link("\(root)/one/Core", to: "../shared/Core")
        try link("\(root)/two/Core", to: "../shared/Core")

        let found = await localPackages()

        XCTAssertEqual(found, ["../Kit", "../one/Base", "../one/Core", "../two/Base"])
    }

    // SwiftPM tells local packages apart by the names of their folders, so one folder by two names is two packages, and
    // one can lead to the other.
    func test_aPackageThatLeadsToItselfByAnotherName_isFollowedByBoth() async throws {
        let root = project
        project = "\(root)/App"
        try write(["Package.swift": #".package(path: "../One")"#])
        try write([
            "shared/Template/Package.swift": #"[.package(path: "../Middle"), .package(path: "../Leaf")]"#,
            "Middle/Package.swift": #".package(path: "../other/Two")"#,
            "other/Leaf/Package.swift": "leaf",
        ], in: root)
        try link("\(root)/One", to: "shared/Template")
        try link("\(root)/other/Two", to: "../shared/Template")

        let found = await localPackages()

        XCTAssertEqual(found, ["../Middle", "../One", "../other/Leaf"])
    }

    // SwiftPM refuses packages that depend on each other in a circle, but a manifest's text can name one in a branch
    // that isn't taken. Through links, each time round is a new path, and two links make twice as many: if a circle
    // isn't noticed, this doesn't fail but goes on for hours.
    func test_packagesThatNameEachOtherThroughLinks_areListedOnce() async throws {
        let root = project
        project = "\(root)/App"
        try write(["Package.swift": #".package(path: "../Core")"#])
        try write([
            "Core/Package.swift": #"[.package(path: "../One/Base"), .package(path: "../Two/Base")]"#,
            "Base/Package.swift": #"[.package(path: "../One/Core"), .package(path: "../Two/Core")]"#,
        ], in: root)
        try link("\(root)/One", to: ".")
        try link("\(root)/Two", to: ".")

        let found = await localPackages()

        XCTAssertEqual(found, ["../Core", "../One/Base"])
    }

    // On the way through Core, the search stops at the Core that Kit names by another link, as it came through it. On
    // the way through Middle it didn't, so it goes on there, to the Base beside that link, whichever way comes first.
    func test_aPackageACircleStoppedTheSearchAt_isFollowedOnAWayWithoutIt() async throws {
        let root = project
        project = "\(root)/App"
        try write([
            "Middle/Package.swift": #".package(path: "../Kit")"#,
            "Kit/Package.swift": #".package(path: "../two/Core")"#,
            "shared/Core/Package.swift": #"[.package(path: "../Base"), .package(path: "../../Kit")]"#,
            "one/Base/Package.swift": "one",
            "two/Base/Package.swift": "two",
        ], in: root)
        try link("\(root)/one/Core", to: "../shared/Core")
        try link("\(root)/two/Core", to: "../shared/Core")

        for names in [["../one/Core", "../Middle"], ["../Middle", "../one/Core"]] {
            try write(["Package.swift": "[\(names.map { ".package(path: \"\($0)\")" }.joined(separator: ", "))]"])

            let found = await localPackages()

            XCTAssertEqual(found, ["../Kit", "../Middle", "../one/Base", "../one/Core", "../two/Base"], "\(names)")
        }
    }

    // Packages that all name each other have more ways through them than could be followed: the search gives up on
    // following each way, not on the packages.
    func test_manyPackagesThatAllNameEachOther_areAllListed() async throws {
        let root = project
        project = "\(root)/App"
        let names = (1...14).map { "Package\($0)" }
        try write(["Package.swift": #".package(path: "../Package1")"#])
        for name in names {
            let others = names.filter { $0 != name }.map { ".package(path: \"../\($0)\")" }
            try write(["\(name)/Package.swift": "[\(others.joined(separator: ", "))]"], in: root)
        }

        let found = await localPackages()

        XCTAssertEqual(found, names.map { "../\($0)" }.sorted())
    }

    /// The local packages found outside the project, by their paths from it.
    private func localPackages() async -> [String] {
        await ProjectTree.fingerprinting(
            listingIn: projectURL,
            hashingIn: projectURL,
            excluding: [],
            packagesInUse: { _ in nil },
            list: { _ in nil }
        )
        .localPackages
        .map(\.relativePath)
    }

    private func link(_ path: String, to destination: String) throws {
        try FileManager.default.createSymbolicLink(atPath: path, withDestinationPath: destination)
    }
}
