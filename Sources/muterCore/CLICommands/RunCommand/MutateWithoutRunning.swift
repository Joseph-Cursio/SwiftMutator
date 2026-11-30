import ArgumentParser

struct MutateWithoutRunning: RunCommand {
    static let configuration = CommandConfiguration(
        commandName: "mutate-without-running",
        abstract: "Mutates the source code and outputs the test plan as JSON."
    )

    // First, as in `run`'s help. The plan records what they chose, and a run that tests the plan records it too.
    @OptionGroup var selection: MutantSelectionArguments
    // As in `run`'s help. The plan holds only the mutants they choose, and records what they chose, which a run that
    // tests the plan records in its results file.
    @OptionGroup var changed: ChangedCodeArguments
    @OptionGroup var sampling: SampleArguments
    @OptionGroup var options: RunArguments
    @OptionGroup var copying: ProjectCopyArguments

    // After the option groups, so it comes last in the help.
    @Flag(
        name: .customLong("discard-fixes"),
        help: "Make the plan again although the last plan's copy holds a fix by hand, which is removed with the copy."
    )
    var discardFixes = false

    init() {
        // ArgumentParser sets the properties from the command line.
    }

    /// The options the command line gives the run. Without `--seed`, a `--sample` gets a seed chosen afresh each time,
    /// so `run()` asks once.
    var runOptions: Run.Options {
        Run.Options(
            skipCoverage: options.skipCoverage,
            skipUpdateCheck: options.skipUpdateCheck,
            configurationURL: options.configurationURL,
            projectFolder: options.projectFolder,
            filesToMutate: selection.filesToMutate,
            exclude: selection.exclude,
            since: changed.since,
            changedLinesOnly: changed.changedLines,
            sample: sampling.chosenSample,
            mutationOperatorsList: selection.mutationOperatorsList,
            operatorsAreNamed: selection.operatorsAreNamed,
            skipOperators: selection.skippedOperators,
            verbose: options.verbose,
            quiet: options.quiet,
            xcodebuild: options.xcodebuild,
            buildTimeout: options.buildTimeout,
            keyFlags: KeyFlags(from: [selection, options, copying]),
            createTestPlan: true,
            discardFixes: discardFixes
        )
    }

    func run() async throws {
        try await run(with: runOptions)
    }

    /// As for `run`: `--since` chooses the files itself, `--changed-lines` narrows its choice, and `--seed` only says
    /// which sample `--sample` takes.
    func validate() throws {
        try changed.validate(filesToMutate: selection.filesToMutate)
        try sampling.validateSeed()
    }
}
