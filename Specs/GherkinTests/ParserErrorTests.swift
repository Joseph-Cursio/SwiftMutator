@testable import Gherkin
import Testing

/// Each line the parser refuses, with its line number and why: a file that ran only part of what it says would
/// read as passing.
struct ParserErrorTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let source: String
        let line: Int
        /// Words the message must hold.
        let message: String
    }

    static let cases: [Case] = [
        Case(
            testDescription: "an unknown keyword",
            source: "Feature: F\n  Scenario: S\n    Given a\n    Whenever b\n",
            line: 4,
            message: "Unknown line \"Whenever b\""
        ),
        Case(
            testDescription: "a step outside a scenario",
            source: "Feature: F\n  Given a\n",
            line: 2,
            message: "must be in a Scenario or a Background"
        ),
        Case(
            testDescription: "a table row with too few cells",
            source: "Feature: F\n  Scenario: S\n    Given t\n      | a | b |\n      | c |\n",
            line: 5,
            message: "This row has 1 cells, but the table's first row has 2."
        ),
        Case(
            testDescription: "an examples row with too many cells",
            source: "Feature: F\n  Scenario Outline: S\n    Given <a>\n  Examples:\n    | a |\n    | 1 | 2 |\n",
            line: 6,
            message: "This row has 2 cells"
        ),
        Case(
            testDescription: "an unterminated doc string",
            source: "Feature: F\n  Scenario: S\n    Given d\n      \"\"\"\n      text\n",
            line: 4,
            message: "never closed with \"\"\""
        ),
        Case(
            testDescription: "a doc string closed by the other delimiter",
            source: "Feature: F\n  Scenario: S\n    Given d\n      ```\n      text\n      \"\"\"\n",
            line: 4,
            message: "never closed with ```"
        ),
        Case(
            testDescription: "examples without a header",
            source: "Feature: F\n  Scenario Outline: S\n    Given <a>\n  Examples:\n\n  Scenario: T\n",
            line: 4,
            message: "Examples needs a table"
        ),
        Case(
            testDescription: "an outline without examples",
            source: "Feature: F\n  Scenario Outline: S\n    Given <a>\n",
            line: 2,
            message: "A Scenario Outline needs Examples"
        ),
        Case(
            testDescription: "examples outside a scenario",
            source: "Feature: F\n  Examples:\n    | a |\n",
            line: 2,
            message: "Examples must follow a Scenario Outline"
        ),
        Case(
            testDescription: "a step after examples",
            source: "Feature: F\n  Scenario Outline: S\n  Examples:\n    | a |\n    Given <a>\n",
            line: 5,
            message: "A step can't follow Examples"
        ),
        Case(
            testDescription: "a scenario before the feature",
            source: "# A comment\nScenario: S\n",
            line: 2,
            message: "Expected a Feature:"
        ),
        Case(
            testDescription: "text before the feature",
            source: "Some words\nFeature: F\n",
            line: 1,
            message: "Expected a Feature:"
        ),
        Case(
            testDescription: "a second feature",
            source: "Feature: F\nFeature: G\n",
            line: 2,
            message: "it has one already, on line 1"
        ),
        Case(
            testDescription: "tags before a background",
            source: "Feature: F\n  @tag\n  Background:\n",
            line: 3,
            message: "after the tags on line 2"
        ),
        Case(
            testDescription: "tags before a step",
            source: "Feature: F\n  Scenario: S\n    @tag\n    Given a\n",
            line: 4,
            message: "after the tags on line 3"
        ),
        Case(
            testDescription: "tags at the end of the file",
            source: "Feature: F\n  Scenario: S\n  @tag\n",
            line: 3,
            message: "but the file ends"
        ),
        Case(
            testDescription: "a word on a tag line that isn't a tag",
            source: "@tag word\nFeature: F\n",
            line: 1,
            message: "\"word\" isn't a tag"
        ),
        Case(
            testDescription: "a background after a scenario",
            source: "Feature: F\n  Scenario: S\n  Background:\n",
            line: 3,
            message: "A Background must come first"
        ),
        Case(
            testDescription: "a second background",
            source: "Feature: F\n  Background:\n    Given a\n  Background:\n",
            line: 4,
            message: "there can be only one, but line 2 is before it"
        ),
        Case(
            testDescription: "a rule's background after its scenario",
            source: "Feature: F\n  Rule: R\n    Scenario: S\n    Background:\n",
            line: 4,
            message: "but line 3 is before it"
        ),
        Case(
            testDescription: "a table row that follows no step",
            source: "Feature: F\n  Scenario: S\n    | a |\n",
            line: 3,
            message: "A table row must follow a step or Examples."
        ),
        Case(
            testDescription: "a doc string that follows no step",
            source: "Feature: F\n  Scenario: S\n    \"\"\"\n    \"\"\"\n",
            line: 3,
            message: "A doc string must follow a step."
        ),
        Case(
            testDescription: "a table after a doc string",
            source: "Feature: F\n  Scenario: S\n    Given d\n      \"\"\"\n      \"\"\"\n      | a |\n",
            line: 6,
            message: "a doc string or a table, not both"
        ),
        Case(
            testDescription: "a second doc string",
            source: "Feature: F\n  Scenario: S\n    Given d\n      \"\"\"\n      \"\"\"\n      ```\n      ```\n",
            line: 6,
            message: "has one already"
        ),
        Case(
            testDescription: "a table row that doesn't end with a bar",
            source: "Feature: F\n  Scenario: S\n    Given t\n      | a | b\n",
            line: 4,
            message: "A table row must end with |."
        ),
        Case(
            testDescription: "a table row whose last bar is escaped",
            source: "Feature: F\n  Scenario: S\n    Given t\n      | a \\|\n",
            line: 4,
            message: "A table row must end with |."
        ),
        Case(
            testDescription: "a doc string under Examples, before the header",
            source: "Feature: F\n  Scenario Outline: S\n    Given x <a>\n  Examples:\n"
                + "    \"\"\"\n    stray\n    \"\"\"\n    | a |\n    | 1 |\n",
            line: 5,
            message: "A doc string can't follow Examples"
        ),
        Case(
            testDescription: "a doc string under Examples, after a row",
            source: "Feature: F\n  Scenario Outline: S\n    Given x <a>\n  Examples:\n    | a |\n    | 1 |\n"
                + "    \"\"\"\n    stray\n    \"\"\"\n",
            line: 7,
            message: "A doc string can't follow Examples"
        ),
        Case(
            testDescription: "examples with a header and no rows",
            source: "Feature: F\n  Scenario Outline: S\n    Given <a>\n  Examples:\n    | a |\n",
            line: 4,
            message: "a header but no rows"
        ),
        Case(
            testDescription: "a table row split by a bar that isn't escaped",
            source: "Feature: F\n  Scenario: S\n    Given t\n      | a | b |\n      | a || b |\n",
            line: 5,
            message: "This row has 3 cells, but the table's first row has 2. Write \\| for a bar inside a cell."
        ),
        Case(
            testDescription: "a language other than English",
            source: "# language: fr\nFonctionnalité: F\n",
            line: 1,
            message: "Only English keywords are read"
        ),
    ]

    @Test(arguments: cases + mistypedKeywordCases)
    func theParserRefuses(_ refused: Case) {
        let error = #expect(throws: GherkinError.self) {
            try GherkinParser.parse(refused.source, uri: "bad.feature")
        }
        #expect(error?.uri == "bad.feature")
        #expect(error?.line == refused.line)
        #expect(error?.message.contains(refused.message) == true, "\(String(describing: error))")
    }

    @Test
    func anErrorNamesItsFileAndLineAsACompilerDoes() {
        let error = GherkinError(uri: "a/b.feature", line: 7, message: "Something is wrong.")
        #expect(error.description == "a/b.feature:7: Something is wrong.")
    }
}
