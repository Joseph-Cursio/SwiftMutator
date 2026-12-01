import ArgumentParser
import Foundation

/// How a new run starts from an earlier run's results file: `run` from a run's, `run-without-mutating` from a run of a
/// test plan's. `--reuse-ignoring` and `--force-reuse` only say what a reuse may reuse.
struct ReuseArguments: ParsableArguments {
    @Option(
        name: .customLong("reuse"),
        help: ArgumentHelp(
            "Start a new run from an earlier run's results file, or the log folder of any of its sessions, "
                + "finished or not. Only mutants without a result that still holds are tested, and the new run "
                + "writes a results file of its own. Repeat it to start from several shards' files of one split.",
            valueName: "results"
        )
    )
    var reuse: [URL] = []

    @Option(
        name: .customLong("reuse-ignoring"),
        help: ArgumentHelp(
            "With --reuse, reuse results although project files matching this glob changed, or with a test plan "
                + "the files of its copy; * also matches /. Test files are never waived. Repeatable.",
            valueName: "glob"
        )
    )
    var reuseIgnoring: [String] = []

    @Flag(
        name: .customLong("force-reuse"),
        help: "With --reuse, reuse results although SwiftMutator, the toolchain or the SDK changed."
    )
    var forceReuse = false

    func validate() throws {
        guard reuse.isEmpty else { return }
        if !reuseIgnoring.isEmpty {
            throw ValidationError("--reuse-ignoring only applies with --reuse.")
        }
        if forceReuse {
            throw ValidationError("--force-reuse only applies with --reuse.")
        }
    }
}
