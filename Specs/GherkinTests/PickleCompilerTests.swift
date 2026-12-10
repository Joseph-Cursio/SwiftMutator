@testable import Gherkin
import Testing

/// How a document becomes the pickles it runs.
struct PickleCompilerTests {
    private func pickles(_ source: String) throws -> [Pickle] {
        PickleCompiler.compile(try GherkinParser.parse(source, uri: "spec.feature"))
    }

    @Test
    func aScenarioIsOnePickle() throws {
        let pickles = try pickles("""
            Feature: F
              Scenario: S
                Given a
            """)
        #expect(pickles == [
            Pickle(
                uri: "spec.feature",
                featureName: "F",
                ruleName: nil,
                name: "S",
                tags: [],
                line: 2,
                exampleLine: nil,
                exampleValues: [],
                steps: [PickleStep(keyword: "Given ", type: .context, text: "a", argument: nil, line: 3)]
            ),
        ])
        #expect(pickles.first?.id == "spec.feature:2")
    }

    @Test
    func anOutlineIsAPickleForEachExampleRowOfEachTable() throws {
        let pickles = try pickles("""
            Feature: F
              Scenario Outline: <a> then <b>
                Given <a> and <b>

                Examples:
                  | a | b |
                  | 1 | 2 |
                  | 3 | 4 |

                Examples:
                  | a | b |
                  | 5 | 6 |
            """)
        #expect(pickles.map(\.name) == ["1 then 2", "3 then 4", "5 then 6"])
        #expect(pickles.map { $0.steps.map(\.text) } == [["1 and 2"], ["3 and 4"], ["5 and 6"]])
        #expect(pickles.map(\.line) == [2, 2, 2])
        #expect(pickles.map(\.exampleLine) == [7, 8, 12])
        #expect(pickles.map(\.id) == ["spec.feature:7", "spec.feature:8", "spec.feature:12"])
        #expect(pickles.first?.exampleValues == [
            ExampleValue(name: "a", value: "1"), ExampleValue(name: "b", value: "2"),
        ])
    }

    @Test
    func anOutlineFillsInItsDocStringsAndTables() throws {
        let pickles = try pickles(#"""
            Feature: F
              Scenario Outline: S
                Given the code:
                  """<kind>
                  x <op> y
                  """
                Then the table:
                  | <op> | plain |

                Examples:
                  | kind  | op |
                  | swift | <  |
            """#)
        let steps = try #require(pickles.first?.steps)
        #expect(steps.first?.argument == .docString(DocString(content: "x < y", mediaType: "swift")))
        #expect(steps.last?.argument == .dataTable(DataTable(rows: [["<", "plain"]])))
    }

    /// As in the reference compiler, so that the runner sees a scenario with nothing of its own to check.
    @Test
    func aScenarioWithNoStepsGetsNoneOfTheBackgrounds() throws {
        let pickles = try pickles(
            "Feature: F\n  Background:\n    Given bg\n  Scenario: Empty\n  Scenario: Full\n    When x\n"
        )
        #expect(pickles.map { $0.steps.map(\.text) } == [[], ["bg", "x"]])
    }

    @Test
    func tagsComeFromTheFeatureRuleScenarioAndExamplesEachOnce() throws {
        let pickles = try pickles("""
            @feature @shared
            Feature: F
              @rule @shared
              Rule: R
                @scenario
                Scenario Outline: S
                  Given <a>

                  @examples @rule
                  Examples:
                    | a |
                    | 1 |
            """)
        #expect(pickles.map(\.tags) == [["@feature", "@shared", "@rule", "@scenario", "@examples"]])
        #expect(pickles.map(\.ruleName) == ["R"])
    }

    @Test
    func andButAndStarTakeTheTypeOfTheStepBeforeThem() throws {
        let pickles = try pickles("""
            Feature: F
              Background:
                * nothing came before
                Given a
              Scenario: S
                And b
                When c
                But d
                Then e
                * f
            """)
        let steps = try #require(pickles.first?.steps)
        #expect(steps.map(\.type) == [.unknown, .context, .context, .action, .action, .outcome, .outcome])
        #expect(steps.map(\.keyword) == ["* ", "Given ", "And ", "When ", "But ", "Then ", "* "])
    }

    @Test
    func backgroundStepsComeFirstTheFeaturesThenTheRules() throws {
        let pickles = try pickles("""
            Feature: F
              Background:
                Given the feature's <a>

              Scenario Outline: Outside
                Then outside <a>
                Examples:
                  | a |
                  | 1 |

              Rule: R
                Background:
                  Given the rule's
                Scenario: Inside
                  Then inside

              Rule: Plain
                Scenario: Elsewhere
                  Then elsewhere
            """)
        #expect(pickles.map { $0.steps.map(\.text) } == [
            // A background is the same for every row, so its placeholders stay.
            ["the feature's <a>", "outside 1"],
            ["the feature's <a>", "the rule's", "inside"],
            ["the feature's <a>", "elsewhere"],
        ])
        #expect(pickles.map(\.ruleName) == [nil, "R", "Plain"])
        #expect(pickles.map { $0.steps.map(\.line) } == [[3, 6], [3, 13, 15], [3, 19]])
    }

    @Test
    func aDocumentWithoutAFeatureHasNoPickles() throws {
        #expect(try pickles("# Nothing\n").isEmpty)
    }
}
