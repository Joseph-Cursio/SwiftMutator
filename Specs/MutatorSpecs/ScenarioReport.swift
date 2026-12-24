import Foundation
import Gherkin
@testable import muterCore

/// The results of a run's mutants, as a scenario's `Given` steps describe them, and the reports made of them. Nothing
/// is run or saved: SwiftMutator's own reporters read the results.
struct ScenarioReport {
    /// The columns `Given mutants with these results:` can have. Only `outcome` is needed.
    enum ResultColumn: String, CaseIterable {
        case file, line, outcome, mutants
    }

    /// The file a mutant is in when a scenario doesn't say.
    private static let defaultFile = "Sources/File.swift"
    /// The project's folder and its mutated copy's, neither of which exists: no report needs a mutant's code.
    static let project = URL(fileURLWithPath: "/muterSpecs/project", isDirectory: true)
    private static let copy = URL(fileURLWithPath: "/muterSpecs/copy", isDirectory: true)

    /// nil until a `Given` step says what the results are, even that there are none.
    private var mutants: [MutationTestOutcome.Mutation]?
    private var saysThereAreNone = false
    private var filesNoTestRan: [String] = []
    /// The threshold the run's score is checked against, and which part of a run it is.
    var check = ScenarioCheck()
    private var made: MadeReports?

    /// `Given mutants with these results:`.
    mutating func add(_ table: DataTable) throws {
        try requireNotMade()
        try expect(!saysThereAreNone, "An earlier step says that no mutant has a result.")
        let unknown = (table.header ?? []).filter { ResultColumn(rawValue: $0) == nil }
        let columns = ResultColumn.allCases.map(\.rawValue).joined(separator: ", ")
        try expect(
            unknown.isEmpty,
            "The results can have the columns \(columns), not \(unknown.joined(separator: ", "))."
        )
        var added = mutants ?? []
        try expect(table.rows.count > 1, "The table has no results: \"Given no mutant has a result\" says so.")
        for row in try table.hashes() {
            let outcome = try Self.outcome(named: row[ResultColumn.outcome.rawValue] ?? "")
            let file = row[ResultColumn.file.rawValue] ?? Self.defaultFile
            let line = try Self.number(in: row, .line) ?? 1
            for _ in 0 ..< (try Self.number(in: row, .mutants) ?? 1) {
                added.append(Self.mutant(in: file, line: line, column: added.count + 1, outcome: outcome))
            }
        }
        mutants = added
    }

    /// `Given no mutant has a result`.
    mutating func haveNoResults() throws {
        try requireNotMade()
        try expect(mutants == nil, "An earlier step gives mutants with results.")
        mutants = []
        saysThereAreNone = true
    }

    /// `Given no test ran the file {word}`.
    mutating func leaveOut(_ file: String) throws {
        try requireNotMade()
        filesNoTestRan.append(file)
    }

    /// `Given {int} more mutants were taken out of the build with others`: build errors, as the reports name them.
    mutating func takeOutWithOthers(_ count: Int) throws {
        try requireNotMade()
        try expect(!saysThereAreNone, "An earlier step says that no mutant has a result.")
        try expect(count > 1, "A mutant taken out with others isn't alone: there must be 2 or more.")
        var added = mutants ?? []
        for _ in 0 ..< count {
            var mutant = Self.mutant(in: Self.defaultFile, line: 1, column: added.count + 1, outcome: .buildError)
            mutant.leftOutWithOthers = true
            added.append(mutant)
        }
        mutants = added
    }

    /// A `Given` step about the threshold or the part of a run, which adds to what the steps before it said.
    mutating func describeCheck(_ change: (inout ScenarioCheck) throws -> Void) throws {
        try requireNotMade()
        try change(&check)
    }

    /// `When the reports are made`, `When the run finishes` and `When the run is stopped before it finishes`. The
    /// reports are of the results alone unless the run is `checked`: then its verdict is in them too.
    mutating func make(checked: Bool = false, stoppedEarly: Bool = false) throws {
        guard let mutants else {
            throw StepFailure("There are no results: say what they are, or that no mutant has one.")
        }
        try expect(!mutants.isEmpty || saysThereAreNone, "The tables add up to no mutant.")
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
            coverage: Coverage(percent: 80, filesWithoutCoverage: filesNoTestRan.map(Self.path(of:))),
            project: Self.project,
            copy: Self.copy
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
        made = MadeReports(
            scoreLine: MuterTestReport.scoreLine(of: outcome),
            plain: Self.text(PlainTextReporter().report(from: outcome)),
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

    /// `text` with the baseline file's path from the project's folder. A failure if it gives anything but the whole
    /// path, each time.
    func shortened(_ text: String) throws -> String {
        let folder = Self.project.path + "/"
        let file = check.baseline.path
        let short = text.replacingOccurrences(of: folder, with: "")
        try expect(
            text == short.replacingOccurrences(of: file, with: folder + file),
            "The baseline file's whole path is \(folder)\(file), but this gives another: \(text)"
        )
        return short
    }

    /// The outcome a report's list of mutants names with `words`. A file no test ran has a row there too, which is no
    /// mutant's.
    private static func outcome(named words: String) throws -> TestSuiteOutcome {
        if words == AppliedMutationOperator.notCoveredWords { return .noCoverage }
        let tested = TestSuiteOutcome.allCases.filter { $0 != .noCoverage }
        guard let outcome = tested.first(where: { $0.asMutationTestOutcome == words }) else {
            let known = tested.map(\.asMutationTestOutcome) + [AppliedMutationOperator.notCoveredWords]
            throw StepFailure(
                "No mutant's outcome is \"\(words)\". The outcomes are "
                    + "\(known.map { "\"\($0)\"" }.joined(separator: ", "))."
            )
        }
        return outcome
    }

    /// The number in `column`, nil without one. An outline can have no mutants of an outcome, but no line is 0.
    private static func number(in row: [String: String], _ column: ResultColumn) throws -> Int? {
        guard let text = row[column.rawValue] else { return nil }
        guard let number = Int(text), number >= (column == .line ? 1 : 0) else {
            throw StepFailure("\"\(text)\" can't be in the column \(column.rawValue).")
        }
        return number
    }

    private static func mutant(
        in file: String,
        line: Int,
        column: Int,
        outcome: TestSuiteOutcome
    ) -> MutationTestOutcome.Mutation {
        MutationTestOutcome.Mutation(
            testSuiteOutcome: outcome,
            mutationPoint: MutationPoint(
                mutationOperatorId: .ror,
                filePath: path(of: file),
                position: MutationPosition(line: line, column: column)
            ),
            mutationSnapshot: MutationOperator.Snapshot(before: "<", after: "<=", description: "changed < to <="),
            originalProjectDirectoryUrl: project,
            mutatedProjectDirectoryURL: copy,
            killingTests: nil,
            reusedFrom: nil,
            key: MutantKey(path: file, mutationOperatorId: .ror, line: line, column: column, occurrence: 0),
            durationSeconds: nil
        )
    }

    /// Where `file` is in the mutated copy.
    private static func path(of file: String) -> String {
        copy.appendingPathComponent(file).path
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
