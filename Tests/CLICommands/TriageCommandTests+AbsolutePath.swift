@testable import muterCore
import XCTest

/// An absolute path names one file, so never the mutant or the label at the same place in a file whose path ends with
/// that one's path in the project.
extension TriageCommandTests {
    func test_anAbsolutePath_neverLabelsAnotherFilesMutant() async throws {
        try write([.make(path: "Other/Sources/Zeta.swift", line: 9, outcome: .passed)])

        for place in ["9", "9:22", "9:22 RelationalOperatorReplacement"] {
            await assertRefused(
                try triage(
                    "\(directory)/Sources/Zeta.swift:\(place)", "--results", resultsPath, "--label", "equivalent"
                ),
                saying: "These results have no mutant at \(directory)/Sources/Zeta.swift:\(place)."
            )
        }
        XCTAssertNil(try saved)
    }

    func test_anAbsolutePath_namesItsFilesMutantAlone() throws {
        try write([
            .make(path: "Sources/Zeta.swift", line: 9, outcome: .passed),
            .make(path: "Other/Sources/Zeta.swift", line: 9, outcome: .passed),
        ])

        try triage("\(directory)/Sources/Zeta.swift:9", "--results", resultsPath, "--label", "equivalent")

        XCTAssertEqual(try saved?.map(\.mutant), [zeta(line: 9)])
    }

    func test_removing_byAnAbsolutePath_leavesAnotherFilesLabel() async throws {
        let other = zeta(line: 9, in: "Other/Sources")
        try write([
            .make(path: "Sources/Zeta.swift", line: 9, outcome: .passed),
            .make(path: "Other/Sources/Zeta.swift", line: 9, outcome: .passed),
        ])
        for (option, path) in [("--results", resultsPath), ("--file", triagePath)] {
            try save(labelsOn: [other])
            await assertRefused(
                try triage("\(directory)/Sources/Zeta.swift:9", "--remove", option, path),
                saying: "has no label for"
            )
            XCTAssertEqual(try saved?.map(\.mutant), [other])

            try triage("\(directory)/Other/Sources/Zeta.swift:9", "--remove", option, path)
            XCTAssertEqual(try saved, [])
        }
    }

    // In a subfolder, the path relative to the current folder is another file's path in the project.
    func test_removing_byAnAbsolutePath_fromASubfolder_isRelativeToTheTriageFilesFolder() async throws {
        let project = directory.canonicalPath
        current.fileManager = FileManagerInFolder("\(project)/Other")
        try save(labelsOn: [zeta(line: 9)])
        let path = "\(project)/Other/Sources/Zeta.swift:9"

        await assertRefused(try triage(path, "--remove", "--file", triagePath), saying: "has no label for")
        XCTAssertEqual(try saved?.map(\.mutant), [zeta(line: 9)])

        try save(labelsOn: [zeta(line: 9), zeta(line: 9, in: "Other/Sources")])
        try triage(path, "--remove", "--file", triagePath)
        XCTAssertEqual(try saved?.map(\.mutant), [zeta(line: 9)])
    }

    // Only a file with the default name can say which folder is the project's, and one apart from the project doesn't.
    // One with another name can be kept anywhere: above the project, or in a folder of it that holds the source.
    func test_removing_byAnAbsolutePath_withATriageFileElsewhere_isRelativeToTheCurrentFolder() throws {
        let project = "\(directory.canonicalPath)/App"
        current.fileManager = FileManagerInFolder(project)
        let files = [
            "../app.triage.yml",
            "Sources/app.triage.yml",
            "../Apart/app.triage.yml",
            "../Apart/muter.triage.yml",
        ]
        for file in files {
            let path = URL(fileURLWithPath: "\(project)/\(file)").standardizedFileURL.path
            try save(labelsOn: [zeta(line: 9)], in: path)

            try triage("\(project)/Sources/Zeta.swift:9", "--remove", "--file", path)

            XCTAssertEqual(try labels(in: path), [], file)
        }
    }

    func test_removing_byAnAbsolutePath_withATriageFileInASubfolder_leavesAnotherFilesLabel() async throws {
        let project = directory.canonicalPath
        current.fileManager = FileManagerInFolder(project)
        let path = "\(project)/Tools/app.triage.yml"
        try save(labelsOn: [zeta(line: 9)], in: path)

        await assertRefused(
            try triage("\(project)/Tools/Sources/Zeta.swift:9", "--remove", "--file", path),
            saying: "has no label for"
        )
        XCTAssertEqual(try labels(in: path), [zeta(line: 9)])
    }

    // The default name says that a file is in its project's folder, but a `muter.conf.yml` in the current folder alone
    // says that this is the project.
    func test_removing_byAnAbsolutePath_inTheOnlyFolderWithAConfiguration_isRelativeToIt() async throws {
        let project = "\(directory.canonicalPath)/App"
        try FileManager.default.createDirectory(atPath: project, withIntermediateDirectories: true)
        try "".write(toFile: "\(project)/muter.conf.yml", atomically: true, encoding: .utf8)
        current.fileManager = FileManagerInFolder(project)
        let (above, inside) = ("\(directory.canonicalPath)/muter.triage.yml", "\(project)/Tools/muter.triage.yml")
        try save(labelsOn: [zeta(line: 9)], in: above)
        try save(labelsOn: [zeta(line: 9)], in: inside)

        try triage("\(project)/Sources/Zeta.swift:9", "--remove", "--file", above)
        await assertRefused(
            try triage("\(project)/Tools/Sources/Zeta.swift:9", "--remove", "--file", inside),
            saying: "has no label for"
        )

        XCTAssertEqual(try labels(in: above), [])
        XCTAssertEqual(try labels(in: inside), [zeta(line: 9)])
    }

    // Nothing says that the file isn't in its project's folder, so the label it holds is left alone.
    func test_removing_byAnAbsolutePath_withATriageFileAboveTheProject_andNoConfiguration_isRefused() async throws {
        let folder = directory.canonicalPath
        current.fileManager = FileManagerInFolder("\(folder)/App")
        let path = "\(folder)/muter.triage.yml"
        try save(labelsOn: [zeta(line: 9)], in: path)

        await assertRefused(
            try triage("\(folder)/App/Sources/Zeta.swift:9", "--remove", "--file", path),
            saying: "has no label for"
        )
        XCTAssertEqual(try labels(in: path), [zeta(line: 9)])
    }

    /// Saves a triage file at `path`, in a folder made for it, with a label on each of `mutants`.
    private func save(labelsOn mutants: [MutantKey], in path: String) throws {
        try FileManager.default.createDirectory(
            atPath: path.deletingLastPathComponent,
            withIntermediateDirectories: true
        )
        try TriageFile(path: path, entries: mutants.map { TriageEntry(mutant: $0, label: .equivalent) })
            .save(using: FileManager.default)
    }

    private func labels(in path: String) throws -> [MutantKey]? {
        try TriageFile.load(at: path, using: FileManager.default)?.entries.map(\.mutant)
    }

    private func zeta(line: Int, in folder: String) -> MutantKey {
        MutantKey(path: "\(folder)/Zeta.swift", mutationOperatorId: .ror, line: line, column: 22, occurrence: 0)
    }
}
