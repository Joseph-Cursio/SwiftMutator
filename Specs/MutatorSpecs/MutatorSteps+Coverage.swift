import Gherkin

/// The steps about the code the tests never ran, and the files a run leaves out for it.
extension MutatorSteps {
    static func defineStepsAboutCoverage(in registry: inout StepRegistry<MutatorWorld>) throws {
        try registry.define("the tests never ran {string}") { world, context in
            try world.describeCoverage { try $0.neverRan(context.arguments[0].text) }
        }
        try registry.define("the tests ran {int} of the file's {int} lines") { world, context in
            let (covered, count) = (try number(context.arguments[0]), try number(context.arguments[1]))
            try world.describeCoverage { try $0.ran(covered, of: count) }
        }
        try registry.define("the coverage data doesn't name the file") { world, _ in
            try world.describeCoverage { try $0.leaveOutTheFile() }
        }
        try registry.define("coverageThreshold is {int}") { world, context in
            try world.setCoverageThreshold(number(context.arguments[0]))
        }
        try registry.define("the run chooses the files to mutate") { world, _ in
            try await world.chooseFiles()
        }
        try registry.define("the file is mutated") { world, _ in
            try expect(world.requireChoice() == .mutated, "Expected the file to be mutated, but the run leaves it out.")
        }
        try registry.define("the file is left out") { world, _ in
            try expect(world.requireChoice() == .leftOut, "Expected the run to leave the file out, but it mutates it.")
        }
    }
}
