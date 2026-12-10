@testable import Gherkin
import Testing

/// How a pickle's steps run: in order, in a world of the pickle's own, stopping at the first that doesn't pass.
struct ScenarioRunnerTests {
    private struct Thrown: Error {}

    private func runner() throws -> ScenarioRunner<Box> {
        var registry = StepRegistry<Box>()
        try registry.define("remember {word}") { box, context in
            box.values.append(context.arguments[0].text)
        }
        try registry.define("the world holds {int} value") { box, context in
            try expectEqual(box.values.count, Int(context.arguments[0].text), what: "The number of values")
        }
        try registry.define("it fails") { _, _ in
            throw StepFailure("It failed on purpose.")
        }
        try registry.define("it throws") { _, _ in
            throw Thrown()
        }
        try registry.define("it waits") { box, _ in
            await Task.yield()
            box.values.append("waited")
        }
        try registry.define("the table:") { box, context in
            box.values += try context.dataTable().singleColumn()
        }
        try registry.define("the text:") { box, context in
            box.values.append(try context.docString().content)
        }
        try registry.define("the values are {string}") { box, context in
            try expectEqual(box.values.joined(separator: ","), context.arguments[0].text, what: "The values")
        }
        try registry.define("{word} or {word}") { _, _ in
            // Ambiguous with the one below for "remember or forget", so never run.
        }
        try registry.define("{word} or forget") { _, _ in
            // Ambiguous with the one above, so never run.
        }
        return ScenarioRunner(registry: registry) { Box() }
    }

    private func pickle(_ steps: String) throws -> Pickle {
        let source = "Feature: F\n  Scenario: S\n" + steps
        return try #require(PickleCompiler.compile(GherkinParser.parse(source, uri: "run.feature")).first)
    }

    @Test
    func everyStepPasses() async throws {
        let steps = "    Given remember a\n    And it waits\n    Then the values are 'a,waited'\n"
        let result = try await runner().run(pickle(steps))
        #expect(result.passed)
        #expect(result.failure == nil)
        #expect(result.failingLine == nil)
        #expect(result.steps.map(\.status) == [.passed, .passed, .passed])
    }

    @Test
    func theFirstFailureStopsThePickleAndTheRestAreSkipped() async throws {
        let result = try await runner().run(pickle("    Given remember a\n    When it fails\n    Then remember b\n"))
        #expect(!result.passed)
        #expect(result.steps.map(\.status) == [.passed, .failed("It failed on purpose."), .skipped])
        #expect(result.failure?.step.text == "it fails")
        #expect(result.failingLine == 4)
    }

    @Test
    func anErrorThatIsntAStepFailureFailsTheStepNamingIt() async throws {
        let result = try await runner().run(pickle("    When it throws\n"))
        guard case let .failed(message)? = result.failure?.status else {
            Issue.record("Expected a failure: \(result.steps)")
            return
        }
        #expect(message.contains("Thrown"))
    }

    @Test
    func anUndefinedStepStopsThePickle() async throws {
        let result = try await runner().run(pickle("    When nobody knows this\n    Then remember a\n"))
        #expect(result.steps.map(\.status) == [.undefined, .skipped])
        #expect(result.failingLine == 3)
    }

    @Test
    func anAmbiguousStepStopsThePickleListingTheCandidates() async throws {
        let result = try await runner().run(pickle("    When remember or forget\n    Then remember a\n"))
        guard case let .ambiguous(candidates)? = result.failure?.status else {
            Issue.record("Expected an ambiguous step: \(result.steps)")
            return
        }
        #expect(candidates.count == 2)
        #expect(candidates.allSatisfy { $0.contains("GherkinTests/ScenarioRunnerTests.swift:") })
        #expect(result.steps.last?.status == .skipped)
    }

    @Test
    func eachPickleRunsInAFreshWorld() async throws {
        let runner = try runner()
        let pickle = try pickle("    Given remember a\n    Then the world holds 1 value\n")
        #expect(await runner.run(pickle).passed)
        #expect(await runner.run(pickle).passed)
    }

    @Test
    func aStepGetsItsTableAndDocString() async throws {
        let result = try await runner().run(pickle(#"""
                Given the table:
                  | x |
                  | y |
                And the text:
                  """
                  z
                  """
                Then the values are "x,y,z"

            """#))
        #expect(result.passed, "\(result.steps)")
    }

    @Test
    func aStepThatNeedsATableOrDocStringFailsWithoutOne() async throws {
        let result = try await runner().run(pickle("    Given the table:\n"))
        #expect(result.failure?.status == .failed(#""the table:" needs a table after it."#))
        let text = try await runner().run(pickle("    Given the text:\n"))
        #expect(text.failure?.status == .failed(#""the text:" needs a doc string after it."#))
    }

    /// A scenario with no steps checks nothing, so it mustn't read as passing.
    @Test
    func aPickleWithNoStepsDoesntPass() async throws {
        let result = try await runner().run(pickle(""))
        #expect(!result.passed)
        #expect(result.hasNoSteps)
        #expect(result.failure == nil)
        #expect(result.failingLine == 2)
    }
}
