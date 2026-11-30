import ArgumentParser
import Foundation

struct Run: RunCommand {
    static let configuration = CommandConfiguration(
        commandName: "run",
        abstract: "Performs mutation testing for the Swift project in the current folder, or in --project-folder's."
    )

    // First, so the help lists --files-to-mutate and --operators before the rest.
    @OptionGroup var selection: MutantSelectionArguments

    // After the files, as they narrow what discovery finds.
    @OptionGroup var changed: ChangedCodeArguments

    @OptionGroup var sharding: ShardArguments

    @OptionGroup var sampling: SampleArguments

    // After the options that choose mutants, of which it is the narrowest.
    @OptionGroup var lone: MutantArguments

    @OptionGroup var options: RunArguments
    @OptionGroup var copying: ProjectCopyArguments
    @OptionGroup var testing: TestingArguments
    @OptionGroup var reruns: RerunArguments
    @OptionGroup var reportOptions: ReportArguments

    // After the option groups, so these come last in the help. Not in `RunArguments`, which `mutate-without-running`
    // shares.
    @OptionGroup var resuming: ResumeArguments

    @OptionGroup var reusing: ReuseArguments

    init() {
        // ArgumentParser sets the properties from the command line.
    }

    /// The options the command line gives the run. Without `--seed`, a `--sample` gets a seed chosen afresh each time,
    /// so `run()` asks once. `--mutant` skips coverage, which only leaves files and code out of discovery. It leaves
    /// the files and the operators alone, the configuration's too: its path may be the end of one, and a wrong operator
    /// is refused with the mutants near its place, whatever their operators, so every file is discovered with every
    /// operator, and `SelectMutant` picks the mutant.
    var runOptions: Self.Options {
        Self.Options(
            skipCoverage: options.skipCoverage || lone.mutant != nil,
            skipUpdateCheck: options.skipUpdateCheck,
            configurationURL: options.configurationURL,
            projectFolder: options.projectFolder,
            filesToMutate: selection.filesToMutate,
            exclude: selection.exclude,
            since: changed.since,
            changedLinesOnly: changed.changedLines,
            shard: sharding.chosenShard,
            sample: sampling.chosenSample,
            reportFormat: reportOptions.reportFormat,
            reportURL: reportOptions.reportURL,
            reports: reportOptions.reportRequests,
            mutationOperatorsList: selection.mutationOperatorsList,
            operatorsAreNamed: selection.operatorsAreNamed,
            skipOperators: selection.skippedOperators,
            verbose: options.verbose,
            quiet: options.quiet,
            xcodebuild: options.xcodebuild,
            workers: testing.workers,
            timeout: testing.timeout,
            buildTimeout: options.buildTimeout,
            failUnder: reportOptions.failUnder,
            baseline: reportOptions.baseline,
            maxNewSurvivors: reportOptions.maxNewSurvivors,
            maxScoreDrop: reportOptions.maxScoreDrop,
            maxDoubtfulKills: reportOptions.maxDoubtfulKills,
            writeBaseline: reportOptions.writeBaseline,
            propertyTests: reportOptions.propertyTestGlobs,
            keyFlags: KeyFlags(from: [selection, options, copying, testing, reruns]),
            resumeURL: resuming.resume,
            reuseURLs: reusing.reuse,
            // Only one of each pair can be given: `validate()` ties each to its own option.
            resumeIgnoring: resuming.resume == nil ? reusing.reuseIgnoring : resuming.resumeIgnoring,
            forceResume: resuming.resume == nil ? reusing.forceReuse : resuming.forceResume,
            mutant: lone.mutant
        )
    }

    func run() async throws {
        try await run(with: runOptions)
    }

    /// `--resume` continues a run's own results file and `--reuse` starts a new one, so only one can be given.
    /// `--reuse-ignoring` and `--force-reuse` only say what a reuse may reuse (`ReuseArguments`), as
    /// `--resume-ignoring` and `--force-resume` say what a resume may (`ResumeArguments`). `--since` chooses the files
    /// itself, and `--changed-lines` narrows its choice. `--seed` only says which sample `--sample` takes, and the
    /// shards of a sampled split, and a resume of a sample, need it to take the same one: a seed SwiftMutator chose
    /// would differ. `--mutant` names its mutant alone, so no other option that chooses mutants, nor one that continues
    /// a run, can be given with it. A stopped run writes each report's partial report beside it, which no other report
    /// may take. A baseline file holds a whole run's survivors, so `--write-baseline` can't be given with an option
    /// that tests only some of the project's mutants.
    func validate() throws {
        try reportOptions.validateForARun()
        try validateWriteBaseline()
        try changed.validate(filesToMutate: selection.filesToMutate)
        try validateSample()
        try validateMutant()
        if resuming.resume != nil, !reusing.reuse.isEmpty {
            throw ValidationError("--resume and --reuse can't be given together.")
        }
    }

    private func validateWriteBaseline() throws {
        guard reportOptions.writeBaseline != nil else { return }
        let limits: [(option: String, isGiven: Bool)] = [
            ("--mutant", lone.mutant != nil),
            ("--shard", sharding.splits),
            ("--sample", sampling.sample != nil),
            ("--since", changed.since != nil),
            ("--files-to-mutate", !selection.filesToMutate.isEmpty),
        ]
        if let limit = limits.first(where: \.isGiven) {
            throw ValidationError(
                "--write-baseline can't be given with \(limit.option): a baseline file holds a whole run's survivors."
            )
        }
    }

    private func validateMutant() throws {
        guard lone.mutant != nil else { return }
        let others: [(option: String, isGiven: Bool)] = [
            ("--operators", !selection.operators.isEmpty),
            ("--skip-operators", !selection.skipOperators.isEmpty),
            ("--files-to-mutate", !selection.filesToMutate.isEmpty),
            ("--exclude", !selection.exclude.isEmpty),
            ("--since", changed.since != nil),
            ("--shard", sharding.splits),
            ("--sample", sampling.sample != nil),
            ("--resume", resuming.resume != nil),
            ("--reuse", !reusing.reuse.isEmpty),
        ]
        if let other = others.first(where: \.isGiven) {
            throw ValidationError("--mutant can't be given with \(other.option).")
        }
    }

    private func validateSample() throws {
        try sampling.validateSeed()
        guard sampling.sample != nil, sampling.seed == nil else { return }
        if sharding.splits {
            throw ValidationError("--sample with --shard needs --seed, so that every shard takes the same sample.")
        }
        if resuming.resume != nil {
            throw ValidationError(
                "--sample with --resume needs the sample's --seed, which the Continue line gives, and the results "
                    + "file's header records as sample.seed."
            )
        }
    }
}
