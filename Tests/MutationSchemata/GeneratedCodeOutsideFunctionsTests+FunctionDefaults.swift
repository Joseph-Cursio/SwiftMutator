@testable import muterCore
import SwiftParser
import SwiftSyntax
import XCTest

/// The default of a parameter whose type is a function, however the type is written. A switch around one is a closure
/// called on the spot, whose result can't become a non-escaping function.
extension GeneratedCodeOutsideFunctionsTests {
    /// Each `DROPPED` line's mutants have no place, and each `KEPT` line's do. The file is compiled with the switches
    /// in it, so a kept one that can't build fails, and so does a line the compiler wouldn't take as written.
    func test_theDefaultOfANonEscapingFunction_isLeftOut_howeverItsTypeIsWritten() throws {
        let compiled = try compileMutated(
            ["Defaults.swift": functionDefaults],
            plain: ["main.swift": driver("print(inParentheses(), escaping())")]
        )

        XCTAssertEqual(try run(compiled.program).output, "1 1\n")
        let lines = functionDefaults.components(separatedBy: "\n")
        // The bodies have mutants too, but only the defaults hold a comparison.
        let mutated = Set(
            compiled.mutants(in: "Defaults.swift").filter { $0.mutationOperatorId == .ror }.map(\.position.line)
        )
        for (index, line) in lines.enumerated() where line.contains("// DROPPED") || line.contains("// KEPT") {
            XCTAssertEqual(mutated.contains(index + 1), line.contains("// KEPT"), line)
        }
    }

    /// Aliases that name each other, which doesn't compile, must not keep discovery going for ever.
    func test_aliasesThatNameEachOther_areNoFunction() throws {
        let source = Parser.parse(source: """
        typealias First = Second
        typealias Second = First
        func f(act: First = 2 > 1 ? run : stop) {}
        """)
        let value = try XCTUnwrap(source.statements.last?.item.as(FunctionDeclSyntax.self)?
            .signature.parameterClause.parameters.first?.defaultValue)

        XCTAssertTrue(value.canHoldASwitch)
    }

    private var functionDefaults: String {
        """
        let many = CommandLine.arguments.count
        func one() -> Int { 1 }
        func two() -> Int { 2 }

        func plain(_ make: () -> Int = many > 5 ? two : one) -> Int { make() } // DROPPED
        func inParentheses(_ make: (() -> Int) = many > 5 ? two : one) -> Int { make() } // DROPPED
        func inTwo(_ make: ((() -> Int)) = many > 5 ? two : one) -> Int { make() } // DROPPED
        func sendable(_ make: (@Sendable () -> Int) = many > 5 ? two : one) -> Int { make() } // DROPPED
        func escaping(_ make: @escaping (() -> Int) = many > 5 ? { 2 } : { 1 }) -> Int { make() } // KEPT
        func escapingInside(_ make: (@escaping () -> Int) = many > 5 ? { 2 } : { 1 }) -> Int { make() } // KEPT
        func optional(_ make: (() -> Int)? = many > 5 ? two : one) -> Int? { make?() } // KEPT
        func labelled(_ make: (_: () -> Int) = many > 5 ? { 2 } : { 1 }) -> Int { make() } // KEPT
        func ofC(_ make: @convention(c) () -> Int = many > 5 ? { 2 } : { 1 }) -> Int { make() } // KEPT
        func ofCInside(_ make: (@convention(c) () -> Int) = many > 5 ? { 2 } : { 1 }) -> Int { make() } // KEPT
        func pair(_ pair: (Int, Int) = many > 5 ? (1, 2) : (3, 4)) -> Int { pair.0 } // KEPT

        typealias Make = () -> Int
        typealias Remade = (Make)
        typealias Giving<Value> = () -> Value
        typealias Same<Value> = Value
        typealias Maybe = (() -> Int)?
        typealias Number = Int
        typealias Pointer = @convention(c) () -> Int
        func aliased(_ make: Make = many > 5 ? two : one) -> Int { make() } // DROPPED
        func realiased(_ make: (Remade) = many > 5 ? two : one) -> Int { make() } // DROPPED
        func genericAlias(_ make: Giving<Int> = many > 5 ? two : one) -> Int { make() } // DROPPED
        func escapingAlias(_ make: @escaping Make = many > 5 ? { 2 } : { 1 }) -> Int { make() } // KEPT
        func autoclosure(_ make: @autoclosure Make = many > 5 ? 1 : 2) -> Int { make() } // KEPT
        func optionalAlias(_ make: Maybe = many > 5 ? two : one) -> Int? { make?() } // KEPT
        func pointerAlias(_ make: Pointer = many > 5 ? { 2 } : { 1 }) -> Int { make() } // KEPT
        func number(_ number: Number = many > 5 ? 1 : 2) -> Int { number } // KEPT
        func shadowed<Make: ExpressibleByIntegerLiteral>(_ make: Make = many > 5 ? 1 : 2) -> Make { make } // KEPT

        struct Outer {
            typealias Act = () -> Int
            typealias Make = Int
            func member(_ make: Act = many > 5 ? two : one) -> Int { make() } // DROPPED
            func nearest(_ make: Make = many > 5 ? 1 : 2) -> Int { make } // KEPT
            subscript(_ make: Self.Act = many > 5 ? two : one) -> Int { make() } // DROPPED
            struct Inner {
                typealias Deep = () -> Int
                init(_ make: Act = many > 5 ? two : one) { _ = make() } // DROPPED
            }
        }

        extension Outer {
            typealias Late = () -> Int
            func fromTheType(_ make: Act = many > 5 ? two : one) -> Int { make() } // DROPPED
        }

        extension Outer.Inner {
            func ofANestedType(_ make: Deep = many > 5 ? two : one) -> Int { make() } // DROPPED
        }

        struct Box<Make: ExpressibleByIntegerLiteral> {}
        extension Box {
            func ofItsParameter(_ make: Make = many > 5 ? 1 : 2) -> Make { make } // KEPT
        }

        extension [Int] {
            typealias OfArray = () -> Int
            func ofAnArray(_ make: OfArray = many > 5 ? two : one) -> Int { make() } // DROPPED
        }
        extension [String: Int] {
            typealias OfDictionary = () -> Int
            func ofADictionary(_ make: OfDictionary = many > 5 ? two : one) -> Int { make() } // DROPPED
        }
        extension Int? {
            typealias OfOptional = () -> Int
            func ofAnOptional(_ make: Self.OfOptional = many > 5 ? two : one) -> Int { make() } // DROPPED
        }

        func qualified(_ make: Outer.Act = many > 5 ? two : one) -> Int { make() } // DROPPED
        func fromAnExtension(_ make: Outer.Late = many > 5 ? two : one) -> Int { make() } // DROPPED
        func ofANested(_ make: Outer.Inner.Deep = many > 5 ? two : one) -> Int { make() } // DROPPED
        func qualifiedNumber(_ make: Outer.Make = many > 5 ? 1 : 2) -> Int { make } // KEPT

        #if DEBUG
        typealias Conditional = () -> Int
        #else
        typealias Conditional = @Sendable () -> Int
        #endif
        func conditional(_ make: Conditional = many > 5 ? two : one) -> Int { make() } // DROPPED
        """
    }
}
