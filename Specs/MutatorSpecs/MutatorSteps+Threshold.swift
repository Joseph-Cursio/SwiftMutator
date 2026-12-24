import Gherkin
@testable import muterCore

/// The steps about the threshold for a run's score, and the verdict on it.
extension MutatorSteps {
    static func defineStepsAboutTheThreshold(in registry: inout StepRegistry<MutatorWorld>) throws {
        try registry.define("{int} more mutants were taken out of the build with others") { world, context in
            try world.report.takeOutWithOthers(number(context.arguments[0]))
        }
        try registry.define("--fail-under is {word}") { world, context in
            try world.report.describeCheck { try $0.setFlag(context.arguments[0].text) }
        }
        try registry.define("failUnder in muter.conf.yml is {word}") { world, context in
            try world.report.describeCheck { try $0.setKey(context.arguments[0].text) }
        }
        try registry.define("the run was given {word}") { world, context in
            try world.report.describeCheck { try $0.setPart(context.arguments[0].text) }
        }
        try registry.define("no other shard holds a mutant") { world, _ in
            try world.report.describeCheck { try $0.emptyOtherShards() }
        }
        try registry.define("the run finishes") { world, _ in
            try world.report.make(checked: true)
        }
        try registry.define("the run is stopped before it finishes") { world, _ in
            try world.report.make(checked: true, stoppedEarly: true)
        }
        try registry.define("{word} is given as the threshold") { world, context in
            try expect(!world.report.check.isDescribed, "An earlier step is about a run, which this isn't.")
            world.givenThreshold = context.arguments[0].text
        }
        try defineChecksOfTheVerdict(in: &registry)
    }

    private static func defineChecksOfTheVerdict(in registry: inout StepRegistry<MutatorWorld>) throws {
        try registry.define("the run exits with status {int}") { world, context in
            try expectEqual(world.report.check.requireExitStatus(), number(context.arguments[0]), what: "exit status")
        }
        try registry.define("the verdict is {string}") { world, context in
            try check(world.report.requireVerdicts(), are: context.arguments[0].text, what: "verdict")
        }
        try registry.define("there is no verdict") { world, _ in
            let given = try world.report.requireVerdicts().compactMap { verdict in
                verdict.text.map { "\(verdict.report): \"\($0)\"" }
            }
            try expect(given.isEmpty, "Expected no verdict, but there is one: \(given.joined(separator: ", ")).")
        }
        try registry.define("summary.json's gate is:") { world, context in
            _ = try world.report.check.requireChecks()
            try checkGate(world.report.requireReports().gate, against: context.dataTable())
        }
        try registry.define("--fail-under and failUnder both take it") { world, _ in
            let text = try world.requireGivenThreshold()
            let taken = [
                try ScenarioCheck.flagValue(text),
                try ScenarioCheck.configuration(failUnder: text).failUnder,
            ]
            try expect(taken == [Double(text), Double(text)], "\(text) was read as \(taken).")
        }
        try registry.define("--fail-under and failUnder both refuse it") { world, _ in
            try checkBothRefuse(world.requireGivenThreshold())
        }
    }

    /// The number an `{int}` in a phrase matched.
    private static func number(_ argument: ParameterValue) throws -> Int {
        guard case let .int(number) = argument else { throw StepFailure("\(argument.text) isn't a number.") }
        return number
    }

    /// Every key of the gate, and no other, must be in `table`, in any order.
    private static func checkGate(_ gate: [String: String]?, against table: DataTable) throws {
        try expect(table.header == ["key", "value"], "The gate needs the columns key, value, in that order.")
        guard let gate else { throw StepFailure("summary.json has no gate.") }
        let rows = gate.sorted { $0.key < $1.key }.map { [$0.key, $0.value] }
        let expected = table.rows.dropFirst().sorted { ($0.first ?? "") < ($1.first ?? "") }
        try expectEqual(rows: rows, expected, what: "summary.json's gate", header: ["key", "value"])
    }

    private static func checkBothRefuse(_ text: String) throws {
        do {
            let taken = try ScenarioCheck.flagValue(text)
            throw StepFailure("--fail-under takes \(text), as \(String(describing: taken)).")
        } catch let failure as StepFailure {
            throw failure
        } catch {
            let status = MuterCommand.exitCode(for: error).rawValue
            try expect(status == 64, "--fail-under refuses \(text) with status \(status), not 64, a usage error's.")
        }
        do {
            let taken = try ScenarioCheck.configuration(failUnder: text).failUnder
            throw StepFailure("failUnder takes \(text), as \(String(describing: taken)).")
        } catch let failure as StepFailure {
            throw failure
        } catch {
            let message = "\(error)"
            try expect(message.contains("failUnder must be"), "\(text) is refused for something else: \(message)")
        }
    }
}
