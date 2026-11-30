import ArgumentParser

/// `--shard`, which tests one shard of the mutants, for `run` and `run-without-mutating`.
struct ShardArguments: ParsableArguments {
    @Option(
        name: .customLong("shard"),
        help: ArgumentHelp(
            "Only test shard k of n, such as 1/2: n runs, on as many machines, test each mutant once between them. "
                + "A mutant's shard follows from where it is. swift-mutator report merges their results files.",
            valueName: "k/n"
        ),
        transform: { text in
            guard let parsedShard = Shard(text) else {
                throw ValidationError(
                    "give two whole numbers k/n with 1 ≤ k ≤ n ≤ \(Shard.largestCount), such as 1/2."
                )
            }
            return parsedShard
        }
    )
    var shard: Shard?

    /// The shard to test; nil for the whole run, which 1/1 is too.
    var chosenShard: Shard? {
        shard?.count == 1 ? nil : shard
    }

    /// Whether a shard that isn't the whole run was given.
    var splits: Bool {
        chosenShard != nil
    }
}
