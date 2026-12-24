import Gherkin
@testable import muterCore

/// Why a run ended before it finished, in a scenario's words, and the error it then ends with. The errors are made
/// here, with details no scenario reads, so that a scenario can say what each exits with. Those that
/// `ScriptedTestRuns` can bring about have scenarios of their own too.
enum RunEnding: String, CaseIterable {
    case nothingChanged = "the --since change has nothing to mutate"
    case emptyShard = "the --shard holds no mutant"
    case baseline = "the baseline failed"
    case workerBaseline = "a worker's baseline failed"
    case buildForTesting = "xcodebuild's build for testing failed"
    case buildTimeout = "buildTimeout was reached"
    case buildErrors = "5 build errors came in a row"
    case noCodeShown = "no run showed whether code ran"
    case mutantNotOn = "a mutant couldn't be switched on"
    case controlRunNotOff = "a control run couldn't switch mutants off"
    case simulatorGone = "a worker's simulator is gone"
    case resumeRefused = "--resume was refused"
    case reuseRefused = "--reuse was refused"
    case copyInUse = "another run is using the project's copy"
    case resultsFileInUse = "another run is using the results file"
    case planRefused = "the test plan was refused"
    case planFixedByHand = "the test plan's copy was fixed by hand"
    case baselineFileRefused = "the baseline file was refused"
    case configuration = "the configuration can't be read"
    case nothingToMutate = "the project has nothing to mutate"
    case noSuchMutant = "--mutant names no mutant"
    case unknownCommit = "git doesn't know the --since commit"

    init(_ words: String) throws {
        guard let ending = Self(rawValue: words) else {
            let known = Self.allCases.map(\.rawValue).joined(separator: "; ")
            throw StepFailure("No run ends because \(words). The reasons a scenario can give are: \(known).")
        }
        self = ending
    }

    /// The error of a run that ended for this reason.
    var error: Error {
        if let abort { return MuterError.mutationTestingAborted(reason: abort) }
        return refusal ?? otherError
    }

    /// The reason mutation testing gives for stopping, if it had started.
    private var abort: MutationTestingAbortReason? {
        switch self {
        case .baseline: .baselineTestFailed(log: "", mutatedFilePaths: [])
        case .workerBaseline: .workerBaselineTestFailed(worker: 2, directory: "", log: "")
        case .buildForTesting: .buildForTestingFailed(description: "", log: nil)
        case .buildTimeout: .buildTimeoutReached(step: .baseline, seconds: 600, output: "", log: nil)
        case .buildErrors: .tooManyBuildErrors
        case .noCodeShown: .noMutantCodeShownRunning(runs: 5)
        case .mutantNotOn: .mutantNotSwitchedOn(id: "", description: "")
        case .controlRunNotOff: .controlRunNotSwitchedOff(number: 1, description: "")
        case .simulatorGone: .simulatorUnavailable(worker: 1, line: "", log: nil)
        default: nil
        }
    }

    /// Which reason mutation testing gives for stopping; nil for an ending that isn't one.
    var kind: MutationTestingAbortReason.Kind? { abort?.kind }

    /// The error of a run refused before it tested anything.
    private var refusal: Error? {
        let changed = ResumeRefusal.filesChanged([ProjectTree.FileChange(path: "File.swift", kind: .changed)])
        let inUse = ResumeRefusal.inUse(holder: nil, lastProcess: 1, lastHost: "")
        return switch self {
        case .resumeRefused: ResumeRefused(path: "", reasons: [changed], beforeTheCopy: true)
        case .reuseRefused: ResumeRefused(path: "", reasons: [changed], beforeTheCopy: true, isReuse: true)
        case .resultsFileInUse: ResumeRefused(path: "", reasons: [inUse], beforeTheCopy: true)
        case .copyInUse: MutatedProjectLockError.inUse(mutatedProject: "", process: 1)
        case .planRefused: TestPlanRefused(path: "", reason: .copyMissing(path: ""))
        case .planFixedByHand: PlanCopyFixedByHand(copy: "", files: ["File.swift"])
        case .baselineFileRefused: BaselineRefused(path: "", reasons: [BaselineRefused.noFile])
        default: nil
        }
    }

    private var otherError: Error {
        switch self {
        case .nothingChanged: NothingToMutate(reason: .noSwiftFileChanged, selection: Self.change)
        case .emptyShard: EmptyShard(shard: Shard(index: 3, count: 4), mutantsInAllShards: 2)
        case .nothingToMutate: MuterError.noSourceFilesDiscovered
        case .noSuchMutant: MutantRefused(reference: Self.mutant, reason: .notFound(nearby: [], files: 0))
        case .unknownCommit: ChangeSelectionError.unknownRef("main")
        default: MuterError.configurationParsingError(reason: "")
        }
    }

    private static let mutant = MutantReference(path: "File.swift", line: 1)

    private static let change = ChangeSelection(
        ref: "main",
        commit: "",
        mergeBase: "",
        changedLines: false,
        files: []
    )
}
