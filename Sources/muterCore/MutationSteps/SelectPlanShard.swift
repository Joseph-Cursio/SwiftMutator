import Foundation

/// `run-without-mutating --shard`: keeps only the test plan's mutants in the shard, as `run --shard` keeps only those
/// of discovery, by the same rule (`Shard.holds`), so that every shard of one plan tests its own part of it and
/// `report` merges them. Of the plan's mutants of code no test ran, it keeps those the shard records by the rule a
/// run's shard records them by (`ShardSelection.recordsUncoveredMutant(at:)`). With a baseline file, the mutants of the
/// other shards are those it left out, which the baseline file's entries for them are paired with. A shard that holds
/// none of the plan's mutants ends the run before the copy is locked, as `EmptyShard` does a run's. It reads only the
/// plan, and runs once `LoadMuterTestPlan` has read it.
struct SelectPlanShard: MutationStep {
    func run(with state: AnyMutationTestState) throws -> [MutationTestState.Change] {
        guard let shard = state.runOptions.shard else { return [] }
        let all = state.mutationMapping
        let (kept, selection) = all.keepingOnly(shard, under: state.mutatedProjectDirectoryURL)
        guard !kept.isEmpty else {
            throw EmptyShard(
                shard: shard,
                mutantsInAllShards: selection.mutantsInAllShards,
                sample: state.sampleSelection.flatMap { $0.isPartial ? $0 : nil },
                ofTestPlan: true
            )
        }
        var changes: [MutationTestState.Change] = [.mutationMappingsDiscovered(kept), .shardSelected(selection)]
        let uncovered = state.uncoveredMutants.map { mutants in
            (
                kept: mutants.filter { selection.recordsUncoveredMutant(at: $0.key) },
                leftOut: mutants.filter { !selection.recordsUncoveredMutant(at: $0.key) }
            )
        }
        if let uncovered {
            changes.append(.mutantsNotCovered(uncovered.kept))
        }
        let project = state.projectDirectoryURL.path
        let unselected = DiscoverMutationPoints.unselectedMutants(of: all, keeping: kept, state: state)
            + (state.muterConfiguration.gates.baseline == nil ? [] : (uncovered?.leftOut ?? []).map {
                UnselectedMutant(
                    key: $0.key,
                    snapshot: $0.snapshot,
                    originalProjectPath: RepoRelativePath.resolve($0.key.path, under: project)
                )
            })
        if !unselected.isEmpty {
            changes.append(.mutantsNotSelected(unselected))
        }
        return changes
    }
}
