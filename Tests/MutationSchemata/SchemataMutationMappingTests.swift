import Foundation
@testable import muterCore
import XCTest

/// The order of a file's mutants (`SchemataMutationMapping.mutationSchemata`), which mutation testing runs them in and
/// reports them in.
final class SchemataMutationMappingTests: XCTestCase {
    private let path = "/project_mutated/Sources/Sum.swift"

    // As text, as in a switch ID, line 10 came before line 9 and line 100 before line 11, and each operator's mutants
    // came in turn.
    func test_aFilesMutants_comeByLineAndColumn_asNumbers_thenByOperator() throws {
        let mapping = try SchemataMutationMapping.make(
            (source: "let later = 1", schemata: [mutant(line: 10, column: 5), mutant(line: 9, column: 12)]),
            (source: "let earlier = 2", schemata: [
                mutant(line: 100, column: 5),
                mutant(line: 9, column: 5, .ror),
                mutant(line: 11, column: 5, .removeSideEffects),
                mutant(line: 9, column: 5, .logicalOperator),
            ]),
            filePath: path
        )

        XCTAssertEqual(mapping.mutationSchemata.map(label), [
            "9:5 ChangeLogicalConnector",
            "9:5 RelationalOperatorReplacement",
            "9:12 RelationalOperatorReplacement",
            "10:5 RelationalOperatorReplacement",
            "11:5 RemoveSideEffects",
            "100:5 RelationalOperatorReplacement",
        ])
    }

    // Their occurrences number them in this order (`MutantKey.keys`), and so does a test plan's run.
    func test_repeatsOfAPlaceAndOperator_keepTheOrderDiscoveryFoundThemIn() throws {
        let mapping = try SchemataMutationMapping.make(
            (source: "let first = 1", schemata: [
                mutant(line: 9, column: 5, after: "first"),
                mutant(line: 10, column: 5),
                mutant(line: 9, column: 5, after: "second"),
            ]),
            filePath: path
        )

        let repeats = mapping.mutationSchemata.filter { $0.position.line == 9 }
        XCTAssertEqual(repeats.map(\.snapshot.after), ["first", "second"])

        let plan = try JSONDecoder().decode(SchemataMutationMapping.self, from: JSONEncoder().encode(mapping))
        XCTAssertEqual(plan.mutationSchemata.map(\.snapshot.after), mapping.mutationSchemata.map(\.snapshot.after))
    }

    // Blocks are kept by key, whose order varies from one process to the next, so they're put in source order: eight
    // in their order by chance would be one run in 40,320.
    func test_repeatsInSeveralBlocks_comeInTheBlocksSourceOrder() throws {
        var mapping = SchemataMutationMapping(filePath: path)
        // The last block first. Each block's leading spaces put its first statement at an offset of its own.
        for number in (1 ... 8).reversed() {
            let block = try sourceCode(String(repeating: " ", count: number) + "let block\(number) = \(number)")
            try mapping.add(block.statements, mutant(line: 9, column: 5, after: "\(number)"))
        }

        XCTAssertEqual(mapping.mutationSchemata.map(\.snapshot.after), (1 ... 8).map { "\($0)" })
    }

    // A test plan writes each path relative to its copy and resolves it again when it is read. The plan's code switches
    // each mutant on by the ID the plan records, so no ID may be made again from the relative path.
    func test_aMappingMadeRelative_andResolvedAgain_isTheSame() throws {
        let mapping = try SchemataMutationMapping.make(
            (source: "let later = 1", schemata: [mutant(line: 10, column: 5), mutant(line: 9, column: 12)]),
            (source: "let earlier = 2", schemata: [
                mutant(line: 9, column: 5, after: "first"),
                mutant(line: 9, column: 5, after: "second"),
            ]),
            filePath: path
        )
        let root = URL(fileURLWithPath: "/project_mutated")

        let relative = mapping.relative(to: root)

        XCTAssertEqual(relative.filePath, "Sources/Sum.swift")
        XCTAssertEqual(Set(relative.mutationSchemata.map(\.filePath)), ["Sources/Sum.swift"])
        XCTAssertEqual(relative.mutationSchemata.map(\.id), mapping.mutationSchemata.map(\.id))
        XCTAssertEqual(relative.mutationSchemata.map(label), mapping.mutationSchemata.map(label))
        XCTAssertEqual(relative.mutationSchemata.map(\.snapshot.after), mapping.mutationSchemata.map(\.snapshot.after))
        XCTAssertEqual(relative.resolved(under: root), mapping)
        XCTAssertEqual(relative.resolved(under: root).filePath, path)
    }

    // A file outside the copy has no path relative to it, so it keeps its own both ways.
    func test_aMappingOutsideTheRoot_keepsItsPaths() throws {
        let mapping = try SchemataMutationMapping.make(
            (source: "let value = 1", schemata: [mutant(line: 3, column: 5)]),
            filePath: path
        )
        let elsewhere = URL(fileURLWithPath: "/elsewhere")

        XCTAssertEqual(mapping.relative(to: elsewhere), mapping)
        XCTAssertEqual(mapping.relative(to: elsewhere).filePath, path)
        XCTAssertEqual(mapping.resolved(under: elsewhere), mapping)
    }

    // An operator's test compares what the visitor found with the mapping it expects, so one that files a mutant under
    // another block has to fail (#387). Each of these holds the same blocks and the same mutants.
    func test_mappingsThatHoldAMutantInAnotherBlock_arentEqual() throws {
        let first = try mutant(line: 6, column: 5)
        let second = try mutant(line: 10, column: 5)
        let third = try mutant(line: 15, column: 5)
        func mapping(_ one: MutationSchemata, _ two: MutationSchemata) throws -> SchemataMutationMapping {
            try .make((source: "let one = 1", schemata: one), (source: "let two = 2", schemata: two), filePath: path)
        }

        XCTAssertNotEqual(try mapping([first], [second]), try mapping([second], [first]))
        XCTAssertNotEqual(try mapping([first, second], [third]), try mapping([first], [second, third]))
    }

    // Two functions can have the same body, so a block's text doesn't always tell it from another. Its place does.
    func test_mappingsThatSwapTheMutantsOfTwoBlocksWithTheSameText_arentEqual() throws {
        let source = try sourceCode("func one() { run() }\nfunc two() { run() }")
        let bodies = CodeBlockListCollector.lists(in: source).filter { $0.description.trimmed == "run()" }
        XCTAssertEqual(bodies.count, 2)
        let found = try [mutant(line: 1, column: 14), mutant(line: 2, column: 14)]
        func mapping(filing schemata: MutationSchemata) -> SchemataMutationMapping {
            var filed = SchemataMutationMapping(filePath: path)
            for (body, schema) in zip(bodies, schemata) {
                filed.add(body, schema)
            }
            return filed
        }

        XCTAssertEqual(mapping(filing: found), mapping(filing: found))
        XCTAssertNotEqual(mapping(filing: found), mapping(filing: found.reversed()))
    }

    // A body's one statement has the body's text and place, and only its kind tells them apart. Blocks are kept by key,
    // whose order varies from one mapping to the next while both are in memory, so many are compared at once.
    func test_mappingsThatSwapTheMutantsOfABodyAndItsOneStatement_arentEqual() throws {
        let body = try sourceCode("run()").statements
        let statement = try XCTUnwrap(body.first)
        let first = try mutant(line: 1, column: 1)
        let second = try mutant(line: 1, column: 4)
        func mapping(ofBody inBody: MutationSchema, ofStatement inOne: MutationSchema) -> SchemataMutationMapping {
            var filed = SchemataMutationMapping(filePath: path)
            filed.add(at: .statements(body), inBody)
            filed.add(at: .statement(statement), inOne)
            return filed
        }

        let same = (0 ..< 100).map { _ in mapping(ofBody: first, ofStatement: second) }
        let swapped = (0 ..< 100).map { _ in mapping(ofBody: second, ofStatement: first) }

        XCTAssertEqual(same.filter { $0 == same[0] }.count, 100)
        XCTAssertEqual(swapped.filter { $0 == same[0] }.count, 0)
    }

    // A test lists the blocks, and the mutants of each, in the order that reads best, not the one they are found in.
    func test_mappingsThatListTheSameBlocksInAnotherOrder_areEqual() throws {
        let first = try mutant(line: 6, column: 5)
        let second = try mutant(line: 7, column: 5)
        let third = try mutant(line: 10, column: 5)

        XCTAssertEqual(
            try SchemataMutationMapping.make(
                (source: "let one = 1", schemata: [first, second]), (source: "let two = 2", schemata: [third])
            ),
            try SchemataMutationMapping.make(
                (source: "let two = 2", schemata: [third]), (source: "let one = 1", schemata: [second, first])
            )
        )
    }

    private func mutant(
        line: Int,
        column: Int,
        _ mutationOperatorId: MutationOperator.Id = .ror,
        after: String = "<"
    ) throws -> MutationSchema {
        try .make(
            filePath: path,
            mutationOperatorId: mutationOperatorId,
            position: MutationPosition(utf8Offset: line * 100 + column, line: line, column: column),
            snapshot: .make(before: ">", after: after, description: "changed > to \(after)")
        )
    }

    private func label(_ schema: MutationSchema) -> String {
        "\(schema.position.line):\(schema.position.column) \(schema.mutationOperatorId.rawValue)"
    }
}
