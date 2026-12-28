@testable import muterCore
import XCTest

extension SwiftPackageBuildConditionsTests {
    // A linked package outside the project is described, for those of the project's packages that it names. None of its
    // files is mutated, so its conditions say nothing, and asking for its manifest would make a build folder in it.
    func test_aLinkedPackageOutside_isntAskedForItsManifest_butTheProjectsOneItNamesIs() async throws {
        let parent = try makeTemporaryDirectory().canonicalPath
        let root = parent + "/App"
        for (folder, manifest) in ["App/Base": "", "Kit": #".package(path: "../Base")"#] {
            let path = parent + "/" + folder
            try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
            try manifest.write(toFile: path + "/Package.swift", atomically: true, encoding: .utf8)
        }
        try FileManager.default.createSymbolicLink(atPath: root + "/Kit", withDestinationPath: "../Kit")
        let packages = [
            root: ("App", root + "/Kit"), parent + "/Kit": ("Kit", parent + "/Base"), root + "/Base": ("Base", nil),
        ]
        process.commandResult = { [self] command in
            guard let path = command.firstIndex(of: "--package-path").map({ command[$0 + 1] }),
                  let (name, dependency) = packages[path]
            else {
                return nil
            }
            guard command.contains("describe") else {
                let define = #"[{"tool": "swift", "kind": {"define": {"_0": "FOR_\#(name.uppercased())"}}}]"#
                return success(#"{"targets": [{"name": "\#(name)", "settings": \#(define)}]}"#)
            }
            let dependencies = dependency.map { #"{"identity": "local", "path": "\#($0)"}"# } ?? ""
            return success("""
            {"name": "\(name)", "path": "\(path)", "dependencies": [\(dependencies)], "targets": [
                {"name": "\(name)", "type": "library", "path": "Sources", "sources": ["\(name).swift"]}
            ]}
            """)
        }

        let result = await SwiftPackageBuildConditions.conditions(
            inProjectAt: root,
            testedBy: MuterConfiguration(executable: swift, arguments: ["test"]),
            process: current.process,
            fileManager: FileManager.default,
            environment: [:]
        )

        let conditions = try result.get()
        XCTAssertEqual(
            conditions.everyTarget.customConditions,
            [["DEBUG", "SWIFT_PACKAGE", "FOR_APP"], ["DEBUG", "SWIFT_PACKAGE", "FOR_BASE"]]
        )
        let asked = process.commandsRun.filter { $0.last == "dump-package" }.map { $0[3] }
        XCTAssertEqual(asked, [root, root + "/Base"])
    }
}
