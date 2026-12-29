@testable import muterCore
import SwiftParser
import SwiftSyntax
import XCTest

/// Whether the type of a body's value can depend on a type the body declares (`givesATypeDeclaredInIt`), so that each
/// branch of a switch around the body would give another type (#490).
final class LocalTypesInAValueTests: MuterTestCase {
    func test_aValueThatNamesADeclaredTypesValue_givesTheType() throws {
        for (declaration, value) in [
            ("func title() -> some View { Text(name) }", "title()"),
            ("var title: some View { Text(name) }", "title"),
            ("let title: some View = Text(name)", "title"),
            ("struct Title: View {}", "Title()"),
            ("final class Item {}", "List([Item()])"),
            ("enum Size { case big }", "Frame(Size.big)"),
            ("enum Parts { struct Title: View {} }", "Parts.Title()"),
            ("enum Parts { static var title: some View { Text(name) } }", "Parts.title"),
            ("struct Title {}; let titles: [Title] = make()", "List(titles)"),
            ("struct Title {}; let titles: List = List([Title()])", "titles"),
            ("struct Title {}; let (title, name) = (Title(), 1)", "Frame(title)"),
            ("struct Title {}; let make = { Title() }", "Frame(make())"),
            ("struct Title {}; func make() -> [Title] { [] }", "List(make())"),
            ("struct Title {}; typealias Name = Title", "Frame(Name())"),
            ("struct Title {}; guard let one = [Title()].first else { fatalError() }", "Frame(one)"),
            ("struct Title {}", "Frame(ready ? Title() : Title())"),
            ("struct Title {}", "Frame(first ?? Title())"),
            // A type that is given to another, though it has no values.
            ("enum Width: PreferenceKey { static let defaultValue = 1 }", "Frame(Width.self)"),
            ("enum Tag {}", "Frame(Tag.self)"),
            ("enum Tag {}", "Frame<Tag>()"),
            ("struct Layout { static let width = 1 }", "Frame(Layout())"),
            ("struct Layout { static let wide = Layout() }", "Frame(Layout.wide)"),
            ("struct Layout { static let wide: Self = .init() }", "Frame(Layout.wide)"),
            // A type written without its arguments, which a literal gives.
            ("enum Tab { case home }; let tabs: Set = [Tab.home]", "List(tabs)"),
            ("enum Tab { case home }; @State var tab = Tab.home", "List($tab)"),
            // Members whose type can be the local one.
            ("struct Row {}; struct Rows { var first: Row }; let rows = Rows()", "Frame(rows.first)"),
            ("struct Box<T> { var value: T }; let box = Box(value: 1)", "Frame(box.value)"),
            ("enum Tab { case home, away }; let tab = Tab.home", "Frame(ready ? tab : .away)"),
            ("struct Item { enum Kind { case on }; var kind: Kind }; let item = Item(kind: .on)", "Frame(item.kind)"),
            ("struct Item { typealias ID = Self; var id: ID }", "Frame(Item().id)"),
            ("struct Item { var last: String }; let items = [Item()]", "Frame(items.last)"),
            ("enum Step { case one; var description: some View { Text(name) } }", "Step.one.description"),
            // A modifier of the same name as a member.
            ("struct Row: View { var padding: Int }", "Row(padding: 1).padding(2)"),
            // Constants of a local type.
            ("struct Item {}; enum Samples { static let items = [Item()] }", "Frame(Samples.items)"),
            ("struct Item {}; enum Samples { static func make() -> [Item] { [] } }", "Frame(Samples.make())"),
        ] {
            XCTAssertTrue(try givesALocalType(value, after: declaration), "\(declaration); \(value)")
        }
    }

    func test_aValueWhoseTypeIsAnother_doesNotGiveTheType() throws {
        for (declaration, value) in [
            ("enum Layout { static let width = 1 }", "Frame(Layout.width)"),
            ("struct Layout { static let width = 1 }", "Frame(Layout.width)"),
            ("enum Layout { enum Padding { static let inner = 1 } }", "Frame(Layout.Padding.inner)"),
            ("struct Layout { static let width = 1; private init() {} }", "Frame(Layout.width)"),
            // What only decides between values, or has a type of its own.
            ("enum Tab { case home }; let tab = Tab.home", "Frame(tab == .home ? 1 : 2)"),
            ("enum Tab { case home }; let tab = Tab.home", "Frame(ready ? 1 : tab == .home ? 2 : 3)"),
            ("enum Tab { case home }; let tab = Tab.home; let size = tab == .home ? 1 : 2", "Frame(size)"),
            ("enum Tab { case home }; let tab = Tab.home; let isBig = tab == .home && ready", "Frame(isBig)"),
            ("enum Tab { case home }; let tab = Tab.home; let size = switch tab { case .home: 1 }", "Frame(size)"),
            ("enum Tab { case home }; let tab = Tab.home; let size = if case .home = tab { 1 } else { 2 }",
             "Frame(size)"),
            ("struct Row {}; let rows = [Row()]", "Frame(!rows.isEmpty)"),
            ("struct Row {}; let rows = [Row()]; let isEmpty = rows.isEmpty", "Frame(isEmpty)"),
            ("enum Tab: String { case home }", "Text(Tab.home.rawValue)"),
            ("struct Row { var name: String }; let row = Row(name: name)", "Text(row.name)"),
            ("enum Tab { case home; var title: String { name } }; let tab = Tab.home", "Text(tab.title)"),
            ("enum Tab { case home }; func title(_ tab: Tab) -> String { name }", "Text(title(Tab.home))"),
            ("struct Row { var isOn: Bool }; let rows = [Row()]", "Frame(rows.contains { $0.isOn })"),
            ("struct Layout { var width = 1 }; let layout = Layout()", "Frame(layout.width)"),
            ("enum Tab { case home; func title() -> String { name } }", "Text(Tab.home.title())"),
            ("struct Title {}; let count: Int = [Title()].count", "Frame(count)"),
            ("struct Title {}", "Text(\"\\(Title())\")"),
            ("struct Title {}", "Frame(Title.width == 1)"),
            ("struct Title: View {}", "AnyView(Title())"),
            ("struct Title {}", "self.Title"),
            ("struct Title {}", "Frame(Title: 1)"),
            ("func title() -> Text { Text(name) }", "title()"),
            ("func isBig(_ view: some View) -> Bool { true }", "Frame(isBig(Text(name)))"),
            ("let title = { (view: some View) in 1 }", "Frame(title)"),
        ] {
            XCTAssertFalse(try givesALocalType(value, after: declaration), "\(declaration); \(value)")
        }
    }

    /// Nothing copies what is nested in a body with no switch of its own.
    func test_keepsTheMutantsNestedInABodyWhoseOwnAreDropped() {
        let lines = keptMutantLines(
            in: """
            func row() -> some View {
                func title() -> some View { Text(size > 1) }
                return Stack {
                    Text(size > 1)
                    title()
                }
                .disabled(size > 1)
            }
            """,
            of: [.relationalBoundary]
        )

        XCTAssertEqual(lines, [2, 4])
    }

    /// A nested switch still changes the type of one value only, where another has to be of its type.
    func test_dropsTheMutantsNestedInOneOfTwoValuesOfABodyWhoseOwnAreDropped() {
        for value in [
            "if isReady { return Stack { title() } }; return Stack { Text(size > 1) }",
            "return isReady ? Stack { title() } : Stack { Text(size > 1) }",
            "return List([Stack { title() }, Stack { Text(size > 1) }], isReady ? 1 : 2)",
            "let on = Stack { title(); Text(size > 1) }; let off = Stack { title() }; return isReady ? on : off",
            "var row = Stack { title() }; row = Stack { Text(size > 1) }; return row.dimmed(size > 1)",
        ] {
            let lines = keptMutantLines(
                in: """
                func row() -> some View {
                    func title() -> some View { Text(size > 1) }
                    \(value)
                }
                """,
                of: [.relationalBoundary, .negateConditional, .swapTernary]
            )

            XCTAssertEqual(lines, [2], value)
        }
    }

    /// A builder's `if` takes branches of two types, and an `any` type takes any value.
    func test_keepsABodysOwnMutantsBesideALocalTypeWhereBranchesMayDiffer() {
        for opening in ["func row() -> any View", "func row() -> Row"] {
            let lines = keptMutantLines(in: """
            \(opening) {
                struct Title: View {}
                return Stack(Title(), isWide: size > 1)
            }
            """)

            XCTAssertEqual(lines, [3], opening)
        }
    }

    /// Whether a function that declares `declaration` and returns `value` gives a type it declares.
    private func givesALocalType(_ value: String, after declaration: String) throws -> Bool {
        let code = "func row() -> some View { \(declaration); return Stack(\(value), isWide: size > 1) }"
        let function = Parser.parse(source: code).statements.first?.item.as(FunctionDeclSyntax.self)
        return try XCTUnwrap(function?.body?.statements, code).givesATypeDeclaredInIt
    }

    /// The lines of the mutants, of `operators` or of all, left after discovery's per-file pruning.
    private func keptMutantLines(in text: String, of operators: [MutationOperator.Id]? = nil) -> [Int] {
        let source = SourceCodeInfo(path: "/path/to/Row.swift", code: Parser.parse(source: text))
        var mappings = generateSchemataMappings(for: source)
        for index in mappings.indices {
            mappings[index].dropSchemataThatBreakAnOpaqueType(of: source.code)
        }

        let kept = mappings.flatMap(\.mutationSchemata)
            .filter { operators?.contains($0.mutationOperatorId) ?? true }
        return Set(kept.map(\.position.line)).sorted()
    }
}
