@testable import Gherkin
import Testing

/// What the parser makes of each construct of the Gherkin it reads.
struct ParserTests {
    private func parse(_ source: String) throws -> GherkinDocument {
        try GherkinParser.parse(source, uri: "test.feature")
    }

    private func feature(_ source: String) throws -> Feature {
        try #require(try parse(source).feature)
    }

    private func scenarios(of feature: Feature) -> [Scenario] {
        feature.children.compactMap { child in
            if case let .scenario(scenario) = child {
                return scenario
            }
            return nil
        }
    }

    @Test
    func aFeatureHasItsNameDescriptionAndTags() throws {
        let feature = try feature("""
            # language: en
            @first @second
            Feature: Counting
              Text under the feature,

              over two paragraphs.
              # A comment, not description.

            Scenario: One
            """)
        #expect(feature.name == "Counting")
        #expect(feature.keyword == "Feature")
        #expect(feature.line == 3)
        #expect(feature.tags == [Tag(line: 2, name: "@first"), Tag(line: 2, name: "@second")])
        #expect(feature.description == "Text under the feature,\n\nover two paragraphs.")
    }

    @Test
    func commentsAreKeptWithTheirLines() throws {
        let document = try parse("# One\nFeature: F\n  # Two\n  Scenario: S\n")
        #expect(document.comments == [Comment(line: 1, text: "# One"), Comment(line: 3, text: "# Two")])
    }

    @Test
    func aFileOfCommentsAloneHasNoFeature() throws {
        let document = try parse("# Nothing yet\n\n")
        #expect(document.feature == nil)
        #expect(document.comments.count == 1)
    }

    @Test
    func aScenarioHasItsStepsInOrder() throws {
        let scenario = try #require(scenarios(of: feature("""
            Feature: F
              Scenario: S
                Given a
                When b
                Then c
                And d
                But e
                * f
            """)).first)
        #expect(scenario.steps.map(\.keyword) == ["Given ", "When ", "Then ", "And ", "But ", "* "])
        #expect(scenario.steps.map(\.keywordType) == [.given, .when, .then, .and, .but, .star])
        #expect(scenario.steps.map(\.text) == ["a", "b", "c", "d", "e", "f"])
        #expect(scenario.steps.map(\.line) == [3, 4, 5, 6, 7, 8])
    }

    @Test
    func exampleIsAScenario() throws {
        let scenario = try #require(scenarios(of: feature("Feature: F\n  Example: E\n    Given a\n")).first)
        #expect(scenario.keyword == "Example")
        #expect(!scenario.isOutline)
    }

    @Test
    func aDocStringKeepsItsIndentationRelativeToTheOpeningDelimiter() throws {
        let step = try #require(scenarios(of: feature("""
            Feature: F
              Scenario: S
                Given the file:
                  ```swift
                  func f() {
                      g()
                  }
                    ```
            """)).first?.steps.first)
        #expect(step.argument == .docString(DocString(content: "func f() {\n    g()\n}", mediaType: "swift")))
    }

    @Test
    func aDocStringMayHoldTheOtherDelimiterAndAnEscapedOwnOne() throws {
        let step = try #require(scenarios(of: feature(#"""
            Feature: F
              Scenario: S
                Given text:
                  """
                  ```
                  \"\"\"
                  """
            """#)).first?.steps.first)
        #expect(step.argument == .docString(DocString(content: "```\n\"\"\"")))
    }

    @Test
    func aDocStringLineIndentedLessThanItsDelimiterLosesOnlyItsWhitespace() throws {
        let step = try #require(scenarios(of: feature("""
            Feature: F
              Scenario: S
                Given text:
                    \"""
                  less
                    \"""
            """)).first?.steps.first)
        #expect(step.argument == .docString(DocString(content: "less")))
    }

    @Test
    func aDataTableIsTrimmedAndUnescaped() throws {
        let step = try #require(scenarios(of: feature(#"""
            Feature: F
              Scenario: S
                Given a table:
                  | a  |   b b   |
                  | \| | \\ \n \x |
            """#)).first?.steps.first)
        #expect(step.argument == .dataTable(DataTable(rows: [["a", "b b"], ["|", "\\ \n \\x"]])))
    }

    @Test
    func aRuleHoldsItsBackgroundAndScenarios() throws {
        let feature = try feature("""
            Feature: F
              Background:
                Given everywhere

              @ruled
              Rule: R
                Why it holds.

                Background: B
                  Given in the rule
                Scenario: S
                  Then it holds
            """)
        #expect(feature.children.count == 2)
        guard case let .background(background) = feature.children[0], case let .rule(rule) = feature.children[1] else {
            Issue.record("Expected a background, then a rule: \(feature.children)")
            return
        }
        #expect(background.steps.map(\.text) == ["everywhere"])
        #expect(rule.name == "R")
        #expect(rule.tags.map(\.name) == ["@ruled"])
        #expect(rule.description == "Why it holds.")
        #expect(rule.children.map(\.line) == [9, 11])
        guard case let .background(ruleBackground) = rule.children[0] else {
            Issue.record("Expected the rule's background first: \(rule.children)")
            return
        }
        #expect(ruleBackground.name == "B")
    }

    @Test
    func anOutlineHasSeveralExamplesEachWithANameTagsAndATable() throws {
        let scenario = try #require(scenarios(of: feature("""
            Feature: F
              Scenario Template: <a>
                Given <a>

                @small
                Examples: Small
                  | a |
                  | 1 |

                Scenarios:
                  Bigger ones.
                  | a  |
                  | 10 |
                  | 20 |
            """)).first)
        #expect(scenario.isOutline)
        #expect(scenario.examples.map(\.name) == ["Small", ""])
        #expect(scenario.examples.map(\.keyword) == ["Examples", "Scenarios"])
        #expect(scenario.examples.map { $0.tags.map(\.name) } == [["@small"], []])
        #expect(scenario.examples[1].description == "Bigger ones.")
        #expect(scenario.examples[1].header == TableRow(line: 12, cells: ["a"]))
        #expect(scenario.examples[1].body.map(\.cells) == [["10"], ["20"]])
    }

    @Test
    func aTagLineMayEndInAComment() throws {
        let scenario = try #require(scenarios(of: feature("Feature: F\n  @a @b #why\n  Scenario: S\n")).first)
        #expect(scenario.tags.map(\.name) == ["@a", "@b"])
    }

    @Test
    func aCommentOnATagLineMayFollowATab() throws {
        let scenario = try #require(scenarios(of: feature("Feature: F\n  @a\t# why\n  Scenario: S\n")).first)
        #expect(scenario.tags.map(\.name) == ["@a"])
    }

    @Test
    func windowsLineEndingsAreRead() throws {
        let scenario = try #require(scenarios(of: feature("Feature: F\r\n  Scenario: S\r\n    Given a\r\n")).first)
        #expect(scenario.steps.map(\.text) == ["a"])
        #expect(scenario.steps.first?.line == 3)
    }

    /// Only `\n` ends a line, so a form feed or line separator in a doc string stays in it, and the lines after it
    /// keep their numbers.
    @Test
    func otherNewlinesStayInTheirLine() throws {
        let scenario = try #require(scenarios(of: feature(
            "Feature: F\n  Scenario: S\n    Given d\n      \"\"\"\n      a\u{2028}b\u{0C}c\n      \"\"\"\n    Then e\n"
        )).first)
        #expect(scenario.steps.first?.argument == .docString(DocString(content: "a\u{2028}b\u{0C}c", mediaType: nil)))
        #expect(scenario.steps.last?.line == 7)
    }

    @Test
    func aByteOrderMarkBeforeTheFeatureIsIgnored() throws {
        #expect(try feature("\u{FEFF}Feature: F\n").name == "F")
    }

    @Test
    func aCommentThatMentionsLanguageIsJustAComment() throws {
        let document = try parse("# language notes: plain English throughout\n# language: en\nFeature: F\n")
        #expect(document.feature?.name == "F")
        #expect(document.comments.count == 2)
    }

    /// Only a scenario's, background's or examples' description is checked for mistyped keywords.
    @Test
    func aFeaturesDescriptionMayStartWithAWordThatIsAKeyword() throws {
        let feature = try feature("Feature: F\n  given prose, and scenario text\n  Scenario: S\n    Given a\n")
        #expect(feature.description == "given prose, and scenario text")
    }
}
