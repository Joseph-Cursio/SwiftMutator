import Foundation
import Gherkin
@testable import muterCore

/// How many of a scenario's kills may be doubtful, and the tests its control runs showed to be flaky.
struct ScenarioDoubt {
    /// What `--max-doubtful-kills` and `maxDoubtfulKills` are given, as written.
    private var flag: String?
    private var key: String?
    /// The tests that failed with no mutant on, each in a control run of its own.
    private var flakyTests: [String] = []

    /// Whether a `Given` step said something only a run that ends has: a limit, or a control run.
    var isDescribed: Bool {
        flag != nil || key != nil || !flakyTests.isEmpty
    }

    var controlRuns: [MutationTestOutcome.ControlRun] {
        flakyTests.map { name in
            .init(
                outcome: .failed,
                failedTests: .init(tests: [.init(name: name, location: nil)], count: 1, isComplete: true)
            )
        }
    }

    /// `Given --max-doubtful-kills is {word}`.
    mutating func setFlag(_ text: String) throws {
        try expect(flag == nil, "An earlier step gives --max-doubtful-kills.")
        flag = text
    }

    /// `Given maxDoubtfulKills in muter.conf.yml is {word}`.
    mutating func setKey(_ text: String) throws {
        try expect(key == nil, "An earlier step gives maxDoubtfulKills.")
        key = text
    }

    /// `Given {word} failed in a control run`.
    mutating func failInAControlRun(_ test: String) {
        flakyTests.append(test)
    }

    /// How many a run in `project` allows: the configuration's number, with the flag's in its place.
    func limit(in project: URL) throws -> Int? {
        let options = flag.map { ["--max-doubtful-kills", $0] } ?? []
        let flags = RunGates(maxDoubtfulKills: try ReportArguments.parse(options).maxDoubtfulKills)
        let keys = try ScenarioSetting.maxDoubtfulKills.configuration(key).gates
        return try keys.overridden(by: flags, in: project.path).maxDoubtfulKills
    }
}
