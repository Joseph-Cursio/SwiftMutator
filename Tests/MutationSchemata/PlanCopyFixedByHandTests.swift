import ArgumentParser
@testable import muterCore
import XCTest

final class PlanCopyFixedByHandTests: XCTestCase {
    // It names up to 10 files, says what lets the plan be made again, and exits as a refused plan does.
    func test_itNamesTheFixedFiles_andTheFlag_andExitsWith7() {
        let one = PlanCopyFixedByHand(copy: "../Foo_plan.noindex", files: ["Sources/Foo/Bar.swift"])
        XCTAssertEqual(
            "\(one)",
            """
            SwiftMutator won't make the test plan again: its copy, ../Foo_plan.noindex, holds 1 file with mutants \
            that differs from what `swift-mutator mutate-without-running` wrote, as a fix by hand would, and making \
            the plan again would remove it:
              - Sources/Foo/Bar.swift
            Test the plan first, or keep the fixes elsewhere, then make the plan again with --discard-fixes. Nothing \
            was copied or removed.
            """
        )
        XCTAssertEqual(ExitCode.exitStatus(afterRunFailedWith: one), .testPlanRefused)
        XCTAssertEqual(MutateWithoutRunning.message(showing: one), "\(one)")

        let many = PlanCopyFixedByHand(copy: "../Foo_plan.noindex", files: (1...12).map { "Sources/F\($0).swift" })
        let text = "\(many)"
        XCTAssertTrue(text.contains("holds 12 files with mutants that differ from"), text)
        XCTAssertTrue(text.contains("would remove them:\n  - Sources/F1.swift\n"), text)
        XCTAssertTrue(text.contains("\n  - Sources/F10.swift\n  - and 2 more\n"), text)
        XCTAssertFalse(text.contains("F11"), text)
    }

    func test_discardFixes_reachesTheRunOptions_onlyOfMutateWithoutRunning() throws {
        let given = try XCTUnwrap(
            MuterCommand.parseAsRoot(["mutate-without-running", "--discard-fixes"]) as? MutateWithoutRunning
        )
        XCTAssertTrue(given.runOptions.discardFixes)
        let plain = try XCTUnwrap(MuterCommand.parseAsRoot(["mutate-without-running"]) as? MutateWithoutRunning)
        XCTAssertFalse(plain.runOptions.discardFixes)
        XCTAssertThrowsError(try MuterCommand.parseAsRoot(["run", "--discard-fixes"]))
    }
}
