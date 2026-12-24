import Foundation
import Gherkin
@testable import muterCore

/// The baseline file a scenario's run is given, and how far its score may fall below the one the file records.
struct ScenarioBaseline {
    private var score: BaselineFile.Score?
    /// Where the file is, from the project's folder.
    private var file: String?
    /// What `--max-score-drop` and `maxScoreDrop` are given, as written.
    private var flag: String?
    private var key: String?

    /// Where the file is, from the project's folder, whether a step says so or not.
    var path: String { file ?? BaselineFile.fileName }

    /// Whether a `Given` step said something of it, which only a run that ends checks.
    var isDescribed: Bool {
        score != nil || file != nil || flag != nil || key != nil
    }

    /// `Given the baseline file records {int} of {int} mutants killed`.
    mutating func setScore(killed: Int, scored: Int) throws {
        try expect(score == nil, "An earlier step gives the baseline file's score.")
        let isPossible = killed >= 0 && killed <= scored
        try expect(isPossible, "No run kills \(killed) of \(scored) mutants, and such a file is refused.")
        score = BaselineFile.Score(killed: killed, scored: scored)
    }

    /// `Given the baseline file is {string}`.
    mutating func setFile(_ path: String) throws {
        try expect(file == nil, "An earlier step says where the baseline file is.")
        file = path
    }

    /// `Given --max-score-drop is {word}`.
    mutating func setFlag(_ text: String) throws {
        try expect(flag == nil, "An earlier step gives --max-score-drop.")
        flag = text
    }

    /// `Given maxScoreDrop in muter.conf.yml is {word}`.
    mutating func setKey(_ text: String) throws {
        try expect(key == nil, "An earlier step gives maxScoreDrop.")
        key = text
    }

    /// Gives `outcome` the baseline file and the limit, as a run in `project` does: the configuration's, with the
    /// flags' in their place. Any number of its survivors may be new, as another check judges those.
    func apply(to outcome: inout MutationTestOutcome, in project: URL) throws {
        guard isDescribed else { return }
        guard let score else { throw StepFailure("An earlier step must say what the baseline file records.") }
        let whole = project.appendingPathComponent(path).path
        let gates = try Self.gates(flag: flag, key: key, baseline: whole, in: project)
        let scope = BaselineScope(configuration: MuterConfiguration(), operators: .allOperators, skipCoverage: false)
        outcome.baseline = gates.baseline.map {
            BaselineFile(path: $0, swiftMutator: version, score: score, scope: scope, survivors: [])
        }
        outcome.maxNewSurvivors = outcome.mutations.count
        outcome.maxScoreDrop = gates.maxScoreDrop
    }

    /// `Then --max-score-drop and maxScoreDrop both need a baseline file`: a run in `project` refuses each without one.
    static func checkBothNeedAFile(_ limit: String, in project: URL) throws {
        let refusals = [
            ("--max-score-drop", { try gates(flag: limit, key: nil, baseline: nil, in: project) }),
            ("`maxScoreDrop:`", { try gates(flag: nil, key: limit, baseline: nil, in: project) }),
        ]
        for (name, read) in refusals {
            let error = try ScenarioSetting.error("\(name) is taken without a baseline file", from: read)
            guard case let MuterError.configurationParsingError(reason) = error else { throw error }
            try expect(reason.hasPrefix("\(name) only applies with"), "It is refused for something else: \(reason)")
        }
    }

    /// What a run in `project` is judged by, given `--baseline` with the path `baseline`, and the limit by either.
    private static func gates(flag: String?, key: String?, baseline: String?, in project: URL) throws -> RunGates {
        let options = (baseline.map { ["--baseline", $0] } ?? []) + (flag.map { ["--max-score-drop", $0] } ?? [])
        let arguments = try ReportArguments.parse(options)
        let flags = RunGates(baseline: arguments.baseline, maxScoreDrop: arguments.maxScoreDrop)
        return try ScenarioSetting.maxScoreDrop.configuration(key).gates.overridden(by: flags, in: project.path)
    }
}
