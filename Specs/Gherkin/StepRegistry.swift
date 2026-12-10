import Foundation

/// What a step body runs with: the scenario's world, and what its step gave it.
public typealias StepBody<World> = @Sendable (World, StepContext) async throws -> Void

/// What a step body is given besides the world: the step, its parameters' values, and its doc string or table.
public struct StepContext: Sendable {
    /// The step being run.
    public var step: PickleStep
    /// The values of its expression's parameters, in order.
    public var arguments: [ParameterValue]

    /// The step's doc string, or a failure saying the step needs one.
    public func docString() throws -> DocString {
        guard let docString = step.docString else {
            throw StepFailure("\"\(step.text)\" needs a doc string after it.")
        }
        return docString
    }

    /// The step's table, or a failure saying the step needs one.
    public func dataTable() throws -> DataTable {
        guard let table = step.dataTable else {
            throw StepFailure("\"\(step.text)\" needs a table after it.")
        }
        return table
    }

    /// A step context for `step`, whose expression gave `arguments`.
    public init(step: PickleStep, arguments: [ParameterValue]) {
        self.step = step
        self.arguments = arguments
    }
}

/// A phrase, and what a step that says it does.
public struct StepDefinition<World>: Sendable {
    /// The phrase.
    public let expression: CucumberExpression
    /// Where it was defined, as `#fileID:#line`, for the candidates of an ambiguous step.
    public let location: String
    /// What it does.
    public let body: StepBody<World>
}

/// What a step's text matched.
public enum StepMatch<World>: Sendable {
    /// One definition, with its parameters' values.
    case matched(StepDefinition<World>, [ParameterValue])
    /// No definition.
    case undefined
    /// More than one definition, each listed.
    case ambiguous([StepDefinition<World>])
}

/// Every step definition of a suite, for a world of type `World`.
public struct StepRegistry<World>: Sendable {
    /// The definitions, in the order they were defined.
    public private(set) var definitions: [StepDefinition<World>] = []

    /// An empty registry.
    public init() {
        // Definitions are added by `define`.
    }

    /// Adds the step `expression` writes, which runs `body`. Throws an `ExpressionError` if the phrase can't be read.
    public mutating func define(
        _ expression: String,
        fileID: String = #fileID,
        line: Int = #line,
        _ body: @escaping StepBody<World>
    ) throws {
        definitions.append(StepDefinition(
            expression: try CucumberExpression(expression),
            location: "\(fileID):\(line)",
            body: body
        ))
    }

    /// The definition `step`'s text matches. The keyword plays no part, as in Cucumber.
    public func match(_ step: PickleStep) -> StepMatch<World> {
        let matches = definitions.compactMap { definition in
            definition.expression.match(step.text).map { (definition, $0) }
        }
        switch matches.count {
        case 0: return .undefined
        case 1: return .matched(matches[0].0, matches[0].1)
        default: return .ambiguous(matches.map(\.0))
        }
    }

    /// The definition to write for `step`, which matches none: its text, numbers turned into `{int}` and `{float}` and
    /// quoted text into `{string}`.
    public static func snippet(for step: PickleStep) -> String {
        let expression = step.text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "{", with: "\\{")
            .replacingOccurrences(of: "}", with: "\\}")
            .replacingMatches(of: #"(["'])(?:(?!\1)[^\\]|\\.)*\1"#, with: "{string}")
            .replacingMatches(of: #"(?<![\w.])-?\d+\.\d+(?![\w.])"#, with: "{float}")
            .replacingMatches(of: #"(?<![\w.])-?\d+(?![\w.])"#, with: "{int}")
        var argument = ""
        if step.docString != nil {
            argument = " Its doc string is context.docString()."
        } else if step.dataTable != nil {
            argument = " Its table is context.dataTable()."
        }
        return """
            try registry.define(\(String(reflecting: expression))) { world, context in
                throw StepFailure("Not written yet.\(argument)")
            }
            """
    }
}

extension String {
    /// The string with every match of `pattern` replaced with `template`.
    func replacingMatches(of pattern: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return self
        }
        return regex.stringByReplacingMatches(
            in: self,
            range: NSRange(startIndex..., in: self),
            withTemplate: NSRegularExpression.escapedTemplate(for: template)
        )
    }
}
