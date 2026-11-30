@testable import muterCore
import XCTest

final class CreateMutatedProjectDirectoryURLTests: MuterTestCase {
    private var state = MutationTestState()

    private let sut = CreateMutatedProjectDirectoryURL()

    func test_whenItsAbleToCreateATempDirectory() throws {
        state.projectDirectoryURL = URL(string: "/tmp/some/projectName")!

        let result = try sut.run(with: state)

        XCTAssertEqual(
            result,
            [.tempDirectoryUrlCreated(URL(fileURLWithPath: "/tmp/some/projectName_mutated.noindex"))]
        )
    }

    // A run of one mutant copies into a folder of its own, under a lock of its own, so it never removes a test plan's
    // copy, which may have been fixed by hand.
    func test_aRunOfOneMutant_namesACopyOfItsOwn() throws {
        state.projectDirectoryURL = URL(fileURLWithPath: "/tmp/some/projectName")
        state.runOptions = .make(mutant: try MutantReference.parse("Bar.swift:12:9"))

        let result = try sut.run(with: state)

        XCTAssertEqual(
            result,
            [.tempDirectoryUrlCreated(URL(fileURLWithPath: "/tmp/some/projectName_mutant.noindex"))]
        )
    }

    // A test plan's copy is its own, so a whole run, in the `_mutated` copy, never removes a fix in it.
    func test_mutateWithoutRunning_namesThePlansCopy_andAWholeRunTheMutatedCopy() throws {
        state.projectDirectoryURL = URL(fileURLWithPath: "/tmp/some/projectName")
        let expected = [
            (Run.Options.make(createTestPlan: true), "/tmp/some/projectName_plan.noindex"),
            (.make(), "/tmp/some/projectName_mutated.noindex"),
        ]

        for (options, copy) in expected {
            state.runOptions = options

            let result = try sut.run(with: state)

            XCTAssertEqual(result, [.tempDirectoryUrlCreated(URL(fileURLWithPath: copy))])
        }
    }
}
