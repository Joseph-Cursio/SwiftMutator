#if !os(Linux)
@testable import muterCore
import XCTest

/// Which `.xctestrun` mutants are tested from, for a scheme with test plans: xcodebuild writes one for each.
extension BuildForTestingTests {
    // The newest file, listed first, is another plan's, whose tests may leave out those that kill a mutant.
    func test_ofSeveralTestPlans_theDefaultOnesTestRunIsUsed() async throws {
        let chosen = try await testRunChosen(among: [
            testRun(ofPlan: "Smoke", isDefault: false),
            testRun(ofPlan: "App", isDefault: true),
            testRun(ofPlan: "Slow", isDefault: false),
        ])

        XCTAssertEqual(chosen, .projectXCTestRun(XCTestRun(testRun(ofPlan: "App", isDefault: true))))
    }

    // `-testPlan` has the build write only the plan it names.
    func test_theOnlyTestPlansTestRun_isUsedThoughItIsNotTheDefault() async throws {
        let chosen = try await testRunChosen(among: [testRun(ofPlan: "Smoke", isDefault: false)])

        XCTAssertEqual(chosen, .projectXCTestRun(XCTestRun(testRun(ofPlan: "Smoke", isDefault: false))))
    }

    func test_withNoDefaultTestPlan_theNewestTestRunIsUsed() async throws {
        let withoutAPlan: [String: AnyHashable] = ["AppTests": ["BlueprintName": "AppTests"] as [String: AnyHashable]]

        let chosen = try await testRunChosen(among: [withoutAPlan, testRun(ofPlan: "Smoke", isDefault: false)])

        XCTAssertEqual(chosen, .projectXCTestRun(XCTestRun(withoutAPlan)))
    }

    /// What the step gives as the project's `.xctestrun` after a build that wrote `testRuns`, the newest first.
    private func testRunChosen(
        among testRuns: [[String: AnyHashable]]
    ) async throws -> MutationTestState.Change? {
        state.muterConfiguration = MuterConfiguration(
            executable: "/path/to/xcodebuild",
            arguments: ["some", "commands", "test"]
        )
        state.mutatedProjectDirectoryURL = URL(fileURLWithPath: "/path/to/temp")
        scriptBuilds([built()])
        fileManager.contentsAtPathSortedToReturn = ["some/Debug"] + testRuns.indices.map { "some/\($0).xctestrun" }
        for testRun in testRuns {
            fileManager.fileContentsToReturn = try PropertyListSerialization.data(
                fromPropertyList: testRun, format: .xml, options: 0
            )
        }

        return try await sut.run(with: state).first
    }

    /// The parts of a test plan's `.xctestrun`, as Xcode 27.3 writes it, that say which plan it is of.
    private func testRun(ofPlan name: String, isDefault: Bool) -> [String: AnyHashable] {
        [
            "TestConfigurations": [["Name": name] as [String: AnyHashable]] as [AnyHashable],
            "TestPlan": ["IsDefault": isDefault, "Name": name] as [String: AnyHashable],
        ]
    }
}
#endif
