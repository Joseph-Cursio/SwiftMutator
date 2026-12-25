import Gherkin
@testable import muterCore

/// The steps about a mutant's test run, and what its log and the way it ends say of the mutant.
extension MutatorSteps {
    static func defineStepsAboutATestRun(in registry: inout StepRegistry<MutatorWorld>) throws {
        try registry.define("a mutant's test run logs:") { world, context in
            try world.testRun.write(context.docString().content)
        }
        try registry.define("it exits with status {int}") { world, context in
            try world.testRun.exit(withStatus: context.arguments[0].text)
        }
        try registry.define("it reaches the time limit") { world, _ in
            try world.testRun.reachTheTimeLimit()
        }
        try registry.define("the tests run with {word}") { world, context in
            try world.testRun.runTests(with: context.arguments[0].text)
        }
        try registry.define("a script runs the tests") { world, _ in
            try world.testRun.runTestsWithAScript()
        }
        try registry.define("stopAtFirstFailure is off") { world, _ in
            try world.testRun.goToTheEnd()
        }
        try registry.define("the passing baseline logs:") { world, context in
            try world.testRun.writeBaseline(context.docString().content)
        }
        try registry.define("the run is classified") { world, _ in
            try await world.testRun.classify()
        }
        try registry.define("the outcome is {string}") { world, context in
            try checkOutcome(of: world.testRun.requireResult(), is: context.arguments[0].text)
        }
        try registry.define("the run stops at {string}") { world, context in
            let (stop, expected) = (try world.testRun.requireResult().stoppingLine, context.arguments[0].text)
            try expect(
                stop == expected,
                "Expected the run to stop at \"\(expected)\", but it "
                    + (stop.map { "stops at \"\($0)\"." } ?? "goes to its end.")
            )
        }
        try registry.define("the run goes to its end") { world, _ in
            let stop = try world.testRun.requireResult().stoppingLine
            try expect(stop == nil, "Expected the run to go to its end, but it stops at \"\(stop ?? "")\".")
        }
    }

    /// Words no outcome has fail as such, so a slip isn't taken for a wrong outcome.
    private static func checkOutcome(of result: ScenarioTestRun.Result, is words: String) throws {
        let known = TestSuiteOutcome.allCases.map(\.asMutationTestOutcome)
        try expect(
            known.contains(words),
            "No outcome is \"\(words)\". The outcomes are \(known.map { "\"\($0)\"" }.joined(separator: ", "))."
        )
        let outcome = result.outcome.asMutationTestOutcome
        try expect(outcome == words, "Expected the outcome \"\(words)\", but it is \"\(outcome)\".")
    }
}
