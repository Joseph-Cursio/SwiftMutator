@testable import muterCore
import SwiftParser
import XCTest

/// A getter or function returning `some …` that is not a result builder compiles its switch as an
/// `if` expression, so every branch must have one type. A switch nested in a builder closure inside
/// it changes the default branch's type (`_ConditionalContent<…>`) and the build of every mutant
/// fails ("failed to produce diagnostic for expression"). Those nested mutants are dropped; the
/// outer ones, and every mutant in a builder or a concretely typed body, are kept.
final class OpaqueBodyNestedSchemataTests: MuterTestCase {

    func test_dropsMutantsNestedInsideAnOpaqueNonBuilderGetter() {
        let lines = keptMutantLines(in: """
        struct Row: View {
            var isExpanded: Bool
            private var toggle: some View {
                Button {
                    print("tap")
                } label: {
                    Image(systemName: isExpanded ? "up" : "down")
                }
                .accessibilityLabel(isExpanded ? "Collapse" : "Expand")
            }
        }
        """)

        XCTAssertEqual(lines, [9], "the label's nested mutant (line 7) is dropped, the outer one kept")
    }

    func test_keepsNestedMutantsInABody() {
        let lines = keptMutantLines(in: """
        struct Row: View {
            var isExpanded: Bool
            var body: some View {
                Button {
                    print("tap")
                } label: {
                    Image(systemName: isExpanded ? "up" : "down")
                }
                .accessibilityLabel(isExpanded ? "Collapse" : "Expand")
            }
        }
        """)

        XCTAssertEqual(lines, [7, 9])
    }

    func test_keepsNestedMutantsInAnExplicitBuilder() {
        let lines = keptMutantLines(in: """
        struct Row: View {
            var isExpanded: Bool
            @ViewBuilder private var toggle: some View {
                Button {
                    print("tap")
                } label: {
                    Image(systemName: isExpanded ? "up" : "down")
                }
                .accessibilityLabel(isExpanded ? "Collapse" : "Expand")
            }
        }
        """)

        XCTAssertEqual(lines, [7, 9])
    }

    func test_keepsNestedMutantsWhenTheReturnTypeIsConcrete() {
        let lines = keptMutantLines(in: """
        func check(_ values: [Int], _ limit: Int) -> Bool {
            let small = values.filter { value in value < limit }
            return small.count > 1
        }
        """)

        XCTAssertEqual(lines, [2, 3])
    }

    /// A `return` turns the builder off, whether an attribute or a protocol gives it.
    func test_dropsNestedMutantsInABuildersBodyWithAReturn() {
        for opening in [
            "var body: some View", "@ViewBuilder func row() -> some View",
            "@ViewBuilder subscript(row: Int) -> some View",
        ] {
            let lines = keptMutantLines(in: """
            struct Row: View {
                var isExpanded: Bool
                \(opening) {
                    return VStack {
                        Image(systemName: isExpanded ? "up" : "down")
                    }
                    .accessibilityLabel(isExpanded ? "Collapse" : "Expand")
                }
            }
            """)

            XCTAssertEqual(lines, [7], opening)
        }
    }

    /// The names of `ViewModifier`'s and a style's builders make one only with their parameters, and a widget's body
    /// has none.
    func test_dropsNestedMutantsInAFunctionThatIsNoProtocolsBuilder() {
        for opening in [
            "func body(of size: Int) -> some View", "func body() -> some View",
            "func makeBody(with configuration: Int) -> some View", "var body: some WidgetConfiguration",
            "var body: some SwiftUI.WidgetConfiguration",
        ] {
            let lines = keptMutantLines(in: """
            struct Row: ViewModifier, ButtonStyle, Widget {
                \(opening) {
                    VStack {
                        Image(systemName: isExpanded ? "up" : "down")
                    }
                    .accessibilityLabel(isExpanded ? "Collapse" : "Expand")
                }
            }
            """)

            XCTAssertEqual(lines, [6], opening)
        }
    }

    /// Which closures are run for what they do is told by how they are passed.
    func test_keepsNestedMutantsInAnActionAlone() {
        for (call, isKept) in [
            ("Button(title) {", true),
            ("Button(role: .cancel) {", true),
            ("Button(action: act) {", false),
            ("Button(intent: save) {", false),
            ("SwiftUI.Button(title) {", true),
            ("row.onChange(of: size) {", true),
            ("SwiftUI.Button.init(title) {", true),
            ("Design.Button(title) {", false),
            ("Button(style: .big) {", false),
            ("Task {", true),
            ("Future {", true),
            ("GeometryReader {", false),
            ("row.onMac {", false),
            ("row.once {", false),
            ("row.on {", false),
            ("row.refreshable {", true),
            ("row.contextMenu {", false),
            ("row.run(perform: act) {", false),
            ("row.run(perform: {", true),
            ("row.run(action: {", true),
            ("SaveButton(action: {", true),
            ("EmptyState(action: {", false),
            ("Binding(set: {", true),
            ("Slot(set: {", false),
            ("Slider(onEditingChanged: {", true),
            ("Toggle(onLabel: {", false),
        ] {
            let lines = keptMutantLines(in: """
            func row() -> some View {
                \(call)
                    log(isExpanded ? "up" : "down")
                }\(call.contains(": {") ? ")" : "")
                .accessibilityLabel(isExpanded ? "Collapse" : "Expand")
            }
            """)

            XCTAssertEqual(lines, isKept ? [3, 5] : [5], call)
        }
    }

    /// A closure's mutant changes the type of what the body gives only when the closure's value is a part of that.
    func test_keepsNestedMutantsThatCannotChangeTheTypeOfTheBody() {
        for (nested, isKept) in [
            ("func isBig() -> Bool { sizes.contains { $0 > 1 } }", true),
            ("var isBig: Bool { sizes.contains { $0 > 1 } }", true),
            ("try await sizes.forEach { log($0 > 1) }", true),
            ("sizes.forEach { one in log(names.filter { $0 > 1 }) }", true),
            ("let row = Stack { sizes.map { one in sizes.forEach { log($0 > 1) }; return one } }", true),
            ("let row = AnyView(Row(sizes.filter { $0 > 1 } + more))", true),
            ("let row = AnyView(other ?? Stack { Text(size > 1) })", false),
            ("let row = AnyView(isBig ? other : Stack { Text(size > 1) })", false),
            ("let row = AnyView([Stack { Text(size > 1) }, other][0])", false),
            ("if sizes.contains(where: { $0 > 1 }) { log() }", true),
            ("if let row = make({ Text(size > 1) }) { rows.append(row) }", false),
            ("await rows.append(Stack { Text(size > 1) })", false),
        ] {
            let lines = keptMutantLines(in: """
            func row() -> some View {
                \(nested)
                return Row(size > 1)
            }
            """, of: [.relationalBoundary])

            XCTAssertEqual(lines.contains(2), isKept, nested)
            XCTAssertTrue(lines.contains(3), nested)
        }
    }

    /// Each `return` of a closure that is passed as a builder's is has to give one type, unless its type is written.
    func test_dropsNestedMutantsInAReturningClosureThatIsPassedAsABuildersIs() {
        for (opening, isKept) in [
            ("GeometryReader { frame in", false), ("text.overlay {", false), ("rows.map { one in", true),
            ("GeometryReader { (frame) -> Row in", true), ("Task {", true), ("text.onAppear {", true),
        ] {
            let lines = keptMutantLines(in: """
            func run() {
                use(\(opening)
                    let row = Stack { Text(size > 1) }
                    return Row(row, size > 1)
                })
            }
            """, of: [.relationalBoundary])

            XCTAssertEqual(lines, isKept ? [3, 4] : [4], opening)
        }
    }

    /// The call that is the body's value is a statement too, but its value is used.
    func test_dropsNestedMutantsInTheCallThatIsTheBodysValue() {
        for (opening, end) in [("", ""), ("#if os(macOS)", "#else\nother\n#endif")] {
            let lines = keptMutantLines(in: """
            var row: some View {
                \(opening)
                Stack(isWide: size > 1) {
                    Text(size > 1)
                }
                \(end)
            }
            """)

            XCTAssertEqual(lines, [3], opening)
        }
    }

    /// A type written with all it holds is the same in every branch.
    func test_keepsNestedMutantsInAValueOfATypeWrittenInFull() {
        for (type, isKept) in [
            ("Stack<Text>", true), ("SwiftUI.Stack<Text>", true), ("Stack<Text>?", true), ("Stack", false),
            ("SwiftUI.Stack", false), ("[Stack]", false), ("Stack<_>", false), ("SwiftUI.Stack<_>?", false),
        ] {
            let lines = keptMutantLines(in: """
            let row: \(type) = Stack(isWide: size > 1) {
                Text(size > 1)
            }
            """)

            XCTAssertEqual(lines, isKept ? [1, 2] : [1], type)
        }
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
