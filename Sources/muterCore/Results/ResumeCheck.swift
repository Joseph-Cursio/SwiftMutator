import Foundation

/// How the last session a results file recorded differs from the run that would resume it: what refuses the resume,
/// what only `--force-resume` lets through, and what changed that no result depends on. The project's files are
/// compared apart, by `ProjectTree.changes(since:)`, and coverage once it is gathered, by `coverageChange`.
enum ResumeCheck {
    /// Configuration keys no recorded outcome depends on: a change is only said, though some choose which kills a later
    /// session tests again alone (`keysThatChooseKillsToTestAgain`). Where one worker tests, on the destination or
    /// on a simulator of its own (`oneWorkerSimulator`), can change a kill's kind, but not whether it is killed.
    /// `failUnder` judges the score once the run finishes, never a result, as `baseline`, `maxNewSurvivors`,
    /// `maxScoreDrop` and `maxDoubtfulKills` judge the survivors, the score and the kills; `propertyTests` only splits
    /// the kills the reports count, which `propertyTestFilter`'s runs only settle. `propertySurvivorReruns` and its
    /// limit only test survivors again, which never changes their result. `reports` only says which reports are saved.
    /// `keepSwiftLintPhases` only says whether the copy's builds lint code whose every rule is turned off.
    /// The keys that choose the operators, which `selectionDifferences` compares, however they were chosen. So a change
    /// of these keys that chooses the same operators is no difference, and one that doesn't is said once.
    static let keysComparedByTheirSelection: Set = [
        MuterConfiguration.CodingKeys.operators.stringValue,
        MuterConfiguration.CodingKeys.skipOperators.stringValue,
    ]

    /// Those of `keysThatDontAffectOutcomes` that change no result recorded, but do choose which kills are tested again
    /// alone, so can change what a later session makes of a kill.
    static let keysThatChooseKillsToTestAgain: Set = [
        MuterConfiguration.CodingKeys.suspectTestFilePercent.stringValue,
        MuterConfiguration.CodingKeys.suspectTestMinimumFiles.stringValue,
        MuterConfiguration.CodingKeys.controlRunEvery.stringValue,
        MuterConfiguration.CodingKeys.suspectKillReruns.stringValue,
    ]

    static let keysThatDontAffectOutcomes: Set = [
        MuterConfiguration.CodingKeys.mutationTestWorkers.stringValue,
        MuterConfiguration.CodingKeys.workersShareBuild.stringValue,
        MuterConfiguration.CodingKeys.stopAtFirstFailure.stringValue,
        MuterConfiguration.CodingKeys.buildTimeout.stringValue,
        MuterConfiguration.CodingKeys.oneWorkerSimulator.stringValue,
        MuterConfiguration.CodingKeys.suspectTestFilePercent.stringValue,
        MuterConfiguration.CodingKeys.suspectTestMinimumFiles.stringValue,
        MuterConfiguration.CodingKeys.controlRunEvery.stringValue,
        MuterConfiguration.CodingKeys.suspectKillReruns.stringValue,
        MuterConfiguration.CodingKeys.keepAllLogs.stringValue,
        MuterConfiguration.CodingKeys.keepLogFolders.stringValue,
        MuterConfiguration.CodingKeys.keepSwiftLintPhases.stringValue,
        MuterConfiguration.CodingKeys.failUnder.stringValue,
        MuterConfiguration.CodingKeys.baseline.stringValue,
        MuterConfiguration.CodingKeys.maxNewSurvivors.stringValue,
        MuterConfiguration.CodingKeys.maxScoreDrop.stringValue,
        MuterConfiguration.CodingKeys.maxDoubtfulKills.stringValue,
        MuterConfiguration.CodingKeys.propertyTests.stringValue,
        MuterConfiguration.CodingKeys.propertyTestFilter.stringValue,
        MuterConfiguration.CodingKeys.propertySurvivorReruns.stringValue,
        MuterConfiguration.CodingKeys.propertySurvivorRerunLimit.stringValue,
        MuterConfiguration.CodingKeys.reports.stringValue,
    ]

    /// The key of a mutant's time limit, `mutationTestTimeout`, which a resume or a reuse lets lengthen
    /// (`isALongerTimeLimit`).
    static let timeLimitKey = MuterConfiguration.CodingKeys.testSuiteTimeout.stringValue

    /// What the resuming run would record in its header, of what a resume compares.
    struct Current: Equatable {
        /// As loaded, as a header records it.
        let configuration: MuterConfiguration
        /// By name.
        let operators: [String]
        let filesToMutate: [String]
        let skipCoverage: Bool
        let usingTestPlan: Bool
        let provenance: Provenance
        /// The SHA-256 of the test plan's file, as read; nil without a plan, or for a header that didn't record it.
        var testPlanSHA256: String?
        /// What `--since` chose; nil without it.
        var since: ChangeSelection?
        /// `--shard`; nil without it.
        var shard: Shard?
        /// `--sample` and its seed; nil without it.
        var sample: Sample?
        /// The key of the mutant `--mutant` chose, as its description; nil without it, and until it is chosen.
        var mutant: String?
        /// The project's folder, which the configuration's paths into the project are compared under
        /// (`ProjectMove`); nil compares them as they are.
        var projectPath: String?
    }

    /// A value the recorded session had and this run has, each as sorted-keys JSON. nil is a configuration key that
    /// isn't set, or a build or toolchain identity that couldn't be read. `name` is the value's key in the header.
    struct Difference: Equatable {
        let name: String
        let was: String?
        let isNow: String?

        /// "was 60 and is 120 now", with `absent` for a value that is nil.
        func change(absent: String) -> String {
            "was \(was ?? absent) and is \(isNow ?? absent) now"
        }
    }

    /// What a recorded session is compared with the current one for, which decides what is compared.
    enum Purpose {
        /// `--resume`: everything.
        case resume
        /// `--reuse`: neither what `--since` chose, nor the shard, nor the sample. A result holds whichever other
        /// mutants are tested, and a reuse keeps only those of the mutants it discovers.
        case reuse
        /// Merging a split's shards (`report`): everything but the shard, in which shards differ. The sample too, which
        /// the shards of a sampled split share.
        case merge
    }

    struct Verdict: Equatable {
        var refusals: [ResumeRefusal] = []
        /// The names of the build and toolchain differences that `--force-resume` let through.
        var forced: [String] = []
        /// A sentence for each change no result depends on.
        var notices: [String] = []
    }

    /// How the coverage a resumed run gathered differs from the coverage the last session recorded. Discovery leaves
    /// out the files and the code no test runs, and without coverage leaves out nothing, so a change is the likeliest
    /// reason the two sessions discover different mutants. Never refuses: a kept result doesn't depend on coverage, and
    /// no flag could bring back the last session's.
    enum CoverageChange: Equatable, CustomStringConvertible {
        /// Coverage couldn't be gathered in the last session, which then discovered every mutant, and is now.
        case gatheredOnlyNow
        /// Coverage was gathered in the last session, and couldn't be now, so this run discovers every mutant.
        case gatheredOnlyThen
        /// The files without coverage, compared as sets: whatever the percent did.
        case filesWithoutCoverageChanged
        /// Only the percent.
        case percentChanged(was: Int, isNow: Int)

        /// Whether one of the two sessions has coverage and the other doesn't.
        var isGatheredInOneSessionOnly: Bool {
            self == .gatheredOnlyNow || self == .gatheredOnlyThen
        }

        /// Whether the change can leave out mutants the last session discovered: any but coverage this run couldn't
        /// gather, without which discovery leaves out nothing.
        var canLeaveOutMutants: Bool {
            self != .gatheredOnlyThen
        }

        /// Whether the change can bring in mutants the last session left out: any but coverage the last session
        /// couldn't gather, without which it left out nothing.
        var canBringInMutants: Bool {
            self != .gatheredOnlyNow
        }

        /// "coverage couldn't be gathered then, and is now": a lowercase clause, to follow a colon or a conjunction, or
        /// to start a sentence once capitalized.
        var description: String {
            switch self {
            case .gatheredOnlyNow:
                return "coverage couldn't be gathered then, and is now"

            case .gatheredOnlyThen:
                return "coverage was gathered then, and couldn't be now"

            case .filesWithoutCoverageChanged:
                return "the files without coverage changed"

            case let .percentChanged(was, isNow):
                return "coverage was \(was)% and is \(isNow)% now"
            }
        }
    }

    /// Compared: every configuration key but `keysThatDontAffectOutcomes` and `keysComparedByTheirSelection`; the
    /// operators, `filesToMutate` (both as sets),
    /// `skipCoverage` and `--mutant`'s mutant; and what identifies the SwiftMutator build, the toolchain and the
    /// SDK. Not compared: SwiftMutator's version and path, which its SHA-256 covers; the process, host and arguments;
    /// and the effective `timeoutSeconds`, `stopsAtFirstFailure` and `failedTestLinesAreReliable`, which follow from
    /// the configuration, the baseline and the timed test run; nor `workersOnOwnSimulators`, where the workers tested.
    /// Only the build and toolchain differences are ever `forced`. Whether a test plan was tested, and which, is
    /// compared too (`testPlanRefusals`).
    ///
    /// A resume compares what `--since` compares the working tree with too: the merge base, and `--changed-lines`; the
    /// shard; and the sample. What `purpose` leaves out isn't compared.
    ///
    /// A resume or a reuse lets through a time limit at least as long as `longestLimit`, the longest any of the file's
    /// results was tested under (`isALongerTimeLimit`); nil, when that isn't known, or for a merge, lets none through.
    static func compare(
        _ recorded: ResultsHeader,
        with current: Current,
        forcing: Bool,
        for purpose: Purpose = .resume,
        longestLimit: Double? = nil
    ) -> Verdict {
        var verdict = Verdict()
        let move = current.projectPath.flatMap { ProjectMove(from: recorded.projectPath, to: $0) }
        let differences = configurationDifferences(recorded.configuration, current.configuration, moving: move)
        for difference in differences where !keysComparedByTheirSelection.contains(difference.name) {
            judge(difference, into: &verdict, for: purpose, longestLimit: longestLimit)
        }
        if let move {
            let movedKeys = Set(configurationDifferences(recorded.configuration, current.configuration).map(\.name))
                .subtracting(differences.map(\.name))
            if !movedKeys.isEmpty {
                verdict.notices.append(move.notice(keys: movedKeys.sorted()))
            }
        }
        let selection = selectionDifferences(recorded, current)
        if purpose != .merge {
            // The operators the configuration's keys choose refuse as a change to the selection.
            let operatorsChanged = selection.contains { $0.name == "operators" }
                && differences.contains { keysComparedByTheirSelection.contains($0.name) }
            sayWhereTheConfigurationCameFrom(
                then: recorded.configurationWorkedOut,
                now: current.configuration.workedOut,
                differs: !differences.isEmpty,
                operatorsChanged: operatorsChanged,
                into: &verdict
            )
        }
        verdict.refusals += selection.map(ResumeRefusal.selectionChanged)
        if purpose != .reuse {
            verdict.refusals += sinceDifferences(recorded.since, current.since).map(ResumeRefusal.selectionChanged)
        }
        if purpose == .resume, let shard = shardDifference(recorded.shard, current.shard) {
            verdict.refusals.append(.selectionChanged(shard))
        }
        if purpose != .reuse, let sample = sampleDifference(recorded.sample, current.sample) {
            verdict.refusals.append(.selectionChanged(sample))
        }
        verdict.refusals += testPlanRefusals(recorded, current, for: purpose)
        let builds = provenanceDifferences(
            recorded.provenance,
            current.provenance,
            testCommand: current.configuration.testCommandExecutable
        )
        if forcing {
            verdict.forced = builds.map(\.name)
        } else {
            verdict.refusals += builds.map(ResumeRefusal.needsForce)
        }
        return verdict
    }

    /// Each key's value as sorted-keys JSON, both sides encoded through MuterConfiguration (whose decoder turns an Int
    /// timeout into a Double), over the union of the keys either side has: a new key is compared by default. Sorted
    /// by key. With a `move`, the recorded side's paths into its project's folder are compared as paths into this
    /// run's, so a results file from another Mac, or from before the project moved, isn't refused for them; a
    /// difference still shows the recorded value as it was.
    static func configurationDifferences(
        _ recorded: MuterConfiguration,
        _ current: MuterConfiguration,
        moving move: ProjectMove? = nil
    ) -> [Difference] {
        // A side that can't be encoded has no keys, so every key the other has differs. `exclude`'s entries choose the
        // same files in any order, as `--exclude`'s come after the file's, and `excludeCalls`' the same calls.
        let was = values(of: recorded.withExcludesInOrder)
        let wasMoved = move.map { values(of: recorded.withExcludesInOrder, moving: $0) } ?? was
        let isNow = values(of: current.withExcludesInOrder)
        return Set(was.keys).union(isNow.keys).sorted().compactMap { name in
            wasMoved[name] == isNow[name] ? nil : Difference(name: name, was: was[name], isNow: isNow[name])
        }
    }

    /// How coverage changed from the last session's `recorded` summary, gathered in the project copy at
    /// `recordedCopy`, to this run's `current` one, gathered in the copy at `currentCopy`; nil if it didn't. nil is a
    /// session without coverage: it couldn't be gathered, or `skipCoverage`, which `compare` refuses to change, skipped
    /// it in both. xcodebuild names the files without coverage by their absolute path in the copy, so they are compared
    /// by their path in it (`RepoRelativePath`), as a project that moved still has the same ones.
    static func coverageChange(
        from recorded: CoverageSummary?,
        in recordedCopy: URL,
        to current: CoverageSummary?,
        in currentCopy: URL
    ) -> CoverageChange? {
        switch (recorded, current) {
        case (nil, nil):
            return nil

        case (nil, _?):
            return .gatheredOnlyNow

        case (_?, nil):
            return .gatheredOnlyThen

        case let (recorded?, current?):
            let recordedFiles = Set(recorded.filesWithoutCoverage.map { RepoRelativePath.of($0, under: recordedCopy) })
            let currentFiles = Set(current.filesWithoutCoverage.map { RepoRelativePath.of($0, under: currentCopy) })
            if recordedFiles != currentFiles {
                return .filesWithoutCoverageChanged
            }
            return recorded.percent == current.percent
                ? nil
                : .percentChanged(was: recorded.percent, isNow: current.percent)
        }
    }

    /// Says `difference`, a configuration key's, in `verdict`: a notice for a key no result depends on, or for a
    /// longer time limit that `purpose` lets through; a refusal otherwise, which for a new limit with no `longest` to
    /// compare it with says so.
    private static func judge(
        _ difference: Difference,
        into verdict: inout Verdict,
        for purpose: Purpose,
        longestLimit: Double?
    ) {
        if keysThatDontAffectOutcomes.contains(difference.name) {
            let effect = keysThatChooseKillsToTestAgain.contains(difference.name)
                ? "which no recorded result depends on, though it chooses which kills are tested again alone"
                : "which no result depends on"
            verdict.notices.append("\(difference.name) \(difference.change(absent: "not set")), \(effect).")
        } else if purpose == .merge || difference.name != timeLimitKey {
            verdict.refusals.append(.configurationChanged(difference))
        } else if isALongerTimeLimit(difference, thanEvery: longestLimit) {
            verdict.notices.append(
                "\(difference.name) \(difference.change(absent: "not set")), no shorter than any session's "
                    + "limit: the timeouts under a shorter one are tested again."
            )
        } else if longestLimit == nil, difference.isNow != nil {
            verdict.refusals.append(.timeLimitUnknown(difference))
        } else {
            verdict.refusals.append(.configurationChanged(difference))
        }
    }

    /// Whether `difference` sets the time limit to at least `longest`, the longest a session tested under: every result
    /// then holds under it, as a run that ended in time still does, but a timeout under a shorter limit, which the plan
    /// tests again (`ResumePlan.Reason.timeoutUnderShorterLimit`). Not a limit no longer set, whose default only the
    /// baseline, after this check, sets; nor any, with no `longest` to compare it with.
    private static func isALongerTimeLimit(_ difference: Difference, thanEvery longest: Double?) -> Bool {
        guard difference.name == timeLimitKey, let longest, let isNow = difference.isNow.flatMap(Double.init) else {
            return false
        }
        return isNow >= longest
    }

    /// What refuses `current` the results `recorded` tested: a run of a test plan only continues one of the same plan,
    /// byte for byte, and a run without a plan one without, whose files a header from before `--resume` doesn't record.
    /// No `--force-resume` lets a changed plan through: its mutants may not be the ones the results are for. A plan
    /// made again of the same sources is the same bytes, so it is the same plan, and the check of its copy decides.
    ///
    /// A reuse starts from a run of any plan, as one made again after a change: each result's file, place, operator
    /// and change, and the copy's files since its session (`ReuseChanges`), decide which still hold. So it needs only
    /// the plan's record and the copy's files, which a SwiftMutator from before plans were resumed didn't record.
    /// A run of a plan still never reuses a run without one, nor the other way round: one records the plan's copy,
    /// rewritten with every mutant's switch, and the other the project.
    private static func testPlanRefusals(
        _ recorded: ResultsHeader,
        _ current: Current,
        for purpose: Purpose
    ) -> [ResumeRefusal] {
        switch (recorded.usingTestPlan, current.usingTestPlan) {
        case (false, false):
            return recorded.project == nil ? [.noProjectTree] : []

        case (true, true):
            guard let plan = recorded.testPlan else { return [.testPlanNotRecorded] }
            if purpose == .reuse {
                return recorded.project == nil ? [.noProjectTree] : []
            }
            guard plan.sha256 != current.testPlanSHA256 else { return [] }
            return [
                .testPlanChanged(
                    Difference(
                        name: "testPlan.sha256",
                        was: json(plan.sha256),
                        isNow: current.testPlanSHA256.flatMap { json($0) }
                    )
                ),
            ]

        case (true, false), (false, true):
            return [.testPlanRun(recordedUsedOne: recorded.usingTestPlan)]
        }
    }

    /// What a build or toolchain identity is of, in words, by its name.
    static func subject(of name: String) -> String {
        [
            "swiftMutator.executableSHA256": "SwiftMutator",
            "toolchain.testCommandVersion": "The toolchain",
            "toolchain.testExecutableSHA256": "The test command",
            "toolchain.environment": "The toolchain's environment",
        ][name] ?? name
    }
}
