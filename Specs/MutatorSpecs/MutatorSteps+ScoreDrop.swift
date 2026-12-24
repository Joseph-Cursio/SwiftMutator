import Gherkin

/// The steps about how far a run's score may fall below its baseline file's, and the verdict on it.
extension MutatorSteps {
    static func defineStepsAboutTheScoreDrop(in registry: inout StepRegistry<MutatorWorld>) throws {
        try registry.define("the baseline file records {int} of {int} mutants killed") { world, context in
            let (killed, scored) = (try number(context.arguments[0]), try number(context.arguments[1]))
            try world.describeCheck { try $0.baseline.setScore(killed: killed, scored: scored) }
        }
        try registry.define("the baseline file is {string}") { world, context in
            try world.describeCheck { try $0.baseline.setFile(context.arguments[0].text) }
        }
        try registry.define("--max-score-drop is {word}") { world, context in
            try world.describeCheck { try $0.baseline.setFlag(context.arguments[0].text) }
        }
        try registry.define("maxScoreDrop in muter.conf.yml is {word}") { world, context in
            try world.describeCheck { try $0.baseline.setKey(context.arguments[0].text) }
        }
        try registry.define("{word} is given as the limit on the score drop") { world, context in
            try world.give(context.arguments[0].text, for: .maxScoreDrop)
        }
        try registry.define("the verdict on the score drop is {string}") { world, context in
            let given = try world.report.requireScoreDropVerdicts()
            try check(given, are: context.arguments[0].text, what: "verdict on the score drop")
        }
        try registry.define("there is no verdict on the score drop") { world, _ in
            try checkNoVerdict(in: world.report.requireScoreDropVerdicts())
        }
        try registry.define("--max-score-drop and maxScoreDrop both take it") { world, _ in
            try ScenarioSetting.maxScoreDrop.checkBothTake(world.requireGiven(for: .maxScoreDrop))
        }
        try registry.define("--max-score-drop and maxScoreDrop both refuse it") { world, _ in
            try ScenarioSetting.maxScoreDrop.checkBothRefuse(world.requireGiven(for: .maxScoreDrop))
        }
        try registry.define("--max-score-drop and maxScoreDrop both need a baseline file") { world, _ in
            let limit = try world.requireGiven(for: .maxScoreDrop)
            try ScenarioBaseline.checkBothNeedAFile(limit, in: ScenarioResults.project)
        }
    }
}
