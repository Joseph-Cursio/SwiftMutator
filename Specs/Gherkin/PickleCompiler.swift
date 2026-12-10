import Foundation

/// Turns a document into the pickles it runs: a scenario becomes one, an outline one for each example row.
public enum PickleCompiler {
    /// What a scenario inherits from the feature and rule it is in.
    private struct Context {
        let uri: String
        let featureName: String
        let featureTags: [String]
        var ruleName: String?
        var ruleTags: [String] = []
        var background: [Step] = []
    }

    /// Every pickle of `document`, in the order of the file.
    public static func compile(_ document: GherkinDocument) -> [Pickle] {
        guard let feature = document.feature else {
            return []
        }
        var context = Context(uri: document.uri, featureName: feature.name, featureTags: feature.tags.map(\.name))
        var pickles: [Pickle] = []
        for child in feature.children {
            switch child {
            case let .background(background):
                context.background = background.steps

            case let .scenario(scenario):
                pickles += Self.pickles(of: scenario, in: context)

            case let .rule(rule):
                pickles += Self.pickles(of: rule, in: context)
            }
        }
        return pickles
    }

    private static func pickles(of rule: Rule, in featureContext: Context) -> [Pickle] {
        var context = featureContext
        context.ruleName = rule.name
        context.ruleTags = rule.tags.map(\.name)
        var pickles: [Pickle] = []
        for child in rule.children {
            switch child {
            case let .background(background):
                context.background = featureContext.background + background.steps

            case let .scenario(scenario):
                pickles += Self.pickles(of: scenario, in: context)
            }
        }
        return pickles
    }

    private static func pickles(of scenario: Scenario, in context: Context) -> [Pickle] {
        let inherited = context.featureTags + context.ruleTags + scenario.tags.map(\.name)
        guard scenario.isOutline else {
            return [
                pickle(of: scenario, in: context, tags: inherited, exampleLine: nil, values: []),
            ]
        }
        return scenario.examples.flatMap { examples in
            let header = examples.header?.cells ?? []
            return examples.body.map { row in
                pickle(
                    of: scenario,
                    in: context,
                    tags: inherited + examples.tags.map(\.name),
                    exampleLine: row.line,
                    values: zip(header, row.cells).map { ExampleValue(name: $0, value: $1) }
                )
            }
        }
    }

    private static func pickle(
        of scenario: Scenario,
        in context: Context,
        tags: [String],
        exampleLine: Int?,
        values: [ExampleValue]
    ) -> Pickle {
        // A background's steps have no placeholders: they are the same for every row. A scenario with no steps gets
        // none of them, as in the reference compiler, so that it has no steps to pass.
        let background = scenario.steps.isEmpty ? [] : context.background
        let written = background.map { (step: $0, values: [ExampleValue]()) }
            + scenario.steps.map { (step: $0, values: values) }
        var previous = PickleStepType.unknown
        let steps = written.map { step, values in
            let type = type(of: step.keywordType, after: previous)
            previous = type
            return PickleStep(
                keyword: step.keyword,
                type: type,
                text: substitute(values, in: step.text),
                argument: step.argument.map { substitute(values, in: $0) },
                line: step.line
            )
        }
        var seen: Set<String> = []
        return Pickle(
            uri: context.uri,
            featureName: context.featureName,
            ruleName: context.ruleName,
            name: substitute(values, in: scenario.name),
            tags: tags.filter { seen.insert($0).inserted },
            line: scenario.line,
            exampleLine: exampleLine,
            exampleValues: values,
            steps: steps
        )
    }

    private static func type(of keyword: StepKeyword, after previous: PickleStepType) -> PickleStepType {
        switch keyword {
        case .given: .context
        case .when: .action
        case .then: .outcome
        case .and, .but, .star: previous
        }
    }

    private static func substitute(_ values: [ExampleValue], in text: String) -> String {
        values.reduce(text) { text, example in
            text.replacingOccurrences(of: "<\(example.name)>", with: example.value)
        }
    }

    private static func substitute(_ values: [ExampleValue], in argument: StepArgument) -> StepArgument {
        switch argument {
        case let .docString(docString):
            .docString(DocString(
                content: substitute(values, in: docString.content),
                mediaType: docString.mediaType.map { substitute(values, in: $0) }
            ))

        case let .dataTable(table):
            .dataTable(DataTable(rows: table.rows.map { row in row.map { substitute(values, in: $0) } }))
        }
    }
}
