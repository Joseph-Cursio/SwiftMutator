import Foundation
@testable import muterCore
import SwiftParser
import TestingExtensions
import XCTest

final class CheckTestPlanCodeTests: MuterTestCase {
    private let state = MutationTestState()
    private let sut = CheckTestPlanCode()
    private let swiftTest = MuterConfiguration(executable: "/usr/bin/swift", arguments: ["test"])

    // A `swift test` run names its mutant in the file `activeMutantFileKey` names. The cache PR #13 generated
    // only reads each mutant's own variable, so every mutant of such a plan would survive.
    func test_whenASwiftPackagePlansCodePredatesTheActiveMutantFile_thenItIsRefused() async throws {
        let file = try mutatedCheck(named: "Check")
        queuePlan(testedWith: swiftTest, file.mapping)
        queueCode("""
        func check(_ value: Int) -> Bool {
            if __SwiftMutator.environment["\(file.identifier)"] != nil {
                return value >= 1
            } else {
                return value > 1
            }
        }

        fileprivate enum __SwiftMutator {
            static let environment = ProcessInfo.processInfo.environment
        }

        """)

        await AssertThrowsError(try sut.run(with: state)) { error in
            XCTAssertEqual(error as? TestPlanRefused, codeTooOld)
            XCTAssertEqual(
                "\(error)",
                "SwiftMutator won't test the plan '/path/to/project/muter-mappings.json': its copy of the project, "
                    + "/path/to/muted, was made by an older SwiftMutator. The copy's code never reads the file this "
                    + "one names each `swift test` run's mutant in, so every mutant would survive. Make the plan "
                    + "again with `swift-mutator mutate-without-running`. Nothing was tested."
            )
        }
    }

    // Before PR #13, each switch read its mutant's own variable straight from the live environment.
    func test_whenASwiftPackagePlansCodePredatesTheEnvironmentCache_thenItIsRefused() async throws {
        let file = try mutatedCheck(named: "Check")
        queuePlan(testedWith: swiftTest, file.mapping)
        queueCode("""
        func check(_ value: Int) -> Bool {
            if ProcessInfo.processInfo.environment["\(file.identifier)"] != nil {
                return value >= 1
            } else {
                return value > 1
            }
        }

        """)

        await AssertThrowsError(try sut.run(with: state)) { error in
            XCTAssertEqual(error as? TestPlanRefused, codeTooOld)
        }
    }

    func test_whenASwiftPackagePlansCodeReadsTheActiveMutantFile_thenItLoads() throws {
        let file = try mutatedCheck(named: "Check")
        queuePlan(testedWith: swiftTest, file.mapping)
        queueCode(file.rewritten)

        let result = try sut.run(with: state)

        XCTAssertEqual(result, [])
    }

    // A file can hold no switch although its mapping has mutants, if it couldn't be rewritten. It says
    // nothing about the SwiftMutator that made the plan, so the next file decides.
    func test_aFileWithoutItsSwitchSettlesNothing() throws {
        let first = try mutatedCheck(named: "First")
        let second = try mutatedCheck(named: "Second")
        queuePlan(testedWith: swiftTest, first.mapping, second.mapping)
        queueCode(first.original)
        queueCode(second.rewritten)

        let result = try sut.run(with: state)

        XCTAssertEqual(result, [])
        XCTAssertEqual(fileManager.contentsAtPath, [first.mapping.filePath, second.mapping.filePath])
    }

    // xcodebuild runs still switch each mutant on through its own variable, which old code reads too.
    func test_anXcodebuildPlanMadeBeforeTheActiveMutantFileStillLoads() throws {
        let file = try mutatedCheck(named: "Check")
        queuePlan(
            testedWith: MuterConfiguration(executable: "/usr/bin/xcodebuild", arguments: ["test"]),
            file.mapping
        )
        queueCode("""
        func check(_ value: Int) -> Bool {
            if ProcessInfo.processInfo.environment["\(file.identifier)"] != nil {
                return value >= 1
            } else {
                return value > 1
            }
        }

        """)

        let result = try sut.run(with: state)

        XCTAssertEqual(result, [])
        XCTAssertEqual(fileManager.contentsAtPath, [])
    }

    // A later run or mutate-without-running of the project removes the copy. Rebuilding it from the plan would lose
    // any fix made in it by hand, so the plan is refused, after the lock, as the copy could be coming back until then.
    func test_whenThePlansCopyIsMissing_thenItIsRefused() async throws {
        let file = try mutatedCheck(named: "Check")
        queuePlan(testedWith: swiftTest, file.mapping)
        fileManager.fileExistsToReturn = [false]

        await AssertThrowsError(try sut.run(with: state)) { error in
            XCTAssertEqual(
                error as? TestPlanRefused,
                TestPlanRefused(
                    path: "/path/to/project/muter-mappings.json",
                    reason: .copyMissing(path: "/path/to/muted")
                )
            )
            XCTAssertEqual(
                "\(error)",
                "SwiftMutator won't test the plan '/path/to/project/muter-mappings.json': its copy of the project "
                    + "isn't at /path/to/muted. If the copy was moved, or the project without it, move the copy "
                    + "there. Otherwise make the plan again with `swift-mutator mutate-without-running`. Nothing was "
                    + "tested."
            )
        }
        XCTAssertEqual(fileManager.fileExistsAtPath, ["/path/to/muted"])
        XCTAssertEqual(fileManager.contentsAtPath, [])
    }

    // MARK: - Helpers

    private let codeTooOld = TestPlanRefused(
        path: "/path/to/project/muter-mappings.json",
        reason: .codeTooOld(mutatedProject: "/path/to/muted")
    )

    private struct MutatedFile {
        let mapping: SchemataMutationMapping
        let identifier: String
        let original: String
        let rewritten: String
    }

    /// A file of the mutated project holding one mutant, before and after this SwiftMutator inserts its switch.
    private func mutatedCheck(named name: String) throws -> MutatedFile {
        let source = SourceCodeInfo(
            path: "/path/to/muted/Sources/\(name).swift",
            code: Parser.parse(source: """
            func check(_ value: Int) -> Bool {
                return value > 1
            }

            """)
        )
        let mapping = try XCTUnwrap(generateSchemataMappings(for: source).first)
        let identifier = try XCTUnwrap(mapping.mutationSchemata.first).id

        return MutatedFile(
            mapping: mapping,
            identifier: identifier,
            original: source.code.description,
            rewritten: MuterRewriter(mapping).rewrite(source.code).description
        )
    }

    /// A loaded plan of the given files, as `LoadMuterTestPlan` leaves the state. Queue each file's code, in the same
    /// order.
    private func queuePlan(testedWith configuration: MuterConfiguration, _ mappings: SchemataMutationMapping...) {
        state.runOptions = .make(testPlanURL: URL(fileURLWithPath: "/path/to/project/muter-mappings.json"))
        state.muterConfiguration = configuration
        state.mutatedProjectDirectoryURL = URL(fileURLWithPath: "/path/to/muted")
        state.mutationMapping = mappings
        fileManager.fileExistsToReturn = [true]
    }

    private func queueCode(_ code: String) {
        fileManager.fileContentsToReturn = Data(code.utf8)
    }
}
