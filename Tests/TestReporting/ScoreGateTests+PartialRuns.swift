@testable import muterCore
import TestingExtensions
import XCTest

extension ScoreGateTests {
    // Each is checked on the score it reports, though that is of part of the project.
    func test_aSample_andTheCodeSinceChose_areChecked() {
        let mutations = MutationTestOutcome.make([.failed, .passed]).mutations
        let sample = SampleSelection(size: 2, seed: 9, mutantsSampledFrom: 40, mutantsSampled: 2)
        let outcomes = [
            MutationTestOutcome(mutations: mutations, sample: sample),
            MutationTestOutcome(mutations: mutations, since: .make()),
            MutationTestOutcome(mutations: mutations, since: .make(changedLines: true)),
        ]
        for outcome in outcomes {
            let below = ScoreGate(failUnder: 80, judging: outcome)
            XCTAssertEqual(below.verdict, .failed)
            XCTAssertEqual(below.exitStatus, .scoreBelowThreshold)
            XCTAssertEqual(below.line, "Mutation score 50.0% is below the required 80%.")
            XCTAssertEqual(ScoreGate(failUnder: 50, judging: outcome).verdict, .passed)
        }
    }
}
