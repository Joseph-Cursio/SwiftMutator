import ArgumentParser

/// `--sample` and `--seed`, which choose a sample of the mutants discovered, for `run` and `mutate-without-running`.
struct SampleArguments: ParsableArguments {
    @Option(
        name: .customLong("sample"),
        help: ArgumentHelp(
            "Only test a sample of about N of the mutants discovered, as for a trend between whole runs. "
                + "The reports give how far the score may be from a whole run's.",
            valueName: "N"
        ),
        transform: { text in
            guard text.allSatisfy({ ("0"..."9").contains($0) }), let size = Int(text), size >= 1 else {
                throw ValidationError("give a whole number of mutants, 1 or more, such as 500.")
            }
            return size
        }
    )
    var sample: Int?

    @Option(
        name: .customLong("seed"),
        help: ArgumentHelp(
            "With --sample, the seed that chooses the sample: the same seed chooses the same mutants anywhere. "
                + "Without it, SwiftMutator chooses one and says which.",
            valueName: "S"
        ),
        transform: { text in
            guard text.allSatisfy({ ("0"..."9").contains($0) }), let parsedSeed = UInt64(text) else {
                throw ValidationError("give a whole number, 0 or more, such as 1234.")
            }
            return parsedSeed
        }
    )
    var seed: UInt64?

    /// The sample asked for. Without `--seed`, it gets a seed chosen afresh each time it is read, so a command reads it
    /// once.
    var chosenSample: Sample? {
        sample.map { Sample(size: $0, seed: seed ?? Sample.chooseSeed(), seedIsChosen: seed == nil) }
    }

    /// `--seed` only says which sample `--sample` takes.
    func validateSeed() throws {
        if seed != nil, sample == nil {
            throw ValidationError("--seed only applies with --sample.")
        }
    }
}
