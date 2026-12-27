@testable import muterCore
import XCTest

extension DirectTestRunTests {
    // Its run never started, so its log shows nothing missing.
    func test_aSwiftTestingRunThatExitsWith0BeforeItsTestsEnd_isACrash_andItsLogSaysWhy() async throws {
        for bundle in ["ExitsBeforeItsRun", "ExitsInATest"] {
            let run = try await runAMutant(bundles: [], with: checked(["AppTests", bundle, "CoreTests"]))

            XCTAssertEqual(run.outcome, .runtimeError, run.testLog)
            XCTAssertEqual(run.exitStatus, 0, run.testLog)
            XCTAssertTrue(run.testLog.contains("CoreTests \(library)"), run.testLog)
            XCTAssertEqual(run.testLog.components(separatedBy: DirectTestRun.noReportNotice).count, 2, run.testLog)
            XCTAssertTrue(run.testLog.contains("so this run counts as a crash.\n"), run.testLog)
        }
    }

    // As when a mutant closes every descriptor but the standard ones: the log shows that every run ended.
    func test_aSwiftTestingRunThatEnds_passes_thoughItsReportIsntFinished() async throws {
        let run = try await runAMutant(bundles: [], with: checked(["ClosesItsReport", "CoreTests"]))

        XCTAssertEqual(run.outcome, .passed, run.testLog)
        XCTAssertTrue(run.testLog.contains(DirectTestRun.noReportNotice), run.testLog)

        let both = try await runAMutant(bundles: [], with: checked(["ClosesItsReport", "ExitsBeforeItsRun"]))
        XCTAssertEqual(both.outcome, .runtimeError, both.testLog)
    }

    // Swift Testing runs no test if it can't open its report.
    func test_aReportThatCantBeWritten_isntAskedFor() async throws {
        let report = DirectTestRun.report(forWorkerIn: worker)
        try FileManager.default.createDirectory(at: report, withIntermediateDirectories: true)

        let run = try await runAMutant(bundles: ["CoreTests"])

        XCTAssertEqual(run.outcome, .passed, run.testLog)
        XCTAssertFalse(run.testLog.contains("--xunit-output"), run.testLog)
        XCTAssertTrue(run.testLog.contains(DirectTestRun.noReportNotice), run.testLog)
    }

    // Nothing else makes its folder: a run with no mutant on has no activation marker.
    func test_aRunWithNoMutantOn_makesItsReportsFolder() throws {
        current.process = { MuterProcessFactory.makeProcess() }
        let configuration = MuterConfiguration(executable: "/usr/bin/swift", arguments: ["test"])
            .withDirectTestRun(makeDirectTestRun(bundles: ["CoreTests"]))

        _ = try sut.testProcess(
            with: configuration, schemata: .null, and: FileHandle(fileDescriptor: 0), workingDirectory: worker,
            alwaysSkippingBuild: true
        )

        let folder = DirectTestRun.report(forWorkerIn: worker).deletingLastPathComponent().path
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder))
    }

    // Until the run with no mutant on finished every report, the log decides.
    func test_aRunThatEndsInATest_isACrashByItsLog_whereReportsArentChecked() async throws {
        let run = try await runAMutant(bundles: ["ExitsInATest"], leftUndoneWhilePassing: 0)

        XCTAssertEqual(run.outcome, .runtimeError, run.testLog)
    }

    // As when a mutant leaves standard error redirected: the tests passed, whatever the log shows.
    func test_aSwiftTestingRunWhoseEndIsHidden_passes_ifItsReportIsWhole() async throws {
        let run = try await runAMutant(bundles: [], with: checked(["HidesItsEnd", "CoreTests"]))

        XCTAssertEqual(run.outcome, .passed, run.testLog)
        XCTAssertFalse(run.testLog.contains("[SwiftMutator]"), run.testLog)
    }

    func test_aRunWithNoTestToRun_orAFailedTest_isntSaidToHaveEndedEarly() async throws {
        for (bundle, outcome) in ["NoTests": TestSuiteOutcome.passed, "Fails": .failed, "Crashes": .runtimeError] {
            let run = try await runAMutant(
                bundles: [], with: checked([bundle], arguments: ["--skip-build", "--filter", "Core"])
            )

            XCTAssertEqual(run.outcome, outcome, run.testLog)
            XCTAssertFalse(run.testLog.contains("[SwiftMutator]"), run.testLog)
        }
    }

    // Else every mutant would seem killed, in a project whose own tests end their process, or a folder no run can
    // write a report to.
    func test_reportsAreGoneBy_onlyOnceARunWithNoMutantOnFinishedThemAll() async throws {
        let unchecked = makeDirectTestRun(bundles: ["ExitsBeforeItsRun"])

        let run = try await runAMutant(bundles: [], with: unchecked)

        XCTAssertEqual(run.outcome, .passed, run.testLog)
        XCTAssertFalse(run.testLog.contains("counts as a crash"), run.testLog)
        XCTAssertFalse(unchecked.checksReports)
        XCTAssertFalse(unchecked.checkingReports(ifFinishedIn: run.testLog).checksReports)
        XCTAssertTrue(unchecked.checkingReports(ifFinishedIn: "✔ Test run with").checksReports)
    }

    // Swift Testing writes one report, so the command's own is left alone.
    func test_aTestCommandThatAsksForAReport_keepsItsOwn() {
        for option in [["--xunit-output", "/r.xml"], ["--xunit-output=/r.xml"]] {
            let direct = checked(["CoreTests"], arguments: ["--skip-build"] + option)
            let script = direct.script(in: worker)

            XCTAssertFalse(direct.checksReports)
            XCTAssertFalse(script.contains("testsuites"), script)
            XCTAssertFalse(script.contains("swift-testing.xml"), script)
        }
    }

    private func checked(_ bundles: [String], arguments: [String] = ["--skip-build"]) -> DirectTestRun {
        makeDirectTestRun(bundles: bundles, arguments: arguments).checkingReports(ifFinishedIn: "")
    }
}
