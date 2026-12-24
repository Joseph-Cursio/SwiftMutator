import Foundation

/// Refuses a test plan whose copy of the project isn't there, and a `swift test` plan whose mutated code was made by a
/// SwiftMutator from before the active-mutant file. It reads the mutated project's files, so it comes after
/// `LockMutatedProject`: until then another run of the project could be removing them, or copying and rewriting them.
/// A plan whose code writes no activation marker still runs: its runs show nothing (`TestRun.activated`), so its
/// verdicts stand as they would have.
struct CheckTestPlanCode: MutationStep {
    @Dependency(\.fileManager)
    private var fileManager: FileSystemManager

    func run(with state: AnyMutationTestState) throws -> [MutationTestState.Change] {
        let plan = state.runOptions.testPlanURL?.path ?? ""
        let copy = state.mutatedProjectDirectoryURL.path
        guard fileManager.fileExists(atPath: copy) else {
            throw TestPlanRefused(path: plan, reason: .copyMissing(path: copy))
        }
        if codePredatesTheActiveMutantFile(in: state.mutationMapping, testedWith: state.muterConfiguration) {
            throw TestPlanRefused(path: plan, reason: .codeTooOld(mutatedProject: copy))
        }
        return []
    }

    /// Whether the plan's code was made before the active-mutant file, and is tested with `swift test`. Such a run
    /// names its mutant in the file `activeMutantFileKey` names, which code made by an older SwiftMutator never reads.
    /// Every file in a plan was made by one SwiftMutator, so the first file that settles it decides: one naming the key
    /// reads the file; one holding a mutant's switch without it predates it. Files with neither, as a file that
    /// couldn't be rewritten, settle nothing. Other test commands still switch each mutant on through its own variable,
    /// which older code reads too.
    private func codePredatesTheActiveMutantFile(
        in mappings: [SchemataMutationMapping],
        testedWith configuration: MuterConfiguration
    ) -> Bool {
        guard configuration.buildSystem == .swift else { return false }
        for mapping in mappings where !mapping.isEmpty {
            guard let data = fileManager.contents(atPath: mapping.filePath) else { continue }
            let code = String(lossyUTF8: data)
            if code.contains(activeMutantFileKey) { return false }
            if mapping.mutationSchemata.contains(where: { code.contains("\"\($0.id)\"") }) { return true }
        }
        return false
    }
}
