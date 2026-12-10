/// One cell of an example row, by the placeholder its column names.
public struct ExampleValue: Sendable, Hashable {
    /// The placeholder, without its angle brackets.
    public var name: String
    /// What it is replaced with.
    public var value: String

    /// `name` standing for `value`.
    public init(name: String, value: String) {
        self.name = name
        self.value = value
    }
}

/// A step of a pickle, ready to match and run.
public struct PickleStep: Sendable, Hashable {
    /// The keyword as written, such as `And `.
    public var keyword: String
    /// Given, When or Then: an `And`, `But` or `*` takes the type of the step before it.
    public var type: PickleStepType
    /// The text after the keyword, its placeholders filled in.
    public var text: String
    /// Its doc string or table, its placeholders filled in.
    public var argument: StepArgument?
    /// The line of the step in its file.
    public var line: Int

    /// Its doc string, if it has one.
    public var docString: DocString? {
        if case let .docString(docString)? = argument {
            return docString
        }
        return nil
    }

    /// Its table, if it has one.
    public var dataTable: DataTable? {
        if case let .dataTable(table)? = argument {
            return table
        }
        return nil
    }

    /// A step as the compiler builds it.
    public init(keyword: String, type: PickleStepType, text: String, argument: StepArgument?, line: Int) {
        self.keyword = keyword
        self.type = type
        self.text = text
        self.argument = argument
        self.line = line
    }
}

/// What a pickle's step is for.
public enum PickleStepType: String, Sendable, Hashable {
    /// It sets something up: `Given`.
    case context
    /// It does something: `When`.
    case action
    /// It checks something: `Then`.
    case outcome
    /// An `And`, `But` or `*` with no step before it.
    case unknown
}

/// One runnable scenario: a scenario, or one example row of an outline, with its background's steps first and every
/// placeholder filled in.
public struct Pickle: Sendable, Hashable, Identifiable {
    /// The file it is from.
    public var uri: String
    /// Its feature's name.
    public var featureName: String
    /// Its rule's name, or nil outside a rule.
    public var ruleName: String?
    /// Its scenario's name, with an outline's placeholders filled in from the example row.
    public var name: String
    /// The tags of its feature, rule, scenario and examples, each once, in that order.
    public var tags: [String]
    /// The line of its scenario's keyword.
    public var line: Int
    /// The line of its example row, or nil for a scenario that isn't an outline.
    public var exampleLine: Int?
    /// The example row's values by placeholder, in the header's order, or empty for a scenario that isn't an outline.
    public var exampleValues: [ExampleValue]
    /// Its steps: the feature's background, the rule's, then the scenario's own.
    public var steps: [PickleStep]

    /// `uri:line`, the line being the example row's for an outline, which tells every pickle of a file apart.
    public var id: String {
        "\(uri):\(exampleLine ?? line)"
    }

    /// A pickle as the compiler builds it.
    public init(
        uri: String,
        featureName: String,
        ruleName: String?,
        name: String,
        tags: [String],
        line: Int,
        exampleLine: Int?,
        exampleValues: [ExampleValue],
        steps: [PickleStep]
    ) {
        self.uri = uri
        self.featureName = featureName
        self.ruleName = ruleName
        self.name = name
        self.tags = tags
        self.line = line
        self.exampleLine = exampleLine
        self.exampleValues = exampleValues
        self.steps = steps
    }
}
