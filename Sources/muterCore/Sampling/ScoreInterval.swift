import Foundation

/// The 95% confidence interval of a whole run's score, from a sample's, in percent: `{"low": 72.4, "high": 83.1}` in
/// the JSON report.
///
/// A sample is drawn without replacement, so the count of kills in it is hypergeometric. The interval is the exact one
/// for that count (Clopper–Pearson's, with the hypergeometric distribution in place of the binomial): the kills a whole
/// run could have for which the sample's count is no further out than 2.5% in either tail. So it holds the whole run's
/// score at least 95% of the time, is narrower the larger the share of the mutants the sample holds, and never runs
/// below 0% or past 100%. It needn't be symmetric about the sample's score: near 100% it reaches further down than up.
/// Each bound is rounded outward to one decimal, as the reports show it.
struct ScoreInterval: Codable, Equatable {
    let low: Double
    let high: Double

    /// How far out in each tail a whole run's kills may put the sample's count: 2.5%, for 95% in all.
    private static let tail = 0.025

    /// The interval for `killed` of the sample's `scored` mutants, for a sample of `sampled` drawn from `population`.
    /// The build errors among them aren't scored, so the whole run's scored mutants are taken to be the same share of
    /// `population` as of `sampled`. nil when none was scored; just the score when the sample holds every mutant.
    static func of(killed: Int, scored: Int, sampled: Int, from population: Int) -> Self? {
        guard scored > 0, killed >= 0, killed <= scored, sampled >= scored else { return nil }
        let estimated = (Double(population) * Double(scored) / Double(max(sampled, 1))).rounded()
        let wholeRun = max(scored, Int(estimated))
        let range = killed...(wholeRun - (scored - killed))
        let draw = Draw(population: wholeRun, sample: scored, observed: killed)
        // The fewest kills a whole run could have, and the most, that put the sample's count no further out. Each
        // tail's chance is 1 at its end of the range, so a sample that killed none has 0 for the fewest, and one that
        // killed all has every mutant for the most.
        let fewest = range.firstBisecting { draw.chanceOfAtLeast(withKills: $0) > tail } ?? range.lowerBound
        let most = range.lastBisecting { draw.chanceOfAtMost(withKills: $0) > tail } ?? range.upperBound
        // Tenths of a percent, rounded outward in whole numbers, so no rounding narrows it.
        return Self(
            low: Double(fewest * 1_000 / wholeRun) / 10,
            high: Double((most * 1_000 + wholeRun - 1) / wholeRun) / 10
        )
    }

    /// "72.4–83.1%", as the HTML report's header shows it.
    var description: String {
        String(format: "%.1f–%.1f%%", low, high)
    }

    /// `sample` mutants drawn without replacement from `population`, `observed` of them kills.
    private struct Draw {
        let population: Int
        let sample: Int
        let observed: Int

        /// The chance of `observed` kills or more, were `kills` of the population kills. It grows with `kills`.
        func chanceOfAtLeast(withKills kills: Int) -> Double {
            (observed...min(sample, kills)).reduce(0) { $0 + chance(of: $1, withKills: kills) }
        }

        /// The chance of `observed` kills or fewer, were `kills` of the population kills. It falls as `kills` grows.
        func chanceOfAtMost(withKills kills: Int) -> Double {
            (max(0, sample - (population - kills))...observed).reduce(0) { $0 + chance(of: $1, withKills: kills) }
        }

        /// The chance that the sample holds exactly `count` kills, were `kills` of the population kills.
        private func chance(of count: Int, withKills kills: Int) -> Double {
            guard count <= kills, sample - count <= population - kills else { return 0 }
            return exp(
                Self.logChoose(kills, count) + Self.logChoose(population - kills, sample - count)
                    - Self.logChoose(population, sample)
            )
        }

        /// The natural log of the number of ways to choose `count` of `total`.
        private static func logChoose(_ total: Int, _ count: Int) -> Double {
            lgamma(Double(total + 1)) - lgamma(Double(count + 1)) - lgamma(Double(total - count + 1))
        }
    }
}

private extension ClosedRange<Int> {
    /// The first element `isMet` holds for, by bisection: `isMet` must hold for every element after one it holds for.
    func firstBisecting(_ isMet: (Int) -> Bool) -> Int? {
        var (low, high) = (lowerBound, upperBound)
        guard isMet(high) else { return nil }
        while low < high {
            let middle = low + (high - low) / 2
            if isMet(middle) { high = middle } else { low = middle + 1 }
        }
        return low
    }

    /// The last element `isMet` holds for, by bisection: `isMet` must hold for every element before one it holds for.
    func lastBisecting(_ isMet: (Int) -> Bool) -> Int? {
        var (low, high) = (lowerBound, upperBound)
        guard isMet(low) else { return nil }
        while low < high {
            let middle = low + (high - low + 1) / 2
            if isMet(middle) { low = middle } else { high = middle - 1 }
        }
        return low
    }
}
