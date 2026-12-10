/// A file's `Feature:`: its name, the text under it, and what it holds.
public struct Feature: Sendable, Hashable {
    /// The line of its keyword.
    public var line: Int
    /// The tags above it.
    public var tags: [Tag]
    /// The keyword as written, such as `Feature`.
    public var keyword: String
    /// The text after the keyword.
    public var name: String
    /// The free text under the keyword, its lines trimmed, or empty.
    public var description: String
    /// Its backgrounds, scenarios and rules, in the order of the file.
    public var children: [FeatureChild]

    /// A feature as the parser builds it.
    public init(line: Int, tags: [Tag], keyword: String, name: String, description: String, children: [FeatureChild]) {
        self.line = line
        self.tags = tags
        self.keyword = keyword
        self.name = name
        self.description = description
        self.children = children
    }
}

/// What a feature holds directly.
public enum FeatureChild: Sendable, Hashable {
    /// The steps every scenario of the feature starts with.
    case background(Background)
    /// A scenario outside any rule.
    case scenario(Scenario)
    /// A rule and its scenarios.
    case rule(Rule)
}

/// A `Rule:`, which groups the scenarios that show one rule.
public struct Rule: Sendable, Hashable {
    /// The line of its keyword.
    public var line: Int
    /// The tags above it.
    public var tags: [Tag]
    /// The keyword as written.
    public var keyword: String
    /// The text after the keyword.
    public var name: String
    /// The free text under the keyword, or empty.
    public var description: String
    /// Its background and scenarios, in the order of the file.
    public var children: [RuleChild]

    /// A rule as the parser builds it.
    public init(line: Int, tags: [Tag], keyword: String, name: String, description: String, children: [RuleChild]) {
        self.line = line
        self.tags = tags
        self.keyword = keyword
        self.name = name
        self.description = description
        self.children = children
    }
}

/// What a rule holds.
public enum RuleChild: Sendable, Hashable {
    /// The steps every scenario of the rule starts with, after the feature's.
    case background(Background)
    /// One of the rule's scenarios.
    case scenario(Scenario)
}

/// A `Background:`, whose steps come before each scenario's own.
public struct Background: Sendable, Hashable {
    /// The line of its keyword.
    public var line: Int
    /// The keyword as written.
    public var keyword: String
    /// The text after the keyword.
    public var name: String
    /// The free text under the keyword, or empty.
    public var description: String
    /// Its steps.
    public var steps: [Step]

    /// A background as the parser builds it.
    public init(line: Int, keyword: String, name: String, description: String, steps: [Step]) {
        self.line = line
        self.keyword = keyword
        self.name = name
        self.description = description
        self.steps = steps
    }
}

/// A `Scenario:`, or an outline, `Scenario Outline:` or `Scenario Template:`, with its examples.
public struct Scenario: Sendable, Hashable {
    /// The line of its keyword.
    public var line: Int
    /// The tags above it.
    public var tags: [Tag]
    /// The keyword as written, such as `Scenario Outline`.
    public var keyword: String
    /// The text after the keyword, which may hold `<placeholders>`.
    public var name: String
    /// The free text under the keyword, or empty.
    public var description: String
    /// Its steps.
    public var steps: [Step]
    /// Its examples tables, which make it an outline.
    public var examples: [Examples]

    /// Whether its steps run once for each example row rather than once.
    public var isOutline: Bool {
        !examples.isEmpty || Keywords.outline.contains(keyword)
    }

    /// A scenario as the parser builds it.
    public init(
        line: Int,
        tags: [Tag],
        keyword: String,
        name: String,
        description: String,
        steps: [Step],
        examples: [Examples]
    ) {
        self.line = line
        self.tags = tags
        self.keyword = keyword
        self.name = name
        self.description = description
        self.steps = steps
        self.examples = examples
    }
}

/// An outline's `Examples:` or `Scenarios:`: a header naming its placeholders, and a row for each run.
public struct Examples: Sendable, Hashable {
    /// The line of its keyword.
    public var line: Int
    /// The tags above it.
    public var tags: [Tag]
    /// The keyword as written.
    public var keyword: String
    /// The text after the keyword, or empty.
    public var name: String
    /// The free text under the keyword, or empty.
    public var description: String
    /// Its table, the header first. The parser refuses examples without one.
    public var table: [TableRow]

    /// The placeholders' names.
    public var header: TableRow? {
        table.first
    }

    /// The rows after the header, one for each run of the outline.
    public var body: ArraySlice<TableRow> {
        table.dropFirst()
    }

    /// Examples as the parser builds them.
    public init(line: Int, tags: [Tag], keyword: String, name: String, description: String, table: [TableRow]) {
        self.line = line
        self.tags = tags
        self.keyword = keyword
        self.name = name
        self.description = description
        self.table = table
    }
}

/// One step as written: its keyword, text, and doc string or table.
public struct Step: Sendable, Hashable {
    /// The line of its keyword.
    public var line: Int
    /// The keyword as written, with the space after it, such as `And `.
    public var keyword: String
    /// What the keyword says the step is.
    public var keywordType: StepKeyword
    /// The text after the keyword.
    public var text: String
    /// Its doc string or data table, if it has one.
    public var argument: StepArgument?

    /// A step as the parser builds it.
    public init(line: Int, keyword: String, keywordType: StepKeyword, text: String, argument: StepArgument?) {
        self.line = line
        self.keyword = keyword
        self.keywordType = keywordType
        self.text = text
        self.argument = argument
    }
}

/// A step's keyword. `And`, `But` and `*` take the type of the step before them when a pickle is compiled.
public enum StepKeyword: String, Sendable, Hashable, CaseIterable {
    /// `Given`.
    case given
    /// `When`.
    case when
    /// `Then`.
    case then
    /// `And`.
    case and
    /// `But`.
    case but
    /// `*`.
    case star
}

/// What a step carries besides its text.
public enum StepArgument: Sendable, Hashable {
    /// Text between `"""` or ``` lines.
    case docString(DocString)
    /// Rows of `|`-separated cells.
    case dataTable(DataTable)
}

/// A step's doc string.
public struct DocString: Sendable, Hashable {
    /// The text, indented relative to the opening delimiter.
    public var content: String
    /// The word after the opening delimiter, such as `swift`, or nil.
    public var mediaType: String?

    /// A doc string of `content`, of `mediaType` if it has one.
    public init(content: String, mediaType: String? = nil) {
        self.content = content
        self.mediaType = mediaType
    }
}

/// A row of a table, with its line.
public struct TableRow: Sendable, Hashable {
    /// The line it is on.
    public var line: Int
    /// Its cells, trimmed and unescaped.
    public var cells: [String]

    /// A row of `cells` on `line`.
    public init(line: Int, cells: [String]) {
        self.line = line
        self.cells = cells
    }
}

/// A tag, such as `@wip`.
public struct Tag: Sendable, Hashable {
    /// The line it is on.
    public var line: Int
    /// Its name, with the `@`.
    public var name: String

    /// A tag named `name` on `line`.
    public init(line: Int, name: String) {
        self.line = line
        self.name = name
    }
}

/// A comment line.
public struct Comment: Sendable, Hashable {
    /// The line it is on.
    public var line: Int
    /// Its text, with the `#`, trimmed.
    public var text: String

    /// A comment of `text` on `line`.
    public init(line: Int, text: String) {
        self.line = line
        self.text = text
    }
}

/// A parsed `.feature` file: what it says, line by line, before outlines are expanded into scenarios to run.
public struct GherkinDocument: Sendable, Hashable {
    /// Where the file came from, as the errors and pickles name it.
    public var uri: String
    /// The file's feature, or nil for a file of comments alone.
    public var feature: Feature?
    /// Every comment line, in the order of the file.
    public var comments: [Comment]

    /// A document as the parser builds it.
    public init(uri: String, feature: Feature?, comments: [Comment]) {
        self.uri = uri
        self.feature = feature
        self.comments = comments
    }
}
