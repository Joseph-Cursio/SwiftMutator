import Gherkin
@testable import muterCore

/// The steps the features in Specs/Features use, exactly those Specs/STEPS.md lists under "Steps the features use
/// now". A new phrase goes in both.
enum MutatorSteps {
    /// The columns `Then the changes are:` can have, each a part of a mutant as a report names it.
    enum ChangeColumn: String, CaseIterable {
        case line, before, after, description

        /// This part of `mutant`.
        func value(in mutant: MutationSchema) -> String {
            switch self {
            case .line: String(mutant.position.line)
            case .before: mutant.snapshot.before
            case .after: mutant.snapshot.after
            case .description: mutant.snapshot.description
            }
        }
    }

    static func registry() throws -> StepRegistry<MutatorWorld> {
        var registry = StepRegistry<MutatorWorld>()
        try registry.define("the Swift file:") { world, context in
            world.write(try context.docString().content)
        }
        try registry.define("excludeCalls lists {string}") { world, context in
            try world.excludeCalls(context.arguments[0].text)
        }
        try registry.define("{word} looks for mutants") { world, context in
            try world.findMutants(by: context.arguments[0].text)
        }
        try registry.define("every operator looks for mutants") { world, _ in
            try await world.discoverMutants()
        }
        try registry.define("the changes are:") { world, context in
            try checkChanges(of: world.requireMutants(), against: context.dataTable())
        }
        try registry.define("the mutated code is:") { world, context in
            try checkMutatedCode(of: world.requireMutants(), against: context.dataTable())
        }
        try registry.define("the mutated code is exactly:") { world, context in
            try checkExactCode(of: world.requireMutants(), against: context.docString().content)
        }
        try registry.define("there are no mutants") { world, _ in
            try checkNoMutants(in: world.requireMutants())
        }
        try registry.define("the mutants come from these operators, in any order:") { world, context in
            try checkOperators(of: world.requireMutants(), against: context.dataTable())
        }
        try defineStepsAboutTheBuild(in: &registry)
        try defineStepsAboutCoverage(in: &registry)
        try defineStepsAboutATestRun(in: &registry)
        try defineStepsAboutTheReports(in: &registry)
        try defineStepsAboutTheThreshold(in: &registry)
        try defineStepsAboutTheScoreDrop(in: &registry)
        try defineStepsAboutDoubtfulKills(in: &registry)
        try defineStepsAboutARun(in: &registry)
        return registry
    }

    /// Each mutant's line and change, in the table's columns, one row for each mutant.
    private static func checkChanges(of mutants: [MutationSchema], against table: DataTable) throws {
        let header = table.header ?? []
        let columns = header.compactMap(ChangeColumn.init(rawValue:))
        let unknown = header.filter { ChangeColumn(rawValue: $0) == nil }
        try expect(
            unknown.isEmpty,
            "The changes can have the columns \(ChangeColumn.allCases.map(\.rawValue).joined(separator: ", ")), "
                + "not \(unknown.joined(separator: ", "))."
        )
        let expected = try table.hashes().map { row in header.map { row[$0] ?? "" } }
        let actual = mutants.map { mutant in columns.map { $0.value(in: mutant) } }
        try expectEqual(rows: actual, expected, what: "The changes", header: header)
    }

    /// Each mutant's statement list, its whitespace collapsed, one row for each mutant.
    private static func checkMutatedCode(of mutants: [MutationSchema], against table: DataTable) throws {
        let expected = try table.singleColumn().map { [$0] }
        let actual = mutants.map { [collapsingWhitespace($0.syntaxMutation.description)] }
        try expectEqual(rows: actual, expected, what: "The mutated code")
    }

    /// The one mutant's statement list, line by line.
    private static func checkExactCode(of mutants: [MutationSchema], against text: String) throws {
        try expect(mutants.count == 1, "This step needs exactly one mutant, and there are \(mutants.count).")
        let actual = mutants.flatMap { codeLines($0.syntaxMutation.description) }
        try expectEqual(rows: actual.map { [$0] }, codeLines(text).map { [$0] }, what: "The mutated code's lines")
    }

    private static func checkNoMutants(in mutants: [MutationSchema]) throws {
        let found = mutants.map { "line \($0.position.line): \($0.snapshot.description)" }
        try expect(
            found.isEmpty,
            "Expected no mutants, but there are \(found.count):\n" + found.map { "  " + $0 }.joined(separator: "\n")
        )
    }

    /// The operator of each mutant, compared as a multiset: sorted on both sides.
    private static func checkOperators(of mutants: [MutationSchema], against table: DataTable) throws {
        let expected = try table.singleColumn().sorted().map { [$0] }
        let actual = mutants.map(\.mutationOperatorId.rawValue).sorted().map { [$0] }
        try expectEqual(rows: actual, expected, what: "The mutants' operators, sorted by name")
    }

    /// The lines of `text`, without the spaces at the end of each, which a reader can't see, or the blank lines at
    /// either end.
    static func codeLines(_ text: String) -> [String] {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            String(line.reversed().drop(while: \.isWhitespace).reversed())
        }
        return Array(lines.drop(while: \.isEmpty).reversed().drop(while: \.isEmpty).reversed())
    }

    /// `text` with every run of whitespace, newlines too, made one space, and none at either end.
    static func collapsingWhitespace(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
