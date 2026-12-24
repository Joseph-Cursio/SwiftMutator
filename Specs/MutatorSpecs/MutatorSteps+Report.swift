import Gherkin

/// The steps about what the reports make of the mutants' results.
extension MutatorSteps {
    static func defineStepsAboutTheReports(in registry: inout StepRegistry<MutatorWorld>) throws {
        try registry.define("mutants with these results:") { world, context in
            try world.report.describeResults { try $0.add(context.dataTable()) }
        }
        try registry.define("no mutant has a result") { world, _ in
            try world.report.describeResults { try $0.haveNone() }
        }
        try registry.define("no test ran the file {word}") { world, context in
            try world.report.leaveOut(context.arguments[0].text)
        }
        try registry.define("the reports are made") { world, _ in
            try world.report.make()
        }
        try registry.define("the mutation score is {string}") { world, context in
            try check(world.report.requireReports().scores, are: context.arguments[0].text, what: "score")
        }
        try registry.define("the counts by outcome are {string}") { world, context in
            try check(world.report.requireReports().counts, are: context.arguments[0].text, what: "counts")
        }
        try registry.define("the score line is {string}") { world, context in
            try check(world.report.requireReports().scoreLines, are: context.arguments[0].text, what: "score line")
        }
        try registry.define("the scores by file are:") { world, context in
            let listed = try world.report.requireReports().filesListed
            try check(listed, against: context.dataTable(), columns: ["file", "mutants", "score"], what: "The scores")
        }
        try registry.define("the surviving mutants are:") { world, context in
            let listed = try world.report.requireReports().survivorsListed
            try check(listed, against: context.dataTable(), columns: ["file", "line", "outcome"], what: "The survivors")
        }
        try registry.define("the mutants not covered are:") { world, context in
            let listed = try world.report.requireReports().notCoveredListed
            try check(listed, against: context.dataTable(), columns: ["file", "line"], what: "The mutants not covered")
        }
    }

    /// Every report must show `expected`, so one that disagrees with the others fails, by name.
    static func check(_ shown: [MadeReports.Shown], are expected: String, what: String) throws {
        let wrong = shown.filter { $0.text != expected }
            .map { "  the \($0.report) report: " + ($0.text.map { "\"\($0)\"" } ?? "none found") }
        try expect(
            wrong.isEmpty,
            "Expected the \(what) \"\(expected)\" in every report, but these differ:\n"
                + wrong.joined(separator: "\n")
        )
    }

    /// Every report must list the rows of `table`, in its order. The table must have every one of `columns`, in order.
    static func check(
        _ listed: [MadeReports.Listed],
        against table: DataTable,
        columns: [String],
        what: String
    ) throws {
        try expect(
            table.header == columns,
            "\(what) need the columns \(columns.joined(separator: ", ")), in that order."
        )
        var failures: [String] = []
        for (report, rows) in listed {
            let shown = "\(what) in the \(report) report"
            do {
                try expectEqual(rows: rows, Array(table.rows.dropFirst()), what: shown, header: columns)
            } catch let failure as StepFailure {
                failures.append(failure.message)
            }
        }
        try expect(failures.isEmpty, failures.joined(separator: "\n"))
    }
}
