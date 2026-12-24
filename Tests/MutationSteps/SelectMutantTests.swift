import ArgumentParser
@testable import muterCore
import TestingExtensions
import XCTest

final class SelectMutantTests: MuterTestCase {
    /// Where a mutant is, and by which operator.
    private struct Place {
        let line: Int
        let column: Int
        let mutationOperatorId: MutationOperator.Id

        init(_ line: Int, _ column: Int, _ mutationOperatorId: MutationOperator.Id) {
            self.line = line
            self.column = column
            self.mutationOperatorId = mutationOperatorId
        }
    }

    private let state = MutationTestState()
    private let sut = SelectMutant()
    private let project = URL(fileURLWithPath: "/code/project")
    private let copy = URL(fileURLWithPath: "/code/project_mutated")

    override func setUpWithError() throws {
        try super.setUpWithError()
        state.projectDirectoryURL = project
        state.mutatedProjectDirectoryURL = copy
        state.mutationMapping = try [
            mapping("Sources/Foo/Bar.swift", [Place(12, 9, .ror), Place(12, 20, .ror), Place(30, 5, .swapTernary)]),
            mapping("Sources/Other/Bar.swift", [Place(12, 9, .ror)]),
            mapping("Sources/Sum.swift", [Place(3, 4, .ror), Place(3, 4, .ror), Place(7, 1, .ror)]),
        ]
    }

    // The copy gets only that mutant's switch, and its key is the one the whole run gives it.
    func test_keepsTheOneMutantNamed_inItsOwnFile() throws {
        state.runOptions = .make(mutant: try MutantReference.parse("Foo/Bar.swift:30:5 SwapTernary"))

        let changes = try sut.run(with: state)
        state.apply(changes)

        let key = MutantKey(
            path: "Sources/Foo/Bar.swift",
            mutationOperatorId: .swapTernary,
            line: 30,
            column: 5,
            occurrence: 0
        )
        XCTAssertEqual(state.selectedMutant, key)
        XCTAssertEqual(state.mutationMapping.map(\.filePath), [copy.appendingPathComponent(key.path).path])
        XCTAssertEqual(MutantKey.keys(for: state.mutationMapping.flatMap(\.mutationSchemata), under: copy), [key])
    }

    // The progress lines name the file alone, and the plain-text report leaves out the column: either names it when
    // only one mutant is there. So does an absolute path in the project or in its copy.
    func test_aReferenceAsTheOutputGivesIt_orAnAbsolutePath_namesTheMutant() throws {
        let texts = [
            "Sum.swift:7:1",
            "Sum.swift:7",
            "/code/project/Sources/Sum.swift:7",
            "/code/project_mutated/Sources/Sum.swift:7:1 RelationalOperatorReplacement",
        ]
        for text in texts {
            state.runOptions = .make(mutant: try MutantReference.parse(text))

            let changes = try sut.run(with: state)

            XCTAssertEqual(
                changes.last,
                .mutantSelected(
                    MutantKey(path: "Sources/Sum.swift", mutationOperatorId: .ror, line: 7, column: 1, occurrence: 0)
                ),
                text
            )
        }
    }

    // In a run of a test plan it reads only the plan's mappings, never the copy, which may have been fixed by hand.
    func test_readsNothing() throws {
        state.runOptions = .make(
            testPlanURL: URL(fileURLWithPath: "/code/project/muter-mappings.json"),
            mutant: try MutantReference.parse("Sum.swift:7:1")
        )

        _ = try sut.run(with: state)

        XCTAssertEqual(fileManager.methodCalls, [])
    }

    func test_withoutMutant_itChangesNothing() throws {
        state.runOptions = .make()

        let changes = try sut.run(with: state)

        XCTAssertEqual(changes, [])
    }

    func test_aPlaceWithNoMutant_listsTheNearestInTheFilesItNames() async throws {
        let reference = try MutantReference.parse("Bar.swift:13")
        state.runOptions = .make(mutant: reference)

        await AssertThrowsError(try sut.run(with: state)) { error in
            XCTAssertEqual(
                "\(error)",
                """
                No mutant is at Bar.swift:13. Mutants near line 13 in the 2 files it names:
                  --mutant 'Sources/Foo/Bar.swift:12:9 RelationalOperatorReplacement'
                  --mutant 'Sources/Foo/Bar.swift:12:20 RelationalOperatorReplacement'
                  --mutant 'Sources/Foo/Bar.swift:30:5 SwapTernary'
                  --mutant 'Sources/Other/Bar.swift:12:9 RelationalOperatorReplacement'
                Nothing was tested.
                """
            )
            XCTAssertEqual(ExitCode.exitStatus(afterRunFailedWith: error), .stoppedOnAnError)
            XCTAssertEqual(Run.message(showing: error), "\(error)")
        }
    }

    // At most five, the nearest by line, listed in the run's order.
    func test_aPlaceWithNoMutant_listsAtMostFive() async throws {
        state.mutationMapping = try [
            mapping("Sources/Long.swift", (1...9).map { Place($0 * 10, 1, .ror) }),
        ]
        state.runOptions = .make(mutant: try MutantReference.parse("Long.swift:52"))

        await AssertThrowsError(try sut.run(with: state)) { error in
            let listed = "\(error)".components(separatedBy: "\n").filter { $0.hasPrefix("  --mutant") }
            XCTAssertEqual(
                listed,
                [30, 40, 50, 60, 70].map { "  --mutant 'Sources/Long.swift:\($0):1 RelationalOperatorReplacement'" }
            )
            XCTAssertTrue("\(error)".hasPrefix("No mutant is at Long.swift:52. Mutants near line 52 in the file"))
        }
    }

    // A file name has to be whole: `ar.swift` isn't `Bar.swift`.
    func test_aPathThatNamesNoFile_saysSo() async throws {
        state.runOptions = .make(mutant: try MutantReference.parse("ar.swift:12:9"))

        await AssertThrowsError(try sut.run(with: state)) { error in
            XCTAssertEqual(
                "\(error)",
                "No mutant is at ar.swift:12:9: no file with mutants matches ar.swift. Nothing was tested."
            )
        }
    }

    func test_aReferenceThatNamesSeveralMutants_listsEveryOne() async throws {
        state.runOptions = .make(mutant: try MutantReference.parse("Bar.swift:12"))

        await AssertThrowsError(try sut.run(with: state)) { error in
            XCTAssertEqual(
                "\(error)",
                """
                Bar.swift:12 names 3 mutants; give one of these:
                  --mutant 'Sources/Foo/Bar.swift:12:9 RelationalOperatorReplacement'
                  --mutant 'Sources/Foo/Bar.swift:12:20 RelationalOperatorReplacement'
                  --mutant 'Sources/Other/Bar.swift:12:9 RelationalOperatorReplacement'
                Nothing was tested.
                """
            )
        }
    }

    // `Sources/A.swift` is the end of the other's path too, so a shorter reference would name both.
    func test_aWholeKey_namesItsMutantAlone() throws {
        let keys = ["Sources/A.swift", "Other/Sources/A.swift"].map { path in
            MutantKey(path: path, mutationOperatorId: .ror, line: 2, column: 2, occurrence: 0)
        }

        for key in keys {
            XCTAssertEqual(try SelectMutant.select(try .parse(key.description), among: keys, roots: []), key)
        }
        XCTAssertThrowsError(try SelectMutant.select(try .parse("Sources/A.swift:2:2"), among: keys, roots: []))
    }

    // Two mutants one operator makes at one place share one switch ID, so neither can be switched on alone.
    func test_aPlaceWithRepeats_isRefused_forEveryOccurrence() async throws {
        let first = "Sources/Sum.swift:3:4 RelationalOperatorReplacement"
        for (text, named) in [(first, first), ("Sum.swift:3:4", first), (first + " (#2)", first + " (#2)")] {
            state.runOptions = .make(mutant: try MutantReference.parse(text))

            await AssertThrowsError(try sut.run(with: state)) { error in
                XCTAssertEqual(
                    "\(error)",
                    "'\(named)' is one of 2 RelationalOperatorReplacement mutants at the same place. They share one "
                        + "switch, so none of them can be tested on its own. Nothing was tested.",
                    text
                )
            }
        }
    }

    // A place with repeats is listed once, as a note rather than an option, since each of its mutants is refused; every
    // option listed is one that's accepted.
    func test_aRefusalsList_marksAPlaceWithRepeats_andOffersOnlyMutantsTestedAlone() throws {
        let keys = MutantKey.keys(for: state.mutationMapping.flatMap(\.mutationSchemata), under: copy)
        let note = "  'Sources/Sum.swift:3:4 RelationalOperatorReplacement': one of 2 RelationalOperatorReplacement "
            + "mutants that share one switch, so can't be tested alone"
        XCTAssertThrowsError(
            try SelectMutant.select(try MutantReference.parse("Sum.swift:5"), among: keys, roots: [project, copy])
        ) { error in
            XCTAssertEqual(
                "\(error)",
                """
                No mutant is at Sum.swift:5. Mutants near line 5 in the file it names:
                \(note)
                  --mutant 'Sources/Sum.swift:7:1 RelationalOperatorReplacement'
                Nothing was tested.
                """
            )
        }

        state.mutationMapping = try [
            mapping(
                "Sources/Sum.swift",
                [Place(3, 4, .ror), Place(3, 4, .ror), Place(3, 9, .ror), Place(3, 9, .ror)]
            ),
        ]
        let everyPlaceRepeated = MutantKey.keys(for: state.mutationMapping.flatMap(\.mutationSchemata), under: copy)
        XCTAssertThrowsError(
            try SelectMutant.select(
                try MutantReference.parse("Sum.swift:3"), among: everyPlaceRepeated, roots: [project]
            )
        ) { error in
            XCTAssertEqual(
                "\(error)",
                """
                Sum.swift:3 names 4 mutants; none of them can be tested on its own:
                \(note)
                  'Sources/Sum.swift:3:9 RelationalOperatorReplacement': one of 2 RelationalOperatorReplacement \
                mutants that share one switch, so can't be tested alone
                Nothing was tested.
                """
            )
        }

        try assertOnlyMutantsTestedAloneAreOffered()
    }

    /// With a place of repeats beside one of a single mutant, the message offers only the single one, and that option
    /// is accepted.
    private func assertOnlyMutantsTestedAloneAreOffered() throws {
        state.mutationMapping = try [
            mapping("Sources/Sum.swift", [Place(3, 4, .ror), Place(3, 9, .ror), Place(3, 9, .ror)]),
        ]
        let repeatedKeys = MutantKey.keys(for: state.mutationMapping.flatMap(\.mutationSchemata), under: copy)
        var message = ""
        XCTAssertThrowsError(
            try SelectMutant.select(try MutantReference.parse("Sum.swift:3"), among: repeatedKeys, roots: [project])
        ) { error in
            message = "\(error)"
        }
        XCTAssertEqual(
            message,
            """
            Sum.swift:3 names 3 mutants; give one of these:
              --mutant 'Sources/Sum.swift:3:4 RelationalOperatorReplacement'
              'Sources/Sum.swift:3:9 RelationalOperatorReplacement': one of 2 RelationalOperatorReplacement \
            mutants that share one switch, so can't be tested alone
            Nothing was tested.
            """
        )
        let offered = message.components(separatedBy: "\n")
            .filter { $0.hasPrefix("  --mutant ") }
            .map { String($0.dropFirst("  --mutant '".count).dropLast()) }
        XCTAssertEqual(offered.count, 1)
        for option in offered {
            let reference = try MutantReference.parse(option)
            XCTAssertNoThrow(try SelectMutant.select(reference, among: repeatedKeys, roots: [project]), option)
        }
    }

    /// A file's mapping in the copy, with a mutant at each of `places`, in their order, each in a code block of its
    /// own.
    private func mapping(
        _ path: String,
        _ places: [Place]
    ) throws -> SchemataMutationMapping {
        let filePath = copy.appendingPathComponent(path).path
        var mapping = SchemataMutationMapping(filePath: filePath)
        for (index, place) in places.enumerated() {
            try mapping.add(
                sourceCode("let value\(index) = a == b").statements,
                MutationSchema.make(
                    filePath: filePath,
                    mutationOperatorId: place.mutationOperatorId,
                    syntaxMutation: "let value\(index) = a != b",
                    position: MutationPosition(utf8Offset: index * 100, line: place.line, column: place.column)
                )
            )
        }
        return mapping
    }
}
