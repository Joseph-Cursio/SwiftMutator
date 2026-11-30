import Foundation
@testable import muterCore
import SwiftParser
import XCTest

/// `run-without-mutating --shard` keeps the plan's mutants of its shard, by the rule `run --shard` keeps a discovery's.
final class SelectPlanShardTests: MuterTestCase {
    private let sut = SelectPlanShard()
    private let copy = URL(fileURLWithPath: "/path/to/project_mutated")

    func test_withoutAShard_nothingChanges() throws {
        let state = makeState(shard: nil)

        XCTAssertEqual(try sut.run(with: state), [])
    }

    // Each shard keeps its own part, as `keepingOnly` splits it, and between them every mutant once.
    func test_eachShard_keepsItsPartOfThePlan_asARunsShardWould() throws {
        var tested: [String] = []
        for index in 1...2 {
            let state = makeState(shard: Shard(index: index, count: 2))
            let (kept, selection) = state.mutationMapping.keepingOnly(Shard(index: index, count: 2), under: copy)
            guard !kept.isEmpty else { continue }

            let changes = try sut.run(with: state)

            XCTAssertEqual(changes.first, .mutationMappingsDiscovered(kept))
            XCTAssertTrue(changes.contains(.shardSelected(selection)), "\(changes)")
            tested += kept.flatMap(\.mutationSchemata).map(\.id)
        }
        let all = makeState(shard: nil).mutationMapping.flatMap(\.mutationSchemata).map(\.id)
        XCTAssertEqual(tested.sorted(), all.sorted())
    }

    // The plan's mutants of code no test ran go to the shard that records them, so merged shards record each once;
    // with a baseline file, the others are left out, and paired with its entries for them.
    func test_theMutantsOfCodeNoTestRan_areSplitByTheShardsRule() throws {
        let uncovered = (1...12).map { line in
            UncoveredMutant(
                key: MutantKey(
                    path: "Sources/New.swift", mutationOperatorId: .ror, line: line, column: 9, occurrence: 0
                ),
                snapshot: .make(before: "<", after: ">", description: "changed < to >")
            )
        }
        var recorded: [UncoveredMutant] = []
        for index in 1...2 {
            let state = makeState(shard: Shard(index: index, count: 2))
            state.muterConfiguration.gates = RunGates(baseline: "muter.baseline.yml")
            state.apply([.mutantsNotCovered(uncovered)])
            guard !state.mutationMapping.keepingOnly(Shard(index: index, count: 2), under: copy).mappings.isEmpty
            else { continue }

            state.apply(try sut.run(with: state))

            let kept = try XCTUnwrap(state.uncoveredMutants)
            recorded += kept
            let leftOut = state.unselectedMutants.filter { $0.key.path == "Sources/New.swift" }
            XCTAssertEqual(Set(leftOut.map(\.key)), Set(uncovered.map(\.key)).subtracting(kept.map(\.key)))
            XCTAssertEqual(leftOut.first?.originalProjectPath, "/path/to/project/Sources/New.swift")
        }
        XCTAssertEqual(Set(recorded.map(\.key)), Set(uncovered.map(\.key)))
        XCTAssertEqual(recorded.count, uncovered.count)
    }

    // As a run's shard with no mutant: not a failure, said before the copy is locked.
    func test_aShardWithNoneOfThePlansMutants_endsTheRun_withNothingToTest() throws {
        let state = makeState(shard: nil, code: "func check(_ value: Int) -> Bool {\n    return value > 1\n}\n")
        let keys = MutantKey.keys(for: state.mutationMapping.flatMap(\.mutationSchemata), under: copy)
        let places = Set(keys.map { Shard.index(ofPlace: $0, among: 1_000) })
        let empty = try XCTUnwrap((1...1_000).first { !places.contains($0) })
        state.runOptions = .make(
            shard: Shard(index: empty, count: 1_000),
            testPlanURL: URL(fileURLWithPath: "/plan.json")
        )

        XCTAssertThrowsError(try sut.run(with: state)) { error in
            let shard = error as? EmptyShard
            XCTAssertEqual(shard?.ofTestPlan, true)
            XCTAssertEqual(shard?.mutantsInAllShards, keys.count)
            XCTAssertTrue("\(error)".hasSuffix("mutants in the test plan, so there is nothing to test."), "\(error)")
        }
    }

    private func makeState(
        shard: Shard?,
        code: String = """
        func check(_ a: Int, _ b: Int) -> Bool {
            if a > b { return a == 3 }
            if a < 10 { return b != 4 }
            return a >= b && b <= 7 || a != b
        }

        """
    ) -> MutationTestState {
        let state = MutationTestState()
        state.runOptions = .make(shard: shard, testPlanURL: URL(fileURLWithPath: "/plan.json"))
        state.projectDirectoryURL = URL(fileURLWithPath: "/path/to/project")
        state.mutatedProjectDirectoryURL = copy
        state.mutationMapping = generateSchemataMappings(
            for: SourceCodeInfo(
                path: copy.appendingPathComponent("Sources/Check.swift").path,
                code: Parser.parse(source: code)
            )
        )
        return state
    }
}
