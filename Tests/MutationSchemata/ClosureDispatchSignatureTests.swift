@testable import muterCore
import SwiftParser
import SwiftSyntax
import XCTest

/// Where `MutationSwitch.inClosures` may switch a list's mutants, each copy in a closure of its own (#291), and the
/// signature its closures take. In each case the list is the one whose first statement is `marked()`.
final class ClosureDispatchSignatureTests: XCTestCase {
    private func signature(_ code: String, file: StaticString = #filePath, line: UInt = #line) throws -> String? {
        let lists = CodeBlockListCollector.lists(in: Parser.parse(source: code))
        let list = try XCTUnwrap(
            lists.first { $0.first?.item.trimmedDescription == "marked()" },
            "no list starts with marked()",
            file: file,
            line: line
        )
        return list.closureDispatchSignature?.text
    }

    func test_aFunctionsOrAGettersBody_takesClosuresOfItsSignature() throws {
        let cases: [(String, String)] = [
            ("func f() -> Int { marked(); return 1 }", "() -> Int"),
            ("func f() { marked(); work() }", "() -> Void"),
            ("func f() -> () { marked(); work() }", "() -> ()"),
            ("func f() throws -> [Int] { marked(); return [] }", "() throws -> [Int]"),
            ("func f(_ g: () throws -> Int) rethrows -> Int { marked(); return try g() }", "() throws -> Int"),
            ("func f() throws(E) -> Int { marked(); return 1 }", "() throws(E) -> Int"),
            ("func f() throws(Never) -> Int { marked(); return 1 }", "() -> Int"),
            ("actor A { static func f() -> Int { marked(); return 1 } }", "() -> Int"),
            ("actor A {}; extension B { func f() -> Int { marked(); return 1 } }", "() -> Int"),
            ("struct S { func g() -> Int { func f() -> Int { marked(); return 1 }; return f() } }", "() -> Int"),
            ("func f<T>(_ t: T) -> T { marked(); return t }", "() -> T"),
            ("mutating func f(_ x: inout Int) -> Int { marked(); return x }", "() -> Int"),
            ("var v: Int { marked(); return 1 }", "() -> Int"),
            ("var v: Int { get throws { marked(); return 1 } }", "() throws -> Int"),
            ("subscript(i: Int) -> String { marked(); return \"\" }", "() -> String"),
            ("subscript(i: Int) -> String { get { marked(); return \"\" } set {} }", "() -> String"),
        ]
        for (code, expected) in cases {
            XCTAssertEqual(try signature(code), expected, code)
        }
    }

    func test_aBlockThatEndsInAReturn_takesTheFunctionsSignature() throws {
        let cases: [String] = [
            "func f(_ x: Int) -> Int { if x > 0 { marked(); return 1 }; return 0 }",
            "func f(_ x: Int?) -> Int { guard let x else { marked(); return 0 }; return x }",
            "func f(_ x: Int) -> Int { switch x { case 0: marked(); return 1; default: return 0 } }",
            "func f(_ xs: [Int]) -> Int { for x in xs { marked(); return x }; return 0 }",
            "func f(_ x: Int) { if x > 0 { marked(); return }; work() }",
            "func f(_ xs: [Int]) -> Int { marked(); for x in xs { if x > 0 { break } }; return 0 }",
            "func f(_ xs: [Int]) -> Int { marked(); outer: for x in xs { for y in xs { continue outer } }; return 0 }",
            "func f() -> Int { marked(); let x: Int; if c { x = 1 } else { x = 2 }; return x }",
            "func f() -> AnyView { marked(); let v: some View = V(); return AnyView(v) }",
            "func f() -> AnyView { marked(); func v() -> some View { V() }; return AnyView(v()) }",
        ]
        for code in cases {
            XCTAssertNotNil(try signature(code), code)
        }
    }

    // The compiler can't work out the getter's type in a closure.
    func test_aLocalOpaqueGetter_keepsTheChain() throws {
        XCTAssertNil(try signature("func f() -> AnyView { marked(); var v: some View { V() }; return AnyView(v) }"))
    }

    func test_whatAClosureWouldChange_keepsTheChain() throws {
        let cases: [(String, String)] = [
            ("init() { marked(); value = 1 }", "an initializer"),
            ("deinit { marked(); work() }", "a deinit"),
            ("var v: Int = 0 { didSet { marked(); v = 1 } }", "an observer"),
            ("var v: Int { get { 1 } set { marked(); work() } }", "a setter"),
            ("let c = { marked(); return 1 }", "a closure"),
            ("marked(); work()", "top-level code"),
            ("func f() -> some P { marked(); return S() }", "an opaque result"),
            ("func f() -> Int! { marked(); return 1 }", "an implicitly unwrapped result"),
            ("@ViewBuilder func f() -> V { marked(); return V() }", "a result builder"),
            ("var body: some View { marked(); Text(\"\") }", "a builder a protocol gives"),
            ("func f(_ x: consuming T) -> Int { marked(); return 1 }", "a consuming parameter"),
            ("func f(_ x: sending T) -> Int { marked(); return 1 }", "a sending parameter"),
            ("consuming func f() -> Int { marked(); return 1 }", "a consuming function"),
            ("func f() async -> Int { marked(); return await g() }", "an await"),
            ("func f() async -> Int { marked(); return 1 }", "an async function, whose caller's isolation it may take"),
            ("var v: Int { get async { marked(); return 1 } }", "an async getter"),
            ("actor A { func f() -> Int { marked(); return 1 } }", "an actor's method"),
            ("actor A { var v: Int { marked(); return 1 } }", "an actor's property"),
            ("actor A {}; extension A { func f() -> Int { marked(); return 1 } }", "an extension of an actor"),
            ("actor Box<T> {}; extension Box<Int> { func f() -> Int { marked(); return 1 } }", "a generic actor's"),
            ("extension Actor { func f() -> Int { marked(); return 1 } }", "an extension of Actor"),
            ("protocol W: Actor {}; extension W { func f() -> Int { marked(); return 1 } }", "an actor protocol's"),
            ("extension P where Self: Actor { func f() -> Int { marked(); return 1 } }", "an actor-bound extension"),
            ("actor A { init() { func f() -> Int { marked(); return 1 }; _ = f() } }", "a function in an actor's init"),
            ("func g(_ a: isolated A) -> Int { func f() -> Int { marked(); return 1 }; return f() }",
             "a function in one with an isolated parameter"),
            ("func g() async -> Int { func f() -> Int { marked(); return 1 }; return f() }",
             "a function in an async one"),
            ("let c = { func f() -> Int { marked(); return 1 }; return f() }", "a function in a closure"),
            ("func f(_ x: NS) -> sending NS { marked(); return x }", "a sending result"),
            ("func f() -> Int { marked(); Task { work() }; return 1 }", "a task"),
            ("func f() -> Int { marked(); let y = consume x; return y }", "a consume"),
            ("func f() -> Int { marked(); work(); }", "a value function that falls off its end"),
            ("func f() -> Int { marked() }", "a single expression"),
            ("func f(_ x: Int) { if x > 0 { marked(); work() }; work() }", "a block that falls through"),
            ("func f(_ x: Int) -> Int { do { if x > 0 { marked(); return try g() } } catch {}; return 0 }", "a do"),
            ("func f(_ xs: [Int]) -> Int { for x in xs { if x > 0 { marked(); break; return 1 } }; return 0 }",
             "a break out of the block"),
            ("func f(_ xs: [Int]) -> Int { for x in xs { if x > 0 { marked(); continue; return 1 } }; return 0 }",
             "a continue out of the block"),
            ("func f(_ x: Int) -> Int { switch x { case 0: marked(); fallthrough; default: return 0 } }",
             "a fallthrough"),
            ("func f(_ c: Bool) -> Int { let x: Int; if c { marked(); x = 1; return x }; x = 2; return x }",
             "a variable the block initializes"),
            ("func f() -> Int { #if DEBUG\nmarked(); return 1\n#else\nreturn 2\n#endif }", "a #if clause"),
        ]
        for (code, shape) in cases {
            XCTAssertNil(try signature(code), shape)
        }
    }
}
