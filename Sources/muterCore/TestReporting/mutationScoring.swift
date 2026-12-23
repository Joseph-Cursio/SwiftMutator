/// The mutants `testResults` kill, by a failed test or a crash, and those scored: every one but a build error.
func scoredMutants(in testResults: [TestSuiteOutcome]) -> (killed: Int, scored: Int) {
    (
        killed: testResults.count { $0 == .failed || $0 == .runtimeError },
        scored: testResults.count { $0 != .buildError }
    )
}

/// The headline score, exactly: the mutants killed, by a failed test or a crash, as a percent of those scored, every
/// one but a build error; nil when none was scored. The reports truncate it to a whole percent
/// (`mutationScore(from:)`), and `ScoreGate` compares it whole, so a change in how the score is shown can't change a
/// verdict.
func exactMutationScore(from testResults: [TestSuiteOutcome]) -> Double? {
    let mutants = scoredMutants(in: testResults)
    return exactMutationScore(killed: mutants.killed, of: mutants.scored)
}

/// `killed` as a percent of `scored`; nil when `scored` is 0. It multiplies before it divides, so a score that is a
/// whole percent comes out exactly: 29 of 50 is 58, where 29 / 50 * 100 is 57.99999999999999.
func exactMutationScore(killed: Int, of scored: Int) -> Double? {
    scored > 0 ? Double(killed * 100) / Double(scored) : nil
}

/// The headline score as every report gives it: `exactMutationScore(from:)` truncated to a whole percent. nil when no
/// mutant was scored, as every result is a build error or there is none: nothing was measured, which a score of 0, of
/// tests that killed nothing, would hide.
func mutationScore(from testResults: [TestSuiteOutcome]) -> Int? {
    exactMutationScore(from: testResults).map { Int($0) }
}

/// `score`, a whole percent, as the reports show it: "83%", or "none" when no mutant was scored.
func shownMutationScore(_ score: Int?) -> String {
    score.map { "\($0)%" } ?? "none"
}
