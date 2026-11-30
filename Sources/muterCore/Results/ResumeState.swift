/// What a resumed run carries from its results file to mutation testing, or a run that reuses an earlier run's results
/// (`--reuse`). A resume's `file` stays open and locked until SwiftMutator exits or mutation testing ends it, so no
/// other run writes to the file meanwhile. The steps run one after another, so one step at a time uses `file`:
/// `LoadResumeState` opens it, and mutation testing writes to it only through `TestingSession`, behind its lock, and
/// closes it once the session is over. A reuse reads its file once, and writes a results file of its own: it holds only
/// shared locks on the earlier run's log folders (`reusedFolders`), which it copies kept logs from later.
final class ResumeState: Equatable, @unchecked Sendable { // `file` is used by one step at a time
    /// One of the results files a run starts from: where it is, what it recorded, and the header of its last session.
    struct StartingFile {
        let path: String
        let recorded: RecordedResults
        let lastHeader: ResultsHeader
    }

    /// The results file, found from what `--resume` or `--reuse` named: for a reuse of several shards' files, the one
    /// of the lowest shard.
    let path: String
    /// A resume's file, open to append the session to; nil for a reuse.
    let file: ResultsRecording?
    /// What the file recorded when the run started. For a reuse of several shards' files, every file's sessions and
    /// results as one file's (`RecordedResults.combining(_:)`), whose sessions `origins` says the files of.
    let recorded: RecordedResults
    /// The header of the file's last session, which this run was compared with: for a reuse of several files, the
    /// lowest shard's. Each file's was compared, and is in `files`.
    let lastHeader: ResultsHeader
    /// Every file the run starts from, `path`'s first: one, but for a reuse of several shards' files (`--reuse` given
    /// more than once), each, by its shard's index.
    let files: [StartingFile]
    /// For a reuse of several files, the file and session each of `recorded`'s sessions was; empty for one file, whose
    /// sessions are `recorded`'s own.
    let origins: [Int: RecordedResults.SessionOrigin]
    /// Probed once, before the copy, then written in the session's header: what was checked is what is recorded.
    let provenance: Provenance
    /// The build and toolchain differences `--force-resume` let through, by their names in the header's `provenance`.
    let forced: [String]
    /// A sentence for each change no result depends on.
    let notices: [String]
    /// A reuse's shared locks on the earlier run's log folders, held as long as the state is, so no run prunes them
    /// before their logs are copied; nil for a resume, whose `file` is locked.
    let reusedFolders: ReusedFolders?

    init(
        path: String,
        file: ResultsRecording?,
        recorded: RecordedResults,
        lastHeader: ResultsHeader,
        provenance: Provenance,
        forced: [String],
        notices: [String],
        reusedFolders: ReusedFolders? = nil,
        files: [StartingFile]? = nil,
        origins: [Int: RecordedResults.SessionOrigin] = [:]
    ) {
        self.path = path
        self.file = file
        self.recorded = recorded
        self.lastHeader = lastHeader
        self.files = files ?? [StartingFile(path: path, recorded: recorded, lastHeader: lastHeader)]
        self.origins = origins
        self.provenance = provenance
        self.forced = forced
        self.notices = notices
        self.reusedFolders = reusedFolders
    }

    /// Whether the run reuses the file's results in a results file of its own, rather than resuming the file's run.
    var isReuse: Bool {
        file == nil
    }

    /// For a reuse of several shards' files, the files after `path`, which its session's header names
    /// (`ResultsHeader.alsoReusedFrom`); nil otherwise.
    var alsoReusedFrom: [String]? {
        isReuse && files.count > 1 ? files.dropFirst().map(\.path) : nil
    }

    /// Where a result of `recorded` was tested: the file it is in, the result as that file records it, and the file's
    /// headers, which a reuse copies it by (`MutantResult.reused`).
    struct Origin {
        let path: String
        let result: MutantResult
        let headers: [ResultsHeader]
    }

    /// Where `result`, one of `recorded`'s, was tested.
    func origin(of result: MutantResult) -> Origin {
        guard let origin = origins[result.session], files.indices.contains(origin.file) else {
            return Origin(path: path, result: result, headers: recorded.headers)
        }
        var recordedThere = result
        recordedThere.session = origin.session
        let startingFile = files[origin.file]
        return Origin(path: startingFile.path, result: recordedThere, headers: startingFile.recorded.headers)
    }

    /// The number of the file's last session; a resumed run's is the next.
    var lastSession: Int {
        recorded.headers.map(\.session).max() ?? 0
    }

    /// The same resume, as there is only ever one.
    static func == (lhs: ResumeState, rhs: ResumeState) -> Bool {
        lhs === rhs
    }
}
