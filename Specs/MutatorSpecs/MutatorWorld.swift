import Foundation
import Gherkin
@testable import muterCore
import SwiftParser

/// What one scenario has set up and found. Each scenario gets its own, and nothing in it is shared, so scenarios can
/// run in parallel. It uses the real `World`, and never changes `current`.
final class MutatorWorld {
    /// Where the file a scenario writes is, as a report would name it.
    static let filePath = "/project/Sources/File.swift"
    /// What the file is called in the folder `When every operator looks for mutants` writes it to.
    static let fileName = "File.swift"

    /// The text of the file `Given the Swift file:` wrote.
    private(set) var code: String?
    /// That file, parsed.
    private(set) var file: SourceCodeInfo?
    /// The configuration the operators are given: the default one, but for what a `Given` step set.
    private var configuration = MuterConfiguration()
    /// What the build compiles with, as far as `Given` steps say; nil, as in a run that couldn't tell, if none does.
    private var build: ScenarioBuild?
    /// The mutants the `When` step found, in the order of the file: by line, then column.
    private(set) var mutants: [MutationSchema]?
    /// The mutants it found and dropped, in the same order. Nil too when discovery stopped, with nothing to mutate, as
    /// it then only announces what it dropped.
    private var droppedMutants: [DroppedMutant]?

    /// `Given the Swift file:`.
    func write(_ text: String) {
        code = text
        file = SourceCodeInfo(path: Self.filePath, code: Parser.parse(source: text))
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

    /// `When {word} looks for mutants`: the operator named `name` walks the file, with no coverage.
    func findMutants(by name: String) throws {
        let source = try requireFile()
        guard let operatorId = MutationOperator.Id(rawValue: name) else {
            throw StepFailure("No operator is named \"\(name)\". The operators are \(MutationOperator.Id.description).")
        }
        let visitor = operatorId.visitor(configuration, source, .empty)
        visitor.inactiveRegions = build?.conditions(ofFile: Self.fileName)
            .conditions(ofFile: Self.fileName)
            .inactiveRegions(in: source.code) ?? []
        visitor.walk(source.code)
        // As discovery does, once it has a file's mutants.
        var found = visitor.schemataMappings
        let nested = found.dropNestedSchemataInOpaqueBodies(of: source.code)
            .map { DroppedMutant($0, path: Self.fileName, reason: .nestedInAnOpaqueBody) }
        mutants = Self.inFileOrder(found.mutationSchemata, by: \.position)
        droppedMutants = Self.inFileOrder(visitor.droppedMutants + nested, by: \.position)
    }

    /// `When every operator looks for mutants`: a run's discovery of the file, written to a file of its own, with
    /// every operator.
    func discoverMutants() async throws {
        guard let code else {
            throw Self.noFile
        }
        // In a folder of its own: preparing a file scans the rest of its folder for imports of Foundation, and the
        // temporary folder can hold anything.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("muterSpecs-\(UUID().uuidString)")
        let url = folder.appendingPathComponent(Self.fileName)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try code.write(to: url, atomically: true, encoding: .utf8)
        let state = MutationTestState()
        state.mutationOperatorList = .allOperators
        state.muterConfiguration = configuration
        state.sourceFileCandidates = [url.path]
        state.mutatedProjectDirectoryURL = folder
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
        guard mutants == nil else {
            throw StepFailure("The mutants are already found: this must come before the When step.")
        }
    }

    private static let noFile = StepFailure("There is no Swift file: `Given the Swift file:` must come first.")

    private func requireFile() throws -> SourceCodeInfo {
        guard let file else {
            throw Self.noFile
        }
        return file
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
