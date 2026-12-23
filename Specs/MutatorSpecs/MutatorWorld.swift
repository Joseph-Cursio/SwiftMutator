import Foundation
import Gherkin
@testable import muterCore
import SwiftParser

/// What one scenario has set up and found. Each scenario gets its own, and nothing in it is shared, so scenarios can
/// run in parallel. It uses the real `World`, and never changes `current`.
final class MutatorWorld {
    /// Where the file a scenario writes is, as a report would name it.
    static let filePath = "/project/Sources/File.swift"

    /// The text of the file `Given the Swift file:` wrote.
    private(set) var code: String?
    /// That file, parsed.
    private(set) var file: SourceCodeInfo?
    /// The configuration the operators are given: the default one, but for what a `Given` step set.
    private var configuration = MuterConfiguration()
    /// The mutants the `When` step found, in the order of the file: by line, then column.
    private(set) var mutants: [MutationSchema]?

    /// `Given the Swift file:`.
    func write(_ text: String) {
        code = text
        file = SourceCodeInfo(path: Self.filePath, code: Parser.parse(source: text))
    }

    /// `Given excludeCalls lists {string}`: `names`, separated by commas, as `muter.conf.yml`'s `excludeCalls`. After a
    /// `When` step it would change nothing, so there it fails, as it does with no name.
    func excludeCalls(_ names: String) throws {
        guard mutants == nil else {
            throw StepFailure("The mutants are already found: this must come before the When step.")
        }
        let list = names.split(separator: ",", omittingEmptySubsequences: false)
            .map { MutatorSteps.collapsingWhitespace(String($0)) }
        guard !list.contains("") else {
            throw StepFailure("excludeCalls needs the names of calls, separated by commas, not \"\(names)\".")
        }
        configuration.excludeCallList = list
    }

    /// `When {word} looks for mutants`: the operator named `name` walks the file, with no coverage.
    func findMutants(by name: String) throws {
        let source = try requireFile()
        guard let operatorId = MutationOperator.Id(rawValue: name) else {
            throw StepFailure("No operator is named \"\(name)\". The operators are \(MutationOperator.Id.description).")
        }
        let visitor = operatorId.visitor(configuration, source, .empty)
        visitor.walk(source.code)
        mutants = Self.inFileOrder(visitor.schemataMappings.mutationSchemata)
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
        let url = folder.appendingPathComponent("File.swift")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try code.write(to: url, atomically: true, encoding: .utf8)
        let state = MutationTestState()
        state.mutationOperatorList = .allOperators
        state.muterConfiguration = configuration
        state.sourceFileCandidates = [url.path]
        do {
            state.apply(try await DiscoverMutationPoints().run(with: state))
        } catch MuterError.noMutationPointsDiscovered {
            // Discovery stops a run with nothing to mutate, and a scenario may expect nothing. Only this error: any
            // other means discovery didn't finish, and read as no mutants it would let `there are no mutants` pass.
        }
        mutants = Self.inFileOrder(state.mutationMapping.flatMap(\.mutationSchemata))
    }

    /// The mutants a `When` step found, or a failure saying no `When` step came first.
    func requireMutants() throws -> [MutationSchema] {
        guard let mutants else {
            throw StepFailure("Nothing has looked for mutants: a When step must come before this.")
        }
        return mutants
    }

    private static let noFile = StepFailure("There is no Swift file: `Given the Swift file:` must come first.")

    private func requireFile() throws -> SourceCodeInfo {
        guard let file else {
            throw Self.noFile
        }
        return file
    }

    /// `mutants` by line, then column, those at one place in the order they came.
    private static func inFileOrder(_ mutants: [MutationSchema]) -> [MutationSchema] {
        mutants.enumerated()
            .sorted { lhs, rhs in
                (lhs.element.position.line, lhs.element.position.column, lhs.offset)
                    < (rhs.element.position.line, rhs.element.position.column, rhs.offset)
            }
            .map(\.element)
    }
}
