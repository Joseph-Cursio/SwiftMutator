import Testing

/// The steps about doubtful kills. Each scenario here says something false, or something no run can be, so a check that
/// stopped checking would show.
struct DoubtfulKillStepTests {
    typealias Case = ThresholdStepTests.Case

    /// Two kills, one whose code never ran and one that only a flaky test made, with a limit of 1.
    static let results = table("Given mutants with these results:", [
        "| outcome                      | line | failed tests | code ran |",
        "| mutant killed (test failure) | 3    | sum()        | no       |",
        "| mutant killed (test failure) | 5    | flaky()      | yes      |",
    ])
    static let flaky = "    And flaky() failed in a control run\n"
    static let flag = "    And --max-doubtful-kills is 1\n"
    static let key = "    And maxDoubtfulKills in muter.conf.yml is 2\n"
    static let finishes = ThresholdStepTests.finishes
    static let line = "\"❌ 2 doubtful kills, more than the 1 allowed: 1 kill only suspect tests made, "
        + "which no rerun alone settled, and 1 kill whose code never ran.\""
    static let neverRan = "| Sources/File.swift | 3 | its code never ran |"
    static let suspectOnly = "| Sources/File.swift | 5 | only suspect tests killed it |"

    static let bothReasons = "| Sources/File.swift | 5 | only suspect tests killed it, and its code never ran |"

    static let falseThens: [Case] = [
        Case("    Then the run exits with status 0\n", "exit status"),
        Case("    Then the verdict on doubtful kills is \"✅ Fine.\"\n", "the printed report: \(line)"),
        Case("    Then the verdict on doubtful kills is \"✅ Fine.\"\n", "the Markdown report: \(line)"),
        Case("    Then there is no verdict on doubtful kills\n", "printed: \(line), Markdown: \(line)"),
        // The one on the threshold is another's, which this run has none of.
        Case("    Then the verdict is \"✅ Fine.\"\n", "the Markdown report: none found"),
        Case(kills([neverRan]), "The doubtful kills in the printed report: the feature has 1 row"),
        Case(kills([neverRan]), "The doubtful kills in the Markdown report: the feature has 1 row"),
        Case(kills([neverRan]), "The doubtful kills in the summary.json report: the feature has 1 row"),
        Case(kills([suspectOnly, neverRan]), "The doubtful kills in the summary.json report"),
        Case(kills([neverRan, bothReasons]), "The doubtful kills in the printed report"),
        Case(kills([neverRan, bothReasons]), "The doubtful kills in the Markdown report"),
        Case(table("Then the doubtful kills are:", ["| file | line |"]), "need the columns file, line, why"),
        Case("    Then the run prints only the first 2 doubtful kills, and how many more\n", "There are only 2"),
        Case("    Then the run prints only the first 1 doubtful kills, and how many more\n", "last line"),
        Case(table("Then summary.json's doubtfulKills is:", ["| key | value |"]), "+ | count"),
    ]

    static let impossible: [Case] = [
        Case(results + flaky + "    When the reports are made\n", "Only a run that finishes"),
        Case("    Given" + flaky.dropFirst(7) + given("3"), "An earlier step is about a run"),
        Case(results + finishes + kills([]), "The run doesn't count its doubtful kills"),
        Case(
            results + flag + "    When the run is stopped before it finishes\n" + kills([]),
            "The run doesn't count its doubtful kills"
        ),
        Case(results + flag + "    And --max-doubtful-kills is 3\n", "An earlier step gives --max-doubtful-kills"),
        Case(
            results + key + key,
            "An earlier step gives maxDoubtfulKills"
        ),
        Case(results + flag + "    When the reports are made\n", "Only a run that finishes, or is stopped, is checked"),
        Case(
            results + "    When the reports are made\n    Then there is no verdict on doubtful kills\n",
            "No run has ended"
        ),
        Case("    Given 0 files each have a mutant that only broad() failed for\n", "There must be 1 or more files"),
        Case("    Then --max-doubtful-kills and maxDoubtfulKills both take it\n", "Nothing is given for --max-doubt"),
        Case("    Then --max-doubtful-kills and maxDoubtfulKills both refuse it\n", "Nothing is given for --max-doubt"),
        Case(given("2") + "    Then --max-doubtful-kills and maxDoubtfulKills both refuse it\n", "takes 2"),
        Case(given("0.5") + "    Then --max-doubtful-kills and maxDoubtfulKills both take it\n", "whole number"),
        Case(given("2") + given("-1"), "An earlier step gives 2."),
    ]

    /// What no run records of a mutant, as a row's outcome, failed tests, whether its code ran, and whether it was
    /// tested again alone.
    static let impossibleRows: [Case] = [
        Case("mutant survived | sum() | yes | no", "Only a killed mutant can have failed tests"),
        Case("mutant survived | | no | no", "is \"mutant survived\" can't have run: no"),
        Case("not covered | | yes | no", "is \"not covered\" can't have run: yes"),
        Case("build error | | yes | no", "is \"build error\" can't have run: yes"),
        Case("mutant killed (test failure) | sum() | maybe | no", "\"maybe\" can't be in the column code ran"),
        Case("mutant killed (test failure) | sum() | yes | maybe", "\"maybe\" can't be in the column tested again"),
        Case("mutant killed (test failure) | | yes | yes", "is tested alone here"),
        Case("mutant killed (test failure) | sum() | no | yes", "is tested alone here"),
        Case("mutant killed (runtime error) | sum() | yes | yes", "is tested alone here"),
    ]

    static let givens: [String] = [
        flaky, flag, key, "    And 3 files each have a mutant that only broad() failed for\n",
    ]

    @Test(arguments: falseThens)
    func aFalseThenFails(_ glue: Case) async throws {
        let run = Self.results + Self.flaky + Self.flag + Self.finishes
        try await ThresholdStepTests.expectFailure(of: run + glue.steps, glue.words)
    }

    @Test(arguments: impossible)
    func whatNoRunCanBeFails(_ glue: Case) async throws {
        try await ThresholdStepTests.expectFailure(of: glue.steps, glue.words)
    }

    @Test(arguments: impossibleRows)
    func whatNoRunRecordsFails(_ glue: Case) async throws {
        let header = "| outcome | failed tests | code ran | tested again alone |"
        let steps = Self.table("Given mutants with these results:", [header, "| \(glue.steps) |"])
        try await ThresholdStepTests.expectFailure(of: steps, glue.words)
    }

    // It would change nothing, and a reader would think it had.
    @Test(arguments: givens)
    func aGivenAfterTheWhenFails(_ step: String) async throws {
        let steps = Self.results + Self.finishes + step
        try await ThresholdStepTests.expectFailure(of: steps, "must come before the When step")
    }

    // Its table comes before that of the counts in the Markdown report.
    @Test
    func theCountsAreReadBesideADoubtfulKill() async throws {
        let steps = Self.results + Self.flag + Self.finishes + "    Then the counts by outcome are \"2 killed\"\n"

        let failure = try await MutatorStepsTests.run(steps).failure

        #expect(failure == nil)
    }

    // A kill listed another way is shown whole, which no table expects.
    @Test
    func aKillPrintedAnotherWayIsShownWhole() {
        let other = "  Sources/File.swift:1:1: < → <= (its code never ran)"

        #expect(MadeReports.doubtfulKill(printed: other) == [other])
    }

    private static func kills(_ rows: [String]) -> String {
        table("Then the doubtful kills are:", ["| file | line | why |"] + rows)
    }

    private static func given(_ value: String) -> String {
        "    When \(value) is given as the limit on doubtful kills\n"
    }

    private static func table(_ step: String, _ rows: [String]) -> String {
        (["    " + step] + rows.map { "      " + $0 } + [""]).joined(separator: "\n")
    }
}
