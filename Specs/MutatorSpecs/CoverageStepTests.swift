import Gherkin
import Testing

/// The steps that say what the tests never ran, and those about the files a run leaves out for it.
struct CoverageStepTests {
    static let twoFunctions = MutatorStepsTests.given(
        "func f(a: Int) -> Bool { a < 0 }\nfunc g(a: Int) -> Bool { a > 0 }"
    )
    static let look = "    When RelationalBoundary looks for mutants\n"
    static let choose = "    When the run chooses the files to mutate\n"
    static let mutated = "    Then the file is mutated\n"
    static let leftOut = "    Then the file is left out\n"
    static let unnamed = "    Given the coverage data doesn't name the file\n"

    static let passing: [(scenario: String, steps: [String])] = [
        ("one piece never ran", [twoFunctions, neverRan("a < 0"), look, changes("| 2 |")]),
        ("the other never ran", [twoFunctions, neverRan("a > 0"), look, changes("| 1 |")]),
        ("both never ran", [
            twoFunctions, neverRan("a < 0"), neverRan("a > 0"), look, "    Then there are no mutants\n",
        ]),
        ("every operator is told too", [
            twoFunctions, neverRan("{ a < 0 }"), "    When every operator looks for mutants\n",
            changes("| 2 |", "| 2 |", "| 2 |"),
        ]),
        ("a piece after a letter of several bytes", [
            MutatorStepsTests.given("func f(é: Int, a: Int) -> Bool { é < 0 && a < 0 }"), neverRan("a < 0"), look,
            changes("| 1 |"),
        ]),
        ("no line ran", [twoFunctions, ran(0, of: 9), choose, leftOut]),
        ("a line ran", [twoFunctions, ran(1, of: 9), choose, mutated]),
        ("under the threshold", [twoFunctions, ran(1, of: 9), threshold(12), choose, leftOut]),
        ("over the threshold", [twoFunctions, ran(1, of: 9), threshold(11), choose, mutated]),
        ("not named", [twoFunctions, unnamed, choose, leftOut]),
        ("every line of every file, at the highest threshold", [
            twoFunctions, ran(9, of: 9), threshold(100), choose, leftOut,
        ]),
    ]

    @Test(arguments: passing)
    func whatTheTestsRanDecides(_ scenario: String, _ steps: [String]) async throws {
        let result = try await MutatorStepsTests.run(steps.joined())

        #expect(result.passed, "\(scenario): \(String(describing: result.failure))")
    }

    static let failing: [(steps: [String], message: String)] = [
        ([twoFunctions, neverRan("a < 1"), look], "holds it 0 times"),
        ([twoFunctions, neverRan("-> Bool"), look], "holds it 2 times"),
        ([twoFunctions, neverRan(" "), look], "needs the code"),
        ([twoFunctions, neverRan("a < 0"), neverRan("a < 0"), look], "An earlier step says"),
        ([twoFunctions, look, neverRan("a < 0")], "must come before the When step"),
        ([twoFunctions, look, threshold(5)], "must come before the When step"),
        ([twoFunctions, ran(0, of: 9), choose, unnamed], "must come before the When step"),
        ([twoFunctions, ran(0, of: 9), look], "decide only whether a run chooses it"),
        ([twoFunctions, unnamed, "    When every operator looks for mutants\n"], "decide only whether"),
        ([twoFunctions, ran(0, of: 9), ran(1, of: 9), choose], "An earlier step says what is known"),
        ([twoFunctions, ran(0, of: 9), unnamed, choose], "An earlier step says what is known"),
        ([twoFunctions, ran(10, of: 9), choose], "can't run 10 of 9 lines"),
        ([twoFunctions, threshold(101), choose], "from 0 to 100, not 101"),
        ([twoFunctions, choose], "must say how many of the file's lines"),
        ([twoFunctions, neverRan("a < 0"), ran(1, of: 9), choose], "chosen by their lines"),
        ([twoFunctions, threshold(5), look], "decides only whether a run chooses the file"),
        ([twoFunctions, "    Given the build is for macOS\n", ran(1, of: 9), choose], "The build and excludeCalls"),
        ([twoFunctions, "    Given excludeCalls lists \"log\"\n", ran(1, of: 9), choose], "The build and"),
        ([ran(1, of: 9), choose], "There is no Swift file"),
        ([twoFunctions, ran(1, of: 9), mutated], "No file is chosen yet"),
        ([twoFunctions, ran(1, of: 9), choose, leftOut], "but it mutates it"),
        ([twoFunctions, ran(0, of: 9), choose, mutated], "but the run leaves it out"),
        ([twoFunctions, neverRan("a < 0"), look, changes("| 1 |", "| 2 |")], "the result has 1 row"),
    ]

    @Test(arguments: failing)
    func theStepFails(_ steps: [String], _ message: String) async throws {
        guard case let .failed(failure) = try await MutatorStepsTests.run(steps.joined()).failure?.status else {
            Issue.record("It passed, and should fail with \"\(message)\".")
            return
        }
        #expect(failure.contains(message), "\(failure)")
    }

    private static func neverRan(_ code: String) -> String {
        "    Given the tests never ran \"\(code)\"\n"
    }

    private static func ran(_ covered: Int, of count: Int) -> String {
        "    Given the tests ran \(covered) of the file's \(count) lines\n"
    }

    private static func threshold(_ percent: Int) -> String {
        "    Given coverageThreshold is \(percent)\n"
    }

    private static func changes(_ rows: String...) -> String {
        (["    Then the changes are:", "      | line |"] + rows.map { "      " + $0 }).joined(separator: "\n") + "\n"
    }
}
