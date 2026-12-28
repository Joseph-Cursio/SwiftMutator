import SwiftSyntax

extension TypeSyntax {
    /// Whether a parameter of this type takes a function that can't escape: `() -> Int`, in parentheses or not, or a
    /// typealias of one that `TypeNames` finds in the file. An `@escaping` one and a C function's pointer can take a
    /// closure's result, an `@autoclosure` one's default is its value, and an optional one always escapes.
    var isANonEscapingFunction: Bool {
        isANonEscapingFunction(followingAliases: 10)
    }

    /// `limit` ends a chain of aliases that comes back to itself, which the compiler refuses but a file can hold.
    private func isANonEscapingFunction(followingAliases limit: Int) -> Bool {
        var type = self
        while let inner = type.withoutAttributesOrParentheses {
            if type.takesAClosuresResult { return false }
            type = inner
        }
        if type.is(FunctionTypeSyntax.self) { return true }
        guard limit > 0 else { return false }
        // The clauses of a `#if` can each declare the alias. A mutant left out costs less than a build that fails.
        return TypeNames(around: Syntax(type)).aliases(named: type.namePath)
            .contains { $0.initializer.value.isANonEscapingFunction(followingAliases: limit - 1) }
    }

    /// The type inside this one's attributes, or inside its parentheses; nil if it has neither. `(_: () -> Int)` is
    /// a tuple to the compiler, whose function escapes.
    private var withoutAttributesOrParentheses: TypeSyntax? {
        if let attributed = self.as(AttributedTypeSyntax.self) {
            return attributed.baseType
        }
        guard let elements = self.as(TupleTypeSyntax.self)?.elements, elements.count == 1,
              let element = elements.first, element.firstName == nil
        else { return nil }
        return element.type
    }

    /// Whether an attribute of this function type lets a closure's result be its parameter's default.
    private var takesAClosuresResult: Bool {
        self.as(AttributedTypeSyntax.self)?.attributes.contains {
            guard let attribute = $0.as(AttributeSyntax.self) else { return false }
            let name = attribute.attributeName.trimmedDescription
            return ["escaping", "autoclosure"].contains(name)
                || name == "convention" && attribute.arguments?.firstToken(viewMode: .sourceAccurate)?.text == "c"
        } == true
    }
}
