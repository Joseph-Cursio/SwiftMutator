import ArgumentParser
import Foundation

struct RunWithoutMutating: RunCommand {
    static let configuration = CommandConfiguration(
        commandName: "run-without-mutating",
        abstract: "Performs mutation testing using the test plan."
    )

    // First, as in `run`'s help they come before the other option groups. A shard is taken of the plan's mutants, so
    // every shard tests the same plan, whose copy is fixed by hand once.
    @OptionGroup var sharding: ShardArguments
    @OptionGroup var lone: MutantArguments
    @OptionGroup var options: RunArguments
    @OptionGroup var testing: TestingArguments
    @OptionGroup var reruns: RerunArguments
    @OptionGroup var reportOptions: ReportArguments
    // A run of a test plan resumes, and reuses an earlier run of a plan, as `run` does. The plan's copy stands for the
    // project: a resume or a reuse compares its files.
    @OptionGroup var resuming: ResumeArguments
    @OptionGroup var reusing: ReuseArguments

    // After the option groups, so it comes last in the help.
    @Option(
        name: .customLong("plan-ignoring"),
        help: ArgumentHelp(
            "Test the plan although files it mutates that match this glob changed since mutate-without-running made "
                + "it; * also matches /. Repeatable.",
            valueName: "glob"
        )
    )
    var planIgnoring: [String] = []

    @Argument(
        help: "The path for the test plan."
    )
    var testPlanURL: URL?

    init() {
        // ArgumentParser sets the properties from the command line.
    }

    /// The options the command line gives the run.
    var runOptions: Run.Options {
        Run.Options(
            skipCoverage: options.skipCoverage,
            skipUpdateCheck: options.skipUpdateCheck,
            configurationURL: options.configurationURL,
            projectFolder: options.projectFolder,
            shard: sharding.chosenShard,
            reportFormat: reportOptions.reportFormat,
            reportURL: reportOptions.reportURL,
            reports: reportOptions.reportRequests,
            verbose: options.verbose,
            quiet: options.quiet,
            testPlanURL: testPlanURL,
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
            keyFlags: KeyFlags(from: [options, testing, reruns]),
            resumeURL: resuming.resume,
            reuseURLs: reusing.reuse,
            // Only one of each pair can be given: `validate()` ties each to its own option.
            resumeIgnoring: resuming.resume == nil ? reusing.reuseIgnoring : resuming.resumeIgnoring,
            forceResume: resuming.resume == nil ? reusing.forceReuse : resuming.forceResume,
            planIgnoring: planIgnoring,
            mutant: lone.mutant
        )
    }

    func run() async throws {
        try await run(with: runOptions)
    }

    /// `--resume` continues a run's own results file and `--reuse` starts a new one, so only one can be given.
    /// `--mutant` tests one of the plan's mutants on its own, which no stopped run of the plan can continue, nor start
    /// from an earlier run's results, and whose survivors make no baseline file, nor do a shard's. A stopped run writes
    /// each report's partial report beside it, which no other report may take.
    func validate() throws {
        if testPlanURL == nil {
            throw MuterError.literal(reason: "Please provide the path to the test plan json.")
        }
        try reportOptions.validateForARun()
        if resuming.resume != nil, !reusing.reuse.isEmpty {
            throw ValidationError("--resume and --reuse can't be given together.")
        }
        if lone.mutant != nil, resuming.resume != nil {
            throw ValidationError("--mutant can't be given with --resume.")
        }
        if lone.mutant != nil, !reusing.reuse.isEmpty {
            throw ValidationError("--mutant can't be given with --reuse.")
        }
        if lone.mutant != nil, sharding.splits {
            throw ValidationError("--mutant can't be given with --shard.")
        }
        let limits: [(option: String, isGiven: Bool)] = [("--mutant", lone.mutant != nil), ("--shard", sharding.splits)]
        if reportOptions.writeBaseline != nil, let limit = limits.first(where: \.isGiven) {
            throw ValidationError(
                "--write-baseline can't be given with \(limit.option): a baseline file holds a whole run's survivors."
            )
        }
    }
}
