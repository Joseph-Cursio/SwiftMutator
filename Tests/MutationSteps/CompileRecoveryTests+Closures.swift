@testable import muterCore
import XCTest

/// Errors in a list whose copies `MutationSwitch.inClosures` put in closures (#291): a mutant's own error takes it
/// out, as in a chain, and an error the closures may cause switches the list in a chain, with its mutants kept.
extension CompileRecoveryTests {
    private var inClosures: String {
        """
        func scaled(_ value: Int) -> Int {
            let offset = value + 3
            return offset * 2 - value
        }

        """
    }

    /// The error at the start of the last `let offset`, which is in the closure that holds the original list.
    private func errorInTheOriginal(of file: File, saying message: String) throws -> String {
        let original = place(
            of: try XCTUnwrap(file.rewritten.range(of: "let offset", options: .backwards)),
            in: file.rewritten
        )
        return "\(path):\(original.line):\(original.column): error: \(message)"
    }

    func test_aMutantsClosure_isItsBranch_andTheGuardAndTheOriginal_areTheClosures() throws {
        let file = try file(inClosures)
        XCTAssertTrue(file.rewritten.contains(".mutantsOn0 { return { () -> Int in"), file.rewritten)
        for id in file.ids {
            let place = place(of: try branchBody(of: id, in: file.rewritten), in: file.rewritten)
            assertBranch(of: id, at: place, in: file)
        }

        let guardIf = place(of: try XCTUnwrap(file.rewritten.range(of: "if __SwiftMutator")), in: file.rewritten)
        let original = place(
            of: try XCTUnwrap(file.rewritten.range(of: "let offset", options: .backwards)), in: file.rewritten
        )
        let dispatcherElse = place(of: try XCTUnwrap(file.rewritten.range(of: "fatalError()")), in: file.rewritten)
        for (line, column) in [guardIf, original, dispatcherElse] {
            guard case let .inClosures(guarded) = locator(file).place(line: line, column: column) else {
                XCTFail("\(line):\(column) " + file.rewritten)
                continue
            }
            XCTAssertEqual(Set(guarded), Set(file.ids))
        }
    }

    // A value a call sends from a closure is a data race to the Swift 6 compiler where the same code in the function
    // isn't, and the syntax can't tell such a call. The error is in the original's closure, and in every copy's.
    func test_anErrorInTheOriginalsClosure_switchesTheListInAChain_andKeepsItsMutants() async throws {
        let file = try file(inClosures)
        var recovery = try recovery(of: file)

        let message = "sending 'value' risks causing data races"
        let inCopies = try file.ids.map { try error(atBranchOf: $0, in: file, saying: message) }
        let log = ([try errorInTheOriginal(of: file, saying: message)] + inCopies).joined(separator: "\n")

        let count = try await recovery.takeOutMutants(failing: log, keptAs: "log")

        // The copies' errors are the closures', and wait for the chain's build.
        XCTAssertEqual(count, 0)
        XCTAssertEqual(recovery.switchedInAChain, file.ids.count)
        XCTAssertTrue(recovery.leftOut.isEmpty)
        let code = try XCTUnwrap(writes.last?.code)
        XCTAssertFalse(code.contains("mutantsOn"), code)
        XCTAssertTrue(code.contains("} else {"), code)
        XCTAssertTrue(CheckMutantSwitches.mutantsWithoutASwitch(in: code, of: file.mapping).isEmpty)

        // In the chain, an error in its final `else` takes its mutants out, as any chain's does.
        let finalElse = place(of: try XCTUnwrap(code.range(of: "let offset", options: .backwards)), in: code)
        let next = try await recovery.takeOutMutants(
            failing: "\(path):\(finalElse.line):\(finalElse.column): error: sending 'value' risks causing data races",
            keptAs: "log"
        )
        XCTAssertEqual(next, file.ids.count)
        XCTAssertEqual(recovery.switchedInAChain, 0)
    }

    // An error the closures cause is in the original's closure too, so errors in copies alone are their mutants',
    // however many of the guard's they are.
    // A block that falls through keeps its chain, in the closure of the original list around it. An error the outer
    // closures cause lands in that chain's final `else` too.
    func test_anErrorInANestedChainInTheOriginalsClosure_switchesTheOuterListInAChain() async throws {
        let file = try file("""
        func scaled(_ value: Int) -> Int {
            var total = value + 1
            if value > 2 {
                total = total * 3
                total -= 1
            }
            return total - value
        }

        """)
        var recovery = try recovery(of: file)
        let finalElse = place(
            of: try XCTUnwrap(file.rewritten.range(of: "total = total * 3", options: .backwards)), in: file.rewritten
        )
        let inner = try XCTUnwrap(file.mapping.mutationSchemata.first { $0.snapshot.before == "*" }?.id)
        let log = [
            "\(path):\(finalElse.line):\(finalElse.column): error: sending 'total' risks causing data races",
            try error(atBranchOf: inner, in: file, saying: "sending 'total' risks causing data races"),
        ].joined(separator: "\n")

        let count = try await recovery.takeOutMutants(failing: log, keptAs: "log")

        XCTAssertEqual(count, 0)
        XCTAssertGreaterThan(recovery.switchedInAChain, 0)
        XCTAssertTrue(recovery.leftOut.isEmpty)
        XCTAssertFalse(try XCTUnwrap(writes.last?.code).contains("mutantsOn"))
    }

    func test_errorsInMostOfAGuardsCopies_takeThoseMutantsOut() async throws {
        let file = try file(inClosures)
        XCTAssertEqual(file.ids.count, 3)
        var recovery = try recovery(of: file)
        let log = try file.ids.prefix(2).map { try error(atBranchOf: $0, in: file, saying: "type mismatch") }

        let count = try await recovery.takeOutMutants(failing: log.joined(separator: "\n"), keptAs: "log")

        XCTAssertEqual(count, 2)
        XCTAssertEqual(recovery.switchedInAChain, 0)
        XCTAssertEqual(Set(recovery.leftOut.keys), Set(file.ids.prefix(2)))
    }

    func test_anErrorInOneOfAGuardsCopies_takesThatMutantOut() async throws {
        let file = try file(inClosures)
        var recovery = try recovery(of: file)
        let id = try XCTUnwrap(file.ids.last)

        let count = try await recovery.takeOutMutants(
            failing: try error(atBranchOf: id, in: file, saying: "binary operator '-' cannot be applied"),
            keptAs: "log"
        )

        XCTAssertEqual(count, 1)
        XCTAssertEqual(recovery.switchedInAChain, 0)
        XCTAssertEqual(recovery.leftOut[id]?.blame, .itself)
        XCTAssertTrue(try XCTUnwrap(writes.last?.code).contains("mutantsOn0"))
    }

    // A builder a protocol gives a getter turns off for its whole body at a `return`, and its errors are reported
    // around it.
    func test_anErrorAroundAFunctionWithGuards_switchesEachOfItsListsInAChain() async throws {
        let file = try file("""
        func scaled(_ value: Int) -> Int {
            if value > 9 {
                let big = value * 2
                return big - 1
            }
            let offset = value + 3
            return offset * 2 - value
        }

        """)
        XCTAssertTrue(file.rewritten.contains("mutantsOn1"), file.rewritten)
        var recovery = try recovery(of: file)
        let name = place(of: try XCTUnwrap(file.rewritten.range(of: "scaled")), in: file.rewritten)

        let count = try await recovery.takeOutMutants(
            failing: "\(path):\(name.line):\(name.column): error: opaque return type mismatch",
            keptAs: "log"
        )

        XCTAssertEqual(count, 0)
        XCTAssertEqual(recovery.switchedInAChain, file.ids.count)
    }
}
