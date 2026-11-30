import Foundation

/// `mutate-without-running`: refuses to make the test plan again when the copy it would remove holds a fix by hand.
/// The last plan is the one at the project's root, `muter-mappings.json`, which this run would replace. When that plan
/// names this copy and records its files with mutants (`mutatedFiles`), a file of them that the copy no longer holds as
/// the plan left it, changed or removed, is a fix by hand, which `PlanCopyFixedByHand` names. A plan that can't be
/// read, that names another copy, or that records no such files, as one in format 0, shows no fix, and the copy is
/// removed as before. A fix to a file without mutants isn't seen. It runs once the copy is locked, so no other run is
/// rewriting it, and before `PreviousRunCleanUp` removes it. `--discard-fixes` drops it.
struct CheckPlanCopyForFixes: MutationStep {
    @Dependency(\.fileManager)
    private var fileManager: FileSystemManager

    func run(with state: AnyMutationTestState) throws -> [MutationTestState.Change] {
        let copy = state.mutatedProjectDirectoryURL
        guard fileManager.fileExists(atPath: copy.path) else { return [] }
        let project = state.projectDirectoryURL
        let planPath = project.appendingPathComponent("muter-mappings").appendingPathExtension("json").path
        guard let data = fileManager.contents(atPath: planPath),
              let plan = try? TestPlanCoding.read(data, path: planPath, under: project),
              plan.mutatedProjectURL.standardized.path == copy.standardized.path,
              let recorded = plan.mutatedFiles
        else { return [] }
        let fixed = recorded.keys.sorted().filter { path in
            guard let contents = fileManager.contents(atPath: copy.appendingPathComponent(path).path) else {
                return true
            }
            return FileDigest.sha256(of: contents) != recorded[path]
        }
        guard !fixed.isEmpty else { return [] }
        // As the plan-made message named it: in full with `--project-folder`.
        let named = state.runOptions.projectFolder != nil ? copy.path : RelativePath.from(project, to: copy)
        throw PlanCopyFixedByHand(copy: named, files: fixed)
    }
}
