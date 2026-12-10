/// Gherkin's English keywords, the only language the parser reads.
enum Keywords {
    static let feature = ["Feature", "Business Need", "Ability"]
    static let rule = ["Rule"]
    static let background = ["Background"]
    static let scenario = ["Scenario", "Example"]
    static let outline = ["Scenario Outline", "Scenario Template"]
    static let examples = ["Examples", "Scenarios"]
    /// Each with the space that must follow it, so `Givens` isn't read as a step.
    static let steps: [(keyword: String, type: StepKeyword)] = [
        ("Given ", .given), ("When ", .when), ("Then ", .then), ("And ", .and), ("But ", .but), ("* ", .star),
    ]
}
