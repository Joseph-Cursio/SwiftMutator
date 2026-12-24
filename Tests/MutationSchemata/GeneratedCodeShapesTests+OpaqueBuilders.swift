#if canImport(SwiftUI)
@testable import muterCore
import XCTest

/// SwiftUI's own builders, whose `if` makes a type of its own, in bodies of a `some` type.
extension GeneratedCodeShapesTests {
    /// Every shape has a mutant in the body, on a line marked `outer`. A line marked `dropped` holds one whose switch
    /// would give a branch of the body's own another type, so the file builds only without it; one marked `needlessly
    /// dropped` is written as such a one is, but would build. The mutants of a line marked `kept` can't change the
    /// type, or are in a builder's body, which takes them.
    func test_theGeneratedCodeBuilds_whenABodysNestedMutantsThatCanChangeItsTypeAreDropped() throws {
        let files = [
            "Bodies.swift": Self.bodies, "Results.swift": Self.results, "Kept.swift": Self.kept,
            "Closures.swift": OpaqueClosureSources.closures, "Names.swift": OpaqueClosureSources.names,
        ]
        for (name, code) in files {
            let compiled = try compileMutated([name: "import SwiftUI\n\n" + code])
            var marks: Set<String> = []
            for (index, line) in code.components(separatedBy: "\n").enumerated() {
                guard let mark = line.components(separatedBy: " // ").dropFirst().last else { continue }
                marks.insert(mark)
                let mutants = compiled.mutants(in: name).filter { $0.position.line == index + 3 }
                XCTAssertEqual(mutants.isEmpty, mark.hasSuffix("dropped"), "\(name): \(line)")
            }
            XCTAssertTrue(marks.isSubset(of: ["outer", "dropped", "needlessly dropped", "kept"]), "\(marks)")
        }
    }

    /// Which bodies are a builder's.
    private static let bodies = """
    struct Returning: View {
        let count: Int
        var body: some View {
            let isOff = count > 1 // outer
            return Button {
                if count > 2 { print(count) } // kept
            } label: {
                Text(count > 3 ? "a" : "b") // dropped
            }
            .disabled(isOff)
        }
    }

    struct Building: View {
        let count: Int
        var body: some View {
            HStack {
                Text(count > 3 ? "a" : "b") // kept
            }
            .disabled(count > 1) // outer
        }
    }

    struct Modifier: ViewModifier {
        let count: Int
        func body(content: Content) -> some View {
            HStack {
                content
                Text(count > 3 ? "a" : "b") // kept
            }
            .disabled(count > 1) // outer
        }
    }

    struct ReturningModifier: ViewModifier {
        let count: Int
        func body(content: Content) -> some View {
            return HStack {
                content
                Text(count > 3 ? "a" : "b") // dropped
            }
            .disabled(count > 1) // outer
        }
    }

    struct Style: ButtonStyle {
        let count: Int
        func makeBody(configuration: Configuration) -> some View {
            HStack {
                configuration.label
                Text(count > 3 ? "a" : "b") // kept
            }
            .disabled(count > 1) // outer
        }
    }

    struct Previews: PreviewProvider {
        static let count = 3
        static var previews: some View {
            HStack {
                Text(count > 3 ? "a" : "b") // kept
            }
            .disabled(count > 1) // outer
        }
    }

    @MainActor func rows(_ count: Int) -> some View {
        ForEach(0..<count, id: \\.self) { row in
            let isOff = row > 1 // outer
            return HStack {
                Text(row > 3 ? "a" : "b") // dropped
                Text([row].filter { $0 > 2 }.description) // needlessly dropped
            }
            .onAppear { print([row].contains { $0 > 4 }) } // kept
            .disabled(isOff)
        }
    }
    """

    /// Results that hold a `some` type, and values.
    private static let results = """
    @MainActor func optional(_ count: Int) -> (some View)? {
        HStack {
            Text(count > 3 ? "a" : "b") // dropped
        }
        .disabled(count > 1) // outer
    }

    @MainActor func several(_ count: Int) -> [some View] {
        [HStack {
            Text(count > 3 ? "a" : "b") // dropped
        }
        .disabled(count > 1)] // outer
    }

    @MainActor func inAClause(_ count: Int) -> some View {
        #if !SWIFTMUTATOR_NEVER_DEFINED
        HStack {
            Text(count > 3 ? "a" : "b") // dropped
        }
        .disabled(count > 1) // outer
        #endif
    }

    @MainActor func inABranch(_ count: Int, _ first: Int?) -> some View {
        if let first {
            return HStack {
                Text(first > 3 ? "a" : "b") // dropped
            }
            .disabled(first > 1) // outer
        }
        return HStack { Text("c" as String) }.disabled(Bool())
    }

    @MainActor func byABranch(_ first: Int?) -> some View {
        if let first {
            HStack {
                Text(first > 3 ? "a" : "b") // dropped
            }
            .disabled(first > 1) // outer
        } else {
            HStack { Text("c" as String) }.disabled(Bool())
        }
    }

    @MainActor struct Several {
        let count: Int
        var views: [some View] {
            [HStack {
                Text(count > 3 ? "a" : "b") // dropped
            }
            .disabled(count > 1)] // outer
        }
    }

    @MainActor struct Table {
        let count: Int
        subscript(row: Int) -> some View {
            HStack {
                Text(count > 3 ? "a" : "b") // dropped
            }
            .disabled(count > 1) // outer
        }
        subscript(gotten row: Int) -> some View {
            get {
                HStack {
                    Text(count > 3 ? "a" : "b") // dropped
                }
                .disabled(count > 1) // outer
            }
        }
        subscript(several row: Int) -> [some View] {
            [HStack {
                Text(count > 3 ? "a" : "b") // dropped
            }
            .disabled(count > 1)] // outer
        }
        @ViewBuilder subscript(built row: Int) -> some View {
            HStack {
                Text(count > 3 ? "a" : "b") // kept
            }
            .disabled(count > 1) // outer
        }
    }

    let count = 3

    @MainActor enum Values {
        static let onTheSpot: some View = {
            HStack {
                Text(count > 3 ? "a" : "b") // dropped
            }
            .disabled(count > 1) // outer
        }()
        static let openType: VStack = VStack(spacing: count > 1 ? 1 : 0) { // outer
            Text(count > 3 ? "a" : "b") // dropped
        }
        static let optional: VStack? = VStack(spacing: count > 1 ? 1 : 0) { // outer
            Text(count > 3 ? "a" : "b") // dropped
        }
        static let qualified: SwiftUI.VStack = SwiftUI.VStack(spacing: count > 1 ? 1 : 0) { // outer
            Text(count > 3 ? "a" : "b") // dropped
        }
        static let written: VStack<Text> = VStack<Text>(spacing: count > 1 ? 1 : 0) { // outer
            return Text(count > 3 ? "a" : "b") // kept
        }
        static let unnamed = AnyView(VStack(spacing: count > 1 ? 1 : 0) { // outer
            Text(count > 3 ? "a" : "b") // kept
        })
        static let byInit = VStack.init(spacing: count > 1 ? 1 : 0) { // outer
            Text(count > 3 ? "a" : "b") // dropped
        }
        static let erased: AnyView = AnyView(VStack(spacing: count > 1 ? 1 : 0) { // outer
            Text(count > 3 ? "a" : "b") // kept
        })
    }

    @MainActor func byDefault<Row: View>(
        _ row: Row = VStack(spacing: count > 1 ? 1 : 0) { // outer
            Text(count > 3 ? "a" : "b") // dropped
        }
    ) {}
    """

    /// Nested code that can't change the type of the body around it.
    private static let kept = """
    @MainActor func actions(_ count: Int) -> some View {
        Button("a") {
            if count > 2 { print(count) } // kept
        }
        .onAppear { print([count].contains { $0 > 3 }) } // kept
        .task {
            if count > 4 { print(count) } // kept
        }
        .onLongPressGesture(perform: {
            if count > 5 { print(count) } // kept
        })
        .disabled(count > 1) // outer
    }

    @MainActor func labels(_ count: Int) -> some View {
        Button(action: {
            if count > 2 { print(count) } // kept
        }) {
            Text(count > 3 ? "a" : "b") // dropped
        }
        .disabled(count > 1) // outer
    }

    @MainActor func statements(_ count: Int, _ counts: [Int]) -> some View {
        for each in counts {
            print(each > 2) // kept
        }
        func isBig() -> Bool {
            count > 3 // kept
        }
        counts.forEach {
            print($0 > 4) // kept
        }
        if isBig() {
            counts.forEach {
                print($0 > 5) // kept
            }
        }
        let row = HStack {
            Text(count > 6 ? "a" : "b") // dropped
        }
        return row.disabled(isBig() && count > 1) // outer
    }

    @MainActor func erased(_ count: Int) -> some View {
        AnyView(HStack {
            Text(count > 3 ? "a" : "b") // kept
        })
        .disabled(count > 1) // outer
    }

    @MainActor func joined(_ counts: [Int]) -> some View {
        Text(counts.map { count in
            return count > 3 ? "a" : "b" // kept
        }.joined())
        .disabled(counts.count > 1) // outer
    }
    """
}
#endif
