@testable import muterCore
import SwiftParser
import SwiftSyntax
import XCTest

extension GeneratedCodeInClosuresTests {
    /// swift-syntax misreads a capture list that holds a postfix `#if` as the closure's first statement, so a switch
    /// around the closure's statements would take in its start. No switch goes there, or in a block or closure nested
    /// there: an `if` or a call that is all the closure does looks like the last of several statements, and a mutant of
    /// it could leave the closure without a value. The code around such a closure is switched.
    func test_theGeneratedCodeBuildsAroundAClosureWithAnIfInItsCaptureList() throws {
        let compiled = try compileMutated(["Captures.swift": Self.capturesCode])

        let mutants = { compiled.mutants(in: "Captures.swift", onTheLineHolding: $0).count }
        XCTAssertGreaterThan(mutants("total += 1 // before"), 0, "the code around the closure")
        XCTAssertGreaterThan(mutants("total -= 1 // after"), 0, "the code after a closure")
        XCTAssertEqual(mutants("total += 2 // nested"), 0, "a block nested in the closure")
        XCTAssertEqual(mutants("if value > 1 { pick(base) }"), 0, "an `if` that is the closure's value")
        XCTAssertEqual(mutants("look($0 + 1)"), 0, "a closure nested in the closure")
        XCTAssertEqual(mutants("return taken.number > value"), 0, "the closure's own statements")
        XCTAssertEqual(mutants("taken.number > 1 // alone"), 0, "the closure's one statement")
    }

    func test_mutantsInAClosureWithAnIfInItsCaptureList_areSaidToBeLeftOut() throws {
        let source = SourceCodeInfo(
            path: "/path/to/project/Sources/Captures.swift",
            code: Parser.parse(source: Self.capturesCode)
        )
        let visitor = MutationOperator.Id.swapTernary.visitor(.init(), source, .empty)
        visitor.projectRoot = URL(fileURLWithPath: "/path/to/project")
        visitor.walk(source.code)

        XCTAssertEqual(visitor.schemataMappings.mutationSchemata.count, 0)
        XCTAssertEqual(visitor.droppedMutants.map(\.reason), [.inAMisreadClosure])
        XCTAssertEqual(
            visitor.droppedMutants.first?.line.hasSuffix(
                "in a closure whose capture list holds an `#if`, which SwiftMutator can't read"
            ),
            true
        )
    }

    private static let capturesCode = """
    struct Box {
        var number = 1
        var wide: Box { self }
    }

    func call<Value>(_ body: (Int) -> Value) -> Value { body(1) }

    func several(_ box: Box) -> Int {
        var total = 0
        total += 1 // before
        return call { [taken = box
            #if true
            .wide
            #endif
        ] (value: Int) -> Int in
            var total = value
            if total == 1 {
                total += 2 // nested
            }
            return taken.number > value ? total : 2
        } + total
    }

    func alone(_ box: Box) -> Bool {
        return call { [box, taken = box
            #if true
            .wide
            #endif
        ] _ in
            taken.number > 1 // alone
                && box.number > 0
        }
    }

    func pick(_ value: Int) -> Int { value }

    func branching(_ base: Int) -> Int {
        var total = call { [base = base
            #if true
            .advanced(by: 1)
            #endif
        ] value in
            if value > 1 { pick(base) } else { pick(3) }
        }
        total -= 1 // after
        return total
    }

    func look(_ key: Int) -> String? { String(key) }

    func coalesced(_ key: Int?, _ base: Int) -> String? {
        let found = key.map { [base = base
            #if true
            .advanced(by: 1)
            #endif
        ] _ in
            Optional(base).map { look($0 + 1) }
        } ?? "none"
        _ = found
        return found ?? nil
    }
    """
}
