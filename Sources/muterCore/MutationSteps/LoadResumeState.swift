import Foundation

/// Opens and locks the results file of the stopped run that `--resume` continues, and checks that this run would
/// reproduce its results. It runs before the last run's copy is removed and the project copied, so every refusal comes
/// first, in one message: a run still writing the file, a changed configuration or selection of mutants, a changed
/// SwiftMutator build or toolchain that `--force-resume` didn't let through, an `-o`, a `--report`, a `reports:` entry
/// or a `--write-baseline` that would replace the file, or that the summary the run writes beside it would replace, and
/// changed project files that no `--resume-ignoring` glob matches. The project's files are fingerprinted in the project
/// itself, as there is no copy yet; `FingerprintProjectTree` checks the copy again.
///
/// For `--reuse` it reads the earlier run's results file once, without a lock on it: the new run writes a file of its
/// own, and a run of the same project still writing it holds the project's copy, which `LockMutatedProject` refuses.
/// It holds shared locks on the earlier run's log folders instead (`ReusedFolders`), so no run prunes them before
/// their logs are copied. The same checks apply, with `--force-reuse` for `--force-resume`, except two. Changed files
/// don't refuse a reuse, but decide which results it keeps, once `FingerprintProjectTree` has listed them in the copy.
/// And a reuse writes its summary in its own log folder, where it replaces nothing the run is asked to save.
///
/// A run that tests a test plan resumes with the same plan, which `ResumeCheck` compares by its SHA-256. Its project's
/// files aren't fingerprinted here: its last session recorded the plan's copy as it was tested, which
/// `FingerprintProjectTree` compares once the copy is locked, and `CheckTestPlanSources` has already checked the
/// project's own files against the plan, as it does in every session. It reuses a run of any plan, as one made again
/// since, whose copy `FingerprintProjectTree` compares with this plan's.
struct LoadResumeState: MutationStep {
    @Dependency(\.events)
    private var events: RunEvents
    @Dependency(\.fileManager)
    private var fileManager: FileSystemManager
    @Dependency(\.resultsFiles)
    private var resultsFiles: ResultsFileOpening
    @Dependency(\.provenance)
    private var provenance: ProvenanceProbe
    @Dependency(\.listProjectFiles)
    private var listProjectFiles: ProjectFileListing
    @Dependency(\.process)
    private var process: ProcessFactory

    func run(with state: AnyMutationTestState) async throws -> [MutationTestState.Change] {
        guard let continuedURL = state.runOptions.continuedFrom else { return [] }
        if state.runOptions.isReuse, state.runOptions.reuseURLs.count > 1 {
            let paths = try state.runOptions.reuseURLs.map { try ResultsFile.find(at: $0.path, using: fileManager) }
            let reuse = try await reuse(paths, against: state)
            let reused = [reuse.path] + (reuse.alsoReusedFrom ?? [])
            events.send(.reuseAccepted(reused, ofTestPlan: state.runOptions.isUsingTestPlan))
            return [.resumeStateLoaded(reuse)]
        }
        let path = try ResultsFile.find(at: continuedURL.path, using: fileManager)
        if state.runOptions.isReuse {
            let reuse = try await check(nil, at: path, against: state)
            events.send(.reuseAccepted([path], ofTestPlan: state.runOptions.isUsingTestPlan))
            return [.resumeStateLoaded(reuse)]
        }
        let file: ResultsRecording
        do {
            file = try resultsFiles.openForResume(at: path)
        } catch let ResultsFileError.inUse(_, holder) {
            if let holder {
                throw ResumeRefused(
                    path: path,
                    reasons: [.inUse(holder: holder, lastProcess: nil, lastHost: nil)],
                    beforeTheCopy: true
                )
            }
            // A holder records itself beside the file. Without that record, as from a SwiftMutator older than this
            // one, the last session's writer is all the file shows, and a resume holds the lock long before it writes
            // its session.
            let last = fileManager.contents(atPath: path)
                .flatMap { try? RecordedResults.read($0, path: path) }?
                .headers.last?.provenance
            throw ResumeRefused(
                path: path,
                reasons: [.inUse(holder: nil, lastProcess: last?.processIdentifier, lastHost: last?.host)],
                beforeTheCopy: true
            )
        }
        do {
            let resume = try await check(file, at: path, against: state)
            // The command that continues a run names its merge base, which the run's reports go on calling by its ref.
            if let recorded = resume.lastHeader.since, let selection = state.changeSelection,
               recorded.mergeBase == selection.mergeBase {
                let named = selection.named(recorded.ref, commit: recorded.commit)
                return [.resumeStateLoaded(resume), .changesSelected(named)]
            }
            return [.resumeStateLoaded(resume)]
        } catch {
            // The lock goes with a refusal, or a file that can't be resumed, rather than when SwiftMutator exits.
            file.close()
            throw error
        }
    }

    /// The reuse of the results files at `paths`, shards of one split (`--reuse` given more than once), once they are
    /// checked as `report` checks the shards it merges (`MergedShards.shards(of:)`), so that their results could be a
    /// whole run's, and each is checked against `state`'s run as a reuse of it alone would be. Refused, for the first
    /// file that is, unless this run would reproduce every file's results. Their results are combined as one file's
    /// (`RecordedResults.combining(_:)`), the lowest shard's first, and the lowest shard's file stands for them where
    /// a reuse names one.
    private func reuse(_ paths: [String], against state: AnyMutationTestState) async throws -> ResumeState {
        let read = try paths.map { path in (path: path, recorded: try readForReuse(at: path)) }
        let parts: [MergedShards.Part]
        do {
            parts = try MergedShards.shards(of: read)
            if let testedTwice = MergedShards.results(of: parts).testedTwice {
                throw MergeRefused(reasons: [testedTwice])
            }
        } catch let refused as MergeRefused {
            throw ResumeRefused(
                path: paths[0],
                reasons: refused.reasons.map(ResumeRefusal.notShardsOfOneSplit),
                beforeTheCopy: true,
                isReuse: true,
                otherPaths: Array(paths.dropFirst())
            )
        }
        let current = await provenance(state.muterConfiguration)
        try Task.checkCancellation()
        let (forced, notices) = try Self.check(parts, against: state, provenance: current)
        let combined = RecordedResults.combining(parts.map(\.recorded))
        let reference = parts[0]
        return ResumeState(
            path: reference.path,
            file: nil,
            recorded: combined.recorded,
            lastHeader: reference.header,
            provenance: current,
            forced: forced,
            notices: notices,
            reusedFolders: ReusedFolders(holding: parts.map { part in
                (folders: [part.path.deletingLastPathComponent] + part.recorded.headers.map(\.logDirectory),
                 resultsFile: part.path)
            }),
            files: parts.map { ResumeState.StartingFile(path: $0.path, recorded: $0.recorded, lastHeader: $0.header) },
            origins: combined.origins
        )
    }

    /// What the results file at `path`, which a reuse of several files names, recorded: refused, as a reuse of it
    /// alone would be, when its run stopped before its first mutant.
    private func readForReuse(at path: String) throws -> RecordedResults {
        guard let data = fileManager.contents(atPath: path) else {
            throw ResultsFileError.unreadable(path: path)
        }
        do {
            return try RecordedResults.read(data, path: path)
        } catch let ResultsFileError.stoppedBeforeFirstMutant(_, stopped) {
            throw ResumeRefused(
                path: path, reasons: [.stoppedBeforeFirstMutant(stopped)], beforeTheCopy: true, isReuse: true
            )
        }
    }

    /// Each of `parts`, shards' files, compared with `state`'s run, whose build and toolchain are `provenance`, as a
    /// reuse of it alone would be: refused for the first that can't be reused, and otherwise every difference
    /// `--force-reuse` let through, and every notice, each once.
    private static func check(
        _ parts: [MergedShards.Part],
        against state: AnyMutationTestState,
        provenance: Provenance
    ) throws -> (forced: [String], notices: [String]) {
        var forced: [String] = []
        var notices: [String] = []
        for part in parts {
            let verdict = ResumeCheck.compare(
                part.header,
                with: ResumeCheck.Current(state: state, provenance: provenance),
                forcing: state.runOptions.forceResume,
                for: .reuse,
                longestLimit: longestLimit(of: part.recorded)
            )
            let reasons = verdict.refusals + filesReplacing(part.path, state: state)
            guard reasons.isEmpty else {
                throw ResumeRefused(path: part.path, reasons: reasons, beforeTheCopy: true, isReuse: true)
            }
            forced += verdict.forced.filter { !forced.contains($0) }
            notices += verdict.notices.filter { !notices.contains($0) }
        }
        return (forced, notices)
    }

    /// The resume of the run that `file`, at `path`, recorded, once it is checked against `state`'s run: refused unless
    /// this run would reproduce the recorded results. A reuse has no `file`.
    private func check(
        _ file: ResultsRecording?,
        at path: String,
        against state: AnyMutationTestState
    ) async throws -> ResumeState {
        let options = state.runOptions
        guard let data = fileManager.contents(atPath: path) else {
            throw ResultsFileError.unreadable(path: path)
        }
        // Refuses a file a newer SwiftMutator wrote, and one without a header. One whose run stopped before its first
        // mutant has nothing to resume or reuse, which a refusal says, as it does any other reason.
        let recorded: RecordedResults
        do {
            recorded = try RecordedResults.read(data, path: path)
        } catch let ResultsFileError.stoppedBeforeFirstMutant(_, stopped) {
            throw ResumeRefused(
                path: path, reasons: [.stoppedBeforeFirstMutant(stopped)], beforeTheCopy: true, isReuse: file == nil
            )
        }
        guard let lastHeader = recorded.headers.last else {
            throw ResultsFileError.notAResultsFile(path: path)
        }
        // Asked in the project, where swiftly finds the same `.swift-version` as in the copy.
        let current = await provenance(state.muterConfiguration)
        // Only a resume refuses changed files, so only a resume fingerprints the project here.
        let tree = file == nil ? nil : await projectTree(after: lastHeader, state: state)
        // A probe or a git that stopping the run killed would read as a changed toolchain, or as removed files.
        try Task.checkCancellation()

        let verdict = ResumeCheck.compare(
            lastHeader,
            with: ResumeCheck.Current(state: state, provenance: current),
            forcing: options.forceResume,
            for: file == nil ? .reuse : .resume,
            longestLimit: Self.longestLimit(of: recorded)
        )
        var reasons = verdict.refusals + Self.filesReplacing(path, state: state)
        if let recordedTree = lastHeader.project, let tree {
            let unwaived = tree.changes(since: recordedTree).partition(by: options.resumeIgnoring).unwaived
            if !unwaived.isEmpty {
                reasons.append(.filesChanged(unwaived))
            }
        }
        guard reasons.isEmpty else {
            throw ResumeRefused(path: path, reasons: reasons, beforeTheCopy: true, isReuse: file == nil)
        }
        return ResumeState(
            path: path,
            file: file,
            recorded: recorded,
            lastHeader: lastHeader,
            provenance: current,
            forced: verdict.forced,
            notices: verdict.notices,
            reusedFolders: file == nil
                ? ReusedFolders(
                    holding: [path.deletingLastPathComponent] + recorded.headers.map(\.logDirectory),
                    resultsFile: path
                )
                : nil
        )
    }

    /// The project's files as a resume of the run whose last header is `lastHeader` compares them, fingerprinted in the
    /// project itself. Neither a run of a test plan nor one that resumes a run of a plan does: a plan run's header
    /// records its copy, not the project, and a run that resumes another kind of run is refused for that alone
    /// (`ResumeRefusal.testPlanRun`).
    private func projectTree(after lastHeader: ResultsHeader, state: AnyMutationTestState) async -> ProjectTree? {
        guard !state.runOptions.isUsingTestPlan, !lastHeader.usingTestPlan else { return nil }
        return await ProjectTree.fingerprint(
            listingIn: state.projectDirectoryURL,
            hashingIn: state.projectDirectoryURL,
            excluding: ProjectTree.excludedPaths(of: state, under: state.projectDirectoryURL)
                + (lastHeader.project?.excluded ?? []),
            packagesInUse: SwiftPackageSources.localPackagesInUse(
                buildingIn: state.projectDirectoryURL,
                testedBy: state.muterConfiguration,
                process: process
            ),
            list: listProjectFiles,
            testedBy: state.muterConfiguration
        )
    }

    /// Why this run would replace the results file at `path` it continues: its `-o` report, a report it is asked for,
    /// or the baseline file it writes. For a resume, also why its summary would replace one of those.
    private static func filesReplacing(_ path: String, state: AnyMutationTestState) -> [ResumeRefusal] {
        let options = state.runOptions
        var reasons: [ResumeRefusal] = []
        if let reportPath = options.reportOptions.path, ResultsFile.isSameFile(reportPath, path) {
            reasons.append(.reportWouldReplaceTheResultsFile(reportPath))
        }
        for request in state.muterConfiguration.reportRequests(in: state.projectDirectoryURL)
            where ResultsFile.isSameFile(request.path, path) {
            reasons.append(.otherReportWouldReplaceTheResultsFile(request, isTheFlags: options.reports != nil))
        }
        if let baselinePath = options.writeBaseline, ResultsFile.isSameFile(URL.expandingTilde(baselinePath), path) {
            reasons.append(.baselineFileWouldReplaceTheResultsFile(baselinePath))
        }
        // A reuse writes its summary in its own log folder, not beside the earlier run's results file.
        return options.isReuse ? reasons : reasons + filesTheSummaryWouldReplace(besideResultsFile: path, state: state)
    }

    /// Why this run's summary, which it writes beside the results file at `path` it resumes once everything else is
    /// saved, would replace what it is asked to save: its `-o` report, a report it is asked for, or the baseline file.
    /// Each would be lost, though the run says it was saved.
    ///
    /// They are compared by where saving puts them (`SavedPlace`), not by what a link there leads to, as neither
    /// saving a report nor writing the summary follows a link at its own path. A hard link to the last session's
    /// summary is refused too, as `report` refuses two for its own files, though saving would part them.
    private static func filesTheSummaryWouldReplace(
        besideResultsFile path: String,
        state: AnyMutationTestState
    ) -> [ResumeRefusal] {
        guard let summaryPath = RunSummary.path(besideResultsFile: path, loggingDirectory: state.loggingDirectory)
        else { return [] }
        let options = state.runOptions
        var outputs: [(output: ResumeRefusal.Output, path: String)] = []
        if let reportPath = options.reportOptions.path {
            outputs.append((.report(reportPath), reportPath))
        }
        for request in state.muterConfiguration.reportRequests(in: state.projectDirectoryURL) {
            outputs.append((.otherReport(request, isTheFlags: options.reports != nil), request.path))
        }
        if let baselinePath = options.writeBaseline {
            outputs.append((.baselineFile(baselinePath), URL.expandingTilde(baselinePath)))
        }
        return outputs.filter { SavedPlace.isOne($0.path, summaryPath) }.map { .summaryWouldReplace($0.output) }
    }

    /// The longest time limit any of `recorded`'s results was tested under: the longest of its sessions that tested
    /// any. A session that tested none, as with nothing left to test or none that compiled, can have a limit no result
    /// ran under; with no other, any limit holds. nil when that isn't known: no session that tested any recorded one,
    /// or a result was kept by `--reuse`, which doesn't record the earlier run's.
    static func longestLimit(of recorded: RecordedResults) -> Double? {
        guard !recorded.latest.values.contains(where: { $0.reusedFrom != nil }) else { return nil }
        let tested = recorded.headers.filter { $0.workers > 0 }
        guard !tested.isEmpty || recorded.latest.isEmpty else { return 0 }
        return (tested.isEmpty ? recorded.headers : tested).compactMap(\.timeoutSeconds).max()
    }
}
