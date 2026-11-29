import Foundation

final class XcodeBuildCoverage: BuildSystemCoverage {
    @Dependency(\.process)
    var process: ProcessFactory
    @Dependency(\.fileManager)
    private var fileManager: FileSystemManager

    /// What the coverage run printed, standard output then standard error, once `run` has run it.
    private(set) var coverageRunOutput: String?

    /// The architecture whose code llvm-cov reads in a universal binary: this Mac's, unless a test asks for another.
    private let architecture: String

    init(architecture: String = XcodeBuildCoverage.hostArchitecture) {
        self.architecture = architecture
    }

    /// The architecture SwiftMutator runs as, and so the tests it starts, as llvm-cov names it.
    static var hostArchitecture: String {
        #if arch(arm64)
        "arm64"
        #else
        "x86_64"
        #endif
    }

    func run(
        with configuration: MuterConfiguration
    ) async -> Result<Coverage, CoverageError> {
        guard let testRun = await runTestsWithCoverageEnabled(using: configuration) else {
            return .failure(.build)
        }
        let log = Self.log(of: testRun)
        coverageRunOutput = log
        if testRun.timedOut, let timeLimit = configuration.buildTimeout {
            return .failure(.timedOut(after: timeLimit))
        }
        guard testRun.succeeded else {
            switch await failedTestsToKeep(in: testRun, log: log) {
            case let .success(failedTests):
                return await coverage(configuration, printedBy: testRun, failedTests: failedTests)

            case let .failure(error): return .failure(error)
            }
        }

        return await coverage(configuration, printedBy: testRun, failedTests: nil)
    }

    /// The coverage in the result bundle whose path `testRun` printed, of a run in which `failedTests` failed: xccov's
    /// lines, and llvm-cov's regions. The files in coverage are those either names: xccov's report can leave out the
    /// local packages whose code an app links, which llvm-cov's export of the app's binary names, and the export leaves
    /// out a target whose binary isn't where xccov says. The lines of a project file that xccov names in no target,
    /// as a local package's, are llvm-cov's, so that it counts toward the percent, and is left out if no test ran it.
    /// xccov's report of a Swift package tested through xcodebuild names only the tests' files: their bundle holds the
    /// library's code, which xccov counts for no target. So then the lines and files come from llvm-cov's export too,
    /// as SwiftPM's do.
    private func coverage(
        _ configuration: MuterConfiguration,
        printedBy testRun: CommandResult,
        failedTests: FailedTestLine.FailedTests?
    ) async -> Result<Coverage, CoverageError> {
        guard let resultBundle = resultBundle(printedBy: testRun),
              let report = await runXccov(with: resultBundle).flatMap(CoverageReport.init(json:))
        else {
            return .failure(.build)
        }
        let projectRoot = fileManager.currentDirectoryPath
        let derivedData = report.derivedData(resultBundle: resultBundle)
        let export = { await self.export(configuration, builtProducts: report.builtProducts, derivedData: derivedData) }

        switch Self.coverage(
            of: report,
            projectRoot: projectRoot,
            buildFolders: derivedData,
            coverageThreshold: configuration.coverageThreshold
        ) {
        case let .success(xccovLines):
            let projectFiles = ProjectSourceFiles(
                root: projectRoot,
                buildFolders: derivedData,
                testFiles: report.testFiles
            )
            let llvmCoverage = Self.decoded(await export())
            let lines = llvmCoverage.map { coverage in
                xccovLines.adding(
                    Self.lines(of: coverage, notNamedIn: xccovLines, projectFiles: projectFiles),
                    coverageThreshold: configuration.coverageThreshold
                )
            } ?? xccovLines
            return .success(
                Coverage(
                    percent: lines.percent,
                    filesWithoutCoverage: lines.filesWithoutCoverage,
                    functionsCoverage: llvmCoverage.map(FunctionsCoverage.init(from:)) ?? .null,
                    filesInCoverage: llvmCoverage.map { _ in lines.files },
                    testsFailedWithCoverageOn: failedTests
                )
            )

        case .failure(.noProjectFilesInXccovReport):
            return await export().flatMap { export in
                Self.coverage(
                    fromExport: export,
                    projectRoot: projectRoot,
                    coverageThreshold: configuration.coverageThreshold,
                    buildFolders: derivedData,
                    testFiles: report.testFiles,
                    testsFailedWithCoverageOn: failedTests
                )
            }

        case let .failure(error):
            return .failure(error)
        }
    }

    /// llvm-cov's export, which says which code no test ran, which xccov's report can't say, having no regions, and
    /// which of the project's files have code in the binaries. nil if it couldn't be had: the report's lines still say
    /// which files no test ran.
    private static func decoded(_ export: Result<Data, CoverageError>) -> LLVMCoverage? {
        guard case let .success(export) = export else {
            return nil
        }
        return try? JSONDecoder().decode(LLVMCoverage.self, from: export)
    }

    /// The lines of each of the project's own files in `export`, llvm-cov's, as `projectFiles` takes them, that
    /// `xccovLines` doesn't name, by their path in the project.
    private static func lines(
        of export: LLVMCoverage,
        notNamedIn xccovLines: LineCoverage,
        projectFiles: ProjectSourceFiles
    ) -> [(path: FilePath, lines: LLVMCoverage.Lines)] {
        let named = Set(xccovLines.files)
        return (export.data.first?.files ?? []).compactMap { file in
            projectFiles.pathInProject(file.filename)
                .flatMap { named.contains($0) ? nil : ($0, file.summary.lines) }
        }
    }

    /// One `llvm-cov export` of `builtProducts`, the binary of each product the coverage run built that exists, with
    /// the newest profile in the build folders of `derivedData`, the run's, or why it couldn't be had.
    private func export(
        _ configuration: MuterConfiguration,
        builtProducts: [String],
        derivedData: [String]
    ) async -> Result<Data, CoverageError> {
        let binaries = builtProducts.flatMap(binaries(of:))
        guard !binaries.isEmpty else {
            return .failure(.noBuiltProducts)
        }
        let buildFolders = await buildFolders(configuration, derivedData: derivedData)
        guard !buildFolders.isEmpty else {
            return .failure(.noXcodeBuildFolder)
        }
        guard let profile = await testProfileData(at: buildFolders) else {
            return .failure(.noProfileData(atPath: buildFolders.joined(separator: " or ")))
        }

        return await regionsExport(of: binaries, profile: profile)
    }

    /// The folders that can hold the coverage run's profile, the newest of which is the run's: `Build` in each of
    /// `derivedData`, the run's, and the folder above `BUILD_DIR`. Xcode keeps the profile in the result bundle's
    /// derived data even when `SYMROOT` or `BUILD_DIR` move the products, but with the products and their intermediate
    /// files when its Build Location setting is Custom or Shared Folder, which can leave an earlier run's profile in
    /// the derived data. A Swift package's scheme has no `BUILD_DIR`: `-showBuildSettings` prints no settings for it,
    /// saying "Supported platforms for the buildables in the current scheme is empty".
    private func buildFolders(_ configuration: MuterConfiguration, derivedData: [String]) async -> [String] {
        (derivedData.map { $0 + "/Build" } + [await buildDirectory(configuration)].compactMap(\.self))
            .reduce(into: []) { folders, folder in
                if !folders.contains(folder) { folders.append(folder) }
            }
    }

    /// llvm-cov's export of `binaries` with `profile`. llvm-cov reads a universal binary, as a build for every
    /// architecture makes, only for an architecture named, and then fails for a binary built only for another, as one
    /// for an Intel Mac's destination is. So one is named only if the export fails for want of it: this Mac's, whose
    /// code the tests ran.
    private func regionsExport(of binaries: [String], profile: String) async -> Result<Data, CoverageError> {
        // xcodebuild runs only on macOS, where xcrun runs the selected Xcode's llvm-cov.
        let llvmCov = (executable: "/usr/bin/xcrun", arguments: ["llvm-cov"])
        let export = await llvmCovExport(of: binaries, profile: profile, llvmCov: llvmCov)
        guard case let .failure(.llvmCovFailed(message)) = export, message.contains("universal binary") else {
            return export
        }

        return await llvmCovExport(of: binaries, profile: profile, llvmCov: llvmCov, architecture: architecture)
    }

    /// The binaries that hold the code of `product`, one the coverage run built: the product, unless it doesn't exist,
    /// and after it, the `<App>.debug.dylib` beside an app's executable, which holds the app's code in a Debug build.
    /// xccov lists a package's library as a framework that isn't built when the library is linked into its tests, and
    /// llvm-cov fails on a file that doesn't exist.
    private func binaries(of product: String) -> [String] {
        guard fileManager.fileExists(atPath: product) else {
            return []
        }
        let debugDylib = product + ".debug.dylib"
        return fileManager.fileExists(atPath: debugDylib) ? [product, debugDylib] : [product]
    }

    /// The folder above `BUILD_DIR`, which holds the coverage profile, under `ProfileData`, unless `SYMROOT` or
    /// `BUILD_DIR` moved the products out of the derived data. xcodebuild prints each setting indented, once per
    /// target. With `BUILD_DIR=…` among the arguments, it first echoes that as given, under "Build settings from
    /// command line:", so the search starts at the first target's block.
    func buildDirectory(_ configuration: MuterConfiguration) async -> String? {
        let settings: String? = await process().runProcess(
            url: configuration.testCommandExecutable,
            arguments: configuration.testCommandArguments + ["-showBuildSettings"]
        )
        return settings
            .map { settings in
                settings.range(of: "Build settings for action").map { String(settings[$0.lowerBound...]) } ?? settings
            }
            .flatMap { $0.firstCaptureOf(#"^\s*BUILD_DIR = (.+)$"#, options: .anchorsMatchLines) }
            .map(\.trimmed)
            .flatMap(\.nilIfEmpty)
            .flatMap { URL(fileURLWithPath: $0).deletingLastPathComponent().path }
    }

    private func runTestsWithCoverageEnabled(
        using configuration: MuterConfiguration
    ) async -> CommandResult? {
        await process().runCommand(
            url: configuration.testCommandExecutable,
            arguments: configuration.enableCoverageArguments,
            timeLimit: configuration.buildTimeout
        )
    }

    /// The `.xcresult` bundle whose path the coverage run printed, whatever its exit status.
    func resultBundle(printedBy testRun: CommandResult) -> String? {
        testRun.output.firstMatchOf("^.*.xcresult$", options: .anchorsMatchLines)
            .map(\.trimmed)
            .flatMap(\.nilIfEmpty)
    }

    private func runXccov(with result: String) async -> Data? {
        await process().runProcess(
            url: process().which("xcrun") ?? "",
            arguments: ["xccov", "view", "--report", "--json", result]
        )
    }

    /// The coverage of the project's own source files in `report`, xccov's JSON: the share of their lines the tests
    /// ran, and the files at or below `coverageThreshold`, by their path in the project. Only targets other than tests
    /// count, and of their files only the project's own: the report also covers the packages the project depends on,
    /// and files Xcode generates. Fails if the report can't be read, or names none of the project's files.
    static func coverage(
        fromReport report: Data,
        projectRoot: String,
        coverageThreshold: Double
    ) -> Result<LineCoverage, CoverageError> {
        guard let coverageReport = CoverageReport(json: report) else {
            return .failure(.build)
        }

        return coverage(
            of: coverageReport,
            projectRoot: projectRoot,
            buildFolders: coverageReport.derivedData,
            coverageThreshold: coverageThreshold
        )
    }

    /// `buildFolders` are the derived data, whose files never count: `-derivedDataPath` can put it in the project.
    private static func coverage(
        of report: CoverageReport,
        projectRoot: String,
        buildFolders: [FilePath],
        coverageThreshold: Double
    ) -> Result<LineCoverage, CoverageError> {
        let projectFiles = ProjectSourceFiles(root: projectRoot, buildFolders: buildFolders)
        // A file built into several targets, such as an app and its extension, counts once, with the most of its lines
        // the tests ran in any of them.
        let files = Dictionary(
            report.targets
                .excludeTestTargets()
                .flatMap(\.files)
                .compactMap { file in projectFiles.pathInProject(file.path).map { ($0, file) } }
        ) { $0.coveredLines >= $1.coveredLines ? $0 : $1 }
        .sorted { $0.key < $1.key }
        // xccov's report of a package tested through xcodebuild lists only its tests' files, so `run` reads llvm-cov's
        // export instead.
        guard !files.isEmpty else {
            return .failure(.noProjectFilesInXccovReport)
        }

        let lines = files.map(\.value.executableLines).reduce(0, +)
        let coveredLines = files.map(\.value.coveredLines).reduce(0, +)
        let filesWithoutCoverage = files
            .filter {
                ProjectSourceFiles.hasNoCoverage(
                    covered: $0.value.coveredLines,
                    of: $0.value.executableLines,
                    threshold: coverageThreshold
                )
            }
            .map(\.key)

        return .success(LineCoverage(
            lines: lines,
            coveredLines: coveredLines,
            filesWithoutCoverage: filesWithoutCoverage,
            files: files.map(\.key)
        ))
    }
}
