import Foundation

/// Names the mutated project, beside the project: `<project>_mutated.noindex`, `<project>_mutant.noindex` for a run of
/// one mutant (`--mutant`), or `<project>_plan.noindex` for `mutate-without-running`'s test plan, as
/// `MutatedProjectNames.copy(of:kind:)` gives them. The last two copies, their locks and their clean-up are their own,
/// so a run never removes a test plan's copy, which may have been fixed by hand, and each can run while another run of
/// the project tests.
struct CreateMutatedProjectDirectoryURL: MutationStep {
    func run(
        with state: AnyMutationTestState
    ) throws -> [MutationTestState.Change] {
        let options = state.runOptions
        let copy = MutatedProjectNames.copy(
            of: state.projectDirectoryURL,
            kind: options.mutant != nil ? .oneMutant : options.createTestPlan ? .testPlan : .run
        )
        return [.tempDirectoryUrlCreated(URL(fileURLWithPath: copy.path))]
    }
}
