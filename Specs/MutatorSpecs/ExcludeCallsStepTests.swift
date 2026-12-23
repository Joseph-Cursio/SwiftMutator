import Gherkin
import Testing

/// `Given excludeCalls lists {string}`, which gives the operators the setting a project's configuration would.
struct ExcludeCallsStepTests {
    static let threeCalls = MutatorStepsTests.given("func f() {\n    log(1)\n    save(1)\n    trace(1)\n}")
    static let lookForMutants = "    When RemoveSideEffects looks for mutants\n"

    @Test(arguments: [
        ("log", ["save(1)", "trace(1)"]),
        ("log, trace", ["save(1)"]),
        ("save,trace", ["log(1)"]),
    ])
    func theCallsItListsAreKept(_ names: String, _ removed: [String]) async throws {
        let result = try await MutatorStepsTests.run(
            Self.threeCalls + Self.given(names) + Self.lookForMutants + Self.changes(removed)
        )

        #expect(result.passed, "\(String(describing: result.failure))")
    }

    @Test
    func aRunOfEveryOperatorIsGivenThemToo() async throws {
        let result = try await MutatorStepsTests.run(
            Self.threeCalls + Self.given("log, trace") + "    When every operator looks for mutants\n"
                + Self.changes(["save(1)"])
        )

        #expect(result.passed, "\(String(describing: result.failure))")
    }

    @Test(arguments: ["", " ", "log,", "log,,trace"])
    func anEmptyNameFails(_ names: String) async throws {
        let message = try await Self.failure(of: Self.threeCalls + Self.given(names) + Self.lookForMutants)

        #expect(message?.contains("needs the names of calls") == true, "\(message ?? "it passed")")
    }

    // It would change nothing, and a reader would think it had.
    @Test
    func listingThemAfterTheMutantsAreFoundFails() async throws {
        let message = try await Self.failure(of: Self.threeCalls + Self.lookForMutants + Self.given("log"))

        #expect(message?.contains("must come before the When step") == true, "\(message ?? "it passed")")
    }

    private static func given(_ names: String) -> String {
        "    Given excludeCalls lists \"\(names)\"\n"
    }

    private static func changes(_ removed: [String]) -> String {
        (["    Then the changes are:", "      | before |"] + removed.map { "      | \($0) |" })
            .joined(separator: "\n") + "\n"
    }

    /// What the step that stops the scenario says is wrong, or `nil` if it passes.
    private static func failure(of steps: String) async throws -> String? {
        guard case let .failed(message) = try await MutatorStepsTests.run(steps).failure?.status else {
            return nil
        }
        return message
    }
}
