import Gherkin

/// The steps about a run that an error stops: what can stop it, and what it had tested.
extension MutatorSteps {
    static func defineStepsAboutARunThatStops(in registry: inout StepRegistry<MutatorWorld>) throws {
        try registry.define("buildTimeout is {int}") { world, context in
            try world.run.setBuildTimeout(number(context.arguments[0]))
        }
        try registry.define("the run measured coverage") { world, _ in
            try world.run.measureCoverage()
        }
        try registry.define("the baseline run comes to {string}") { world, context in
            try world.run.endBaseline(as: context.arguments[0].text)
        }
        try registry.define("the baseline run comes to {string} in the second worker's copy") { world, context in
            try world.run.endBaseline(as: context.arguments[0].text, inSecondWorkersCopy: true)
        }
        try registry.define("the run stops itself") { world, _ in
            try world.report.requireNothingDescribed()
            try await world.run.testMutants(untilItStops: true)
            try showReports(in: world)
        }
        try registry.define("the run ends because {string}") { world, context in
            try world.report.requireNothingDescribed()
            try world.run.end(because: RunEnding(context.arguments[0].text))
        }
        try registry.define("only the mutants on these lines are tested:") { world, context in
            let lines = try world.run.requireTests().runs.keys.sorted()
            let expected = try context.dataTable().singleColumn().map { [$0] }
            try expectEqual(rows: lines.map { ["\($0)"] }, expected, what: "The mutants tested")
        }
        try registry.define("the run was stopped because {string}") { world, context in
            try world.run.requireEnded().expectStop(because: RunEnding(context.arguments[0].text))
        }
        try registry.define("no mutant is tested") { world, _ in
            let lines = try world.run.requireTests().runs.keys.sorted()
            try expect(lines.isEmpty, "Expected no mutant tested, but those on lines \(lines) are.")
        }
    }
}
