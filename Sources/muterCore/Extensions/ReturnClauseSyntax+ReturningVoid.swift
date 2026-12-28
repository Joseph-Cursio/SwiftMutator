import SwiftSyntax

extension ReturnClauseSyntax {
    /// Whether the type is `Void`, however it's written.
    var isReturningVoid: Bool { type.isVoid }
}

extension TypeSyntax {
    /// Whether this is `Void`, however it's written: `()`, `Swift.Void` or `(Void)` too.
    var isVoid: Bool {
        var text = trimmedDescription.filter { !$0.isWhitespace }
        while text.count > 2, text.hasPrefix("("), text.hasSuffix(")") {
            text = String(text.dropFirst().dropLast())
        }
        return ["Void", "Swift.Void", "()"].contains(text)
    }
}
