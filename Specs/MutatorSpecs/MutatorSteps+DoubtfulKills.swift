import Gherkin

/// The steps about the kills a run's own evidence leaves in doubt, and the verdict on them.
extension MutatorSteps {
    static func defineStepsAboutDoubtfulKills(in registry: inout StepRegistry<MutatorWorld>) throws {
        try registry.define("{int} files each have a mutant that only {word} failed for") { world, context in
            let count = try number(context.arguments[0])
            try world.report.describeResults { try $0.add(files: count, whereOnlyFailed: context.arguments[1].text) }
        }
        try registry.define("{word} failed in a control run") { world, context in
            try world.describeCheck { $0.doubt.failInAControlRun(context.arguments[0].text) }
        }
        try registry.define("--max-doubtful-kills is {word}") { world, context in
            try world.describeCheck { try $0.doubt.setFlag(context.arguments[0].text) }
        }
        try registry.define("maxDoubtfulKills in muter.conf.yml is {word}") { world, context in
            try world.describeCheck { try $0.doubt.setKey(context.arguments[0].text) }
        }
        try registry.define("{word} is given as the limit on doubtful kills") { world, context in
            try world.give(context.arguments[0].text, for: .maxDoubtfulKills)
        }
        try registry.define("--max-doubtful-kills and maxDoubtfulKills both take it") { world, _ in
            try ScenarioSetting.maxDoubtfulKills.checkBothTake(world.requireGiven(for: .maxDoubtfulKills))
        }
        try registry.define("--max-doubtful-kills and maxDoubtfulKills both refuse it") { world, _ in
            try ScenarioSetting.maxDoubtfulKills.checkBothRefuse(world.requireGiven(for: .maxDoubtfulKills))
        }
        try defineChecksOfDoubtfulKills(in: &registry)
    }

    private static func defineChecksOfDoubtfulKills(in registry: inout StepRegistry<MutatorWorld>) throws {
        try registry.define("the verdict on doubtful kills is {string}") { world, context in
            let given = try world.report.requireDoubtfulKillVerdicts()
            try check(given, are: context.arguments[0].text, what: "verdict on doubtful kills")
        }
        try registry.define("there is no verdict on doubtful kills") { world, _ in
            try checkNoVerdict(in: world.report.requireDoubtfulKillVerdicts())
        }
        try registry.define("the doubtful kills are:") { world, context in
            let table = try context.dataTable()
            let columns = ["file", "line", "why"]
            let printed = try world.report.requirePrintedDoubtfulKills().map(MadeReports.doubtfulKill(printed:))
            let reports = try world.report.requireReports()
            // summary.json doesn't say why, so it is compared by the rest: the table's reasons stand in for its own.
            let reasons = table.rows.dropFirst().map { $0.last ?? "" }
            let summarised = reports.summarisedDoubtfulKills.enumerated().map { index, kill in
                kill + [index < reasons.count ? reasons[index] : ""]
            }
            try check(
                [
                    ("printed", printed), ("Markdown", reports.markdownDoubtfulKills), ("summary.json", summarised),
                ],
                against: table,
                columns: columns,
                what: "The doubtful kills"
            )
        }
        try registry.define("the run prints only the first {int} doubtful kills, and how many more") { world, context in
            try checkOnlyTheFirstArePrinted(number(context.arguments[0]), in: world.report)
        }
    }

    /// The run must print the first `count` of the kills summary.json lists, in its order, then how many more it lists.
    /// The Markdown report must list every one.
    private static func checkOnlyTheFirstArePrinted(_ count: Int, in report: ScenarioReport) throws {
        let printed = try report.requirePrintedDoubtfulKills()
        let reports = try report.requireReports()
        let all = reports.summarisedDoubtfulKills
        try expect(all.count > count, "There are only \(all.count) doubtful kills, so no more than \(count).")
        try expectEqual(
            rows: printed.dropLast().map { Array(MadeReports.doubtfulKill(printed: $0).prefix(2)) },
            Array(all.prefix(count)),
            what: "The doubtful kills printed",
            header: ["file", "line"]
        )
        try expectEqual(printed.last ?? "", "  …and \(all.count - count) more", what: "last line")
        try expectEqual(
            rows: reports.markdownDoubtfulKills.map { Array($0.prefix(2)) },
            all,
            what: "The doubtful kills in the Markdown report",
            header: ["file", "line"]
        )
    }
}
