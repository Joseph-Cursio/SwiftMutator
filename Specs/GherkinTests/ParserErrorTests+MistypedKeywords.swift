/// A line under a scenario, background or examples that would be read as description, but looks like a step or a
/// keyword written wrongly. Read as description, it would leave a step out, and the scenario could pass having checked
/// nothing.
extension ParserErrorTests {
    static let mistypedKeywordCases: [Case] = [
        Case(
            testDescription: "a step in lower case, alone in its scenario",
            source: "Feature: F\n  Scenario: S\n    then there are no mutants\n",
            line: 3,
            message: "\"then there are no mutants\" would be read as the scenario's description, but it looks like a "
                + "step"
        ),
        Case(
            testDescription: "a Given in lower case before a When",
            source: "Feature: F\n  Scenario: S\n    given the code\n    When it runs\n",
            line: 3,
            message: "looks like a step"
        ),
        Case(
            testDescription: "a star with no space after it",
            source: "Feature: F\n  Scenario: S\n    *a\n",
            line: 3,
            message: "looks like a step"
        ),
        Case(
            testDescription: "a step in lower case in a background",
            source: "Feature: F\n  Background:\n    given x\n",
            line: 3,
            message: "the background's description, but it looks like a step"
        ),
        Case(
            testDescription: "a step in lower case under Examples",
            source: "Feature: F\n  Scenario Outline: S\n    Given <a>\n  Examples:\n    and more\n"
                + "    | a |\n    | 1 |\n",
            line: 5,
            message: "the examples' description"
        ),
        Case(
            testDescription: "a scenario without its colon, after another scenario",
            source: "Feature: F\n  Scenario: A\n  Scenario B\n    Given b\n",
            line: 3,
            message: "it looks like Scenario:"
        ),
        Case(
            testDescription: "a scenario keyword in lower case, after another scenario",
            source: "Feature: F\n  Scenario: A\n  scenario outline: B\n    Given <x>\n",
            line: 3,
            message: "it looks like Scenario Outline:"
        ),
        Case(
            testDescription: "the first scenario without its colon",
            source: "Feature: F\n  Scenario S\n    Given a\n",
            line: 2,
            message: "\"Scenario S\" looks like a keyword without its colon, so the step on line 3 is in no Scenario"
        ),
        Case(
            testDescription: "Example: where Examples: was meant",
            source: "Feature: F\n  Scenario Outline: S\n    Given <a>\n  Example:\n    | a |\n    | 1 |\n",
            line: 4,
            message: "Did you mean Examples:?"
        ),
    ]
}
