struct ProjectMappings: MutationStep {
    @Dependency(\.events)
    private var events: RunEvents

    func run(with state: AnyMutationTestState) throws -> [MutationTestState.Change] {
        // A shard says how many mutants the plan holds, and how many of them it tests, as a run's shard says it.
        if let shard = state.shardSelection {
            events.send(.mutantsSelected(sample: state.sampleSelection, shard: shard, mutations: state.mutationMapping))
        } else {
            events.send(.mutationsDiscoveryFinished(state.mutationMapping))
        }

        return []
    }
}
