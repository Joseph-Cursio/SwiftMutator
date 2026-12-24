import Foundation
import Gherkin
@testable import muterCore

/// The results of a run's mutants, as a scenario's `Given` steps describe them, and the reports made of them. Nothing
/// is run or saved: SwiftMutator's own reporters read the results.
struct ScenarioReport {
    private var results = ScenarioResults()
    private var filesNoTestRan: [String] = []
    /// The threshold the run's score is checked against, and which part of a run it is.
    var check = ScenarioCheck()
    private var made: MadeReports?

    /// A `Given` step about the mutants' results, which adds to what the steps before it said.
    mutating func describeResults(_ change: (inout ScenarioResults) throws -> Void) throws {
        try requireNotMade()
        try change(&results)
    }

    /// `Given no test ran the file {word}`.
    mutating func leaveOut(_ file: String) throws {
        try requireNotMade()
        filesNoTestRan.append(file)
    }

    /// A `Given` step about the threshold or the part of a run, which adds to what the steps before it said.
    mutating func describeCheck(_ change: (inout ScenarioCheck) throws -> Void) throws {
        try requireNotMade()
        try change(&check)
    }

    /// `When the reports are made`, `When the run finishes` and `When the run is stopped before it finishes`. The
    /// reports are of the results alone unless the run is `checked`: then its verdict is in them too.
    mutating func make(checked: Bool = false, stoppedEarly: Bool = false) throws {
        guard let mutants = results.mutants else {
            throw StepFailure("There are no results: say what they are, or that no mutant has one.")
        }
        try expect(!mutants.isEmpty || results.saysThereAreNone, "The tables add up to no mutant.")
        let both = filesNoTestRan.filter { file in mutants.contains { $0.relativePath == file } }
        try expect(both.isEmpty, "A file no test ran has no mutant, but \(both.joined(separator: ", ")) has one.")
        try expect(made == nil, "The reports are already made: a run ends once.")
        try expect(checked || !check.isDescribed, "Only a run that finishes, or is stopped, is checked.")
        try expect(
            !checked || stoppedEarly || !mutants.isEmpty,
            "A run with nothing to test ends before this, and is never checked."
        )
        var outcome = try check.outcome(
            of: mutants,
            coverage: Coverage(percent: 80, filesWithoutCoverage: filesNoTestRan.map(ScenarioResults.path(of:))),
            project: ScenarioResults.project,
            copy: ScenarioResults.copy
        )
        let checks = MutationTestObserver.checks(of: outcome, endedEarly: stoppedEarly)
        // As `MutationTestObserver` does, which gives a run that ends early no verdict to show in its partial reports.
        outcome.checks = checks.isEmpty || stoppedEarly ? nil : checks
        let summary = RunSummary(
            of: outcome,
            ended: stoppedEarly ? .interrupted : .finished,
            report: nil,
            checks: checks
        )
        check.checks = checked ? checks : nil
        check.wasStopped = stoppedEarly
        made = try Self.reports(of: outcome, summary)
    }

    /// `When the mutants are tested`: the reports of `outcome`, which a run of them came to.
    mutating func show(_ outcome: MutationTestOutcome) throws {
        try requireNothingDescribed()
        let summary = RunSummary(of: outcome, ended: .finished, report: nil, checks: RunChecks())
        made = try Self.reports(of: outcome, summary)
    }

    /// A step whose run has its own results, or none, begins with this.
    func requireNothingDescribed() throws {
        try requireNotMade()
        let isDescribed = results.mutants != nil || !filesNoTestRan.isEmpty || check.isDescribed
        try expect(!isDescribed, "An earlier step describes results, or a check of them, but this run has its own.")
    }

    private static func reports(of outcome: MutationTestOutcome, _ summary: RunSummary) throws -> MadeReports {
        MadeReports(
            scoreLine: MuterTestReport.scoreLine(of: outcome),
            plain: text(PlainTextReporter().report(from: outcome)),
            html: HTMLReporter().report(from: outcome),
            markdown: MarkdownReporter().report(from: outcome),
            xcode: XcodeReporter().report(from: outcome),
            json: JsonReporter().report(from: outcome),
            summary: String(bytes: try JSONEncoder().encode(summary), encoding: .utf8) ?? ""
        )
    }

    /// The reports the `When` step made, or a failure saying that none came first.
    func requireReports() throws -> MadeReports {
        guard let made else {
            throw StepFailure("There are no reports: a When step must come before this.")
        }
        return made
    }

    /// The verdict on the score, as the run prints it and as the Markdown report shows it; nil for each without
    /// one. The mark before the printed one is the one `Logger.scoreGateChecked(_:)` puts there.
    func requireVerdicts() throws -> [MadeReports.Shown] {
        let gate = try check.requireChecks().scoreGate
        let printed = gate.flatMap { gate in gate.line.map { "\(gate.result.mark) \($0)" } }
        return [("printed", printed), ("Markdown", try requireReports().markdownVerdict)]
    }

    /// The verdict on the score against the baseline file's, as above, with the file's path from the project's folder.
    /// In the Markdown report it must come after the one on new survivors, which a run with a baseline file always has.
    func requireScoreDropVerdicts() throws -> [MadeReports.Shown] {
        let printed = MadeReports.lines(try check.requireChecks().scoreDrop?.consoleLines ?? [])
        let reports = try requireReports()
        let markdown = reports.markdownScoreDropVerdict
        try expect(
            markdown == nil || reports.markdownScoreDropFollowsTheSurvivors,
            "The Markdown report's verdict on the score drop doesn't come after the one on new survivors."
        )
        return try [("printed", printed), ("Markdown", markdown)].map { ($0.0, try $0.1.map(shortened)) }
    }

    /// The verdict on the doubtful kills, as above. In the Markdown report it must come after every other check's.
    func requireDoubtfulKillVerdicts() throws -> [MadeReports.Shown] {
        let printed = try check.requireChecks().doubtfulKills?.consoleLines.first
        let reports = try requireReports()
        let markdown = reports.markdownDoubtfulKillsVerdict
        try expect(
            markdown == nil || reports.markdownDoubtfulKillsComeLast,
            "The Markdown report's verdict on doubtful kills doesn't come after those of the other checks."
        )
        return [("printed", printed), ("Markdown", markdown)]
    }

    /// The lines the run prints under that verdict.
    func requirePrintedDoubtfulKills() throws -> [String] {
        let doubtfulKills = try check.requireChecks().doubtfulKills
        guard let doubtfulKills, case .checked = doubtfulKills.verdict else {
            throw StepFailure("The run doesn't count its doubtful kills.")
        }
        return Array(doubtfulKills.consoleLines.dropFirst())
    }

    /// `text` with the baseline file's path from the project's folder. A failure if it gives anything but the whole
    /// path, each time.
    func shortened(_ text: String) throws -> String {
        let folder = ScenarioResults.project.path + "/"
        let file = check.baseline.path
        let short = text.replacingOccurrences(of: folder, with: "")
        try expect(
            text == short.replacingOccurrences(of: file, with: folder + file),
            "The baseline file's whole path is \(folder)\(file), but this gives another: \(text)"
        )
        return short
    }

    /// `report` without the colour codes a terminal gets.
    private static func text(_ report: String) -> String {
        report.split(separator: "\n", omittingEmptySubsequences: false)
            .map { FailedTestLine.withoutColours(String($0)) }
            .joined(separator: "\n")
    }

    /// A `Given` step after the `When` would change nothing, and a reader would think it had.
    private func requireNotMade() throws {
        guard made == nil else {
            throw StepFailure("The reports are already made: this must come before the When step.")
        }
    }
}
