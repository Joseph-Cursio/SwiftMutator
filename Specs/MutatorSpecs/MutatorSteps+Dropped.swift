import Gherkin
@testable import muterCore

/// The steps about what the build compiles, and the mutants dropped for it.
extension MutatorSteps {
    /// The columns `Then the dropped mutants are:` can have, each a part of what `--verbose` says of a dropped mutant.
    enum DroppedColumn: String, CaseIterable {
        case line, `operator`, before, after, description, reason

        /// This part of `mutant`.
        func value(in mutant: DroppedMutant) -> String {
            switch self {
            case .line: String(mutant.position.line)
            case .operator: mutant.mutationOperatorId.rawValue
            case .before: mutant.snapshot.before
            case .after: mutant.snapshot.after
            case .description: mutant.snapshot.description
            case .reason: Self.reason(in: mutant)
            }
        }

        /// What `--verbose` gives as the reason: all that follows the change, which is in parentheses.
        private static func reason(in mutant: DroppedMutant) -> String {
            guard let change = mutant.line.range(of: "(\(mutant.snapshot.description)): ") else { return mutant.line }
            return String(mutant.line[change.upperBound...])
        }
    }

    static func defineStepsAboutTheBuild(in registry: inout StepRegistry<MutatorWorld>) throws {
        try registry.define("the build is for {word}") { world, context in
            try world.describeBuild { try $0.build(for: context.arguments[0].text) }
        }
        try registry.define("the project's targets set these conditions:") { world, context in
            try world.describeBuild { try $0.setConditions(context.dataTable()) }
        }
        try registry.define("the file is only in the target {word}") { world, context in
            try world.describeBuild { try $0.putFile(inTarget: context.arguments[0].text) }
        }
        try registry.define("a build file names the condition {word}") { world, context in
            try world.describeBuild { try $0.nameElsewhere(context.arguments[0].text) }
        }
        try registry.define("the compiler is Swift {word}, in Swift {word} mode") { world, context in
            let (version, mode) = (context.arguments[0].text, context.arguments[1].text)
            try world.describeBuild { try $0.compile(withSwift: version, mode: mode) }
        }
        try registry.define("the dropped mutants are:") { world, context in
            try checkDropped(world.requireDroppedMutants(), against: context.dataTable())
        }
        try registry.define("no mutants are dropped") { world, _ in
            let dropped = try world.requireDroppedMutants().map(\.line)
            try expect(
                dropped.isEmpty,
                "Expected no dropped mutants, but there are \(dropped.count):\n"
                    + dropped.map { "  " + $0 }.joined(separator: "\n")
            )
        }
    }

    /// Each dropped mutant's place, change and reason, in the table's columns, one row for each mutant.
    private static func checkDropped(_ mutants: [DroppedMutant], against table: DataTable) throws {
        let header = table.header ?? []
        let columns = header.compactMap(DroppedColumn.init(rawValue:))
        let unknown = header.filter { DroppedColumn(rawValue: $0) == nil }
        try expect(
            unknown.isEmpty,
            "The dropped mutants can have the columns "
                + "\(DroppedColumn.allCases.map(\.rawValue).joined(separator: ", ")), "
                + "not \(unknown.joined(separator: ", "))."
        )
        let expected = try table.hashes().map { row in header.map { row[$0] ?? "" } }
        let actual = mutants.map { mutant in columns.map { $0.value(in: mutant) } }
        try expectEqual(rows: actual, expected, what: "The dropped mutants", header: header)
    }
}
