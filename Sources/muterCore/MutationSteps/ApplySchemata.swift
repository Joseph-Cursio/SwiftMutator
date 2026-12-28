import Foundation
import SwiftParser

struct ApplySchemata: MutationStep {
    @Dependency(\.writeFile)
    private var writeFile: WriteFile

    func run(
        with state: AnyMutationTestState
    ) async throws -> [MutationTestState.Change] {
        var preparedSources: [FilePath: String] = [:]
        for mutationMap in state.mutationMapping {
            // Mappings are keyed by code-block position and text (`CodeBlockKey`), so a
            // fresh parse of the file matches them as well as the discovery tree would.
            let prepared: String
            if let cached = state.sourceCodeByFilePath[mutationMap.filePath] {
                prepared = cached.description
            } else if let loaded = loadSourceCode(from: mutationMap.filePath) {
                prepared = loaded
            } else if mutationMap.isEmpty {
                continue
            } else {
                // Its mutants would still be tested, with no switch in the code: every one would survive.
                throw MuterError.literal(reason: Self.couldNotRead(mutationMap))
            }

            let newFile = await Self.rewritten(prepared, with: mutationMap)

            do {
                try writeFile(
                    newFile,
                    mutationMap.filePath
                )
            } catch {
                throw MuterError.literal(reason: error.localizedDescription)
            }

            if !mutationMap.isEmpty {
                preparedSources[mutationMap.filePath] = prepared
            }
        }

        return preparedSources.isEmpty ? [] : [.preparedSourcesKept(preparedSources)]
    }

    /// `prepared`, a file's code as discovery prepared it, with the switches of `mapping`'s mutants, and the
    /// environment cache they read if it has any. A file's rewrite starts from this code, so a rewrite can leave a
    /// mutant out. Each mutant of a list is an `else if` inside the one before, and walking the rewritten file, as
    /// writing it out does, recurses once per level, so it has a large stack: a task's ran out at about 520 mutants in
    /// one list in a debug build, or about 4,500 in a release one.
    static func rewritten(_ prepared: String, with mapping: SchemataMutationMapping) async -> String {
        await Thread.withALargeStack {
            MuterRewriter(mapping).visit(Parser.parse(source: prepared)).description
        }
    }

    /// Why a file with mutants that can't be read, or isn't UTF-8, stops the run.
    static func couldNotRead(_ mapping: SchemataMutationMapping) -> String {
        let count = mapping.mutationSchemata.count
        return """
        SwiftMutator could not read \(mapping.filePath), or it isn't UTF-8, so it could not insert the \
        \(count == 1 ? "switch of the mutant" : "switches of the \(count) mutants") it found there. \
        Their tests would run without them, and every one would survive.
        """
    }

    private func loadSourceCode(from path: String) -> String? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }
}
