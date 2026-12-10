/// The keywords that open an element, and the closing of the elements they end.
extension DocumentBuilder {
    mutating func readHeader(_ kind: HeaderKind, keyword: String, name: String) throws {
        closeDescription()
        if kind != .feature {
            try requireFeature()
        }
        switch kind {
        case .feature:
            try readFeature(keyword: keyword, name: name)

        case .rule:
            try closeRule()
            rule = Rule(line: lineNumber, tags: takeTags(), keyword: keyword, name: name, description: "", children: [])
            descriptionOwner = .rule

        case .background:
            try readBackground(keyword: keyword, name: name)

        case .scenario, .outline:
            try checkForMisspeltExamples(keyword: keyword)
            try closeScenario()
            closeBackground()
            scenario = Scenario(
                line: lineNumber, tags: takeTags(), keyword: keyword, name: name, description: "", steps: [],
                examples: []
            )
            descriptionOwner = .scenario

        case .examples:
            try readExamples(keyword: keyword, name: name)
        }
    }

    private mutating func readFeature(keyword: String, name: String) throws {
        if let feature {
            throw failure("A file holds one Feature, and it has one already, on line \(feature.line).")
        }
        feature = Feature(
            line: lineNumber, tags: takeTags(), keyword: keyword, name: name, description: "", children: []
        )
        descriptionOwner = .feature
    }

    private mutating func readBackground(keyword: String, name: String) throws {
        try closeScenario()
        let siblings: [Int] = rule.map { open in open.children.map(\.line) } ?? feature?.children.map(\.line) ?? []
        if let earlier = background?.line ?? siblings.first {
            throw failure(
                "A Background must come first in its Feature or Rule, and there can be only one, "
                    + "but line \(earlier) is before it."
            )
        }
        background = Background(line: lineNumber, keyword: keyword, name: name, description: "", steps: [])
        descriptionOwner = .background
    }

    private mutating func readExamples(keyword: String, name: String) throws {
        guard scenario != nil else {
            throw failure("Examples must follow a Scenario Outline's steps.")
        }
        try closeExamples()
        examples = Examples(
            line: lineNumber, tags: takeTags(), keyword: keyword, name: name, description: "", table: []
        )
        descriptionOwner = .examples
    }

    private mutating func takeTags() -> [Tag] {
        defer { pendingTags = [] }
        return pendingTags
    }

    /// Gives the free text read since the last keyword to its element, its lines trimmed and blank ones at either
    /// end dropped.
    mutating func closeDescription() {
        guard let owner = descriptionOwner else {
            return
        }
        let text = descriptionLines
            .drop(while: \.isEmpty)
            .reversed()
            .drop(while: \.isEmpty)
            .reversed()
            .joined(separator: "\n")
        switch owner {
        case .feature: feature?.description = text
        case .rule: rule?.description = text
        case .background: background?.description = text
        case .scenario: scenario?.description = text
        case .examples: examples?.description = text
        }
        descriptionOwner = nil
        descriptionLines = []
        descriptionLineNumbers = []
    }

    private mutating func closeExamples() throws {
        guard let open = examples else {
            return
        }
        if open.table.isEmpty {
            throw failure("Examples needs a table, whose first row names the placeholders.", open.line)
        }
        if open.table.count == 1 {
            throw failure(
                "These Examples have a header but no rows, so the outline runs nothing for them. Add a row under the "
                    + "header.",
                open.line
            )
        }
        scenario?.examples.append(open)
        examples = nil
    }

    /// `Example:` is a scenario, so under an outline that has no Examples yet it is most likely a misspelt
    /// `Examples:`. Saying so here names the line to fix, rather than the outline's.
    private func checkForMisspeltExamples(keyword: String) throws {
        guard keyword == "Example", let open = scenario, open.isOutline, examples == nil, open.examples.isEmpty else {
            return
        }
        throw failure(
            "Example: starts a new scenario, which leaves the \(open.keyword) on line \(open.line) with no Examples. "
                + "Did you mean Examples:?"
        )
    }

    mutating func closeScenario() throws {
        try closeExamples()
        guard let open = scenario else {
            return
        }
        if Keywords.outline.contains(open.keyword), open.examples.isEmpty {
            throw failure("A \(open.keyword) needs Examples, or it runs nothing.", open.line)
        }
        if rule != nil {
            rule?.children.append(.scenario(open))
        } else {
            feature?.children.append(.scenario(open))
        }
        scenario = nil
    }

    private mutating func closeBackground() {
        guard let open = background else {
            return
        }
        if rule != nil {
            rule?.children.append(.background(open))
        } else {
            feature?.children.append(.background(open))
        }
        background = nil
    }

    /// Closes the open rule, with its scenario and background, or those of the feature when no rule is open.
    mutating func closeRule() throws {
        try closeScenario()
        closeBackground()
        guard let open = rule else {
            return
        }
        feature?.children.append(.rule(open))
        rule = nil
    }
}

extension FeatureChild {
    /// The line of its keyword.
    var line: Int {
        switch self {
        case let .background(background): background.line
        case let .scenario(scenario): scenario.line
        case let .rule(rule): rule.line
        }
    }
}

extension RuleChild {
    /// The line of its keyword.
    var line: Int {
        switch self {
        case let .background(background): background.line
        case let .scenario(scenario): scenario.line
        }
    }
}
