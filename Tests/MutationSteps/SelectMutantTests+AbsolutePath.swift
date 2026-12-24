@testable import muterCore
import XCTest

extension SelectMutantTests {
    private var project: URL { URL(fileURLWithPath: "/code/App") }

    private func key(_ path: String, line: Int = 2, occurrence: Int = 0) -> MutantKey {
        MutantKey(path: path, mutationOperatorId: .ror, line: line, column: 2, occurrence: occurrence)
    }

    // Each path is also the end of those after it, and the first is at the project's root.
    func test_anAbsolutePath_namesTheMutantsOfItsFileAlone() throws {
        let keys = ["A.swift", "Sources/A.swift", "Other/Sources/A.swift"].map { key($0) }

        for key in keys {
            let reference = try MutantReference.parse("/code/App/\(key.path):2")

            XCTAssertEqual(try SelectMutant.select(reference, among: keys, roots: [project]), key)
        }
    }

    func test_anAbsolutePath_toAFileWithNoMutants_namesNoOtherFile() throws {
        let reference = try MutantReference.parse("/code/App/Sources/A.swift:2:2 RelationalOperatorReplacement")

        XCTAssertThrowsError(
            try SelectMutant.select(reference, among: [key("Other/Sources/A.swift")], roots: [project])
        ) { error in
            XCTAssertEqual(
                error as? MutantRefused,
                MutantRefused(reference: reference, reason: .notFound(nearby: [], files: 0))
            )
        }
    }

    func test_anAbsolutePath_listsTheMutantsNearby_inItsFileAlone() throws {
        let reference = try MutantReference.parse("/code/App/Sources/A.swift:3")
        let keys = [key("Other/Sources/A.swift"), key("Sources/A.swift", line: 9)]

        XCTAssertThrowsError(try SelectMutant.select(reference, among: keys, roots: [project])) { error in
            XCTAssertEqual(
                error as? MutantRefused,
                MutantRefused(
                    reference: reference,
                    reason: .notFound(nearby: [.init(key: keys[1], sharing: 1)], files: 1)
                )
            )
        }
    }

    // A package's files have the links in their folders resolved in their keys, and `--files-to-mutate` keeps a link's
    // spelling. So a path through a link may be either, whether or not the link's path is the end of the real one, and
    // whether or not it also goes through a link to the project. A whole name names the first of two at one place.
    func test_anAbsolutePath_throughALinkedFolderInTheProject_namesTheMutant() throws {
        let parent = try makeTemporaryDirectory().canonicalPath
        let root = URL(fileURLWithPath: "\(parent)/App")
        for folder in ["Packages/Kit/Sources/Kit", "Real/Deep", "Sources"] {
            let path = root.appendingPathComponent(folder).path
            try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        }
        for (link, target) in [("Kit", "../Packages/Kit/Sources/Kit"), ("Alias", "../Real/Deep")] {
            try FileManager.default.createSymbolicLink(
                atPath: root.appendingPathComponent("Sources/\(link)").path,
                withDestinationPath: target
            )
        }
        try FileManager.default.createSymbolicLink(atPath: "\(parent)/Link", withDestinationPath: "App")
        let spellings = [
            ("Sources/Kit/A.swift", "Packages/Kit/Sources/Kit/A.swift"),
            ("Sources/Alias/A.swift", "Real/Deep/A.swift"),
        ]

        for (linked, real) in spellings {
            for (named, way) in [(linked, "App"), (real, "App"), (linked, "Link"), (real, "Link")] {
                let keys = [key("Other/\(linked)"), key(named), key("Other/\(real)")]
                let path = "\(parent)/\(way)/\(linked)"

                XCTAssertEqual(
                    try SelectMutant.select(.parse("\(path):2"), among: keys, roots: [root]), keys[1], path
                )
                let whole = try MutantReference.parse("\(path):2:2 RelationalOperatorReplacement")
                let repeated = keys + [key(named, occurrence: 1)]
                XCTAssertEqual(whole.relative(toFirstOf: [root]).named(among: repeated) { $0 }, [keys[1]], path)
            }
        }
    }
}
