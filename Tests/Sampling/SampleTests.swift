@testable import muterCore
import XCTest

final class SampleTests: XCTestCase {
    private let mutatedRoot = URL(fileURLWithPath: "/project_mutated")

    // A change to how a place is ranked takes another sample with the same seed, which breaks a trend line: these pin
    // it.
    func test_aPlacesRank_isFixed() {
        XCTAssertEqual(
            [1, 2, 1_234].map { Sample.rank(ofPlace: key("Sources/Sum.swift", line: 3, column: 4), seed: $0) },
            [11_193_250_018_876_588_436, 4_200_978_237_720_625_508, 9_794_570_722_480_245_170]
        )
    }

    func test_aPlacesRepeats_shareItsRank() {
        for seed: UInt64 in [0, 1, 99] {
            XCTAssertEqual(
                Sample.rank(ofPlace: key("Sources/Sum.swift", line: 3, column: 5), seed: seed),
                Sample.rank(ofPlace: key("Sources/Sum.swift", line: 3, column: 5, occurrence: 1), seed: seed)
            )
        }
    }

    func test_theSameSeed_takesTheSameSample_whateverTheOrderOfTheFiles() throws {
        let mappings = try manyPlaces()
        let sample = Sample(size: 40, seed: 1_234, seedIsChosen: false)

        let first = keys(of: mappings.keepingSample(sample, under: mutatedRoot).mappings)
        let reordered = keys(of: Array(mappings.reversed()).keepingSample(sample, under: mutatedRoot).mappings)

        XCTAssertEqual(first.count, 40)
        XCTAssertEqual(Set(first), Set(reordered))
        let other = keys(of: mappings.keepingSample(Sample(size: 40, seed: 99, seedIsChosen: false), under: mutatedRoot)
            .mappings)
        XCTAssertNotEqual(Set(first), Set(other))
    }

    func test_theSample_keepsTheWholeRunsKeys_andAPlacesRepeatsTogether() throws {
        let mappings = try [
            mapping("/project_mutated/Sources/Sum.swift", places: [(3, 4), (3, 5), (3, 5), (9, 1)]),
            mapping("/project_mutated/Sources/Other.swift", places: [(10, 1), (12, 2)]),
        ]
        let wholeRun = keys(of: mappings)
        let repeated = key("Sources/Sum.swift", line: 3, column: 5)

        for size in 1...6 {
            for seed: UInt64 in 0..<20 {
                let sample = Sample(size: size, seed: seed, seedIsChosen: false)
                let picked = mappings.keepingSample(sample, under: mutatedRoot)
                let (kept, selection, leftOut) = (picked.mappings, picked.selection, picked.leftOut)
                let sampled = keys(of: kept)
                XCTAssertTrue(Set(sampled).isSubset(of: Set(wholeRun)), "\(size), seed \(seed)")
                XCTAssertEqual(leftOut, Set(wholeRun).subtracting(sampled), "\(size), seed \(seed)")
                XCTAssertEqual(sampled, wholeRun.filter(Set(sampled).contains), "\(size), seed \(seed): job order")
                let second = key("Sources/Sum.swift", line: 3, column: 5, occurrence: 1)
                XCTAssertEqual(sampled.contains(repeated), sampled.contains(second), "\(size), seed \(seed)")
                // At least `size`, and one more only when the last place taken was the one with a repeat.
                XCTAssertTrue((size...size + 1).contains(sampled.count), "\(size), seed \(seed): \(sampled.count)")
                XCTAssertEqual(selection.mutantsSampled, sampled.count)
                XCTAssertEqual(selection.mutantsSampledFrom, 6)
                XCTAssertTrue(kept.allSatisfy { !$0.isEmpty })
            }
        }
    }

    func test_aSampleOfAtLeastEveryMutant_isTheWholeRun() throws {
        let mappings = try manyPlaces()
        let sample = Sample(size: 500, seed: 3, seedIsChosen: true)
        let picked = mappings.keepingSample(sample, under: mutatedRoot)
        let (kept, selection) = (picked.mappings, picked.selection)

        XCTAssertEqual(keys(of: kept), keys(of: mappings))
        XCTAssertEqual(selection, SampleSelection(size: 500, seed: 3, mutantsSampledFrom: 200, mutantsSampled: 200))
        XCTAssertFalse(selection.isPartial)
        XCTAssertNil(SampleScope(selection, killed: 150, scored: 200, tested: 200, cutShort: false))
    }

    // After a small change most of the sample stays: a trend line moves with the tests, not the sample.
    func test_aSmallChange_keepsMostOfTheSample() throws {
        let before = try manyPlaces()
        let after = try manyPlaces(skipping: Set(stride(from: 0, to: 200, by: 20)))
        let sample = Sample(size: 50, seed: 1_234, seedIsChosen: false)

        let kept = Set(keys(of: before.keepingSample(sample, under: mutatedRoot).mappings))
        let keptAfter = Set(keys(of: after.keepingSample(sample, under: mutatedRoot).mappings))

        XCTAssertGreaterThanOrEqual(kept.intersection(keptAfter).count, 40)
    }

    // 500 of 2,497 mutants, 76% killed. The values are the exact hypergeometric interval's, worked out apart with
    // whole-number binomials; the symmetric margin it replaced gave 76 ± 3.3.
    func test_theInterval_isTheExactOne_narrowedForTheSampledPopulation() {
        XCTAssertEqual(
            ScoreInterval.of(killed: 380, scored: 500, sampled: 500, from: 2_497),
            ScoreInterval(low: 72.4, high: 79.3)
        )
        // A larger sample of the same population narrows it.
        XCTAssertEqual(
            ScoreInterval.of(killed: 760, scored: 1_000, sampled: 1_000, from: 2_497),
            ScoreInterval(low: 73.8, high: 78.1)
        )
        // Every mutant tested: no sampling error.
        XCTAssertEqual(
            ScoreInterval.of(killed: 380, scored: 500, sampled: 500, from: 500),
            ScoreInterval(low: 76, high: 76)
        )
        // All killed, or none, still has an interval, which stops at 100% or 0%.
        XCTAssertEqual(
            ScoreInterval.of(killed: 50, scored: 50, sampled: 50, from: 1_000),
            ScoreInterval(low: 93.1, high: 100)
        )
        XCTAssertEqual(
            ScoreInterval.of(killed: 0, scored: 50, sampled: 50, from: 1_000),
            ScoreInterval(low: 0, high: 6.9)
        )
        // Build errors aren't scored: the whole run's scored mutants are taken to be the sample's share, 2401 of
        // 2497.
        XCTAssertEqual(
            ScoreInterval.of(killed: 380, scored: 500, sampled: 520, from: 2_497),
            ScoreInterval(low: 72.4, high: 79.3)
        )
        XCTAssertNil(ScoreInterval.of(killed: 0, scored: 0, sampled: 5, from: 100))
    }

    // Whatever a whole run's score, the interval holds it at least 95% of the time: here every score a run of 60 scored
    // mutants can have, against every sample of 15 it can give, weighted by its chance.
    func test_theInterval_holdsTheWholeRunsScore_atLeast95PercentOfTheTime() throws {
        let (population, sample) = (60, 15)
        let intervals = try (0...sample).map {
            try XCTUnwrap(ScoreInterval.of(killed: $0, scored: sample, sampled: sample, from: population))
        }
        for kills in 0...population {
            let score = Double(kills * 100) / Double(population)
            let held = (0...sample)
                .filter { intervals[$0].low <= score && score <= intervals[$0].high }
                .reduce(0.0) { $0 + Self.chance(of: $1, in: sample, from: population, withKills: kills) }
            XCTAssertGreaterThanOrEqual(held, 0.95, "a whole run's score of \(kills) in \(population)")
        }
    }

    // The old margin was symmetric, so near 100% it ran past it; the interval reaches further down than up.
    func test_theInterval_isntSymmetric_nearAScoreOf100() throws {
        let interval = try XCTUnwrap(ScoreInterval.of(killed: 49, scored: 50, sampled: 50, from: 1_000))
        XCTAssertLessThanOrEqual(interval.high, 100)
        XCTAssertGreaterThan(98 - interval.low, interval.high - 98)
    }

    func test_aPartialSample_saysWhatItTested_andTheInterval() throws {
        let selection = SampleSelection(size: 500, seed: 1_234, mutantsSampledFrom: 2_497, mutantsSampled: 500)
        let scope = try XCTUnwrap(SampleScope(selection, killed: 380, scored: 500, tested: 500, cutShort: false))

        XCTAssertEqual(
            scope.sentence,
            "Only a sample of 500 of the 2497 mutants discovered was tested (seed 1234): a whole run's score is from "
                + "72.4% to 79.3%, at 95% confidence."
        )
        XCTAssertEqual(scope.mutantsTested, 500)
    }

    // A run stopped early has the first files' results, no random part of the sample: no interval.
    func test_aSampleWithoutEveryResult_givesNoInterval() throws {
        let selection = SampleSelection(size: 500, seed: 1_234, mutantsSampledFrom: 2_497, mutantsSampled: 500)
        let stopped = try XCTUnwrap(SampleScope(selection, killed: 76, scored: 100, tested: 100, cutShort: true))

        XCTAssertNil(stopped.scoreInterval)
        XCTAssertEqual(
            stopped.sentence,
            "Only a sample of 500 of the 2497 mutants discovered was tested (seed 1234), and 100 of them have a "
                + "result, so no interval is given: the others have none yet, so these are the first ones tested, not "
                + "a random part of the sample."
        )
        let json = try XCTUnwrap(
            JSONSerialization.hashableObject(with: JSONEncoder().encode(stopped)) as? [String: Any]
        )
        XCTAssertNil(json["scoreInterval"])
        XCTAssertEqual(json["mutantsTested"] as? Int, 100)
    }

    /// The chance that a sample of `sample` drawn from `population`, `kills` of them kills, holds `count` kills.
    private static func chance(of count: Int, in sample: Int, from population: Int, withKills kills: Int) -> Double {
        guard count <= kills, sample - count <= population - kills else { return 0 }
        return choose(kills, count) * choose(population - kills, sample - count) / choose(population, sample)
    }

    private static func choose(_ total: Int, _ count: Int) -> Double {
        (0..<count).reduce(1.0) { $0 * Double(total - $1) / Double($1 + 1) }
    }

    private func keys(of mappings: [SchemataMutationMapping]) -> [MutantKey] {
        MutantKey.keys(for: mappings.flatMap(\.mutationSchemata), under: mutatedRoot)
    }

    /// 200 places, one mutant each, in 10 files; `skipping` leaves out those places, by their number.
    private func manyPlaces(skipping: Set<Int> = []) throws -> [SchemataMutationMapping] {
        try (0..<10).map { file in
            let places = (0..<20).map { file * 20 + $0 }
                .filter { !skipping.contains($0) }
                .map { (line: $0 + 1, column: 1) }
            return try mapping("/project_mutated/Sources/File\(file).swift", places: places)
        }
    }

    private func key(
        _ path: String,
        line: Int,
        column: Int,
        mutationOperatorId: MutationOperator.Id = .ror,
        occurrence: Int = 0
    ) -> MutantKey {
        MutantKey(
            path: path,
            mutationOperatorId: mutationOperatorId,
            line: line,
            column: column,
            occurrence: occurrence
        )
    }

    /// A file's mapping with a `==` mutant at each of `places`, in their order, each in a code block of its own line.
    private func mapping(_ filePath: String, places: [(line: Int, column: Int)]) throws -> SchemataMutationMapping {
        var mapping = SchemataMutationMapping(filePath: filePath)
        for (index, place) in places.enumerated() {
            let block = try sourceCode("let value\(index) = a == b").statements
            try mapping.add(
                block,
                MutationSchema.make(
                    filePath: filePath,
                    syntaxMutation: "let value\(index) = a != b",
                    position: MutationPosition(utf8Offset: index * 100, line: place.line, column: place.column)
                )
            )
        }
        return mapping
    }
}
