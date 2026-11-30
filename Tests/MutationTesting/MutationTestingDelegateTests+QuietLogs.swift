@testable import muterCore
import XCTest

extension MutationTestingDelegateTests {
    private static let xctestOutput = """
    Test Suite 'SumTests' started at 2026-11-29 10:00:00.000.
    Test Case '-[SumTests.SumTests test_adds]' started.
    Test Case '-[SumTests.SumTests test_adds]' passed (0.001 seconds).
    Test Suite 'SumTests' passed at 2026-11-29 10:00:00.001.
    \t Executed 1 test, with 0 failures (0 unexpected) in 0.001 (0.001) seconds

    """

    private static let quietOutput = """
    Test Suite 'SumTests' started at 2026-11-29 10:00:00.000.
    Test Suite 'SumTests' passed at 2026-11-29 10:00:00.001.
    \t Executed 1 test, with 0 failures (0 unexpected) in 0.001 (0.001) seconds

    """

    // `--quiet` drops Swift Testing's lines for each test that starts or passes, and the run drops XCTest's, from the
    // log it scores and from the file kept as the mutant's log.
    func test_aQuietRunOfAMutant_leavesXCTestsLinesForTestsThatStartOrPassOutOfItsLog() async throws {
        current.process = { ScriptedProcessSpy([.write(Self.xctestOutput, after: 0)]) }
        let file = outputFolderURL.appendingPathComponent("running/mutant.log").path

        let run = try await sut.runTestSuite(
            withSchemata: MutationSchema.make(filePath: "/path/fileName", position: .init(line: 1)),
            using: MuterConfiguration(executable: "/tmp/swift", arguments: ["test"]),
            savingResultsIntoFileNamed: file
        )

        XCTAssertEqual(run.outcome, .passed)
        XCTAssertEqual(run.testLog, Self.quietOutput)
        XCTAssertEqual(try String(contentsOfFile: file, encoding: .utf8), Self.quietOutput)
    }

    // A run that prints all it can, by the arguments' `-v`, keeps them, as does a baseline, which builds.
    func test_aVerboseRun_andABaseline_keepXCTestsLines() async throws {
        current.process = { ScriptedProcessSpy([.write(Self.xctestOutput, after: 0)]) }
        let file = outputFolderURL.appendingPathComponent("running/mutant.log").path

        let verbose = try await sut.runTestSuite(
            withSchemata: MutationSchema.make(filePath: "/path/fileName", position: .init(line: 1)),
            using: MuterConfiguration(executable: "/tmp/swift", arguments: ["test", "-v"]),
            savingResultsIntoFileNamed: file
        )
        let baseline = await sut.benchmarkTests(
            using: MuterConfiguration(executable: "/tmp/swift", arguments: ["test"]),
            savingResultsIntoFileNamed: file
        )

        XCTAssertEqual(verbose.testLog, Self.xctestOutput)
        XCTAssertEqual(baseline.testLog, Self.xctestOutput)
        XCTAssertEqual(try String(contentsOfFile: file, encoding: .utf8), Self.xctestOutput)
    }
}
