/// SwiftUI code for `test_theGeneratedCodeBuilds_whenABodysNestedMutantsThatCanChangeItsTypeAreDropped`, marked as the
/// sources beside it are.
enum OpaqueClosureSources {
    /// Closures in a body with a `return`, or that have one.
    static let closures = """
    struct Closures: View {
        let count: Int
        let counts: [Int]
        var body: some View {
            let isOff = count > 1 // outer
            return VStack {
                Text(counts.map { one in
                    return one > 3 ? "a" : "b" // kept
                }.joined())
                List {
                    ForEach(counts, id: \\.self) { one in
                        return Text(one > 3 ? "a" : "b") // kept
                    }
                    ForEach(counts, id: \\.self) { one in
                        Text(one > 3 ? "a" : "b") // dropped
                    }
                }
                Text(counts.map { one in
                    counts.forEach { print($0 > 4) } // kept
                    return "c" as String
                }.joined())
                Slider(
                    value: Binding(get: { count > 5 ? 1.0 : 2.0 }, set: { print($0 > 6) }), // kept
                    onEditingChanged: { print($0, count > 7) } // kept
                )
            }
            .sheet(isPresented: .constant(isOff), onDismiss: { print(count > 8) }) { // kept
                Text(count > 9 ? "a" : "b") // dropped
            }
            .disabled(isOff)
        }
    }

    @MainActor func stored(_ count: Int) -> some View {
        let isBig: (Int) -> Bool = { $0 > 3 } // kept
        let name: String = { count > 4 ? "a" : "b" }() // kept
        let names = [count].map { (one: Int) -> String in one > 5 ? "a" : "b" } // kept
        let view = AnyView([HStack { Text(count > 6 ? "a" : "b") }, HStack { Text("b") }][0]) // dropped
        let other = AnyView(isBig(1) ? HStack {
            Text(count > 7 ? "a" : "b") // dropped
        } : HStack { Text("b") }) // outer
        return HStack { view; other; Text(name + names.joined()) }.disabled(isBig(2) && count > 1) // outer
    }

    @MainActor func assigned(_ count: Int) -> some View {
        var row = HStack { Text("a" as String) }
        var rows = [row]
        if count > 2 { // outer
            row = HStack { Text(count > 3 ? "a" : "b") } // dropped
        }
        rows.append(HStack {
            Text(count > 4 ? "a" : "b") // dropped
        }) // outer
        [count].forEach {
            print($0 > 5) // kept
        }
        [count].forEach { one in
            rows += [HStack { Text(one > 6 ? "a" : "b") }] // dropped
        }
        return HStack { row; rows[0] }.disabled(count > 1) // outer
    }

    struct Modifiers: View {
        let count: Int
        var body: some View {
            GeometryReader { frame in
                let isWide = frame.size.width > 1 // outer
                return Text([count].filter { $0 > 2 }.description).overlay { // kept
                    Text(count > 3 ? "a" : "b") // dropped
                }
                .disabled(isWide)
            }
            .overlay {
                let isOff = count > 1 // outer
                return HStack { Text(count > 3 ? "a" : "b") }.disabled(isOff) // dropped
            }
        }
    }
    """

    /// Names that a project uses its own way.
    static let names = """
    protocol CardStyle {
        associatedtype Body: View
        @MainActor func makeBody(configuration: Int) -> Body
    }

    struct Plain: CardStyle {
        func makeBody(configuration: Int) -> some View {
            HStack {
                Text(configuration > 3 ? "a" : "b") // dropped
            }
            .disabled(configuration > 1) // outer
        }
    }

    @MainActor struct Holder {
        static let count = 3
        func body(content: Int) -> some View {
            HStack {
                Text(content > 3 ? "a" : "b") // dropped
            }
            .disabled(content > 1) // outer
        }
        static var previews: some View {
            HStack {
                Text(count > 3 ? "a" : "b") // dropped
            }
            .disabled(count > 1) // outer
        }
    }

    struct Empty<Actions: View>: View {
        let actions: Actions
        init(_ title: String, @ViewBuilder action: () -> Actions) { actions = action() }
        var body: some View { actions }
    }

    enum Design {
        struct Button<Label: View>: View {
            let label: Label
            init(onTap: () -> Void, @ViewBuilder label: () -> Label) { self.label = label() }
            var body: some View { label }
        }
        struct PlainButton: View {
            let action: () -> Void
            var body: some View { SwiftUI.Button("a", action: action) }
        }
    }

    extension View {
        func onMac<Result: View>(@ViewBuilder _ change: (Self) -> Result) -> some View { change(self) }
    }

    @MainActor func ownNames(_ count: Int) -> some View {
        VStack {
            Text("a" as String)
        }
        .background(Empty("a", action: { Text(count > 3 ? "a" : "b") })) // dropped
        .background(Design.Button(onTap: {}) { Text(count > 4 ? "a" : "b") }) // dropped
        .background(Design.PlainButton(action: { print(count > 5) })) // kept
        .onMac { $0.opacity(count > 6 ? 1 : 0) } // dropped
        .disabled(count > 1) // outer
    }
    """
}
