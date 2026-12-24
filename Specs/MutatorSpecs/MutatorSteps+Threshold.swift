import Gherkin

/// The steps about the threshold for a run's score, and the verdict on it.
extension MutatorSteps {
    static func defineStepsAboutTheThreshold(in registry: inout StepRegistry<MutatorWorld>) throws {
        try registry.define("{int} more mutants were taken out of the build with others") { world, context in
            try world.report.describeResults { try $0.takeOutWithOthers(number(context.arguments[0])) }
        }
        try registry.define("--fail-under is {word}") { world, context in
            try world.describeCheck { try $0.setFlag(context.arguments[0].text) }
        }
        try registry.define("failUnder in muter.conf.yml is {word}") { world, context in
            try world.describeCheck { try $0.setKey(context.arguments[0].text) }
        }
        try registry.define("the run was given {word}") { world, context in
            try world.describeCheck { try $0.setPart(context.arguments[0].text) }
        }
        try registry.define("no other shard holds a mutant") { world, _ in
            try world.describeCheck { try $0.emptyOtherShards() }
        }
        try registry.define("the sample holds every mutant") { world, _ in
            try world.describeCheck { try $0.sampleEveryMutant() }
        }
        try registry.define("the run finishes") { world, _ in
            try world.report.make(checked: true)
        }
        try registry.define("the run is stopped before it finishes") { world, _ in
            try world.report.make(checked: true, stoppedEarly: true)
        }
        try registry.define("{word} is given as the threshold") { world, context in
            try world.give(context.arguments[0].text, for: .failUnder)
        }
        try defineChecksOfTheVerdict(in: &registry)
    }

    private static func defineChecksOfTheVerdict(in registry: inout StepRegistry<MutatorWorld>) throws {
        try registry.define("the run exits with status {int}") { world, context in
            let status = try world.run.ended?.exitStatus ?? world.report.check.requireExitStatus()
            try expectEqual(status, number(context.arguments[0]), what: "exit status")
        }
        try registry.define("the verdict is {string}") { world, context in
            try check(world.report.requireVerdicts(), are: context.arguments[0].text, what: "verdict")
        }
        try registry.define("there is no verdict") { world, _ in
            try checkNoVerdict(in: world.report.requireVerdicts())
        }
        try registry.define("summary.json's {word} is:") { world, context in
            _ = try world.report.check.requireChecks()
            let name = context.arguments[0].text
            let values = try world.report.requireReports().summarised(name)?.mapValues(world.report.shortened)
            try check(values, against: context.dataTable(), named: name)
        }
        try registry.define("--fail-under and failUnder both take it") { world, _ in
            try ScenarioSetting.failUnder.checkBothTake(world.requireGiven(for: .failUnder))
        }
        try registry.define("--fail-under and failUnder both refuse it") { world, _ in
            try ScenarioSetting.failUnder.checkBothRefuse(world.requireGiven(for: .failUnder))
        }
    }

    /// The number an `{int}` in a phrase matched.
    static func number(_ argument: ParameterValue) throws -> Int {
        guard case let .int(number) = argument else { throw StepFailure("\(argument.text) isn't a number.") }
        return number
    }

    /// Neither what the run prints nor the Markdown report may show a verdict.
    static func checkNoVerdict(in shown: [MadeReports.Shown]) throws {
        let given = shown.compactMap { verdict in verdict.text.map { "\(verdict.report): \"\($0)\"" } }
        try expect(given.isEmpty, "Expected no verdict, but there is one: \(given.joined(separator: ", ")).")
    }

    /// Every key of the check summary.json has under `name`, and no other, must be in `table`, in any order.
    private static func check(_ values: [String: String]?, against table: DataTable, named name: String) throws {
        try expect(table.header == ["key", "value"], "The \(name) needs the columns key, value, in that order.")
        guard let values else { throw StepFailure("summary.json has no \(name).") }
        let rows = values.sorted { $0.key < $1.key }.map { [$0.key, $0.value] }
        let expected = table.rows.dropFirst().sorted { ($0.first ?? "") < ($1.first ?? "") }
        try expectEqual(rows: rows, expected, what: "summary.json's \(name)", header: ["key", "value"])
    }
}
