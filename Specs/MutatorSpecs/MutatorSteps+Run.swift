import Gherkin

/// The steps about a run that tests mutants, and which of them it tests again.
extension MutatorSteps {
    static func defineStepsAboutARun(in registry: inout StepRegistry<MutatorWorld>) throws {
        try registry.define("mutationTestWorkers is {int}") { world, context in
            try world.run.setWorkers(number(context.arguments[0]))
        }
        try registry.define("mutationTestTimeout is {int}") { world, context in
            try world.run.setTimeLimit(number(context.arguments[0]))
        }
        try registry.define("the tests end like this for the mutant on each line:") { world, context in
            try world.run.add(context.dataTable())
        }
        try registry.define("{int} mutants loop forever") { world, context in
            try world.run.addEndlessLoops(number(context.arguments[0]))
        }
        try registry.define("{int} other mutants survive") { world, context in
            try world.run.addSurvivors(number(context.arguments[0]))
        }
        try registry.define("the mutants are tested") { world, _ in
            try await world.run.testMutants()
            try showReports(in: world)
        }
        try defineStepsAboutARunThatStops(in: &registry)
        try defineChecksOfARun(in: &registry)
    }

    /// The reports of what the run tested, if it tested anything.
    static func showReports(in world: MutatorWorld) throws {
        if let outcome = try world.run.requireEnded().outcome { try world.report.show(outcome) }
    }

    private static func defineChecksOfARun(in registry: inout StepRegistry<MutatorWorld>) throws {
        let testedAgain = "once every mutant is tested, those on these lines are tested again, in order:"
        try registry.define(testedAgain) { world, context in
            let tests = try world.run.requireTests()
            let expected = try context.dataTable().singleColumn().map { [$0] }
            try expectEqual(rows: tests.linesTestedAgain.map { ["\($0)"] }, expected, what: "The mutants tested again")
            try expect(!tests.startedTooEarly, "One was tested again before every mutant was tested.")
        }
        try registry.define("no mutant is tested again") { world, _ in
            let lines = try world.run.requireTests().linesTestedAgain
            try expect(lines.isEmpty, "Expected no mutant tested again, but those on lines \(lines) are.")
        }
        try registry.define("the most mutants tested again at once is {int}") { world, context in
            let most = try world.run.requireTests().mostAtOnce
            let expected = try number(context.arguments[0])
            try expect(most == expected, "Expected \(expected) at once at most, but there are \(most).")
        }
        try registry.define("every test run is stopped after {int} seconds") { world, context in
            let limits = try world.run.requireTests().timeLimits
            try expect(!limits.isEmpty, "No mutant is tested, so no test run has a limit.")
            let expected = try Double(number(context.arguments[0]))
            let others = limits.filter { $0 != expected }.map { $0.map { "\($0) s" } ?? "none" }
            try expect(others.isEmpty, "Expected that limit for each of \(limits.count) runs, but some have \(others).")
        }
        try registry.define("nothing the run prints contains {string}") { world, context in
            let words = context.arguments[0].text
            try expect(!words.isEmpty, "The step must say what the run doesn't print.")
            let lines = try world.run.requireEnded().printed.filter { $0.contains(words) }
            try expect(lines.isEmpty, "Expected no line with \"\(words)\", but the run printed:\n\(lines)")
        }
        try registry.define("the run prints {string}") { world, context in
            let expected = context.arguments[0].text
            let printed = try world.run.requireEnded().printed
            // Those that start as it does are the likeliest to be meant.
            let alike = printed.filter { $0.first == expected.first }
            try expect(
                printed.filter { $0 == expected }.count == 1,
                "Expected the run to print this once: \(expected)\n"
                    + "Of the lines that start with the same character, it printed:\n"
                    + alike.map { "  " + $0 }.joined(separator: "\n")
            )
        }
    }
}
