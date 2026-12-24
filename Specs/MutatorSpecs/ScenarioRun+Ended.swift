import ArgumentParser
import Gherkin
@testable import muterCore

extension ScenarioRun {
    /// What the run did and said.
    struct Ended {
        /// What it tested, before it stopped if it did; nil for one that stopped before its first mutant.
        let outcome: MutationTestOutcome?
        /// The error that stopped it, nil for a run that finished.
        let error: Error?
        /// The test runs it asked for; nil when nothing was run, and only the error is known.
        let tests: ScriptedTestRuns.Record?
        /// Every line it printed, without colour codes.
        let printed: [String]

        /// The status `run` exits with after it, as a shell shows it, which is its lowest 8 bits: -1 is 255. None of
        /// these runs has a check that can fail.
        var exitStatus: Int {
            let result: Result<RunChecks, Error> = error.map { .failure($0) } ?? .success(RunChecks())
            let status = Interruptions.Ended(result: result, signal: nil).exitStatus
            return Int(UInt8(truncatingIfNeeded: status?.rawValue ?? 0))
        }

        /// `Then the run was stopped because {string}`.
        func expectStop(because ending: RunEnding) throws {
            guard case let MuterError.mutationTestingAborted(reason)? = error else {
                throw StepFailure("Nothing stopped the run.")
            }
            try expect(
                reason.kind == ending.kind,
                "The run wasn't stopped because \(ending.rawValue): its reason is \(reason.kind)."
            )
        }
    }
}
