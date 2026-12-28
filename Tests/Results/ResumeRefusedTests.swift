@testable import muterCore
import XCTest

final class ResumeRefusedTests: XCTestCase {
    func test_listsEveryReason_andSaysNothingWasCopiedOrRemoved() {
        let refused = ResumeRefused(
            path: path,
            reasons: [
                .configurationChanged(.init(name: "mutationTestTimeout", was: "120", isNow: "60")),
                .needsForce(
                    .init(
                        name: "toolchain.testCommandVersion",
                        was: #""Apple Swift version 6.3.3""#,
                        isNow: #""Apple Swift version 6.4""#
                    )
                ),
                .filesChanged([
                    .init(path: "README.md", kind: .changed),
                    .init(path: "notes.txt", kind: .added),
                ]),
            ],
            beforeTheCopy: true
        )

        XCTAssertEqual(
            "\(refused)",
            """
            SwiftMutator won't resume the run in '/logs/results.jsonl', so that no result is reused that this run \
            might not reproduce:
              - mutationTestTimeout was 120 and is 60 now. A time limit shorter than a session's, or none, needs a \
            new run: one at least as long as every session's only tests timeouts again.
              - The toolchain (toolchain.testCommandVersion) was "Apple Swift version 6.3.3" and is \
            "Apple Swift version 6.4" now. --force-resume reuses the results anyway.
              - 2 project files changed since the run stopped: README.md (changed), notes.txt (added).
                If they can't change any test's result: --resume-ignoring 'README.md' --resume-ignoring 'notes.txt'
                Mutants in a changed source file are tested again either way.
            Nothing was copied or removed.
            """
        )
    }

    func test_afterTheCopy_doesNotSayNothingWasCopied() {
        let refused = ResumeRefused(
            path: path,
            reasons: [.filesChanged([.init(path: "Sources/Sum.swift", kind: .changed)])],
            beforeTheCopy: false
        )

        XCTAssertFalse("\(refused)".contains("Nothing was copied"))
        XCTAssertTrue("\(refused)".hasSuffix("Mutants in a changed source file are tested again either way."))
    }

    func test_isInUse_onlyWhenTheLockIsTheOnlyReason() {
        let locked = ResumeRefusal.inUse(holder: nil, lastProcess: 81_234, lastHost: "studio.local")
        let changed = ResumeRefusal.filesChanged([.init(path: "notes.txt", kind: .added)])
        let alone = ResumeRefused(path: path, reasons: [locked], beforeTheCopy: true)
        let otherReasons = ResumeRefused(path: path, reasons: [changed, .noProjectTree], beforeTheCopy: true)
        let lockedAndChanged = ResumeRefused(path: path, reasons: [locked, changed], beforeTheCopy: true)

        XCTAssertTrue(alone.isInUse)
        XCTAssertFalse(otherReasons.isInUse)
        XCTAssertFalse(lockedAndChanged.isInUse)
        XCTAssertFalse(ResumeRefused(path: path, reasons: [changed], beforeTheCopy: true).isInUse)
        XCTAssertEqual(
            "\(alone)",
            "SwiftMutator won't resume the run in '/logs/results.jsonl': \(locked)\nNothing was copied or removed."
        )
        XCTAssertTrue(
            "\(otherReasons)".hasPrefix(
                "SwiftMutator won't resume the run in '/logs/results.jsonl', so that no result is reused"
            ),
            "\(otherReasons)"
        )
        XCTAssertTrue(
            "\(lockedAndChanged)".hasPrefix(
                "SwiftMutator won't resume the run in '/logs/results.jsonl', so that no result is reused"
            ),
            "\(lockedAndChanged)"
        )
    }

    func test_oneChangedFile_isSaidInTheSingular() {
        XCTAssertEqual(
            "\(ResumeRefusal.filesChanged([.init(path: "Docs/rules/Sum.md", kind: .removed)]))",
            """
            1 project file changed since the run stopped: Docs/rules/Sum.md (removed).
            If it can't change any test's result: --resume-ignoring 'Docs/rules/Sum.md'
            Mutants in a changed source file are tested again either way.
            """
        )
    }

    func test_moreThanTenChangedFiles_namesTen_andCountsTheRest() {
        let changes = (1 ... 13).map { ProjectTree.FileChange(path: "Docs/\($0).md", kind: .changed) }

        let lines = "\(ResumeRefusal.filesChanged(changes))".components(separatedBy: "\n")

        XCTAssertEqual(lines.count, 3)
        XCTAssertTrue(lines[0].hasPrefix("13 project files changed since the run stopped: Docs/1.md (changed), "))
        XCTAssertTrue(lines[0].hasSuffix(", Docs/10.md (changed), and 3 more."))
        XCTAssertFalse(lines[0].contains("Docs/11.md"))
        XCTAssertTrue(lines[1].hasPrefix("If they can't change any test's result: --resume-ignoring 'Docs/1.md' "))
        XCTAssertTrue(lines[1].hasSuffix(" --resume-ignoring 'Docs/10.md', plus globs for the other 3"))
        XCTAssertFalse(lines[1].contains("Docs/11.md"))
    }

    func test_eachIgnoringGlob_matchesOnlyItsOwnFile() {
        let paths = ["Docs/a*b.md", "Docs/aXb.md", "Tests/[x].json", "Tests/x.json", "q?.md", "qq.md", #"back\slash"#]
        let changes = paths.map { ProjectTree.FileChange(path: $0, kind: .changed) }

        for changedPath in paths {
            let glob = ResumeRefusal.glob(matching: changedPath)

            XCTAssertEqual(changes.partition(by: [glob]).waived.map(\.path), [changedPath], glob)
        }
        XCTAssertEqual(ResumeRefusal.glob(matching: "Docs/a*b.md"), #"Docs/a\*b.md"#)
    }

    // The keycap emoji is a `*` and two marks after it.
    func test_anIgnoringGlob_matchesOnlyItsOwnFile_whateverMarkFollowsAWildcard() {
        let paths = [
            "Docs/[\u{301}x].md",
            "Docs/*\u{FE0F}\u{20E3}.md",
            "Docs/a*\u{FE0F}\u{20E3}.md",
            "q?\u{301}.md",
            "qq\u{301}.md",
            "back\\\u{301}slash",
        ]
        let changes = paths.map { ProjectTree.FileChange(path: $0, kind: .changed) }

        for changedPath in paths {
            let glob = ResumeRefusal.glob(matching: changedPath)

            XCTAssertEqual(changes.partition(by: [glob]).waived.map(\.path), [changedPath], glob)
        }
    }

    func test_anIgnoringFlag_isQuotedForAShell() {
        let description = "\(ResumeRefusal.filesChanged([.init(path: "it's here.md", kind: .added)]))"

        XCTAssertTrue(description.contains(#"--resume-ignoring 'it'\''s here.md'"#), description)
    }

    func test_aChangedCopy_namesTheCopy_andItsFlags() {
        let refused = ResumeRefused(
            path: path,
            reasons: [
                .copyChanged(
                    [.init(path: "Sources/Sum.swift", kind: .changed)],
                    copy: "/code/project_mutated"
                ),
            ],
            beforeTheCopy: true
        )

        XCTAssertEqual(
            "\(refused)",
            """
            SwiftMutator won't resume the run in '/logs/results.jsonl', so that no result is reused that this run \
            might not reproduce:
              - 1 file of the test plan's copy, /code/project_mutated, changed since the run's last session, as a fix \
            by hand would: Sources/Sum.swift (changed).
                If it can't change any test's result: --resume-ignoring 'Sources/Sum.swift'
                Mutants in a changed source file are tested again either way.
            Nothing was copied or removed.
            """
        )
        let two = ResumeRefusal.copyChanged(
            [.init(path: "a", kind: .added), .init(path: "b", kind: .removed)],
            copy: "/c"
        )
        XCTAssertTrue(
            "\(two)".hasPrefix("2 files of the test plan's copy, /c, changed since the run's last session, as a fix "),
            "the plural"
        )
        // Nobody edited the copy.
        let outside = ResumeRefusal.copyChanged([.init(path: "../App/a.swift", kind: .changed)], copy: "/c")
        XCTAssertEqual(
            "\(outside)",
            "1 file of the test plan's copy, /c, or built from outside it, changed since the run's last session: "
                + "../App/a.swift (changed).\nIf it can't change any test's result: --resume-ignoring '../App/a.swift'"
        )
    }

    func test_aTestPlanRun_andARunWithoutOne_sayWhichCommandContinuesTheFile() {
        XCTAssertEqual(
            "\(ResumeRefusal.testPlanRun(recordedUsedOne: true))",
            "The file's run tested a test plan, so only `swift-mutator run-without-mutating` with that plan and "
                + "--resume can continue it."
        )
        XCTAssertEqual(
            ResumeRefusal.testPlanRun(recordedUsedOne: true).describe(reusing: true),
            "The file's run tested a test plan, whose copy its results were tested in, so `swift-mutator run` can't "
                + "reuse them: `swift-mutator run-without-mutating` with a plan and --reuse can."
        )
        XCTAssertEqual(
            "\(ResumeRefusal.testPlanRun(recordedUsedOne: false))",
            "The file's run didn't test a test plan, so `swift-mutator run-without-mutating` can't continue it: "
                + "`swift-mutator run` with --resume can."
        )
        XCTAssertEqual(
            ResumeRefusal.testPlanRun(recordedUsedOne: false).describe(reusing: true),
            "The file's run didn't test a test plan, so `swift-mutator run-without-mutating` can't reuse its "
                + "results, which weren't tested in a plan's copy: `swift-mutator run` with --reuse can."
        )
    }

    func test_aChangedTestPlan_andOneNotRecorded_needANewRun() {
        let changed = ResumeRefusal.testPlanChanged(
            .init(name: "testPlan.sha256", was: #""91a""#, isNow: #""b07""#)
        )

        XCTAssertEqual(
            "\(changed)",
            #"testPlan.sha256 was "91a" and is "b07" now: the test plan was made again or edited, so its mutants "#
                + "may not be the ones the results are for. A new run is needed: "
                + "`swift-mutator run-without-mutating` without --resume."
        )
        XCTAssertEqual(
            "\(ResumeRefusal.testPlanNotRecorded)",
            "The file's last session tested a test plan with a SwiftMutator that recorded nothing to check it by. "
                + "A new run is needed: `swift-mutator run-without-mutating` without --resume."
        )
        XCTAssertTrue(
            ResumeRefusal.testPlanNotRecorded.describe(reusing: true).hasSuffix("mutating` without --reuse.")
        )
    }

    func test_otherReasons_sayWhatIsNeeded() {
        XCTAssertEqual(
            "\(ResumeRefusal.noProjectTree)",
            "The file's last session recorded no project files, as SwiftMutator didn't before --resume, "
                + "so nothing shows that they haven't changed. A new run is needed."
        )
        XCTAssertEqual(
            "\(ResumeRefusal.reportWouldReplaceTheResultsFile("/logs/results.jsonl"))",
            "-o '/logs/results.jsonl' is the results file itself, which the report would replace. "
                + "Write the report to another file."
        )
        XCTAssertEqual(
            "\(ResumeRefusal.baselineFileWouldReplaceTheResultsFile("/logs/results.jsonl"))",
            "--write-baseline '/logs/results.jsonl' is the results file itself, which the baseline file would replace. "
                + "Save the baseline file to another file."
        )
        let request = ReportRequest(format: .markdown, path: "/logs/results.jsonl")
        XCTAssertEqual(
            "\(ResumeRefusal.otherReportWouldReplaceTheResultsFile(request, isTheFlags: true))",
            "--report 'markdown:/logs/results.jsonl' is the results file itself, which the report would replace. "
                + "Save that report to another file."
        )
        XCTAssertEqual(
            "\(ResumeRefusal.otherReportWouldReplaceTheResultsFile(request, isTheFlags: false))",
            "reports: names 'markdown:/logs/results.jsonl', the results file itself, which the report would replace. "
                + "Save that report to another file."
        )
    }

    // Each names what asked for the file, and what would be lost.
    func test_anOutputTheSummaryWouldReplace_saysWhich() {
        XCTAssertEqual(
            "\(ResumeRefusal.summaryWouldReplace(.report("/logs/summary.json")))",
            "-o '/logs/summary.json' is where the run writes its summary, which would replace the report. "
                + "Write the report to another file."
        )
        XCTAssertEqual(
            "\(ResumeRefusal.summaryWouldReplace(.baselineFile("/logs/summary.json")))",
            "--write-baseline '/logs/summary.json' is where the run writes its summary, which would replace the "
                + "baseline file. Save the baseline file to another file."
        )
        let request = ReportRequest(format: .markdown, path: "/logs/summary.json")
        XCTAssertEqual(
            "\(ResumeRefusal.summaryWouldReplace(.otherReport(request, isTheFlags: true)))",
            "--report 'markdown:/logs/summary.json' is where the run writes its summary, which would replace the "
                + "report. Save that report to another file."
        )
        XCTAssertEqual(
            "\(ResumeRefusal.summaryWouldReplace(.otherReport(request, isTheFlags: false)))",
            "reports: names 'markdown:/logs/summary.json', where the run writes its summary, which would replace the "
                + "report. Save that report to another file."
        )
    }
}
