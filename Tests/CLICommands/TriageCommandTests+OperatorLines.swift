@testable import muterCore
import XCTest

extension TriageCommandTests {
    /// A run of `>` at the start of lines 2 and 3 of Zeta.swift, each placed at the end of the line above, column 22.
    private func writeChainResults() throws {
        let text = "let c = aaaaaaaaaaaaa\n    > bbbbbbbbbbbbbbb\n    > d\n"
        current.readSourceFile = { _ in Data(text.utf8) }
        let tree = ProjectTree(
            listedBy: .git,
            files: ["Sources/Zeta.swift": FileDigest.sha256(of: Data(text.utf8))],
            excluded: [],
            treeSHA256: "e5b8"
        )
        let records: [any Encodable] = [
            ResultsHeader.make(projectPath: directory, mutantsDiscovered: 2, project: tree),
            MutantResult.make(path: "Sources/Zeta.swift", line: 1, outcome: .passed),
            MutantResult.make(path: "Sources/Zeta.swift", line: 2, outcome: .passed),
            ResultsEnd.make(),
        ]
        let data = try records.reduce(into: Data()) { data, record in
            data += try ResultsCoding.encoder.encode(record) + Data("\n".utf8)
        }
        try data.write(to: URL(fileURLWithPath: resultsPath))
    }

    // The second operator's label keeps the line labels have always held for it, the one above, so labelling the first
    // doesn't take it for a label that followed its code. The first has none above, and says its label won't follow.
    func test_operatorsThatStartALine_keepTheLinesLabelsHaveAlwaysHeld() throws {
        try writeChainResults()

        try triage("Zeta.swift:2", "--results", resultsPath, "--label", "equivalent")
        XCTAssertEqual(try saved?.map(\.line), ["> bbbbbbbbbbbbbbb"])
        XCTAssertEqual(printer.linesPassed.count, 1, "\(printer.linesPassed)")

        try triage("Zeta.swift:1", "--results", resultsPath, "--label", "out-of-scope")
        XCTAssertEqual(try saved?.map(\.mutant).sorted { $0.line < $1.line }, [zeta(line: 1), zeta(line: 2)])
        XCTAssertNil(try XCTUnwrap(saved?.first { $0.mutant == self.zeta(line: 1) }).line)
        XCTAssertEqual(try saved?.first { $0.mutant == self.zeta(line: 2) }?.label, .equivalent)
        XCTAssertEqual(printer.linesPassed.last?.contains("won't follow the code"), true, "\(printer.linesPassed)")
        XCTAssertFalse(printer.linesPassed.contains { $0.contains("followed") }, "\(printer.linesPassed)")
    }
}
