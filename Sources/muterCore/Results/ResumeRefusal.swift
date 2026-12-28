/// One reason a run can't be resumed, and what would let it be.
enum ResumeRefusal: Equatable, CustomStringConvertible {
    /// Another process holds the results file's lock: `holder`, if its record shows which. Without a record, the
    /// file's last session's process and host, if it has one, which may not be the holder.
    case inUse(holder: ResultsFileError.Holder?, lastProcess: Int32?, lastHost: String?)
    /// A configuration key that some outcome depends on.
    case configurationChanged(ResumeCheck.Difference)
    /// Either session worked out its configuration, as it found no configuration file, which explains a
    /// `configurationChanged` it comes after: the recorded one if `then`, this run if `now`.
    case configurationWorkedOut(then: Bool, now: Bool)
    /// A new time limit, where the file doesn't record the limit each of its results was tested under, so none is
    /// known to be long enough: one that `--reuse` kept was tested under the earlier run's.
    case timeLimitUnknown(ResumeCheck.Difference)
    /// The run stopped before its first mutant, as the file's record says, so it has no result to resume or reuse.
    case stoppedBeforeFirstMutant(ResultsStopped)
    /// `operators`, `filesToMutate`, `skipCoverage` or what `--since` chose: which mutants are tested.
    case selectionChanged(ResumeCheck.Difference)
    /// What identifies the SwiftMutator build, the toolchain or the SDK, which `--force-resume` lets through.
    case needsForce(ResumeCheck.Difference)
    /// Project files that changed, and that no `--resume-ignoring` glob matches.
    case filesChanged([ProjectTree.FileChange])
    /// Files of the test plan's copy, at `copy`, that changed since the last session tested it, and that no
    /// `--resume-ignoring` glob matches.
    case copyChanged([ProjectTree.FileChange], copy: String)
    /// One of the two runs tested a test plan and the other didn't: the recorded one if `recordedUsedOne`.
    case testPlanRun(recordedUsedOne: Bool)
    /// The test plan's SHA-256, `testPlan.sha256`, differs from the one the last session tested.
    case testPlanChanged(ResumeCheck.Difference)
    /// The last session tested a test plan, and was written by a SwiftMutator that didn't record which.
    case testPlanNotRecorded
    /// The last session was written by a SwiftMutator from before `--resume`, which recorded no project files.
    case noProjectTree
    /// `-o` names the results file itself.
    case reportWouldReplaceTheResultsFile(String)
    /// One of the other reports names the results file itself: `--report`'s if `isTheFlags`, and else the
    /// configuration's `reports:`.
    case otherReportWouldReplaceTheResultsFile(ReportRequest, isTheFlags: Bool)
    /// `--write-baseline` names the results file itself, which saving the baseline file at the end would replace.
    case baselineFileWouldReplaceTheResultsFile(String)
    /// An output names the `summary.json` this run writes beside the results file at its end, once the output is
    /// saved, which would replace it.
    case summaryWouldReplace(Output)
    /// Only for `--reuse` given more than once: the files aren't shards of one split that a whole run's results could
    /// be, for the reason a merge of them would give (`MergedShards.shards(of:)`).
    indirect case notShardsOfOneSplit(MergeRefusal)

    /// A file the run is asked to save, by what asks for it.
    enum Output: Equatable {
        /// `-o`'s report, at this path.
        case report(String)
        /// One of the other reports: `--report`'s if `isTheFlags`, and else the configuration's `reports:`.
        case otherReport(ReportRequest, isTheFlags: Bool)
        /// `--write-baseline`'s file, at this path.
        case baselineFile(String)
    }

    /// How many changed files are named, each with a `--resume-ignoring` flag; the rest are counted.
    static let changedFilesNamed = 10

    var description: String {
        describe(reusing: false)
    }

    /// The reason, naming `--reuse`'s flags if `reusing`, and `--resume`'s otherwise.
    func describe(reusing: Bool) -> String {
        switch self {
        case .stoppedBeforeFirstMutant, .inUse:
            runDescription(reusing: reusing)

        case .configurationChanged, .configurationWorkedOut, .timeLimitUnknown, .selectionChanged, .needsForce:
            changeDescription(reusing: reusing)

        case .filesChanged, .copyChanged, .testPlanRun, .testPlanChanged, .testPlanNotRecorded, .noProjectTree:
            projectDescription(reusing: reusing)

        case .reportWouldReplaceTheResultsFile, .otherReportWouldReplaceTheResultsFile,
             .baselineFileWouldReplaceTheResultsFile, .summaryWouldReplace:
            replacementDescription

        case let .notShardsOfOneSplit(refusal):
            "\(refusal) Several --reuse files must each be a shard of one split, as for report."
        }
    }

    /// "file of the test plan's copy, …,", or "files …", for those at `paths`, some of which may be built from outside
    /// `copy`, as a local package's are.
    static func fileOfTheCopy(at copy: String, one: Bool, among paths: [String]) -> String {
        "file\(one ? "" : "s") of the test plan's copy, \(copy),"
            + (paths.contains(where: OutsidePackageTests.isOutside) ? " or built from outside it," : "")
    }

    /// `describe(reusing:)` for a run that stopped before its first mutant, or whose file another run holds.
    private func runDescription(reusing: Bool) -> String {
        switch self {
        case let .stoppedBeforeFirstMutant(stopped):
            let next = stopped.resuming.map { "--resume \(Logger.shellQuoted($0)), the run it was resuming" }
                ?? (reusing ? "start a run without --reuse" : "start a new run, without --resume")
            return (["its run \(stopped.stoppedClause)."] + stopped.detailLines + ["Fix that, then \(next)."])
                .joined(separator: "\n")

        case let .inUse(.running(holder), _, _):
            return "another SwiftMutator run, \(holder), holds its lock. Wait for that run to end, or stop it, then "
                + "resume again."

        case let .inUse(.unchecked(holder), _, _):
            return "another SwiftMutator run holds its lock: by its record, \(holder), which this host can't check."

        case let .inUse(nil, process, host):
            var writer = process.map { " by process \($0)" } ?? ""
            if let host, !host.isEmpty {
                writer += " on \(host)"
            }
            guard !writer.isEmpty else { return "another SwiftMutator run holds its lock." }
            return "another SwiftMutator run holds its lock, and doesn't say which. The file's last session was "
                + "written\(writer), but that run may not be the one: a resume holds the lock before it writes a "
                + "session of its own."

        default:
            preconditionFailure("\(self) is neither a stopped run nor a file in use")
        }
    }

    /// `describe(reusing:)` for a change to the configuration, the selection, or the build and toolchain.
    private func changeDescription(reusing: Bool) -> String {
        switch self {
        case let .configurationChanged(difference) where difference.name == ResumeCheck.timeLimitKey:
            return "\(difference.name) \(difference.change(absent: "not set")). A time limit shorter than a "
                + "session's, or none, needs a new run: one at least as long as every session's only tests timeouts "
                + "again."

        case let .configurationChanged(difference):
            return "\(difference.name) \(difference.change(absent: "not set")). "
                + "A configuration change needs a new run."

        case let .configurationWorkedOut(then, now):
            // The change can be the project's, the file's, or this run's options', which override either.
            let file = MuterConfiguration.fileNameWithExtension
            let verb = reusing ? "reuse" : "resume"
            switch (then, now) {
            case (true, true):
                return "Both runs worked out their configuration, as there was no \(file), so the project or this "
                    + "run's options gave a different one. Run with the last session's options, or have "
                    + "`swift-mutator init`, with the run's `--project-folder` if it has one, write this run's "
                    + "configuration to a file and set it back to the last session's, to \(verb)."

            case (true, false):
                return "The last session worked out its configuration, as there was no \(file), and this run reads "
                    + "\(file). Set the file, and this run's options, to the last session's to \(verb)."

            default:
                return "The last session read \(file), and this run works out its configuration, as there is none. "
                    + "Put the file back, and run with the last session's options, to \(verb)."
            }

        case let .timeLimitUnknown(difference):
            return "\(difference.name) \(difference.change(absent: "not set")). The file doesn't record the time "
                + "limit every result was tested under, as for one --reuse kept, so a new limit needs a new run."

        case let .selectionChanged(difference):
            return "\(difference.name) \(difference.change(absent: "not set")). "
                + "A change to which mutants are tested needs a new run."

        case let .needsForce(difference):
            let subject = "\(ResumeCheck.subject(of: difference.name)) (\(difference.name))"
            let change = difference.was == nil && difference.isNow == nil
                ? "is unknown, so it may have changed"
                : difference.change(absent: "unknown")
            return "\(subject) \(change). \(reusing ? "--force-reuse" : "--force-resume") reuses the results anyway."

        default:
            preconditionFailure("\(self) is no change to the configuration, the selection or the build")
        }
    }

    /// `describe(reusing:)` for changed files, or a test plan that doesn't match, or a session without a project tree.
    private func projectDescription(reusing: Bool) -> String {
        switch self {
        case let .filesChanged(changes):
            return Self.describe(changes, of: ("project file", "project files"), changedSince: "the run stopped")

        case let .copyChanged(changes, copy):
            let onlyInTheCopy = !changes.contains { OutsidePackageTests.isOutside($0.path) }
            return Self.describe(
                changes,
                of: (
                    Self.fileOfTheCopy(at: copy, one: true, among: changes.map(\.path)),
                    Self.fileOfTheCopy(at: copy, one: false, among: changes.map(\.path))
                ),
                changedSince: "the run's last session" + (onlyInTheCopy ? ", as a fix by hand would" : "")
            )

        case .testPlanRun(recordedUsedOne: true):
            guard reusing else {
                return "The file's run tested a test plan, so only `swift-mutator run-without-mutating` with that plan "
                    + "and --resume can continue it."
            }
            return "The file's run tested a test plan, whose copy its results were tested in, so `swift-mutator run` "
                + "can't reuse them: `swift-mutator run-without-mutating` with a plan and --reuse can."

        case .testPlanRun(recordedUsedOne: false):
            guard reusing else {
                return "The file's run didn't test a test plan, so `swift-mutator run-without-mutating` can't continue "
                    + "it: `swift-mutator run` with --resume can."
            }
            return "The file's run didn't test a test plan, so `swift-mutator run-without-mutating` can't reuse its "
                + "results, which weren't tested in a plan's copy: `swift-mutator run` with --reuse can."

        case let .testPlanChanged(difference):
            return "\(difference.name) \(difference.change(absent: "unknown")): the test plan was made again or "
                + "edited, so its mutants may not be the ones the results are for. A new run is needed: "
                + "`swift-mutator run-without-mutating` without --resume."

        case .testPlanNotRecorded:
            return "The file's last session tested a test plan with a SwiftMutator that recorded nothing to check it "
                + "by. A new run is needed: `swift-mutator run-without-mutating` without "
                + (reusing ? "--reuse." : "--resume.")

        case .noProjectTree:
            return "The file's last session recorded no project files, as SwiftMutator didn't before --resume, "
                + "so nothing shows that they haven't changed. A new run is needed."

        default:
            preconditionFailure("\(self) is no change to the project or its test plan")
        }
    }

    /// `describe(reusing:)` for a report or a baseline file that would replace the results file, or that the run's
    /// summary would replace.
    private var replacementDescription: String {
        switch self {
        case let .reportWouldReplaceTheResultsFile(path):
            return "-o \(Logger.shellQuoted(path)) is the results file itself, which the report would replace. "
                + "Write the report to another file."

        case let .otherReportWouldReplaceTheResultsFile(request, isTheFlags):
            let named = isTheFlags
                ? "--report \(Logger.shellQuoted(request.description)) is"
                : "reports: names \(Logger.shellQuoted(request.description)),"
            return "\(named) the results file itself, which the report would replace. Save that report to another file."

        case let .baselineFileWouldReplaceTheResultsFile(path):
            return "--write-baseline \(Logger.shellQuoted(path)) is the results file itself, which the baseline file "
                + "would replace. Save the baseline file to another file."

        case let .summaryWouldReplace(.report(path)):
            return "-o \(Logger.shellQuoted(path)) is where the run writes its summary, which would replace the "
                + "report. Write the report to another file."

        case let .summaryWouldReplace(.otherReport(request, isTheFlags)):
            let named = isTheFlags
                ? "--report \(Logger.shellQuoted(request.description)) is"
                : "reports: names \(Logger.shellQuoted(request.description)),"
            return "\(named) where the run writes its summary, which would replace the report. Save that report to "
                + "another file."

        case let .summaryWouldReplace(.baselineFile(path)):
            return "--write-baseline \(Logger.shellQuoted(path)) is where the run writes its summary, which would "
                + "replace the baseline file. Save the baseline file to another file."

        default:
            preconditionFailure("\(self) would replace no file")
        }
    }

    /// A `--resume-ignoring` glob that matches `path` alone, as `partition(by:)` reads globs: `*`, `?`, `[` and `\`
    /// escaped with a backslash. Each is looked for among the scalars, as `fnmatch` reads it by itself, though Swift
    /// takes it and a combining accent after it as one character.
    static func glob(matching path: String) -> String {
        var glob = String.UnicodeScalarView()
        for scalar in path.unicodeScalars {
            if "*?[\\".unicodeScalars.contains(scalar) {
                glob.append("\\")
            }
            glob.append(scalar)
        }
        return String(glob)
    }

    /// The changed files, up to `changedFilesNamed` of them by name, and the flags that would let those through,
    /// ready to paste. `noun` names one of them, and several, such as "project file" and "project files", and `since`
    /// says when they changed.
    private static func describe(
        _ changes: [ProjectTree.FileChange],
        of noun: (one: String, many: String),
        changedSince since: String
    ) -> String {
        let named = changes.prefix(changedFilesNamed)
        let others = changes.count - named.count
        let one = changes.count == 1
        let files = named.map { "\($0.path) (\($0.kind.rawValue))" }.joined(separator: ", ")
            + (others > 0 ? ", and \(others) more" : "")
        let flags = named.map { "--resume-ignoring " + Logger.shellQuoted(glob(matching: $0.path)) }
            .joined(separator: " ")
            + (others > 0 ? ", plus globs for the other \(others)" : "")
        // A file outside has no mutants there, though a test plan's copy may have some in its own.
        let mayHaveMutants = changes.contains { !OutsidePackageTests.isOutside($0.path) }
        return ([
            "\(changes.count) \(one ? noun.one : noun.many) changed since \(since): \(files).",
            "If \(one ? "it" : "they") can't change any test's result: \(flags)",
        ] + (mayHaveMutants ? ["Mutants in a changed source file are tested again either way."] : []))
            .joined(separator: "\n")
    }
}
