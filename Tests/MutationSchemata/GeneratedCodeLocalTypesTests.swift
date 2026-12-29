@testable import muterCore
import XCTest

/// Bodies that declare a type, or a value of a `some` type, compiled as a run compiles them (#490).
final class GeneratedCodeLocalTypesTests: GeneratedCodeTestCase {
    /// Each branch of the switch of a body of a `some` type would declare a type of its own. So where the body's value
    /// can have that type its own mutants are dropped, and where it can't they stay, as do those nested in it.
    func test_theGeneratedCodeBuildsInAnOpaqueBodyThatDeclaresTypes() throws {
        let compiled = try compileMutated(["Views.swift": Self.views + Self.opaqueBodies])

        func isMutated(_ text: String) -> Bool {
            !compiled.mutants(in: "Views.swift", onTheLineHolding: text).isEmpty
        }
        for own in 101 ... 114 {
            XCTAssertFalse(isMutated("size > \(own)"), "the body's own \(own)")
        }
        for kept in 201 ... 219 {
            XCTAssertTrue(isMutated("size > \(kept)"), "\(kept)")
        }
    }

    /// A closure can't hold a variable of a `some` type with a getter, so the copies go in a chain.
    func test_theGeneratedCodeBuildsInABodyWithALocalOpaqueGetter() throws {
        let code = Self.views + """
        func erased(_ size: Int) -> AnyView {
            var title: some View { Text("title") }
            return AnyView(title.dimmed(size > 1))
        }

        """
        let compiled = try compileMutated(["Views.swift": code])

        XCTAssertEqual(
            compiled.operators(in: "Views.swift", onTheLineHolding: "size > 1"), [.ror, .relationalBoundary]
        )
    }

    private static let views = """
    protocol View {}
    struct Text: View { var text: String; init(_ text: String) { self.text = text } }
    struct Dimmed<Content: View>: View { var content: Content; var isOn: Bool }
    struct Stack<Content: View>: View { init(@Builder _ content: () -> Content) {} }
    enum Either<First: View, Second: View>: View { case first(First), second(Second) }
    @resultBuilder enum Builder {
        static func buildBlock<Content: View>(_ content: Content) -> Content { content }
        static func buildEither<First: View, Second: View>(first: First) -> Either<First, Second> { .first(first) }
        static func buildEither<First: View, Second: View>(second: Second) -> Either<First, Second> { .second(second) }
    }
    protocol Key { static var defaultValue: Int { get } }
    struct Setting<Content: View, Name: Key>: View { var content: Content }
    extension View { func setting<Name: Key>(_ key: Name.Type) -> some View { Setting<Self, Name>(content: self) } }
    struct Box<Content>: View { var content: Content }
    struct AnyView: View { init(_ view: some View) {} }
    struct Each<Item, Row: View>: View { init(_ items: [Item], row: (Item) -> Row) {} }
    extension View { func dimmed(_ isOn: Bool) -> some View { Dimmed(content: self, isOn: isOn) } }

    """

    private static let opaqueBodies = """
    func localFunction(_ size: Int) -> some View {
        func title() -> some View { Text(size > 201 ? "big" : "small") }
        return title().dimmed(size > 101)
    }
    var size: Int { 3 }
    var localGetter: some View {
        var title: some View { Text(size > 202 ? "big" : "small") }
        return title.dimmed(size > 102)
    }
    func localView(_ size: Int) -> some View {
        struct Title: View { var isBig: Bool }
        let title = Title(isBig: size > 103)
        return title.dimmed(true)
    }
    func localConstant(_ size: Int) -> some View {
        let title: some View = Text("title")
        return title.dimmed(size > 104)
    }
    func localData(_ size: Int) -> some View {
        struct Row { var size: Int }
        let rows = [Row(size: size)]
        return Each(rows) { row in Text(row.size > 1 ? "big" : "small") }
            .dimmed(size > 105)
    }
    func inABranch(_ size: Int, _ isReady: Bool) -> some View {
        if isReady {
            struct Title: View {}
            return Dimmed(content: Title(), isOn: size > 106)
        }
        fatalError()
    }
    func aliased(_ size: Int) -> some View {
        struct Title: View {}
        typealias Heading = Title
        func made() -> Heading? { Heading() }
        guard let title = made() else { fatalError() }
        return title.dimmed(size > 107)
    }
    func aList(_ size: Int) -> [some View] {
        struct Title: View {}
        return Array([Title(), Title()].prefix(size > 108 ? 1 : 2))
    }

    func twoReturns(_ size: Int, _ isReady: Bool) -> some View {
        func title(_ isOn: Bool) -> some View { Text("title").dimmed(isOn) }
        guard isReady else {
            return Stack { title(true) }
        }
        return Stack { title(size > 109) }
    }
    func aKey(_ size: Int) -> some View {
        enum Width: Key { static var defaultValue: Int { 1 } }
        return Text("title").setting(Width.self).dimmed(size > 110)
    }

    func aModifierNamedAsAMember(_ size: Int) -> some View {
        struct Row: View { var dimmed: Bool }
        return Row(dimmed: true).dimmed(size > 111)
    }
    func aNestedType(_ size: Int) -> some View {
        struct Item { enum Kind { case on }; var kind: Kind }
        return Box(content: Item(kind: .on).kind).dimmed(size > 112)
    }
    func constantsOfALocalType(_ size: Int) -> some View {
        struct Item {}
        enum Samples { static let item = Item() }
        return Box(content: Samples.item).dimmed(size > 113)
    }
    func inAVariable(_ size: Int, _ isReady: Bool) -> some View {
        func title(_ isOn: Bool) -> some View { Text("title").dimmed(isOn) }
        let on = Stack { title(size > 114) }
        let off = Stack { title(true) }
        return isReady ? on : off
    }

    func inAClosure(_ size: Int) -> some View {
        func title(_ isOn: Bool) -> some View { Text("title").dimmed(isOn) }
        return Stack { title(size > 211) }.dimmed(true)
    }
    func aTernary(_ size: Int) -> some View {
        enum Level { case low, high }
        let level: Level = size > 212 ? .high : .low
        return Text(level == .high ? "\\(level)" : "\\(level)!").dimmed(size > 213)
    }
    func aStructOfConstants(_ size: Int) -> some View {
        struct Layout { static let isOn = true }
        return Text("title").dimmed(Layout.isOn).dimmed(size > 214)
    }
    func members(_ size: Int) -> some View {
        struct Draft { var name: String; var isValid: Bool { !name.isEmpty } }
        let draft = Draft(name: "a")
        return Text(draft.name).dimmed(draft.isValid).dimmed(size > 215)
    }
    func whetherAnyIsOn(_ size: Int) -> some View {
        struct Row { var isOn: Bool }
        let rows = [Row(isOn: true)]
        return Text("title").dimmed(rows.contains { $0.isOn }).dimmed(size > 217)
    }
    func aMethodsText(_ size: Int) -> some View {
        enum Level { case low; func title() -> String { "low" } }
        return Text(Level.low.title()).dimmed(size > 218)
    }
    func aLiteralsMember(_ size: Int) -> some View {
        struct Layout { var isOn = true }
        let layout = Layout()
        return Text("title").dimmed(layout.isOn).dimmed(size > 219)
    }
    func aFunctionOfALocalType(_ size: Int) -> some View {
        enum Level { case low, high }
        func title(_ level: Level) -> String { "\\(level)" }
        return Text(title(.high)).dimmed(size > 216)
    }

    func unrelatedType(_ size: Int) -> some View {
        struct Row { var size: Int }
        let count: Int = [Row(size: size)].count
        return Text("\\(count)").dimmed(size > 203)
    }
    func constants(_ size: Int) -> some View {
        enum Layout { static let limit = 1 }
        return Text("title").dimmed(size > 204 && Layout.limit > 1)
    }
    func inAString(_ size: Int) -> some View {
        struct Row { var size: Int }
        let row = Row(size: size)
        return Text("\\(row.size)").dimmed(size > 205)
    }
    func erased(_ size: Int) -> some View {
        func title() -> some View { Text("title") }
        return AnyView(title().dimmed(size > 206))
    }
    func compared(_ size: Int) -> some View {
        struct Row { var size: Int }
        return Text("title").dimmed(Row(size: size).size == 1).dimmed(size > 207)
    }
    func concrete(_ size: Int) -> some View {
        func title() -> Text { Text("title") }
        return title().dimmed(size > 208)
    }
    func notOpaque(_ size: Int) -> Bool {
        struct Row { var size: Int }
        return Row(size: size).size > 1 && size > 209
    }
    func anArgument(_ size: Int) -> some View {
        func isBig(_ view: some View) -> Bool { size > 1 }
        return Text("title").dimmed(isBig(Text("a"))).dimmed(size > 210)
    }

    """
}
