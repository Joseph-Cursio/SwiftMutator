import Gherkin
import Testing

/// The steps about the reports. Each scenario here says something false, or leaves out what the reports need, so a
/// check that stopped checking would show.
struct ReportStepTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let steps: String
        /// Words the failure must hold.
        let words: String

        var testDescription: String { words }

        init(_ steps: String, _ words: String) {
            self.steps = steps
            self.words = words
        }
    }

    /// A step that reads several reports.
    struct Reader: Sendable, CustomTestStringConvertible {
        let step: String
        /// What the step's failure must say of the report it is given.
        let failure: @Sendable (String) -> String
        let reports: [String]

        var testDescription: String { step }
    }

    static let made = "    When the reports are made\n"
    static let results = table("Given mutants with these results:", [
        "| file       | line | outcome                      | mutants |",
        "| Cart.swift | 3    | mutant killed (test failure) | 1       |",
        "| Cart.swift | 5    | mutant survived              | 1       |",
        "| Cart.swift | 8    | not covered                  | 2       |",
    ])

    static let falseThens: [Case] = [
        Case("    Then the mutation score is \"26%\"\n", "the plain report: \"25%\""),
        Case("    Then the mutation score is \"26%\"\n", "the HTML report: \"25%\""),
        Case("    Then the mutation score is \"26%\"\n", "the Markdown report: \"25%\""),
        Case("    Then the mutation score is \"26%\"\n", "the Xcode report: \"25%\""),
        Case("    Then the mutation score is \"26%\"\n", "the JSON report: \"25%\""),
        Case("    Then the mutation score is \"26%\"\n", "the summary.json report: \"25%\""),
        Case(
            table("Then the scores by file are:", ["| file | mutants | score |", "| Cart.swift | 4 | 50% |"]),
            "+ | Cart.swift | 4       | 25%   |"
        ),
        Case(
            table("Then the scores by file are:", ["| file | score |", "| Cart.swift | 25 |"]),
            "need the columns file, mutants, score"
        ),
        Case(
            table("Then the surviving mutants are:", ["| file | line | outcome |", "| Cart.swift | 5 | timed out |"]),
            "+ | Cart.swift | 5    | survived  |"
        ),
        Case(
            table("Then the mutants not covered are:", ["| file | line |", "| Cart.swift | 8 |"]),
            "the feature has 1 row, and the result has 2 rows"
        ),
    ]

    /// Each step that reads several reports, with something false, and the reports that must each be named for it.
    static let readers: [Reader] = [
        Reader(
            step: "    Then the counts by outcome are \"1 killed\"\n",
            failure: { "the \($0) report: \"1 killed, 1 survived, 2 not covered\"" },
            reports: ["plain", "HTML", "Markdown", "Xcode", "JSON", "summary.json"]
        ),
        Reader(
            step: "    Then the score line is \"Mutation score: 25%\"\n",
            failure: { "the \($0) report: \"Mutation score: 25% (1 killed, 1 survived, 2 not covered)\"" },
            reports: ["printed", "Markdown"]
        ),
        Reader(
            step: table("Then the scores by file are:", ["| file | mutants | score |"]),
            failure: { "The scores in the \($0) report: the feature has 0 rows, and the result has 1 row." },
            reports: ["plain", "HTML", "Markdown", "JSON"]
        ),
        Reader(
            step: table("Then the surviving mutants are:", ["| file | line | outcome |"]),
            failure: { "The survivors in the \($0) report: the feature has 0 rows, and the result has 1 row." },
            reports: ["plain", "HTML", "Markdown"]
        ),
        Reader(
            step: table("Then the mutants not covered are:", ["| file | line |"]),
            failure: { "The mutants not covered in the \($0) report: the feature has 0 rows" },
            reports: ["plain", "HTML", "Markdown"]
        ),
    ]

    static let impossibleResults: [Case] = [
        Case(made, "There are no results"),
        Case(results + "    Then the mutation score is \"25%\"\n", "a When step must come before this"),
        Case(results + "    And no mutant has a result\n", "An earlier step gives mutants"),
        Case("    Given no mutant has a result\n" + results, "says that no mutant has a result"),
        Case(
            "    Given no mutant has a result\n"
                + table("Given mutants with these results:", ["| outcome | mutants |", "| time out | 0 |"]),
            "says that no mutant has a result"
        ),
        Case(results + "    And no test ran the file Cart.swift\n" + made, "has no mutant, but Cart.swift has one"),
        Case(table("Given mutants with these results:", ["| outcome |"]), "The table has no results"),
        Case(
            table("Given mutants with these results:", ["| outcome | mutants |", "| time out | 0 |"]) + made,
            "add up to no mutant"
        ),
        Case(
            table("Given mutants with these results:", ["| outcome | line |", "| time out | 0 |"]),
            "\"0\" can't be in the column line"
        ),
        Case(outcome("killed"), "No mutant's outcome is \"killed\""),
        Case(outcome("skipped (no coverage)"), "No mutant's outcome is \"skipped (no coverage)\""),
        Case(table("Given mutants with these results:", ["| outcome | count |", "| time out | 2 |"]), "not count"),
        Case(table("Given mutants with these results:", ["| mutants |", "| 2 |"]), "No mutant's outcome is \"\""),
        Case(
            table("Given mutants with these results:", ["| outcome | mutants |", "| time out | two |"]),
            "\"two\" can't be in the column mutants"
        ),
        Case(
            table("Given mutants with these results:", ["| outcome | mutants |", "| time out | -1 |"]),
            "\"-1\" can't be in the column mutants"
        ),
    ]

    static let givens: [String] = [
        results, "    And no mutant has a result\n", "    And no test ran the file Price.swift\n",
    ]

    @Test(arguments: falseThens)
    func aFalseThenFails(_ glue: Case) async throws {
        try await expectFailure(of: Self.results + Self.made + glue.steps, glue.words)
    }

    // A step that no longer read one of its reports would still fail for the others, so each must be named.
    @Test(arguments: readers)
    func everyReportIsRead(_ reader: Reader) async throws {
        for report in reader.reports {
            try await expectFailure(of: Self.results + Self.made + reader.step, reader.failure(report))
        }
    }

    @Test(arguments: impossibleResults)
    func resultsThatCannotBeFail(_ glue: Case) async throws {
        try await expectFailure(of: glue.steps, glue.words)
    }

    // It would change nothing, and a reader would think it had.
    @Test(arguments: givens)
    func aGivenAfterTheWhenFails(_ step: String) async throws {
        try await expectFailure(of: Self.results + Self.made + step, "must come before the When step")
    }

    // Two tables add up, so a scenario can say some of its results in a step of their own.
    @Test
    func theResultsOfTwoTablesAddUp() async throws {
        let result = try await MutatorStepsTests.run(
            Self.results + Self.results + Self.made
                + "    Then the counts by outcome are \"2 killed, 2 survived, 4 not covered\"\n"
        )

        #expect(result.passed, "\(String(describing: result.failure))")
    }

    // One report that disagrees with the others fails the step, as does one that no longer says the score.
    @Test
    func theReportThatDiffersIsNamed() throws {
        let failure = try #require(throws: StepFailure.self) {
            try MutatorSteps.check([("plain", "25%"), ("HTML", "26%"), ("Xcode", nil)], are: "25%", what: "score")
        }

        #expect(failure.message == """
        Expected the score "25%" in every report, but these differ:
          the HTML report: "26%"
          the Xcode report: none found
        """)
    }

    private static func outcome(_ words: String) -> String {
        table("Given mutants with these results:", ["| outcome |", "| \(words) |"])
    }

    private static func table(_ step: String, _ rows: [String]) -> String {
        (["    " + step] + rows.map { "      " + $0 } + [""]).joined(separator: "\n")
    }

    private func expectFailure(of steps: String, _ message: String) async throws {
        let failure = try #require(try await MutatorStepsTests.run(steps).failure, "It passed.")
        guard case let .failed(text) = failure.status else {
            Issue.record("Expected a step to fail, but it is \(failure.status).")
            return
        }
        #expect(text.contains(message), "\(text)")
    }
}
