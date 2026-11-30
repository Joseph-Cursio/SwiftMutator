/// Why a report has no project coverage: `--skip-coverage` skipped it, as a run of one mutant does, or SwiftMutator
/// failed to gather it. The JSON report and `summary.json` hold it as `"skipped"` or `"failed"`.
enum CoverageNotGathered: String, Codable, Equatable {
    case skipped
    case failed
}

extension MutationTestOutcome {
    /// Why it has no coverage; nil when it has some.
    var coverageNotGathered: CoverageNotGathered? {
        guard coverage == .null else { return nil }
        return coverageSkipped ? .skipped : .failed
    }
}
