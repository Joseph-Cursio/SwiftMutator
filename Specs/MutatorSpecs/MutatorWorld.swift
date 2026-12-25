import Foundation
import Gherkin
@testable import muterCore

/// What one scenario has set up and found. Each scenario gets its own, and nothing in it is shared, so scenarios can
/// run in parallel. It uses the real dependencies, and never changes `current`: a run of mutants gets a `World` of its
/// own (`ScenarioRun`).
final class MutatorWorld {
    /// What the file a scenario writes is called, in the folder a `When` step makes for it.
    static let fileName = "File.swift"

    /// The text of the file `Given the Swift file:` wrote.
    private var code: String?
    /// The configuration the operators are given: the default one, but for what a `Given` step set.
    private var configuration = MuterConfiguration()
    /// What the build compiles with, as far as `Given` steps say; nil, as in a run that couldn't tell, if none does.
    private var build: ScenarioBuild?
    /// What the tests ran of the file, as far as `Given` steps say; no coverage if none does.
    private var coverage = ScenarioCoverage()
    /// What becomes of the file, once `When the run chooses the files to mutate` has said.
    private var choice: ScenarioCoverage.Choice?
    /// The mutants the `When` step found, in the order of the file: by line, then column.
    private(set) var mutants: [MutationSchema]?
    /// The mutants it found and dropped, in the same order. Nil too when discovery stopped, with nothing to mutate, as
    /// it then only announces what it dropped.
    private var droppedMutants: [DroppedMutant]?
    /// The test run a scenario about its outcome describes.
    var testRun = ScenarioTestRun()
    /// The mutants' results a scenario about the reports describes, and the reports made of them.
    var report = ScenarioReport()
    /// The run a scenario about testing its mutants describes, and what it did.
    var run = ScenarioRun()
    /// What `When {word} is given as the threshold`, or as a limit, gives.
    private var given: (setting: ScenarioSetting, text: String)?

    /// A `When` step that gives `text` for `setting`, to no run.
    func give(_ text: String, for setting: ScenarioSetting) throws {
        try expect(!report.check.isDescribed, "An earlier step is about a run, which this isn't.")
        try expect(given == nil, "An earlier step gives \(given?.text ?? "another value").")
        given = (setting, text)
    }

    /// A `Given` step about what a run is judged by, which adds to what the steps before it said.
    func describeCheck(_ change: (inout ScenarioCheck) throws -> Void) throws {
        try expect(given == nil, "An earlier step gives \(given?.text ?? "a value") to no run, but this is about one.")
        try report.describeCheck(change)
    }

    /// What the `When` step gave for `setting`, or a failure saying that none came first.
    func requireGiven(for setting: ScenarioSetting) throws -> String {
        guard let given, given.setting == setting else {
            throw StepFailure("Nothing is given for \(setting.flag): a When step must come before this.")
        }
        return given.text
    }

    /// `Given the Swift file:`.
    func write(_ text: String) {
        code = text
    }

    /// `Given excludeCalls lists {string}`: `names`, separated by commas, as `muter.conf.yml`'s `excludeCalls`. After a
    /// `When` step it would change nothing, so there it fails, as it does with no name.
    func excludeCalls(_ names: String) throws {
        try requireNothingFound()
        let list = names.split(separator: ",", omittingEmptySubsequences: false)
            .map { MutatorSteps.collapsingWhitespace(String($0)) }
        guard !list.contains("") else {
            throw StepFailure("excludeCalls needs the names of calls, separated by commas, not \"\(names)\".")
        }
        configuration.excludeCallList = list
    }

    /// A `Given` step about the build, which adds to what the steps before it said.
    func describeBuild(_ change: (inout ScenarioBuild) throws -> Void) throws {
        try requireNothingFound()
        var described = build ?? ScenarioBuild()
        try change(&described)
        build = described
    }

    /// A `Given` step about what the tests ran, which adds to what the steps before it said.
    func describeCoverage(_ change: (inout ScenarioCoverage) throws -> Void) throws {
        try requireNothingFound()
        try change(&coverage)
    }

    /// `Given coverageThreshold is {int}`: a percentage from 0 to 100, as `muter.conf.yml` takes it.
    func setCoverageThreshold(_ percent: Int) throws {
        try requireNothingFound()
        try expect((0...100).contains(percent), "coverageThreshold is from 0 to 100, not \(percent).")
        configuration.coverageThreshold = Double(percent)
    }

    /// `When the run chooses the files to mutate`: whether the scenario's file is one, by the coverage of its lines.
    func chooseFiles() async throws {
        guard let code else {
            throw StepFailure("There is no Swift file: `Given the Swift file:` must come first.")
        }
        try expect(!coverage.isAboutCode, "Files are chosen by their lines, not by code the tests never ran.")
        try expect(
            build == nil && configuration.excludeCallList.isEmpty,
            "The build and excludeCalls don't decide which files a run chooses."
        )
        choice = try await coverage.choice(of: code, with: configuration)
    }

    /// What becomes of the file, or a failure saying no `When` step chose.
    func requireChoice() throws -> ScenarioCoverage.Choice {
        guard let choice else {
            throw StepFailure("No file is chosen yet: `When the run chooses the files to mutate` must come first.")
        }
        return choice
    }

    /// `When {word} looks for mutants`: what a run's discovery finds in the file with the operator named `name` alone,
    /// and the coverage the `Given` steps describe. It reads what discovery keeps of one file, which it has even when
    /// nothing is left to mutate.
    func findMutants(by name: String) throws {
        guard let operatorId = MutationOperator.Id(rawValue: name) else {
            throw StepFailure("No operator is named \"\(name)\". The operators are \(MutationOperator.Id.description).")
        }
        let url = try writeFile()
        let folder = url.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: folder) }
        guard let prepared = PrepareSourceCode().prepareSourceCode(url.path) else {
            throw StepFailure("The Swift file couldn't be prepared as a run prepares it.")
        }
        let scope = DiscoverMutationPoints.Scope(
            operators: [operatorId],
            configuration: configuration,
            projectRoot: folder,
            buildConditions: build?.conditions(ofFile: Self.fileName)
        )
        let found = DiscoverMutationPoints().discoverNewSchemataMappings(
            in: scope,
            inFile: prepared,
            coverage: try coverageOfTheFile(at: url).coverage(ofFile: url.path)
        )
        mutants = Self.inFileOrder(found.mappings.flatMap(\.mutationSchemata), by: \.position)
        droppedMutants = Self.inFileOrder(found.dropped, by: \.position)
    }

    /// `When every operator looks for mutants`: a run's discovery of the file, with every operator.
    func discoverMutants() async throws {
        let url = try writeFile()
        let folder = url.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: folder) }
        let state = MutationTestState()
        state.mutationOperatorList = .allOperators
        state.muterConfiguration = configuration
        state.sourceFileCandidates = [url.path]
        state.mutatedProjectDirectoryURL = folder
        state.projectCoverage = Coverage(functionsCoverage: try coverageOfTheFile(at: url))
        droppedMutants = nil
        state.buildConditions = build?.conditions(ofFile: Self.fileName)
        do {
            state.apply(try await DiscoverMutationPoints().run(with: state))
            droppedMutants = Self.inFileOrder(state.droppedMutants, by: \.position)
        } catch MuterError.noMutationPointsDiscovered {
            // Discovery stops a run with nothing to mutate, and a scenario may expect nothing. Only this error: any
            // other means discovery didn't finish, and read as no mutants it would let `there are no mutants` pass.
        }
        mutants = Self.inFileOrder(state.mutationMapping.flatMap(\.mutationSchemata), by: \.position)
    }

    /// The coverage of the scenario's file, written at `url`, for a `When` step that looks for mutants in it.
    private func coverageOfTheFile(at url: URL) throws -> FunctionsCoverage {
        try expect(!coverage.isAboutTheFile, "The file's lines decide only whether a run chooses it.")
        try expect(
            configuration.coverageThreshold == MuterConfiguration().coverageThreshold,
            "coverageThreshold decides only whether a run chooses the file."
        )
        return try coverage.functions(ofFileAt: url.path, text: code ?? "")
    }

    /// Writes the scenario's file to a new temporary folder of its own, for a `When` step to read and then remove:
    /// preparing a file scans the rest of its folder for imports of Foundation, and the temporary folder can hold
    /// anything.
    private func writeFile() throws -> URL {
        guard let code else {
            throw StepFailure("There is no Swift file: `Given the Swift file:` must come first.")
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("muterSpecs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(Self.fileName)
        try code.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// The mutants a `When` step found, or a failure saying no `When` step came first.
    func requireMutants() throws -> [MutationSchema] {
        guard let mutants else {
            throw StepFailure("Nothing has looked for mutants: a When step must come before this.")
        }
        return mutants
    }

    /// The mutants a `When` step found and dropped, or a failure saying why that isn't known.
    func requireDroppedMutants() throws -> [DroppedMutant] {
        _ = try requireMutants()
        guard let droppedMutants else {
            throw StepFailure(
                "Discovery stopped, as no mutant was left, so what it dropped isn't known. Let one operator look, or "
                    + "add code that keeps a mutant."
            )
        }
        return droppedMutants
    }

    /// A `Given` step after a `When` would change nothing, and a reader would think it had.
    private func requireNothingFound() throws {
        guard mutants == nil, choice == nil else {
            throw StepFailure("The mutants or files are already found: this must come before the When step.")
        }
    }

    /// `mutants` by line, then column, those at one place in the order they came.
    private static func inFileOrder<Mutant>(
        _ mutants: [Mutant],
        by position: (Mutant) -> MutationPosition
    ) -> [Mutant] {
        mutants.enumerated()
            .map { (place: position($0.element), offset: $0.offset, mutant: $0.element) }
            .sorted { lhs, rhs in
                (lhs.place.line, lhs.place.column, lhs.offset) < (rhs.place.line, rhs.place.column, rhs.offset)
            }
            .map(\.mutant)
    }
}
