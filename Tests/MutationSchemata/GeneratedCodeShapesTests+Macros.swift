@testable import muterCore
import XCTest

/// A body or a value that is a macro alone, in parentheses, in a `#if` or neither. `#Predicate { … }` as the value of
/// an `if` expression's branch doesn't compile, so each branch of its switch has to return it.
extension GeneratedCodeShapesTests {
    /// Every predicate is `$0 > 1` but for the ones in clauses that aren't compiled, so 1 fits none of them until the
    /// boundary mutant of its line is on.
    func test_aMacroAlone_isReturned_inParenthesesAndIfConfigs() throws {
        let compiled = try compileMutated(
            ["Predicates.swift": predicates],
            plain: ["main.swift": driver(printingTheFitting)]
        )

        XCTAssertEqual(try run(compiled.program).output, "\n", "no mutant named")
        let names = [
            "bare", "parens", "twice", "inIf", "clauseParens", "inInnerIf", "inElse", "getter", "closure", "untyped",
            "global", "annotated", "argument",
        ]
        for name in names {
            let mutant = try XCTUnwrap(
                compiled.mutants(in: "Predicates.swift", onTheLineHolding: "// \(name)")
                    .first { $0.mutationOperatorId == .relationalBoundary }?.id,
                name
            )
            XCTAssertEqual(try run(compiled.program, switchingOn: mutant).output, "\(name)\n")
        }
    }

    /// What the other clauses do can't always be returned: a call that never returns, one whose result a `Void` closure
    /// throws away, or the parts of a result builder. Each compiles in the switch as it is.
    func test_theOtherClausesOfAMacrosIfConfig_areLeftAsTheyAre() throws {
        let compiled = try compileMutated(
            ["Others.swift": otherClauses],
            plain: ["main.swift": driver("print(choosing(5), dropped(2), Home(size: 1).text)")]
        )

        XCTAssertEqual(try run(compiled.program).output, "2 1 <small>\n", "no mutant named")
        for (text, expected) in [("size > 5", "1 1 <small>\n"), ("size > 0", "2 1 <big>\n")] {
            let swapped = try XCTUnwrap(
                compiled.mutants(in: "Others.swift", onTheLineHolding: text)
                    .first { $0.mutationOperatorId == .swapTernary }?.id,
                text
            )
            XCTAssertEqual(try run(compiled.program, switchingOn: swapped).output, expected, text)
        }
        for text in ["never made", "dropping(key"] {
            XCTAssertFalse(compiled.mutants(in: "Others.swift", onTheLineHolding: text).isEmpty, text)
        }
    }

    /// A `return` turns a result builder off. One that a protocol gives a property isn't seen, but for the array.
    func test_aMacroAlone_isNotReturned_inAResultBuildersBody() throws {
        let builders = """
        import Foundation

        @resultBuilder enum ListBuilder {
            static func buildExpression(_ part: Predicate<Int>) -> [Predicate<Int>] { [part] }
            static func buildBlock(_ parts: [Predicate<Int>]...) -> [Predicate<Int>] { Array(parts.joined()) }
            static func buildEither(first part: [Predicate<Int>]) -> [Predicate<Int>] { part }
            static func buildEither(second part: [Predicate<Int>]) -> [Predicate<Int>] { part }
        }
        typealias List = [Predicate<Int>]
        protocol Listed { @ListBuilder var parts: [Predicate<Int>] { get } }

        @ListBuilder func bare() -> List { #Predicate<Int> { $0 > 1 } }
        @ListBuilder var parens: List { (#Predicate<Int> { $0 > 2 }) }
        @ListBuilder func inIf() -> List {
            #if !SWIFTMUTATOR_NEVER_DEFINED
            #Predicate<Int> { $0 > 3 }
            #endif
        }
        struct Bare: Listed { var parts: [Predicate<Int>] { #Predicate<Int> { $0 > 4 } } }
        struct InIf: Listed {
            var parts: [Predicate<Int>] {
                #if !SWIFTMUTATOR_NEVER_DEFINED
                #Predicate<Int> { $0 > 5 }
                #endif
            }
        }
        """
        let main = driver("print(bare().count, parens.count, inIf().count, Bare().parts.count, InIf().parts.count)")
        let compiled = try compileMutated(["Builders.swift": builders], plain: ["main.swift": main])

        XCTAssertEqual(try run(compiled.program).output, "1 1 1 1 1\n")
    }

    private var otherClauses: String {
        """
        import Foundation

        func perform(_ work: () -> Void) { work() }
        extension NSMutableArray {
            @discardableResult func dropping(_ index: Int) -> Int { removeObject(at: index); return count }
        }

        func choosing(_ size: Int) -> Int {
            #if SWIFTMUTATOR_NEVER_DEFINED
            #size(1 > 2)
            #else
            size > 5 ? 1 : 2
            #endif
        }
        func never(_ size: Int) -> Predicate<Int> {
            #if SWIFTMUTATOR_NEVER_DEFINED
            #Predicate { $0 > 1 }
            #else
            fatalError("never made" + (size > 1 ? "a" : "b"))
            #endif
        }
        func dropped(_ key: Int) -> Int {
            let sizes = NSMutableArray(array: [1, 3])
            perform {
                #if SWIFTMUTATOR_NEVER_DEFINED
                #log(1 > 2)
                #else
                sizes.dropping(key - 1)
                #endif
            }
            return sizes.count
        }

        @resultBuilder enum LineBuilder {
            static func buildBlock(_ parts: String...) -> String { parts.joined() }
            static func buildEither(first part: String) -> String { part }
            static func buildEither(second part: String) -> String { part }
            static func buildFinalResult(_ line: String) -> String { "<" + line + ">" }
        }
        protocol Page { @LineBuilder var text: String { get } }
        struct Home: Page {
            let size: Int
            var text: String {
                #if SWIFTMUTATOR_NEVER_DEFINED
                #banner(1 > 2)
                #else
                size > 0 ? "small" : "big"
                #endif
            }
        }
        """
    }

    /// Prints the name of each predicate that 1 fits.
    private var printingTheFitting: String {
        """
        import Foundation

        let all: [(String, Predicate<Int>)] = [
            ("bare", bare()), ("parens", parens()), ("twice", twice()), ("inIf", inIf()),
            ("clauseParens", clauseParens()), ("inInnerIf", inInnerIf()), ("inElse", inElse()), ("getter", getter),
            ("closure", closure()), ("untyped", untyped()), ("global", global), ("annotated", annotated),
            ("argument", argument()),
        ]
        print(try all.filter { try $0.1.evaluate(1) }.map(\\.0).joined(separator: " "))
        """
    }

    private var predicates: String {
        """
        import Foundation

        func bare() -> Predicate<Int> { #Predicate { $0 > 1 } } // bare
        func parens() -> Predicate<Int> { (#Predicate { $0 > 1 }) } // parens
        func twice() -> Predicate<Int> {
            // A comment before the value.
            ((#Predicate { $0 > 1 })) // twice
        }
        func inIf() -> Predicate<Int> {
            #if !SWIFTMUTATOR_NEVER_DEFINED
            #Predicate { $0 > 1 } // inIf
            #endif
        }
        func clauseParens() -> Predicate<Int> {
            #if !SWIFTMUTATOR_NEVER_DEFINED
            (#Predicate { $0 > 1 }) // clauseParens
            #endif
        }
        func inInnerIf() -> Predicate<Int> {
            #if !SWIFTMUTATOR_NEVER_DEFINED
            #if !SWIFTMUTATOR_NEVER_DEFINED
            #Predicate { $0 > 1 } // inInnerIf
            #endif
            #endif
        }
        func inElse() -> Predicate<Int> {
            #if SWIFTMUTATOR_NEVER_DEFINED
            #Predicate { $0 > 100 }
            #else
            (#Predicate { $0 > 1 }) // inElse
            #endif
        }
        var getter: Predicate<Int> {
            get {
                #if !SWIFTMUTATOR_NEVER_DEFINED
                #Predicate { $0 > 1 } // getter
                #endif
            }
        }
        func closure() -> Predicate<Int> {
            let made = { () -> Predicate<Int> in
                #if !SWIFTMUTATOR_NEVER_DEFINED
                (#Predicate<Int> { $0 > 1 }) // closure
                #endif
            }
            return made()
        }
        func untyped() -> Predicate<Int> {
            let made = { (#Predicate<Int> { $0 > 1 }) } // untyped
            return made()
        }
        let global = (#Predicate<Int> { $0 > 1 }) // global
        let annotated: Predicate<Int> = ((#Predicate { $0 > 1 })) // annotated
        func argument(_ given: Predicate<Int> = (#Predicate { $0 > 1 })) -> Predicate<Int> { given } // argument
        """
    }
}
