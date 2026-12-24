@testable import muterCore
import XCTest

/// What `triage` lists when a reference names several mutants, or several labels, to choose from: each quoted for a
/// shell, and one the same command takes when pasted, unless it says it takes no label.
extension TriageCommandTests {
    private var several: [MutantResult] {
        [
            .make(path: "Sources/Zeta.swift", line: 9, outcome: .passed),
            .make(path: "Other/Sources/Zeta.swift", line: 9, outcome: .passed),
        ]
    }

    /// The mutant at the place of `zeta(line: 9)` in a file whose path ends with that one's.
    private var other: MutantKey {
        MutantKey(path: "Other/Sources/Zeta.swift", mutationOperatorId: .ror, line: 9, column: 22, occurrence: 0)
    }

    /// The repeat of `zeta(line: 9)`.
    private var second: MutantKey {
        MutantKey(path: "Sources/Zeta.swift", mutationOperatorId: .ror, line: 9, column: 22, occurrence: 1)
    }

    func test_theMutantsToChooseFrom_areQuotedForAShell() async throws {
        try write(several)

        await assertRefused(
            try triage("Zeta.swift:9", "--results", resultsPath, "--label", "equivalent"),
            saying: """
            Zeta.swift:9 names 2 mutants; give one of:
              'Other/Sources/Zeta.swift:9:22 RelationalOperatorReplacement'
              'Sources/Zeta.swift:9:22 RelationalOperatorReplacement'
            """
        )
    }

    // The path of one is the end of the other's, which a shorter reference may leave out, but a whole key doesn't.
    func test_eachMutantToChooseFrom_isTakenAsListed() throws {
        try write(several)

        try triage(zeta(line: 9).description, "--results", resultsPath, "--label", "equivalent")

        XCTAssertEqual(try saved?.map(\.mutant), [zeta(line: 9)])
    }

    func test_theLabelsToChooseFrom_areQuotedForAShell() async throws {
        try save(labelsOn: [zeta(line: 9), second])

        await assertRefused(
            try triage("Zeta.swift:9", "--remove", "--file", triagePath),
            saying: """
            Zeta.swift:9 names 2 labelled mutants; give one of:
              'Sources/Zeta.swift:9:22 RelationalOperatorReplacement'
              'Sources/Zeta.swift:9:22 RelationalOperatorReplacement (#2)'
            """
        )
        XCTAssertEqual(try saved?.count, 2)

        try triage(zeta(line: 9).description, "--remove", "--file", triagePath)

        XCTAssertEqual(try saved?.map(\.mutant), [second])
    }

    // With results, a label is named by the place they show, not by the one the file holds.
    func test_theLabelsToChooseFrom_withResults_areAtThePlacesTheyShow() async throws {
        let line = String(repeating: " ", count: 19) + "a > b"
        current.readSourceFile = { _ in Data("\n\n\n\(line)\n".utf8) }
        try write([
            .make(path: "Sources/Zeta.swift", line: 4, outcome: .passed),
            .make(path: "Other/Sources/Zeta.swift", line: 4, outcome: .passed),
        ])
        let moved = MutantKey(
            path: "Other/Sources/Zeta.swift", mutationOperatorId: .ror, line: 3, column: 22, occurrence: 0
        )
        try TriageFile(path: triagePath, entries: [zeta(line: 3), moved].map { key in
            TriageEntry(mutant: key, label: .equivalent, before: ">", after: "<", line: "a > b")
        }).save(using: FileManager.default)

        await assertRefused(
            try triage("Zeta.swift:4", "--remove", "--results", resultsPath),
            saying: """
              'Other/Sources/Zeta.swift:4:22 RelationalOperatorReplacement'
              'Sources/Zeta.swift:4:22 RelationalOperatorReplacement'
            """
        )

        try triage(zeta(line: 4).description, "--remove", "--results", resultsPath)

        XCTAssertEqual(try saved?.map(\.mutant), [moved])
    }

    func test_aMutantThatTakesNoLabel_saysSoInTheList() async throws {
        try write([several[0], .make(path: "Other/Sources/Zeta.swift", line: 9, outcome: .failed)])

        await assertRefused(
            try triage("Zeta.swift:9", "--results", resultsPath, "--label", "equivalent"),
            saying: """
            Zeta.swift:9 names 2 mutants; give one of:
              'Other/Sources/Zeta.swift:9:22 RelationalOperatorReplacement': killed, so it takes no label
              'Sources/Zeta.swift:9:22 RelationalOperatorReplacement'
            """
        )
    }

    func test_whenNoneNamedTakesALabel_noneIsOffered() async throws {
        try write([
            .make(path: "Sources/Zeta.swift", line: 9, outcome: .failed),
            .make(path: "Other/Sources/Zeta.swift", line: 9, outcome: .failed),
        ])

        await assertRefused(
            try triage("Zeta.swift:9", "--results", resultsPath, "--label", "equivalent"),
            saying: "Zeta.swift:9 names 2 mutants; none of them takes a label:"
        )
    }

    // The label's own mutant isn't in these results, and one whose path ends with its path is, with a label too.
    func test_removing_theWholeKeyOfALabelOnNoMutant_removesThatLabel() throws {
        try write([several[1]])
        try save(labelsOn: [zeta(line: 9), other])

        try triage(zeta(line: 9).description, "--remove", "--results", resultsPath)

        XCTAssertEqual(try saved?.map(\.mutant), [other])
    }

    // This mutant has no label, and the one label is on no mutant: of another file, or of a repeat at its place.
    func test_removing_aWholeKeyWithNoLabel_leavesALabelOnNoMutant() async throws {
        try write([several[0]])
        for label in [other, second] {
            try save(labelsOn: [label])

            await assertRefused(
                try triage(zeta(line: 9).description, "--remove", "--results", resultsPath),
                saying: "has no label for"
            )
            XCTAssertEqual(try saved?.map(\.mutant), [label])
        }
    }

    // Only the other mutant has a label, whose path ends with this one's.
    func test_removing_aWholeKeyWithNoLabel_leavesAnothersLabel() async throws {
        try write(several)
        try save(labelsOn: [other])

        await assertRefused(
            try triage(zeta(line: 9).description, "--remove", "--results", resultsPath),
            saying: "has no label for"
        )
        XCTAssertEqual(try saved?.count, 1)
    }

    private func save(labelsOn mutants: [MutantKey]) throws {
        try TriageFile(path: triagePath, entries: mutants.map { TriageEntry(mutant: $0, label: .equivalent) })
            .save(using: FileManager.default)
    }

    private func write(_ results: [MutantResult]) throws {
        let records: [any Encodable] = [
            ResultsHeader.make(projectPath: directory, mutantsDiscovered: results.count),
        ] + results + [ResultsEnd.make()]
        let data = try records.reduce(into: Data()) { data, record in
            data += try ResultsCoding.encoder.encode(record) + Data("\n".utf8)
        }
        try data.write(to: URL(fileURLWithPath: resultsPath))
    }
}
