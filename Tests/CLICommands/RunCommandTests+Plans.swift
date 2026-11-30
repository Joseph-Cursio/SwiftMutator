import ArgumentParser
import Foundation
@testable import muterCore
import XCTest

/// The options that choose a test plan's mutants, and the shard of them its run tests.
extension RunCommandTests {
    // The plan holds only the mutants they choose, with the same limits as on `run`. A plan has no shards.
    func test_mutateWithoutRunning_takesSinceAndSample_withRunsLimits() throws {
        let plan = try XCTUnwrap(
            MuterCommand.parseAsRoot(
                ["mutate-without-running", "--since", "origin/main", "--changed-lines", "--sample", "40", "--seed", "7"]
            ) as? MutateWithoutRunning
        ).runOptions
        XCTAssertEqual(plan.since, "origin/main")
        XCTAssertTrue(plan.changedLinesOnly)
        XCTAssertEqual(plan.sample, Sample(size: 40, seed: 7, seedIsChosen: false))
        XCTAssertTrue(plan.createTestPlan)
        let chosen = try XCTUnwrap(
            XCTUnwrap(MuterCommand.parseAsRoot(["mutate-without-running", "--sample", "40"]) as? MutateWithoutRunning)
                .runOptions.sample
        )
        XCTAssertTrue(chosen.seedIsChosen)
        let plain = try XCTUnwrap(MuterCommand.parseAsRoot(["mutate-without-running"]) as? MutateWithoutRunning)
        XCTAssertNil(plain.runOptions.since)
        XCTAssertNil(plain.runOptions.sample)

        assertUsageError(["mutate-without-running", "--changed-lines"], "--changed-lines only applies with --since.")
        assertUsageError(
            ["mutate-without-running", "--since", "main", "--files-to-mutate", "A.swift"],
            "--since and --files-to-mutate can't be given together."
        )
        assertUsageError(
            ["mutate-without-running", "--since=--all"],
            "--since takes a git ref, such as main or origin/main, not an option."
        )
        assertUsageError(["mutate-without-running", "--seed", "7"], "--seed only applies with --sample.")
        XCTAssertThrowsError(try MuterCommand.parseAsRoot(["mutate-without-running", "--shard", "1/2"]))

        let help = MutateWithoutRunning.helpMessage(columns: 200)
        for flag in ["--since <ref>", "--changed-lines", "--sample <N>", "--seed <S>"] {
            XCTAssertTrue(help.contains("\n  \(flag)"), help)
        }
    }

    // A shard of the plan's mutants: every shard tests one plan, as `report` merges them. Not with --mutant, whose
    // run tests one mutant, nor --write-baseline, as a baseline file holds a whole run's survivors.
    func test_runWithoutMutating_takesAShard_withRunsLimits() throws {
        let plan = try XCTUnwrap(
            MuterCommand.parseAsRoot(["run-without-mutating", "--shard", "2/3", "plan.json"]) as? RunWithoutMutating
        ).runOptions
        XCTAssertEqual(plan.shard, Shard(index: 2, count: 3))
        let whole = try XCTUnwrap(
            MuterCommand.parseAsRoot(["run-without-mutating", "--shard", "1/1", "plan.json"]) as? RunWithoutMutating
        )
        XCTAssertNil(whole.runOptions.shard)

        assertUsageError(
            ["run-without-mutating", "--shard", "1/2", "--mutant", "Bar.swift:12", "plan.json"],
            "--mutant can't be given with --shard."
        )
        assertUsageError(
            ["run-without-mutating", "--shard", "1/2", "--write-baseline", "b.yml", "plan.json"],
            "--write-baseline can't be given with --shard: a baseline file holds a whole run's survivors."
        )
        let whole1Of1 = ["run-without-mutating", "--shard", "1/1", "--write-baseline", "b.yml", "p.json"]
        XCTAssertNoThrow(try MuterCommand.parseAsRoot(whole1Of1))
        XCTAssertTrue(RunWithoutMutating.helpMessage(columns: 200).contains("\n  --shard <k/n>"))
    }
}
