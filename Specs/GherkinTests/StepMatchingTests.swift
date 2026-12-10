@testable import Gherkin
import Testing

/// How a step's text finds its definition, and what its parameters give.
struct StepMatchingTests {
    private func values(of expression: String, in text: String) throws -> [ParameterValue]? {
        try CucumberExpression(expression).match(text)
    }

    private func step(_ text: String) -> PickleStep {
        PickleStep(keyword: "Given ", type: .context, text: text, argument: nil, line: 1)
    }

    @Test
    func literalTextMatchesOnlyTheWholeText() throws {
        #expect(try values(of: "there are no mutants", in: "there are no mutants")?.isEmpty == true)
        #expect(try values(of: "there are no mutants", in: "there are no mutants yet") == nil)
        #expect(try values(of: "no mutants", in: "there are no mutants") == nil)
    }

    @Test
    func regularExpressionCharactersAreLiteral() throws {
        let expression = "the mutants (all of them) come from these operators, in any order: a.b*c+[d]?^$|"
        #expect(try values(of: expression, in: expression)?.isEmpty == true)
        #expect(try values(of: "a.c", in: "abc") == nil)
        #expect(try values(of: "a/b", in: "a/b")?.isEmpty == true)
    }

    @Test
    func anEscapedBraceIsLiteral() throws {
        #expect(try values(of: #"a \{int\} b"#, in: "a {int} b")?.isEmpty == true)
        #expect(try values(of: #"a \{int\} b"#, in: "a 1 b") == nil)
    }

    @Test
    func intMatchesAWholeNumber() throws {
        #expect(try values(of: "{int} mutants", in: "12 mutants") == [.int(12)])
        #expect(try values(of: "{int} mutants", in: "-3 mutants") == [.int(-3)])
        #expect(try values(of: "{int} mutants", in: "1.5 mutants") == nil)
        #expect(try values(of: "{int} mutants", in: "many mutants") == nil)
    }

    @Test
    func floatMatchesANumberWithOrWithoutAFraction() throws {
        #expect(try values(of: "{float}%", in: "12.5%") == [.float(12.5)])
        #expect(try values(of: "{float}%", in: "-0.25%") == [.float(-0.25)])
        #expect(try values(of: "{float}%", in: ".5%") == [.float(0.5)])
        #expect(try values(of: "{float}%", in: "80%") == [.float(80)])
        #expect(try values(of: "{float}%", in: "x%") == nil)
    }

    @Test
    func wordMatchesUpToWhitespace() throws {
        #expect(try values(of: "{word} looks for mutants", in: "RelationalBoundary looks for mutants") == [
            .word("RelationalBoundary"),
        ])
        #expect(try values(of: "{word} looks for mutants", in: "every operator looks for mutants") == nil)
    }

    @Test
    func stringMatchesDoubleOrSingleQuotesAndLeavesThemOut() throws {
        #expect(try values(of: "the mutant is {string}", in: #"the mutant is "killed""#) == [.string("killed")])
        #expect(try values(of: "the mutant is {string}", in: "the mutant is 'not killed'") == [.string("not killed")])
        #expect(try values(of: "say {string}", in: #"say "a \"b\" c""#) == [.string(#"a "b" c"#)])
        #expect(try values(of: "say {string}", in: "say ''") == [.string("")])
        #expect(try values(of: "say {string}", in: "say unquoted") == nil)
    }

    @Test
    func severalParametersGiveTheirValuesInOrder() throws {
        let values = try values(of: "{word} at {int}:{int} is {string}", in: "mutant at 3:14 is 'x'")
        #expect(values == [.word("mutant"), .int(3), .int(14), .string("x")])
        #expect(values?.map(\.text) == ["mutant", "3", "14", "x"])
    }

    @Test
    func anUnknownParameterOrAStrayBraceIsRefused() {
        let unknown = ExpressionError(
            expression: "{number}",
            message: "{number} isn't one of {int}, {float}, {word}, {string}"
        )
        #expect(throws: unknown) {
            try CucumberExpression("{number}")
        }
        #expect(throws: ExpressionError(expression: "a {int", message: "a { with no } after it")) {
            try CucumberExpression("a {int")
        }
        #expect(throws: ExpressionError(expression: "a }", message: "a } with no { before it")) {
            try CucumberExpression("a }")
        }
    }

    @Test
    func aStepMatchingOneDefinitionGetsItAndItsValues() throws {
        var registry = StepRegistry<Box>()
        try registry.define("there are no mutants") { _, _ in
            // Matched, not run.
        }
        try registry.define("{word} looks for mutants") { _, _ in
            // Matched, not run.
        }
        guard case let .matched(definition, values) = registry.match(step("ROR looks for mutants")) else {
            Issue.record("Expected a match")
            return
        }
        #expect(definition.expression.source == "{word} looks for mutants")
        #expect(definition.location.hasPrefix("GherkinTests/StepMatchingTests.swift:"))
        #expect(values == [.word("ROR")])
    }

    @Test
    func aStepMatchingNoDefinitionIsUndefined() throws {
        var registry = StepRegistry<Box>()
        try registry.define("there are no mutants") { _, _ in
            // Never matched.
        }
        guard case .undefined = registry.match(step("there are some mutants")) else {
            Issue.record("Expected no match")
            return
        }
    }

    @Test
    func aStepMatchingTwoDefinitionsIsAmbiguousAndListsThem() throws {
        var registry = StepRegistry<Box>()
        try registry.define("{word} looks for mutants") { _, _ in
            // Matched, not run.
        }
        try registry.define("ROR looks for {word}") { _, _ in
            // Matched, not run.
        }
        guard case let .ambiguous(definitions) = registry.match(step("ROR looks for mutants")) else {
            Issue.record("Expected two matches")
            return
        }
        #expect(definitions.map(\.expression.source) == ["{word} looks for mutants", "ROR looks for {word}"])
    }

    @Test
    func anUndefinedStepsSnippetTurnsNumbersAndQuotesIntoParameters() {
        let snippet = StepRegistry<Box>.snippet(for: step(#"the score is 12.5% after 3 "fast" runs of {x}"#))
        #expect(snippet.contains(#"try registry.define("the score is {float}% after {int} {string} runs of \\{x\\}")"#))
        #expect(snippet.contains("throw StepFailure"))
    }
}
