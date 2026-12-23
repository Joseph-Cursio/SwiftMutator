import Gherkin
import Testing

/// The steps that say what the build compiles with, and those that say what was dropped for it.
struct BuildStepTests {
    /// The conditions that hold in a build, and those that don't.
    struct Answers: Sendable {
        let holding: [String]
        let failing: [String]
    }

    static let twoBranches = MutatorStepsTests.given(
        "func f() {\n    #if os(iOS)\n    g(true)\n    #else\n    g(false)\n    #endif\n}"
    )
    static let widgetOnly = MutatorStepsTests.given(
        "func f() {\n    #if WIDGET\n    g(true)\n    #else\n    g(false)\n    #endif\n}"
    )
    static let forMacOS = "    Given the build is for macOS\n"
    static let forIOS = "    Given the build is for iOS\n"
    static let flip = "    When FlipBooleanLiteral looks for mutants\n"
    static let every = "    When every operator looks for mutants\n"
    static let noneDropped = "    Then no mutants are dropped\n"
    static let targets = targets("| App | DEBUG |", "| Widget | DEBUG, WIDGET |")

    static let passing: [(build: String, steps: [String])] = [
        ("for a Mac", [twoBranches, forMacOS, flip, dropped("| line |", "| 3 |")]),
        ("for an iPhone", [twoBranches, forIOS, flip, dropped("| line |", "| 5 |")]),
        ("of the last platform named", [twoBranches, forIOS, forMacOS, flip, dropped("| line |", "| 3 |")]),
        ("not described", [twoBranches, flip, noneDropped]),
        ("with a condition of some targets", [widgetOnly, targets, flip, noneDropped]),
        ("of a file in one target", [widgetOnly, targets, inTarget("App"), flip, dropped("| line |", "| 3 |")]),
        ("of a target, for a Mac", [
            widgetOnly, targets, inTarget("Widget"), forMacOS, flip, dropped("| line |", "| 5 |"),
        ]),
        ("whose targets don't set what a build file names", [
            widgetOnly, targets("| App | DEBUG |"), "    Given a build file names the condition WIDGET\n", flip,
            noneDropped,
        ]),
        ("whose targets all set what a build file names", [
            widgetOnly, targets("| Widget | WIDGET |"), "    Given a build file names the condition WIDGET\n", flip,
            dropped("| line |", "| 5 |"),
        ]),
    ]

    @Test(arguments: passing)
    func whatTheBuildLeavesOutIsDropped(_ build: String, _ steps: [String]) async throws {
        let result = try await MutatorStepsTests.run(steps.joined())

        #expect(result.passed, "\(build): \(String(describing: result.failure))")
    }

    /// What STEPS.md says each platform is, and a compiler's versions: conditions that hold, and that don't.
    static let facts: [(given: String, conditions: Answers)] = [
        (forMacOS, Answers(
            holding: ["canImport(AppKit)", "canImport(SwiftUI)", "arch(arm64)"],
            failing: ["canImport(UIKit)"]
        )),
        (forIOS, Answers(
            holding: ["os(iOS)", "canImport(UIKit)", "canImport(SwiftUI)", "arch(arm64)"],
            failing: ["canImport(AppKit)", "targetEnvironment(simulator)"]
        )),
        ("    Given the build is for iOS-Simulator\n", Answers(
            holding: [
                "os(iOS)", "canImport(UIKit)", "canImport(SwiftUI)", "arch(arm64)", "targetEnvironment(simulator)",
            ],
            failing: ["canImport(AppKit)"]
        )),
        ("    Given the compiler is Swift 6.2, in Swift 5 mode\n", Answers(
            holding: ["compiler(>=6.2)", "swift(>=5.10)"],
            failing: ["compiler(>=6.3)", "swift(>=6)"]
        )),
    ]

    @Test(arguments: facts)
    func aBuildDecidesTheseConditions(_ given: String, _ answers: Answers) async throws {
        for (conditions, line) in [(answers.holding, 5), (answers.failing, 3)] {
            for condition in conditions {
                let code = MutatorStepsTests.given(
                    "func f() {\n    #if \(condition)\n    g(true)\n    #else\n    g(false)\n    #endif\n}"
                )
                let steps = [code, given, Self.flip, Self.dropped("| line |", "| \(line) |")]
                let result = try await MutatorStepsTests.run(steps.joined())

                #expect(result.passed, "\(condition): \(String(describing: result.failure))")
            }
        }
    }

    // One operator's mutants can conflict with each other, and a run drops the nested ones.
    @Test(arguments: ["SwapTernary", "every operator"])
    func aMutantNestedInAnOpaqueBodyIsDropped(_ who: String) async throws {
        let code = MutatorStepsTests.given("""
            var toggle: some View {
                Button { act() } label: {
                    Image(isOpen ? up : down)
                }
                .label(isOpen ? less : more)
            }
            """)
        let result = try await MutatorStepsTests.run(
            [code, "    When \(who) looks for mutants\n", Self.noneDropped].joined()
        )
        guard case let .failed(failure) = result.failure?.status else {
            Issue.record("It passed, though one is nested in the other's body.")
            return
        }
        #expect(failure.contains("nested in a `some` body"), "\(failure)")
    }

    // Discovery reads the file from a folder of its own, and must still know which target it is in.
    @Test
    func everyOperatorIsToldOfTheBuildToo() async throws {
        let code = MutatorStepsTests.given("#if WIDGET\nlet isOn = true\n#else\nlet isOn = false\n#endif")
        let result = try await MutatorStepsTests.run(
            code + Self.targets + Self.inTarget("App") + Self.every
                + Self.dropped("| line | operator |", "| 2 | FlipBooleanLiteral |")
        )

        #expect(result.passed, "\(String(describing: result.failure))")
    }

    @Test
    func aDroppedMutantHasTheseColumns() async throws {
        let result = try await MutatorStepsTests.run(
            Self.twoBranches + Self.forMacOS + Self.flip + Self.dropped(
                "| operator | before | after | description | reason |",
                "| FlipBooleanLiteral | true | false | changed true to false "
                    + "| in an `#if` branch this build doesn't compile |"
            )
        )

        #expect(result.passed, "\(String(describing: result.failure))")
    }

    static let failing: [(steps: [String], message: String)] = [
        ([twoBranches, "    Given the build is for Windows\n", flip], "iOS, iOS-Simulator, macOS, not Windows"),
        ([twoBranches, flip, forMacOS], "must come before the When step"),
        ([twoBranches, flip, targets], "must come before the When step"),
        ([widgetOnly, targets, flip, inTarget("App")], "must come before the When step"),
        ([twoBranches, flip, "    Given a build file names the condition BETA\n"], "must come before the When step"),
        ([twoBranches, "    Given a build file names the condition -DBETA\n", flip], "can't be a condition's name"),
        ([twoBranches, "    Given the compiler is Swift 5.9, in Swift 5 mode\n", flip], "needs a Swift 6 version"),
        ([twoBranches, "    Given the compiler is Swift 6.2, in Swift 7 mode\n", flip], "a mode it has"),
        ([widgetOnly, targets("| App | DEBUG WIDGET |"), flip], "separated by commas"),
        ([widgetOnly, targets("| App | -DWIDGET |"), flip], "separated by commas"),
        ([widgetOnly, targets, inTarget("Other"), flip], "No target is named Other"),
        ([widgetOnly, inTarget("App"), targets, flip], "No target is named App"),
        ([widgetOnly, targets("| App | DEBUG |", "| App | |"), flip], "a target no other row has"),
        ([widgetOnly, targets("| | DEBUG |"), flip], "a target no other row has"),
        ([widgetOnly, targets("| App | DEBUG,, BETA |"), flip], "separated by commas"),
        ([widgetOnly, table("Given the project's targets set these conditions:", ["| target |"]), flip], "the columns"),
        ([twoBranches, forMacOS, flip, noneDropped], "Expected no dropped mutants, but there are 1"),
        ([twoBranches, forMacOS, flip, dropped("| line |")], "the feature has 0 rows, and the result has 1 row"),
        ([twoBranches, forMacOS, flip, dropped("| line |", "| 5 |")], "The dropped mutants"),
        ([twoBranches, forMacOS, flip, dropped("| line | why |", "| 3 | x |")], "not why"),
        ([twoBranches, forMacOS, dropped("| line |", "| 3 |")], "a When step must come before this"),
        ([
            MutatorStepsTests.given("#if os(iOS)\nlet isOn = true\n#endif"), forMacOS, every, noneDropped,
        ], "Discovery stopped"),
        ([
            MutatorStepsTests.given("#if os(iOS)\nlet isOn = true\n#endif"), forMacOS, flip, every,
            dropped("| line |", "| 2 |"),
        ], "Discovery stopped"),
    ]

    @Test(arguments: failing)
    func theStepFails(_ steps: [String], _ message: String) async throws {
        guard case let .failed(failure) = try await MutatorStepsTests.run(steps.joined()).failure?.status else {
            Issue.record("It passed, and should fail with \"\(message)\".")
            return
        }
        #expect(failure.contains(message), "\(failure)")
    }

    private static func targets(_ rows: String...) -> String {
        table("Given the project's targets set these conditions:", ["| target | conditions |"] + rows)
    }

    private static func inTarget(_ name: String) -> String {
        "    Given the file is only in the target \(name)\n"
    }

    private static func dropped(_ rows: String...) -> String {
        table("Then the dropped mutants are:", rows)
    }

    private static func table(_ step: String, _ rows: [String]) -> String {
        (["    " + step] + rows.map { "      " + $0 }).joined(separator: "\n") + "\n"
    }
}
