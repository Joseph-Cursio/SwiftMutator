import SwiftSyntax

extension ExprSyntax {
    /// Whether this is a macro alone, in parentheses or not, as `#Predicate { … }`. A `#warning` or an `#error` gives
    /// no value.
    var isAMacroAlone: Bool {
        if let elements = self.as(TupleExprSyntax.self)?.elements {
            guard elements.count == 1, let element = elements.first else { return false }
            return element.label == nil && element.expression.isAMacroAlone
        }
        guard let macro = self.as(MacroExpansionExprSyntax.self) else { return false }
        return !["warning", "error"].contains(macro.macroName.text)
    }
}

extension CodeBlockItemListSyntax {
    /// Whether this list is the body of a function, a getter or a closure, and its one item a macro that is the body's
    /// value, as in `func byID(_ id: String) -> Predicate<Item> { #Predicate { $0.id == id } }`. Returning it there
    /// returns what the body did. The macro can be in parentheses, or alone in a clause of a `#if` that is the body's
    /// one item; this list can be that clause's too.
    ///
    /// These bodies hold no such value, or do without the `return`:
    /// - an initializer's, or one whose type is `Void`, has no value to return, and `return` in a `case` would leave
    ///   the function;
    /// - in one marked `@…Builder`, a `return` would turn the result builder off;
    /// - an array can be a branch's value, and a macro in a body of an array's type may be a part of a builder's that a
    ///   protocol gives it, as a `Tip`'s `rules`;
    /// - a closure whose type isn't written may be `Void`, and throw the value of a `#if`'s macro away.
    ///
    /// A builder that only a protocol, a closure's parameter or another name shows isn't seen.
    var isAMacroItsBodyReturns: Bool {
        guard holdsAMacroAlone else { return false }
        var body = self
        while body.parent?.is(IfConfigClauseSyntax.self) == true {
            guard let enclosing = body.enclosingListOfIfConfig, enclosing.count == 1 else { return false }
            body = enclosing
        }
        return body.isABodyThatReturnsItsMacro
    }

    /// Whether this list's one item is a macro alone, or a `#if` with one in a clause.
    var holdsAMacroAlone: Bool {
        guard count == 1, let item = first?.item else { return false }
        if let ifConfig = item.as(IfConfigDeclSyntax.self) {
            return ifConfig.clauses.contains {
                $0.elements?.as(CodeBlockItemListSyntax.self)?.holdsAMacroAlone == true
            }
        }
        return item.as(ExprSyntax.self)?.isAMacroAlone == true
    }

    private var isABodyThatReturnsItsMacro: Bool {
        guard let parent, let owner = parent.is(CodeBlockSyntax.self) ? parent.parent : parent,
              let body = CodeBody(of: owner), body.statements.id == id, !body.isMarkedAsABuilders
        else { return false }
        guard let type = body.type else {
            return owner.is(ClosureExprSyntax.self) && first?.item.is(IfConfigDeclSyntax.self) == false
        }
        return body.givesAValue && !type.is(ArrayTypeSyntax.self)
    }
}
