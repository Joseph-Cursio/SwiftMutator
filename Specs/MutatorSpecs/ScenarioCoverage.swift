import Foundation
import Gherkin
@testable import muterCore

/// What a scenario says the tests ran of the file, in the coverage run that comes before any mutant is made.
struct ScenarioCoverage {
    /// What a run makes of the file.
    enum Choice {
        case mutated, leftOut
    }

    /// How many of a file's lines the tests ran.
    private struct LineCount {
        let covered: Int
        let count: Int

        /// llvm-cov's summary of the file at `path`, as its JSON export has it.
        func summary(ofFileAt path: String) -> [String: Any] {
            ["filename": path, "summary": ["lines": ["count": count, "covered": covered]]]
        }
    }

    /// The folder of the project that holds the scenario's file and one the tests ran all of, so that a run always has
    /// a file to mutate.
    private static let folder = "Sources/Lib"

    /// The code no test ran, as the file writes it.
    private var neverRun: [String] = []
    /// How many lines of the file the tests ran, of how many they could.
    private var lines: LineCount?
    /// Whether the coverage data doesn't name the file.
    private var isUnnamed = false

    /// Whether a step says which code never ran, or what is known of the file as a whole.
    var isAboutCode: Bool { !neverRun.isEmpty }
    var isAboutTheFile: Bool { lines != nil || isUnnamed }

    mutating func neverRan(_ code: String) throws {
        try expect(!code.allSatisfy(\.isWhitespace), "This needs the code the tests never ran.")
        try expect(!neverRun.contains(code), "An earlier step says that the tests never ran \"\(code)\".")
        neverRun.append(code)
    }

    mutating func ran(_ covered: Int, of count: Int) throws {
        try expect(!isAboutTheFile, "An earlier step says what is known of the file.")
        try expect(covered <= count, "The tests can't run \(covered) of \(count) lines.")
        lines = LineCount(covered: covered, count: count)
    }

    mutating func leaveOutTheFile() throws {
        try expect(!isAboutTheFile, "An earlier step says what is known of the file.")
        isUnnamed = true
    }

    /// The coverage of the file at `path`, whose text is `text`: each piece of code no test ran as a region of its own
    /// that ran 0 times, inside one over the whole file that ran once, as a function's body is around its pieces.
    /// Without any, no coverage, as in a run with `--skip-coverage`.
    func functions(ofFileAt path: String, text: String) throws -> FunctionsCoverage {
        guard isAboutCode else { return .null }
        let end = Self.point(at: text.endIndex, in: text)
        let ran = Region(lineStart: 1, columnStart: 1, lineEnd: end.line, columnEnd: end.column, executionCount: 1)
        let functions = try ([ran] + neverRun.map { try Self.region(of: $0, in: text) }).map { region in
            Function(filenames: [path], regions: [region])
        }
        return FunctionsCoverage(from: LLVMCoverage(data: [LLVMCoverageData(functions: functions)]))
    }

    /// What a run makes of a file that holds `text`, by llvm-cov's export and the run's own choice of files.
    func choice(of text: String, with configuration: MuterConfiguration) async throws -> Choice {
        try expect(isAboutTheFile, "A Given step must say how many of the file's lines the tests ran.")
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("muterSpecs-\(UUID().uuidString)")
            .resolvingSymlinksInPath()
        let sources = root.appendingPathComponent(Self.folder)
        try FileManager.default.createDirectory(at: sources, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = sources.appendingPathComponent(MutatorWorld.fileName)
        let otherFile = sources.appendingPathComponent("Covered.swift")
        try text.write(to: file, atomically: true, encoding: .utf8)
        try "func ran() {}\n".write(to: otherFile, atomically: true, encoding: .utf8)

        let summaries = [LineCount(covered: 1, count: 1).summary(ofFileAt: otherFile.path)]
            + (lines.map { [$0.summary(ofFileAt: file.path)] } ?? [])
        let export = ["functions": [], "files": summaries]
        let read = SwiftCoverage.coverage(
            fromExport: try JSONSerialization.data(withJSONObject: ["data": [export]]),
            projectRoot: root.path,
            coverageThreshold: configuration.coverageThreshold
        )
        let state = MutationTestState()
        state.muterConfiguration = configuration
        state.mutatedProjectDirectoryURL = root
        state.candidatePaths = [MutatorWorld.fileName, "Covered.swift"].map { "\(Self.folder)/\($0)" }
        state.projectCoverage = try read.get()
        do {
            state.apply(try await DiscoverSourceFiles().run(with: state))
        } catch MuterError.noSourceFilesDiscovered {
            // With coverageThreshold at 100 the other file is left out too, and a run with no file to mutate stops.
        }
        return state.sourceFileCandidates.contains(file.path) ? .mutated : .leftOut
    }

    /// The region of `code` in `text`, which must hold it once, or a step would mean code its reader can't tell.
    private static func region(of code: String, in text: String) throws -> Region {
        let places = text.components(separatedBy: code).count - 1
        guard places == 1, let range = text.range(of: code) else {
            throw StepFailure("The file must hold \"\(code)\" exactly once, and holds it \(places) times.")
        }
        let start = point(at: range.lowerBound, in: text)
        let end = point(at: range.upperBound, in: text)
        return Region(lineStart: start.line, columnStart: start.column, lineEnd: end.line, columnEnd: end.column)
    }

    /// The line and column of `index`, from 1, as llvm-cov counts them: a column for each byte.
    private static func point(at index: String.Index, in text: String) -> (line: Int, column: Int) {
        let before = text[..<index].split(separator: "\n", omittingEmptySubsequences: false)
        return (before.count, (before.last?.utf8.count ?? 0) + 1)
    }
}
