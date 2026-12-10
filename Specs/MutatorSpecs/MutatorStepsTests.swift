import Gherkin
import Testing

/// The step definitions themselves. Each scenario here says something false about the code, so the step that checks it
/// must fail: if it passed, a feature that said the same would pass too, and the documentation would be wrong
/// unnoticed. The scenarios that pass show the failures aren't just a step that always fails.
struct MutatorStepsTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let testDescription: String
        /// The scenario's steps, indented as under `Scenario:`.
        let steps: String
        /// The text of the step that must stop it.
        let failingStep: String
        /// Words its failure must hold.
        let message: String
    }

    static let comparison = given("func f(a: Int, b: Int) -> Bool { return a < b }")
    static let twoComparisons = given("func f(value: Int) -> Bool {\n    return value > 0 && value <= 10\n}")
    static let comparisonOnLineTwo = given("func f() -> Bool {\n    return count < 10\n}")
    static let comparisonsOnTwoLines = given(
        "func f(a: Int) -> Bool {\n    if a < 1 { return true }\n    return a > 5\n}"
    )

    static let failing: [Case] = [
        Case(
            testDescription: "an operator's mutants counted once too few",
            steps: comparison + """
                    When every operator looks for mutants
                    Then the mutants come from these operators, in any order:
                      | RelationalBoundary            |
                      | RelationalOperatorReplacement |

                """,
            failingStep: "the mutants come from these operators, in any order:",
            message: "the feature has 2 rows, and the result has 3 rows"
        ),
        Case(
            testDescription: "an operator's mutants counted once too many",
            steps: comparison + """
                    When every operator looks for mutants
                    Then the mutants come from these operators, in any order:
                      | RelationalBoundary            |
                      | RelationalOperatorReplacement |
                      | RelationalOperatorReplacement |
                      | RelationalBoundary            |

                """,
            failingStep: "the mutants come from these operators, in any order:",
            message: "the feature has 4 rows, and the result has 3 rows"
        ),
        Case(
            testDescription: "changes with a mutant left out",
            steps: twoComparisons + """
                    When RelationalBoundary looks for mutants
                    Then the changes are:
                      | line | after |
                      | 2    | >=    |

                """,
            failingStep: "the changes are:",
            message: "the feature has 1 row, and the result has 2 rows"
        ),
        Case(
            testDescription: "changes with a header and no rows",
            steps: comparisonOnLineTwo + """
                    When RelationalBoundary looks for mutants
                    Then the changes are:
                      | line | after |

                """,
            failingStep: "the changes are:",
            message: "the feature has 0 rows, and the result has 1 row"
        ),
        Case(
            testDescription: "changes in the wrong order",
            steps: comparisonsOnTwoLines + """
                    When RelationalBoundary looks for mutants
                    Then the changes are:
                      | line | after |
                      | 3    | >=    |
                      | 2    | <=    |

                """,
            failingStep: "the changes are:",
            message: "- | 3    | >=    |"
        ),
        Case(
            testDescription: "a column that isn't one of the changes'",
            steps: comparisonOnLineTwo + """
                    When RelationalBoundary looks for mutants
                    Then the changes are:
                      | line | Description         |
                      | 2    | changed < to <=     |

                """,
            failingStep: "the changes are:",
            message: "not Description."
        ),
        Case(
            testDescription: "mutated code with a mutant left out",
            steps: twoComparisons + """
                    When RelationalBoundary looks for mutants
                    Then the mutated code is:
                      | return value >= 0 && value <= 10 |

                """,
            failingStep: "the mutated code is:",
            message: "the feature has 1 row, and the result has 2 rows"
        ),
        Case(
            testDescription: "mutated code with a space taken out",
            steps: comparisonOnLineTwo + """
                    When RelationalBoundary looks for mutants
                    Then the mutated code is:
                      | return count<= 10 |

                """,
            failingStep: "the mutated code is:",
            message: "+ | return count <= 10 |"
        ),
        Case(
            testDescription: "no mutants, where there is one on line 2",
            steps: comparisonOnLineTwo + """
                    When RelationalBoundary looks for mutants
                    Then there are no mutants

                """,
            failingStep: "there are no mutants",
            message: "Expected no mutants, but there are 1:\n  line 2: changed < to <="
        ),
        Case(
            testDescription: "a Then with no When before it",
            steps: comparisonOnLineTwo + """
                    Then there are no mutants

                """,
            failingStep: "there are no mutants",
            message: "Nothing has looked for mutants: a When step must come before this."
        ),
        Case(
            testDescription: "an operator that doesn't exist",
            steps: comparisonOnLineTwo + """
                    When Bogus looks for mutants
                    Then there are no mutants

                """,
            failingStep: "Bogus looks for mutants",
            message: "No operator is named \"Bogus\". The operators are"
        ),
    ]

    static let passing: [Case] = [
        Case(
            testDescription: "an operator's mutants counted right",
            steps: comparison + """
                    When every operator looks for mutants
                    Then the mutants come from these operators, in any order:
                      | RelationalOperatorReplacement |
                      | RelationalBoundary            |
                      | RelationalOperatorReplacement |

                """,
            failingStep: "",
            message: ""
        ),
        Case(
            testDescription: "changes on two lines, in the order of the file",
            steps: comparisonsOnTwoLines + """
                    When RelationalBoundary looks for mutants
                    Then the changes are:
                      | line | before | after | description     |
                      | 2    | <      | <=    | changed < to <= |
                      | 3    | >      | >=    | changed > to >= |

                """,
            failingStep: "",
            message: ""
        ),
        Case(
            testDescription: "mutated code with its whitespace collapsed",
            steps: comparisonOnLineTwo + """
                    When RelationalBoundary looks for mutants
                    Then the mutated code is:
                      | return count <= 10 |

                """,
            failingStep: "",
            message: ""
        ),
    ]

    @Test(arguments: failing)
    func theStepFails(_ glue: Case) async throws {
        let result = try await Self.run(glue.steps)
        let failure = try #require(result.failure, "It passed: \(result.steps.map(\.step.text))")
        #expect(failure.step.text == glue.failingStep)
        guard case let .failed(message) = failure.status else {
            Issue.record("Expected the step to fail, but it is \(failure.status).")
            return
        }
        #expect(message.contains(glue.message), "\(message)")
    }

    @Test(arguments: passing)
    func theScenarioPasses(_ glue: Case) async throws {
        let result = try await Self.run(glue.steps)
        #expect(result.passed, "\(String(describing: result.failure))")
    }

    @Test
    func collapsingWhitespaceKeepsOneSpaceBetweenWords() {
        #expect(MutatorSteps.collapsingWhitespace("\n  return\n    value  <=\t10 \n") == "return value <= 10")
        #expect(MutatorSteps.collapsingWhitespace("value<=10") == "value<=10")
    }

    /// `Given the Swift file:` with `code`, indented as under `Scenario:`.
    private static func given(_ code: String) -> String {
        let lines = code.split(separator: "\n", omittingEmptySubsequences: false).map { "      " + $0 }
        return (["    Given the Swift file:", "      \"\"\""] + lines + ["      \"\"\"", ""]).joined(separator: "\n")
    }

    private static func run(_ steps: String) async throws -> ScenarioResult {
        let source = "Feature: F\n  Scenario: S\n" + steps
        let pickle = try #require(PickleCompiler.compile(GherkinParser.parse(source, uri: "glue.feature")).first)
        return await ScenarioRunner(registry: try MutatorSteps.registry()) { MutatorWorld() }.run(pickle)
    }
}
