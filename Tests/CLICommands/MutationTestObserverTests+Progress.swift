@testable import muterCore
import XCTest

extension MutationTestObserverTests {
    func test_configurationKeysUnknown_isPrinted() throws {
        try sut.start()

        runEvents.send(
            .configurationKeysUnknown(
                [.init(key: "mutationTestTimeOut", closest: "mutationTestTimeout")],
                file: "ci.yml"
            )
        )

        XCTAssertEqual(
            printer.linesPassed.last,
            "⚠️ ci.yml: \("mutationTestTimeOut".bold) isn't a configuration key, so it is ignored. "
                + "Did you mean \("mutationTestTimeout".bold)?"
        )
    }

    func test_operatorsMisspelled_arePrinted_oneLineEach() throws {
        try sut.start()

        runEvents.send(.operatorsMisspelled([
            MisspelledOperator(path: "Sources/A.swift", line: 3, written: "SwapTernery", closest: .swapTernary),
            MisspelledOperator(path: "Sources/B.swift", line: 9, written: "swapTernary", closest: .swapTernary),
        ]))

        XCTAssertEqual(printer.linesPassed.suffix(2), [
            "⚠️ Sources/A.swift:3: \("SwapTernery".bold) isn't an operator, so it starts the comment's reason. "
                + "Did you mean \("SwapTernary".bold)?",
            "⚠️ Sources/B.swift:9: \("swapTernary".bold) isn't an operator, so it starts the comment's reason. "
                + "Did you mean \("SwapTernary".bold)?",
        ])
    }

    // The command, as a shell reads it, then what init says of the scheme and the trust checks.
    func test_configurationWorkedOut_isPrinted_withTheCommand_theSchemeGuessed_andTheTrustChecksSkipped() throws {
        try sut.start()

        runEvents.send(.configurationWorkedOut(
            GeneratedConfiguration(
                configuration: MuterConfiguration(
                    executable: "/usr/bin/xcodebuild",
                    arguments: [
                        "-project", "App.xcodeproj", "-scheme", "Core", "-skipMacroValidation",
                        "-destination", "platform=iOS Simulator,name=iPhone 17", "test",
                    ]
                ),
                scheme: SchemeChoice(listed: ["Core", "App Tests"], containerName: "App")
            ),
            missing: "muter.conf.yml"
        ))

        // Each line typed on its own: as one array literal of sums, Xcode 26.6's compiler gives up on it.
        let command: String = "/usr/bin/xcodebuild -project App.xcodeproj -scheme Core -skipMacroValidation "
            + "-destination 'platform=iOS Simulator,name=iPhone 17' test"
        let workedOut: String = "⚙️ There is no muter.conf.yml, so this run tests with what `swift-mutator init` "
            + "would write there: \(command.bold). `swift-mutator init` writes it to a file you can edit."
        let schemeGuessed: String = "⚠️ No scheme is named after App, so the arguments take `-scheme Core`, the "
            + "first of Core, App Tests. Change it in muter.conf.yml if another one runs your tests."
        let trustChecksSkipped: String = "⚠️ The project seems to use macros, so the arguments include "
            + "`-skipMacroValidation`: xcodebuild then runs them without asking anyone to trust them first, which a "
            + "run with no one at the Mac, as on CI, needs. Take the argument out of muter.conf.yml if you don't "
            + "trust that code."
        XCTAssertEqual(Array(printer.linesPassed.suffix(3)), [workedOut, schemeGuessed, trustChecksSkipped])
    }

    // #262: with `--project-folder`, a plain `init` would write in the folder the command was given in, so the line
    // names the project's folder, and the `init` that writes the file there.
    func test_configurationWorkedOut_withAProjectFolder_namesItInTheInitCommand() throws {
        try sut.start()

        runEvents.send(.configurationWorkedOut(
            GeneratedConfiguration(
                configuration: MuterConfiguration(executable: "/usr/bin/swift", arguments: ["test"]),
                scheme: nil
            ),
            missing: "muter.conf.yml",
            projectFolder: "/Users/a/My Package"
        ))

        let command: String = "/usr/bin/swift test"
        let workedOut: String = "⚙️ There is no muter.conf.yml in /Users/a/My Package, so this run tests with what "
            + "`swift-mutator init` would write there: \(command.bold). `swift-mutator init --project-folder "
            + "'/Users/a/My Package'` writes it to a file you can edit."
        XCTAssertEqual(printer.linesPassed.last, workedOut)
    }

    func test_stopAtFirstFailureTurnedOff_isPrinted() throws {
        try sut.start()

        runEvents.send(.stopAtFirstFailureTurnedOff(reason: "the reason"))

        XCTAssertEqual(
            printer.linesPassed.last,
            "⚠️ stopAtFirstFailure is off for this run, so every mutant's tests run to the end: the reason"
        )
    }

    func test_propertyRerunsKeepClones_isPrinted() throws {
        try sut.start()

        runEvents.send(.propertyRerunsKeepClones)

        XCTAssertEqual(
            printer.linesPassed.last,
            "ℹ️ Workers can't share one build: property and example reruns of XCTest tests run `swift test`, in each "
                + "worker's own folder."
        )
    }

    func test_macWorkersShareUserDefaults_isPrinted() throws {
        try sut.start()

        runEvents.send(.macWorkersShareUserDefaults)

        XCTAssertEqual(
            printer.linesPassed.last,
            "ℹ️ Workers on this Mac share `UserDefaults.standard` and your home folder, as Xcode's `xctest` runs "
                + "every worker's tests: tests that write to them can fail each other and kill mutants they don't "
                + "check. See \"Tests that share state across workers\" in SwiftMutator's Docs/configuration.md."
        )
    }

    func test_workersShareUserDefaults_isPrinted() throws {
        try sut.start()

        runEvents.send(.workersShareUserDefaults)

        XCTAssertEqual(
            printer.linesPassed.last,
            "ℹ️ Workers share `UserDefaults.standard` in tests run through `swift test`, by `xctest` or on Linux: "
                + "tests that write to it can fail each other and kill mutants they don't check. See \"Tests that "
                + "share state across workers\" in SwiftMutator's Docs/configuration.md."
        )
    }

    func test_resumePlanned_reachesTheLogger() throws {
        try sut.start()

        runEvents.send(
            .resumePlanned(
                ResumeSummary.make(
                    path: "/logs/results.jsonl",
                    reused: 3,
                    toTest: 1,
                    retestedBecause: [.buildError: 1]
                )
            )
        )

        XCTAssertEqual(
            printer.linesPassed.last,
            "♻️ Resuming the run in \("/logs/results.jsonl".bold): 3 results still hold, "
                + "so 1 mutant is left to test (1 build error)."
        )
    }

    // The time left is the rate since the mutants started, which the Logger only knows from this event. Without
    // it, the bar would show its first estimate until 100%.
    func test_mutantRunsStarted_reachesTheLogger() throws {
        let milliseconds = Locked<UInt64>(1_000_000)
        current.instant = { DispatchTime(uptimeNanoseconds: milliseconds.value * 1_000_000) }
        try sut.start()
        runEvents.send(.resumePlanned(ResumeSummary.make(reused: 0, toTest: 10, retestedBecause: [.notRecorded: 10])))
        // 10 mutants, 120 s each, on one worker.
        runEvents.send(
            .newTestLogAvailable(MutationTestLog.make(timePerBuildTestCycle: 120, remainingMutationPointsCount: 10))
        )

        runEvents.send(.mutantRunsStarted)
        milliseconds.change { $0 += 60_000 }
        runEvents.send(.newTestLogAvailable(MutationTestLog.make(mutationPoint: .make())))

        let draw = printer.linesPassed.last { $0.contains("ETC:") } ?? ""
        // 60 s a mutant, and 9 left. The first estimate would say 20 min.
        XCTAssertTrue(draw.hasSuffix("ETC: 9 min"), draw)
    }

    // Without a terminal, each mutant's result is a line of progress, which the Logger only gets from this event.
    func test_aMutantsOutcome_reachesTheLogger_forItsLineOfProgress() throws {
        current.standardOutIsATerminal = false
        try sut.start()
        runEvents.send(.resumePlanned(ResumeSummary.make(reused: 0, toTest: 2, retestedBecause: [.notRecorded: 2])))
        runEvents.send(
            .newTestLogAvailable(MutationTestLog.make(timePerBuildTestCycle: 60, remainingMutationPointsCount: 2))
        )

        runEvents.send(.newMutationTestOutcomeAvailable(MutationTestOutcome.Mutation.make()))

        let line = printer.linesPassed.last ?? ""
        XCTAssertTrue(line.hasPrefix("[02:42:00] 1 of 2 (50%) | 1 survived | "), line)
    }

    func test_resultsFileCreated_isLogged_andNamedAtTheEnd() throws {
        try sut.start()

        runEvents.send(.resultsFileCreated(path: "/logs/results.jsonl"))

        XCTAssertEqual(
            printer.linesPassed.last,
            "💾 SwiftMutator saves each mutant's result as it finishes, in \("/logs/results.jsonl".bold)"
        )

        runEvents.send(.mutationTestingFinished(MutationTestOutcome.make()))

        XCTAssertEqual(printer.linesPassed.last, "💾 Each mutant's result is in \("/logs/results.jsonl".bold)")
    }
}
