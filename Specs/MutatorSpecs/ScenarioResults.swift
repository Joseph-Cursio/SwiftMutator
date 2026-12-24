import Foundation
import Gherkin
@testable import muterCore

/// What testing a scenario's mutants came to, as its `Given` steps say it.
struct ScenarioResults {
    /// The columns `Given mutants with these results:` can have. Only `outcome` is needed.
    enum Column: String, CaseIterable {
        case file, line, outcome, mutants
        case failedTests = "failed tests", codeRan = "code ran", testedAlone = "tested again alone"
    }

    /// What a mutant's run recorded besides its outcome: the tests that failed for it, whether its code ran, and
    /// whether it was tested again alone, as a kill only suspect tests made is.
    struct Evidence {
        var killingTests: MutationTestOutcome.KillingTests?
        var activated: MutantActivation = .unknown
        var rerun: MutantResult.Rerun?
    }

    /// The file a mutant is in when a scenario doesn't say.
    private static let defaultFile = "Sources/File.swift"
    /// The project's folder and its mutated copy's, neither of which exists: no report needs a mutant's code.
    static let project = URL(fileURLWithPath: "/muterSpecs/project", isDirectory: true)
    static let copy = URL(fileURLWithPath: "/muterSpecs/copy", isDirectory: true)

    /// nil until a `Given` step says what the results are, even that there are none.
    private(set) var mutants: [MutationTestOutcome.Mutation]?
    private(set) var saysThereAreNone = false

    /// `Given mutants with these results:`.
    mutating func add(_ table: DataTable) throws {
        try expect(!saysThereAreNone, "An earlier step says that no mutant has a result.")
        let unknown = (table.header ?? []).filter { Column(rawValue: $0) == nil }
        let columns = Column.allCases.map(\.rawValue).joined(separator: ", ")
        try expect(
            unknown.isEmpty,
            "The results can have the columns \(columns), not \(unknown.joined(separator: ", "))."
        )
        try expect(table.rows.count > 1, "The table has no results: \"Given no mutant has a result\" says so.")
        for row in try table.hashes() {
            let outcome = try Self.outcome(named: row[Column.outcome.rawValue] ?? "")
            let file = row[Column.file.rawValue] ?? Self.defaultFile
            let line = try Self.number(in: row, .line) ?? 1
            let evidence = try Self.evidence(in: row, of: outcome)
            for _ in 0 ..< (try Self.number(in: row, .mutants) ?? 1) {
                try add(outcome, in: file, line: line, evidence)
            }
        }
        // A table can add up to none, which the `When` step refuses.
        mutants = mutants ?? []
    }

    /// `Given no mutant has a result`.
    mutating func haveNone() throws {
        try expect(mutants == nil, "An earlier step gives mutants with results.")
        mutants = []
        saysThereAreNone = true
    }

    /// `Given {int} more mutants were taken out of the build with others`: build errors, as the reports name them.
    mutating func takeOutWithOthers(_ count: Int) throws {
        try expect(count > 1, "A mutant taken out with others isn't alone: there must be 2 or more.")
        for _ in 0 ..< count {
            try add(.buildError, in: Self.defaultFile, line: 1) { $0.leftOutWithOthers = true }
        }
    }

    /// `Given {int} files each have a mutant that only {word} failed for`.
    mutating func add(files count: Int, whereOnlyFailed test: String) throws {
        try expect(count > 0, "There must be 1 or more files.")
        let row = [Column.failedTests.rawValue: test]
        let evidence = try Self.evidence(in: row, of: .failed)
        for number in 1 ... count {
            try add(.failed, in: "Sources/File\(number).swift", line: 1, evidence)
        }
    }

    private mutating func add(
        _ outcome: TestSuiteOutcome,
        in file: String,
        line: Int,
        _ evidence: Evidence = Evidence(),
        change: (inout MutationTestOutcome.Mutation) -> Void = { _ in }
    ) throws {
        try expect(!saysThereAreNone, "An earlier step says that no mutant has a result.")
        let column = (mutants ?? []).count + 1
        var mutant = MutationTestOutcome.Mutation(
            testSuiteOutcome: outcome,
            mutationPoint: MutationPoint(
                mutationOperatorId: .ror,
                filePath: Self.path(of: file),
                position: MutationPosition(line: line, column: column)
            ),
            mutationSnapshot: MutationOperator.Snapshot(before: "<", after: "<=", description: "changed < to <="),
            originalProjectDirectoryUrl: Self.project,
            mutatedProjectDirectoryURL: Self.copy,
            killingTests: evidence.killingTests,
            reusedFrom: nil,
            key: MutantKey(path: file, mutationOperatorId: .ror, line: line, column: column, occurrence: 0),
            durationSeconds: nil
        )
        mutant.activated = evidence.activated
        mutant.rerun = evidence.rerun
        change(&mutant)
        mutants = (mutants ?? []) + [mutant]
    }

    /// Where `file` is in the mutated copy.
    static func path(of file: String) -> String {
        copy.appendingPathComponent(file).path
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
    private static func number(in row: [String: String], _ column: Column) throws -> Int? {
        guard let text = row[column.rawValue] else { return nil }
        guard let number = Int(text), number >= (column == .line ? 1 : 0) else {
            throw StepFailure("\"\(text)\" can't be in the column \(column.rawValue).")
        }
        return number
    }
}
