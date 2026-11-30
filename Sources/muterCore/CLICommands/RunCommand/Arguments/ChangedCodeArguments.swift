import ArgumentParser

/// `--since` and `--changed-lines`, which choose the mutants of the code a branch changed, for `run` and
/// `mutate-without-running`.
struct ChangedCodeArguments: ParsableArguments {
    @Option(
        name: .customLong("since"),
        help: ArgumentHelp(
            "Only mutate the Swift files changed since the merge base of this git ref and HEAD: committed, "
                + "uncommitted, and new files git doesn't ignore. The excludes and the coverage filter still apply.",
            valueName: "ref"
        )
    )
    var since: String?

    @Flag(
        name: .customLong("changed-lines"),
        help: "With --since, only mutate code on the lines the change added or changed."
    )
    var changedLines = false

    /// `--since` chooses the files itself, so it can't be given with `--files-to-mutate`, and `--changed-lines` narrows
    /// its choice. No ref starts with a dash, and git would read one that did as an option.
    func validate(filesToMutate: [String]) throws {
        if since != nil, !filesToMutate.isEmpty {
            throw ValidationError("--since and --files-to-mutate can't be given together.")
        }
        if since == nil, changedLines {
            throw ValidationError("--changed-lines only applies with --since.")
        }
        if since?.hasPrefix("-") == true {
            throw ValidationError("--since takes a git ref, such as main or origin/main, not an option.")
        }
    }
}
