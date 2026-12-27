@testable import muterCore
import XCTest

extension DirectTestRunTests {
    /// Skips a test of the tests' `UserDefaults` domains where there is no `defaults` to read and remove them with, as
    /// on Linux, where direct test runs make no helper link and `removeDefaultsDomain(_:)` does nothing.
    func skipUnlessDefaultsIsThere() throws {
        try XCTSkipUnless(FileManager.default.isExecutableFile(atPath: "/usr/bin/defaults"), "no /usr/bin/defaults")
    }

    /// What `defaults` printed with `arguments`, run as the tests' helpers would, outside this process: reading the
    /// domains here would leave a copy of them that is written back to disk when the tests end.
    @discardableResult
    func defaults(_ arguments: String...) throws -> String {
        let process = Foundation.Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(lossyUTF8: data)
    }

    func makeDirectTestRun(
        bundles: [String],
        testFiles: [String: [String]] = [:],
        xctestBundles: Set<String> = [],
        arguments: [String] = ["--skip-build", "--filter", "Core"]
    ) -> DirectTestRun {
        DirectTestRun(
            platform: .macOS(helper: helper.path, platformDeveloperFolder: "/Developer", xctest: xctest.path),
            productsFolder: ".build/out/Products/Debug",
            bundles: bundles,
            testFiles: testFiles,
            arguments: arguments,
            xctestBundles: xctestBundles
        )
    }

    /// Runs the tests of a mutant in `Sample.swift` in the worker's folder, as a worker runs them, with the bundles run
    /// directly. Cancels the run after 30 seconds, which kills its processes, so a run that never ends fails the test
    /// instead of hanging it.
    func runAMutant(
        bundles: [String],
        testFiles: [String: [String]] = [:],
        stoppingAtFirstFailure: Bool = false,
        in folder: URL? = nil,
        leftUndoneWhilePassing: Int? = nil,
        with direct: DirectTestRun? = nil
    ) async throws -> TestRun {
        current.process = { MuterProcessFactory.makeProcess() }
        current.writeFile = World().writeFile
        current.testingTimeOutExecutor = { TestingTimeoutExecutor() }
        // Unless stopped at the first failed test or crash, every bundle runs.
        var configuration = MuterConfiguration(
            executable: "/usr/bin/swift",
            arguments: ["test", "--filter", "Core"],
            testSuiteTimeOut: 60,
            stopAtFirstFailure: stoppingAtFirstFailure ? .enabled : .disabled
        ).withDirectTestRun(direct ?? makeDirectTestRun(bundles: bundles, testFiles: testFiles))
        configuration.unfinishedRunsWhilePassing = leftUndoneWhilePassing
        let mutant = try MutationSchema.make(filePath: "/path/Sample.swift", position: .init(line: 1))
        let workingDirectory = try folder ?? XCTUnwrap(worker)
        let run = Task { [sut] in
            await sut.runTestSuite(
                withSchemata: mutant,
                using: configuration,
                savingResultsIntoFileNamed: "\(UUID().uuidString).log",
                workingDirectory: workingDirectory
            )
        }
        let deadline = Task {
            try await Task.sleep(nanoseconds: 30_000_000_000)
            run.cancel()
        }
        defer { deadline.cancel() }
        return await run.value
    }
}
