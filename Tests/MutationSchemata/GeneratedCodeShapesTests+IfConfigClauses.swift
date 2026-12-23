@testable import muterCore
import XCTest

/// A `#if` isn't a scope: what its clause declares, binds, checks or defers lasts to the end of the code around it. So
/// the switch of a mutant in such a clause goes around the `#if`, as one inside the clause would end that early.
extension GeneratedCodeShapesTests {
    func test_aDeferInAnIfConfigClause_stillRunsLast() throws {
        let work = """
        func order(_ count: Int) -> [String] {
            var log: [String] = []
            func work() {
                #if !SWIFTMUTATOR_NEVER_DEFINED
                log.append(count > 1 ? "big" : "small")
                defer { log.append("unlock") }
                #endif
                log += ["work"]
            }
            work()
            return log
        }

        func nested(_ count: Int) -> [String] {
            var log: [String] = []
            func work() {
                #if !SWIFTMUTATOR_NEVER_DEFINED
                #if !SWIFTMUTATOR_NEVER_DEFINED
                defer { log.append("unlock") }
                log.append(count > 2 ? "big" : "small")
                #endif
                log += ["inner"]
                #endif
                log += ["work"]
            }
            work()
            return log
        }
        """
        let compiled = try compileMutated(
            ["Work.swift": work],
            plain: ["main.swift": driver("print((order(2) + nested(3)).joined(separator: \" \"))")]
        )

        let original = "big work unlock big inner work unlock\n"
        XCTAssertEqual(try run(compiled.program).output, original, "no mutant named")
        for (text, expected) in [
            ("count > 1", "small work unlock big inner work unlock\n"),
            ("count > 2", "big work unlock small inner work unlock\n"),
        ] {
            let swapped = try mutant(of: .swapTernary, in: "Work.swift", onTheLineHolding: text, of: compiled)
            XCTAssertEqual(try run(compiled.program, switchingOn: swapped).output, expected, text)
        }
    }

    /// On macOS the `#available` fails, and elsewhere its `*` passes, so what each gives is the same.
    func test_whatAGuardInAnIfConfigClauseBindsOrChecks_isThereAfterIt() throws {
        let guards = """
        @available(macOS 9999, *)
        func latest() -> Int { -3 }

        func bound(_ size: Int, _ found: inout Int) {
            #if !SWIFTMUTATOR_NEVER_DEFINED
            guard let part = size > 1 ? size / 2 : nil else { return }
            #endif
            found = part
        }

        func matched(_ size: Int, _ found: inout Int) {
            #if !SWIFTMUTATOR_NEVER_DEFINED
            guard case let (part, true) = (size, size > 2) else { return }
            #endif
            found = part
        }

        func checked(_ size: Int) -> Int {
            #if !SWIFTMUTATOR_NEVER_DEFINED
            guard #available(macOS 9999, *), size > 3 else { return -3 }
            #endif
            return latest()
        }
        """
        let main = driver("""
        var found = [-1, -1, -1, -1]
        bound(4, &found[0])
        bound(1, &found[1])
        matched(3, &found[2])
        matched(2, &found[3])
        print(found[0], found[1], found[2], found[3], checked(4))
        """)
        let compiled = try compileMutated(["Guards.swift": guards], plain: ["main.swift": main])

        XCTAssertEqual(try run(compiled.program).output, "2 -1 3 -1 -3\n", "no mutant named")
        for (text, expected) in [("size > 1", "2 0 3 -1 -3\n"), ("size > 2", "2 -1 3 2 -3\n")] {
            let boundary = try mutant(of: .relationalBoundary, in: "Guards.swift", onTheLineHolding: text, of: compiled)
            XCTAssertEqual(try run(compiled.program, switchingOn: boundary).output, expected, text)
        }
        XCTAssertFalse(compiled.mutants(in: "Guards.swift", onTheLineHolding: "size > 3").isEmpty)
    }

    /// The list around the `#if` is then the file's, which can't hold a switch, so it goes around each statement of the
    /// clause alone, and the mutants of a `guard let` have no place.
    func test_atAMainFilesTopLevel_anIfConfigClausesStatementsAreSwitchedAlone() throws {
        let main = driver("""
        let size = CommandLine.arguments.count
        #if !SWIFTMUTATOR_NEVER_DEFINED
        print(size > 7 ? "big" : "small")
        defer { print("unlock") }
        guard let part = size > 8 ? nil : size else { exit(1) }
        #endif
        #if !SWIFTMUTATOR_NEVER_DEFINED
        guard #available(macOS 10, *), size > 0 else { exit(1) }
        #endif
        print("work", part)
        """)
        let compiled = try compileMutated(["main.swift": main])

        XCTAssertEqual(try run(compiled.program).output, "small\nwork 1\nunlock\n", "no mutant named")
        let swapped = try mutant(of: .swapTernary, in: "main.swift", onTheLineHolding: "size > 7", of: compiled)
        XCTAssertEqual(try run(compiled.program, switchingOn: swapped).output, "big\nwork 1\nunlock\n")
        XCTAssertEqual(compiled.operators(in: "main.swift", onTheLineHolding: "size > 8"), [])
        XCTAssertFalse(compiled.mutants(in: "main.swift", onTheLineHolding: "size > 0").isEmpty)
    }

    #if canImport(SwiftUI)
    /// A macro alone can declare anything, as `#Preview` does, and a file's top level can't hold an `if` around it.
    func test_aMacroAloneInAFileScopeIfConfigClause_hasNoPlaceForASwitch() throws {
        let row = """
        import SwiftUI

        func isBig(_ size: Int) -> Bool { size > 1 }

        #if !SWIFTMUTATOR_NEVER_DEFINED
        #Preview {
            Text("a").disabled(CommandLine.argc > 2)
        }
        #endif
        """
        let compiled = try compileMutated(["Row.swift": row])

        XCTAssertFalse(compiled.mutants(in: "Row.swift", onTheLineHolding: "size > 1").isEmpty)
        XCTAssertEqual(compiled.operators(in: "Row.swift", onTheLineHolding: "argc > 2"), [])
    }
    #endif

    /// The ID of the first mutant of `operatorId` on the line of the file named `name` that holds `text`.
    private func mutant(
        of operatorId: MutationOperator.Id,
        in name: String,
        onTheLineHolding text: String,
        of compiled: Compiled
    ) throws -> String {
        try XCTUnwrap(
            compiled.mutants(in: name, onTheLineHolding: text).first { $0.mutationOperatorId == operatorId }?.id,
            text
        )
    }
}
