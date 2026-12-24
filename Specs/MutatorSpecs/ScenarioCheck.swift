import Foundation
import Gherkin
@testable import muterCore

/// The threshold a scenario's run is given for its score, the part of a whole run it is, and the verdict it ends with.
struct ScenarioCheck {
    /// The flag that made the run test only some of the project's mutants.
    enum Part: String, CaseIterable {
        case mutant = "--mutant", shard = "--shard", sample = "--sample", since = "--since"
    }

    private static let change = ChangeSelection(
        ref: "main",
        commit: "0000000000000000000000000000000000000000",
        mergeBase: "0000000000000000000000000000000000000000",
        changedLines: false,
        files: []
    )

    /// What `--fail-under` and `failUnder` are given, as written.
    private var flag: String?
    private var key: String?
    private var part: Part?
    private var noOtherShardHoldsAMutant = false
    /// Set by the `When` step of a run that ends; nil when only the reports were made.
    var checks: RunChecks?
    var wasStopped = false

    /// Whether a `Given` step said something of the check, which only a run that ends makes.
    var isDescribed: Bool {
        flag != nil || key != nil || part != nil
    }

    /// The threshold the run checks: the configuration's, with the flag's in its place, as `run` works it out.
    var failUnder: Double? {
        get throws {
            let configuration = try Self.configuration(failUnder: key)
            return configuration.overriding(
                workers: nil,
                timeout: nil,
                failUnder: try flag.flatMap { try Self.flagValue($0) }
            ).failUnder
        }
    }

    /// `Given --fail-under is {word}`.
    mutating func setFlag(_ text: String) throws {
        try expect(flag == nil, "An earlier step gives --fail-under.")
        flag = text
    }

    /// `Given failUnder in muter.conf.yml is {word}`.
    mutating func setKey(_ text: String) throws {
        try expect(key == nil, "An earlier step gives failUnder.")
        key = text
    }

    /// `Given the run was given {word}`.
    mutating func setPart(_ option: String) throws {
        try expect(part == nil, "An earlier step says which part of a run it is.")
        guard let named = Part(rawValue: option) else {
            let known = Part.allCases.map(\.rawValue).joined(separator: ", ")
            throw StepFailure("The run can be given \(known), not \(option).")
        }
        part = named
    }

    /// `Given no other shard holds a mutant`.
    mutating func emptyOtherShards() throws {
        try expect(part == .shard, "An earlier step must give the run --shard.")
        noOtherShardHoldsAMutant = true
    }

    /// The outcome of a run of `mutants`, with the part of a whole run they are, each as a run records it.
    func outcome(
        of mutants: [MutationTestOutcome.Mutation],
        coverage: Coverage,
        project: URL,
        copy: URL
    ) throws -> MutationTestOutcome {
        let isPossible = part != .mutant || mutants.count == 1
        try expect(isPossible, "A run given --mutant tests one mutant, not \(mutants.count).")
        // Two more than it tested, which are in the other shard, or which the sample left out.
        let discovered = mutants.count + 2
        let shard = ShardSelection(
            index: 1,
            count: 2,
            mutantsInAllShards: noOtherShardHoldsAMutant ? mutants.count : discovered,
            mutantsPerShard: [mutants.count, noOtherShardHoldsAMutant ? 0 : 2],
            allKeysSHA256: ""
        )
        let sample = SampleSelection(
            size: mutants.count,
            seed: 1,
            mutantsSampledFrom: discovered,
            mutantsSampled: mutants.count
        )
        return MutationTestOutcome(
            mutations: mutants,
            coverage: coverage,
            since: part == .since ? Self.change : nil,
            shards: part == .shard ? shard.scopeAlone : nil,
            sample: part == .sample ? sample : nil,
            mutant: part == .mutant ? mutants.first?.key?.description : nil,
            failUnder: try failUnder,
            projectPath: project.path,
            mutatedProjectPath: copy.path
        )
    }

    /// The verdict on the score the run ends with, or a failure saying that no run ended.
    func requireChecks() throws -> RunChecks {
        guard let checks else {
            throw StepFailure("No run has ended: a When step must say that it finishes or is stopped before this.")
        }
        return checks
    }

    /// The status a finished run exits with. One that was stopped exits for what stopped it, which no step says.
    func requireExitStatus() throws -> Int {
        let status = try requireChecks().exitStatus
        try expect(!wasStopped, "The run was stopped, so it exits for that, not for its score.")
        return Int(status?.rawValue ?? 0)
    }

    /// `--fail-under`'s value, as the command line's parser reads it, or the error it stops with.
    static func flagValue(_ text: String) throws -> Double? {
        try ReportArguments.parse(["--fail-under", text]).failUnder
    }

    /// The configuration of a file whose `failUnder` is `text`, or that has none.
    static func configuration(failUnder text: String?) throws -> MuterConfiguration {
        let lines = ["executable: /usr/bin/swift", "arguments: [test]"] + (text.map { ["failUnder: \($0)"] } ?? [])
        return try MuterConfiguration(from: Data(lines.joined(separator: "\n").utf8))
    }
}
