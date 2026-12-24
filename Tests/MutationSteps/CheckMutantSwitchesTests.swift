import Foundation
@testable import muterCore
import SwiftParser
import TestingExtensions
import XCTest

final class CheckMutantSwitchesTests: MuterTestCase {
    /// Without ReplaceBooleanValue, the fixture's mutants are no more than a refusal names one by one
    /// (`CheckMutantSwitches.namedPerFile`).
    override var operatorsToDiscoverWith: MutationOperatorList {
        super.operatorsToDiscoverWith.filter { $0 != .replaceBooleanValue }
    }

    let state = MutationTestState()
    private let sut = CheckMutantSwitches()

    func test_whenEveryMutantHasItsSwitch_thenItPasses() throws {
        let file = try mutatedFile(named: "Check")
        XCTAssertGreaterThan(file.mapping.mutationSchemata.count, 1, "the fixture should hold several mutants")
        state.mutationMapping = [file.mapping]
        queueCode(file.rewritten)

        let result = try sut.run(with: state)

        XCTAssertEqual(result, [])
        XCTAssertEqual(fileManager.contentsAtPath, [file.mapping.filePath])
    }

    // The rewrite inserted nothing, as when its lookup of each statement list never matched (`CodeBlockKey`).
    func test_whenAFileHoldsNoSwitch_thenThrowErrorNamingItsMutants() async throws {
        let file = try mutatedFile(named: "Check")
        state.mutationMapping = [file.mapping]
        queueCode(file.original)
        let gap = CheckMutantSwitches.Gap(
            mapping: file.mapping,
            missing: file.mapping.mutationSchemata,
            unreadable: false
        )

        try await assertThrowsMuterError(
            sut.run(with: state),
            .literal(reason: CheckMutantSwitches.reason(for: [gap]))
        )
        let reason = CheckMutantSwitches.reason(for: [gap])
        let count = file.mapping.mutationSchemata.count
        XCTAssertTrue(reason.contains("\(count) mutants have no switch"), reason)
        XCTAssertTrue(reason.contains("/muted/Sources/Check.swift lacks the switches of \(count) mutants:"), reason)
        for schema in file.mapping.mutationSchemata {
            XCTAssertTrue(reason.contains("    \(schema.id)\n"), reason)
        }
        XCTAssertTrue(reason.contains("a bug in SwiftMutator's rewriting"), reason)
    }

    // A nested block's switch was once dropped while its enclosing block's was kept.
    func test_whenOneMutantLacksItsSwitch_thenOnlyItIsNamed() async throws {
        let file = try mutatedFile(named: "Check")
        let lost = try XCTUnwrap(file.mapping.mutationSchemata.last)
        state.mutationMapping = [file.mapping]
        queueCode(file.rewritten.replacingOccurrences(of: "\"\(lost.id)\"", with: "\"\""))

        try await assertThrowsMuterError(sut.run(with: state)) { error in
            guard case let .literal(reason) = error else { return XCTFail("\(error)") }
            XCTAssertTrue(reason.contains("1 mutant has no switch"), reason)
            XCTAssertTrue(reason.contains("Check.swift lacks the switch of 1 mutant:\n    \(lost.id)\n"), reason)
            XCTAssertEqual(reason.components(separatedBy: "\n    ").count, 2, reason)
        }
    }

    // An ID inside a longer string, or in a comment, is no switch.
    func test_anIDThatIsntAWholeQuotedString_isNoSwitch() throws {
        let file = try mutatedFile(named: "Check")
        let ids = file.mapping.mutationSchemata.map(\.id)
        let code = ids.map { "let note = \"see \($0)\" // \($0)" }.joined(separator: "\n")

        XCTAssertEqual(CheckMutantSwitches.mutantsWithoutASwitch(in: code, of: file.mapping).map(\.id), ids)
        XCTAssertEqual(CheckMutantSwitches.mutantsWithoutASwitch(in: file.rewritten, of: file.mapping), [])
    }

    func test_whenAFileCannotBeRead_thenThrowErrorNamingIt() async throws {
        let file = try mutatedFile(named: "Check")
        state.mutationMapping = [file.mapping]

        try await assertThrowsMuterError(sut.run(with: state)) { error in
            guard case let .literal(reason) = error else { return XCTFail("\(error)") }
            XCTAssertTrue(reason.contains("Check.swift can't be read, so these mutants' switches can't be"), reason)
            // They may well be there.
            XCTAssertFalse(reason.contains("no switch"), reason)
        }
    }

    // A file that can't be read may hold every switch, so only the other file's mutants are said to have none.
    func test_whenATestPlansFilesLackSwitchesOrCannotBeRead_thenTheRefusalTellsThemApart() throws {
        let edited = try mutatedFile(named: "Edited")
        let locked = try mutatedFile(named: "Locked")
        let lost = try XCTUnwrap(edited.mapping.mutationSchemata.last)
        let kept = try XCTUnwrap(locked.mapping.mutationSchemata.last)
        let gap = CheckMutantSwitches.Gap(mapping: edited.mapping, missing: [lost], unreadable: false)
        let unreadable = CheckMutantSwitches.Gap(mapping: locked.mapping, missing: [kept], unreadable: true)

        XCTAssertEqual("\(TestPlanRefusal.switchesMissing([unreadable]))", """
        its copy of the project can't be checked. Files with mutants can't be read, so whether their code has every \
        mutant's switch can't be checked.

          /path/to/muted/Sources/Locked.swift can't be read, so this mutant's switch can't be checked:
            \(kept.id)

        Make the files readable, or make the plan again with `swift-mutator mutate-without-running --discard-fixes`, \
        which removes any fix made by hand in the copy: keep those elsewhere first.
        """)
        let both = "\(TestPlanRefusal.switchesMissing([gap, unreadable]))"
        XCTAssertTrue(both.hasPrefix("its copy of the project no longer holds the code it was made with. 1 "), both)
        XCTAssertTrue(both.contains("Locked.swift can't be read"), both)
    }

    // run-without-mutating: the plan's code may have been edited by hand since it was made.
    func test_whenATestPlansCodeLacksASwitch_thenThePlanIsRefused() async throws {
        let file = try mutatedFile(named: "Check")
        let lost = try XCTUnwrap(file.mapping.mutationSchemata.last)
        state.runOptions = .make(testPlanURL: URL(fileURLWithPath: "/project/muter-mappings.json"))
        state.mutationMapping = [file.mapping]
        queueCode(file.rewritten.replacingOccurrences(of: "\"\(lost.id)\"", with: "\"\""))

        await AssertThrowsError(try sut.run(with: state)) { error in
            XCTAssertEqual(
                error as? TestPlanRefused,
                TestPlanRefused(
                    path: "/project/muter-mappings.json",
                    reason: .switchesMissing([.init(mapping: file.mapping, missing: [lost], unreadable: false)])
                )
            )
            XCTAssertEqual("\(error)", """
            SwiftMutator won't test the plan '/project/muter-mappings.json': its copy of the project no longer holds \
            the code it was made with. 1 mutant has no switch in the mutated project's code. Its tests would run the \
            original code, and it would survive.

              /path/to/muted/Sources/Check.swift lacks the switch of 1 mutant:
                \(lost.id)

            The copy may have been edited, a build step may have rewritten it, or another SwiftMutator may have made \
            it again. Put the files back as they were, or make the plan again with \
            `swift-mutator mutate-without-running --discard-fixes`, which removes any fix made by hand in the copy: \
            keep those elsewhere first.
            Nothing was tested.
            """)
        }
    }

    // Every file is checked before the run stops, so one error names every gap.
    func test_everyFileWithAGapIsNamed_andOneWithoutMutantsIsNotRead() async throws {
        let first = try mutatedFile(named: "First")
        let second = try mutatedFile(named: "Second")
        let third = try mutatedFile(named: "Third")
        state.mutationMapping = [
            first.mapping,
            SchemataMutationMapping(filePath: "/path/to/muted/Empty.swift"),
            second.mapping,
            third.mapping,
        ]
        queueCode(first.original)
        queueCode(second.rewritten)
        queueCode(third.original)

        try await assertThrowsMuterError(sut.run(with: state)) { error in
            guard case let .literal(reason) = error else { return XCTFail("\(error)") }
            XCTAssertTrue(reason.contains("First.swift lacks"), reason)
            XCTAssertFalse(reason.contains("Second.swift"), reason)
            XCTAssertTrue(reason.contains("Third.swift lacks"), reason)
        }
        XCTAssertEqual(
            fileManager.contentsAtPath,
            [first.mapping.filePath, second.mapping.filePath, third.mapping.filePath]
        )
    }

    // A rewrite that missed thousands of mutants still gives an error that can be read.
    func test_aFilesMissingMutantsAreNamedUpToALimit() throws {
        let file = try mutatedFile(named: "Check")
        let missing = Array(repeating: file.mapping.mutationSchemata, count: 10).flatMap(\.self)
        XCTAssertGreaterThan(missing.count, CheckMutantSwitches.namedPerFile)

        let reason = CheckMutantSwitches.reason(
            for: [.init(mapping: file.mapping, missing: missing, unreadable: false)]
        )

        XCTAssertEqual(reason.components(separatedBy: "\n    ").count - 1, CheckMutantSwitches.namedPerFile + 1, reason)
        XCTAssertTrue(reason.contains("    and \(missing.count - CheckMutantSwitches.namedPerFile) more"), reason)
    }

    // MARK: - Helpers

    struct MutatedFile {
        let mapping: SchemataMutationMapping
        let original: String
        let rewritten: String
    }

    /// A file of the mutated project holding several mutants, before and after this SwiftMutator inserts their
    /// switches.
    func mutatedFile(named name: String) throws -> MutatedFile {
        let source = SourceCodeInfo(
            path: "/path/to/muted/Sources/\(name).swift",
            code: Parser.parse(source: """
            func check(_ value: Int, _ flag: Bool) -> Bool {
                if value > 1 && flag {
                    return flag
                }
                return flag ? value < 0 : false
            }

            """)
        )
        let mapping = try XCTUnwrap(generateSchemataMappings(for: source).first)

        return MutatedFile(
            mapping: mapping,
            original: source.code.description,
            rewritten: MuterRewriter(mapping).rewrite(source.code).description
        )
    }

    /// The code the next file read holds, in the order the mappings are read.
    func queueCode(_ code: String) {
        fileManager.fileContentsToReturn = Data(code.utf8)
    }
}
