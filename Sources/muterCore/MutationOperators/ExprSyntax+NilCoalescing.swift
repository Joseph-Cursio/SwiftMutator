import SwiftSyntax

// The shapes `NilCoalescing` reads to tell whether a mutant would build.

extension Syntax {
    /// Whether the nearest closure or declaration around this is a closure that writes no return type, so what a
    /// `return` in it gives decides its type.
    var isInAClosureThatWritesNoReturnType: Bool {
        var node = parent
        while let current = node {
            if let closure = current.as(ClosureExprSyntax.self) {
                return closure.signature?.returnClause == nil
            }
            if current.isProtocol(DeclSyntaxProtocol.self) {
                return false
            }
            node = current.parent
        }
        return false
    }

    /// Whether a `try`, `await` or `unsafe` above this covers nothing in it: a closure has its own, and a statement or
    /// declaration is past any expression's.
    var endsTheReachOfAMarker: Bool {
        `is`(ClosureExprSyntax.self) || `is`(CodeBlockItemSyntax.self) || isProtocol(StmtSyntaxProtocol.self)
            || isProtocol(DeclSyntaxProtocol.self)
    }
}

extension PatternSyntax {
    /// Whether this says nothing of the type of what it matches: `let x`, `_`, `.fast` or `.some(let x)`, where
    /// `Mode.fast`, `0` and a name do.
    var namesNoType: Bool {
        `as`(ExpressionPatternSyntax.self)?.expression.hasNoTypeOfItsOwn ?? true
    }
}

extension ExprSyntax {
    /// Whether this needs its type from where it is, as Swift can't tell it from the expression alone, or would
    /// give it a default that needn't be the left side's, inside any parentheses, `try`, `await`, `unsafe` and prefix
    /// operators: `nil`, a number, string or regex literal, an array or dictionary literal, a closure, an implicit
    /// member such as `.zero` or `.init()`, operators between such terms, as in `0 + 1`, a ternary whose branches all
    /// do, and a tuple with an element that does. `true` and `false` are always Bools, and so are a comparison, `&&`
    /// and `||`, whatever they compare.
    var takesItsTypeFromItsContext: Bool {
        // The terms still to look at, listed rather than recursed into: a chain of operators folds into a tree as deep
        // as the chain is long, and a generated one can overflow a discovery thread's stack.
        var terms = [self]
        while let term = terms.popLast() {
            let core = term.withoutParenthesesOrAnyMarker
            if let prefix = core.as(PrefixOperatorExprSyntax.self) {
                terms.append(prefix.expression)
            } else if let branches = core.ternaryBranches {
                terms += branches
            } else if let elements = core.elementsOfATuple {
                guard elements.contains(where: \.takesItsTypeFromItsContext) else { return false }
            } else if let infix = core.as(InfixOperatorExprSyntax.self) {
                guard infix.operator.is(BinaryOperatorExprSyntax.self) else { return false }
                terms += [infix.leftOperand, infix.rightOperand]
            } else if let sequence = core.as(SequenceExprSyntax.self) {
                guard !sequence.elements.contains(where: \.alwaysGivesABool) else { return false }
                terms += sequence.elements.filter { !$0.is(BinaryOperatorExprSyntax.self) }
            } else if !core.isALiteralOrImplicitMember {
                return false
            }
        }
        return true
    }

    /// Whether this is a literal other than `true` and `false`, a closure, or rooted in an implicit member: the terms
    /// that take their type from where they are (`takesItsTypeFromItsContext`).
    private var isALiteralOrImplicitMember: Bool {
        `is`(NilLiteralExprSyntax.self) || `is`(IntegerLiteralExprSyntax.self) || `is`(FloatLiteralExprSyntax.self)
            || `is`(StringLiteralExprSyntax.self) || `is`(RegexLiteralExprSyntax.self) || `is`(ArrayExprSyntax.self)
            || `is`(DictionaryExprSyntax.self) || `is`(ClosureExprSyntax.self) || isRootedInAnImplicitMember
    }

    /// What this names, inside any parentheses, `try`, `await` and `unsafe`, when it is one of the two shapes Swift
    /// won't assign to themselves: a variable, as `one`, or `self`'s property, as `self.one`. Nil for anything else, as
    /// `b.v`, a call or a subscript, or a `try?`, which makes another value of what it covers.
    var selfAssignedName: String? {
        let core = withoutParenthesesOrMarkers
        if let reference = core.as(DeclReferenceExprSyntax.self), reference.argumentNames == nil,
           reference.baseName.tokenKind != .keyword(.self) {
            return reference.baseName.plainName
        }
        if let member = core.as(MemberAccessExprSyntax.self), member.declName.argumentNames == nil,
           member.base?.as(DeclReferenceExprSyntax.self)?.baseName.tokenKind == .keyword(.self) {
            return "self." + member.declName.baseName.plainName
        }
        return nil
    }

    /// Whether Swift can't give this a type alone, inside any parentheses, `try`, `await`, `unsafe` and prefix
    /// operators: `nil`, an implicit member such as `.zero`, a closure, an array literal with no element that has a
    /// type, an empty one included, a dictionary literal with no key, or no value, that has one, a ternary with no
    /// branch that has one, and a tuple with an element that has none. A number or string literal has a default type of
    /// its own, and one element or branch with a type gives it to the others: `[.zero, size]` is an array of what
    /// `size` is. Operators between implicit members and numbers don't count, as some compile alone: `.pi * 2.0` does,
    /// and `.pi / 2` doesn't.
    var hasNoTypeOfItsOwn: Bool {
        hasNoTypeOfItsOwn { _ in false }
    }

    /// Whether this gives no type to a value beside it, in an array or as a ternary's other branch: it has none of its
    /// own, and is no closure, which has one mostly, nor a tuple or a dictionary, which may give one to only a part of
    /// the other, as `(other, nil)` does beside `(x ?? .zero, y)`.
    var givesNoTypeToThoseBesideIt: Bool {
        hasNoTypeOfItsOwn {
            $0.is(ClosureExprSyntax.self) || $0.is(TupleExprSyntax.self) || $0.is(DictionaryExprSyntax.self)
        }
    }

    /// `hasNoTypeOfItsOwn`, but for a term in this, inside any parentheses and markers, that `hasOne` says has a type.
    func hasNoTypeOfItsOwn(unlessIn hasOne: (ExprSyntax) -> Bool) -> Bool {
        // Listed rather than recursed into, as in `takesItsTypeFromItsContext`: a chain of ternaries can be long. The
        // rest goes only as deep as the brackets in the code do.
        var terms = [self]
        while let term = terms.popLast() {
            let core = term.withoutParenthesesOrAnyMarker
            guard !hasOne(core) else { return false }
            if let prefix = core.as(PrefixOperatorExprSyntax.self) {
                terms.append(prefix.expression)
            } else if let branches = core.ternaryBranches {
                terms += branches
            } else if let array = core.as(ArrayExprSyntax.self) {
                terms += array.elements.map(\.expression)
            } else if let dictionary = core.as(DictionaryExprSyntax.self) {
                guard dictionary.hasNoTypeOfItsOwn(unlessIn: hasOne) else { return false }
            } else if let elements = core.elementsOfATuple {
                guard elements.contains(where: { $0.hasNoTypeOfItsOwn(unlessIn: hasOne) }) else { return false }
            } else if !core.is(NilLiteralExprSyntax.self), !core.is(ClosureExprSyntax.self),
                      !core.isRootedInAnImplicitMember {
                return false
            }
        }
        return true
    }

    /// What this gives when it is a ternary, one value for each branch, those of a ternary in the last branch too; nil
    /// when it isn't one. Only the sequence around a `??` is folded, and a ternary in its fallback is in parentheses,
    /// as `??` binds tighter, so it is still as the file has it: `isOn ? a : isOff ? b : c` is the one sequence `isOn`,
    /// `? a :`, `isOff`, `? b :`, `c`, whose last branch is all that follows the last `:`. A branch beside a `??` may
    /// be folded.
    private var ternaryBranches: [ExprSyntax]? {
        if let ternary = self.as(TernaryExprSyntax.self) {
            return [ternary.thenExpression, ternary.elseExpression]
        }
        guard let elements = self.as(SequenceExprSyntax.self).map({ Array($0.elements) }),
              let last = elements.lastIndex(where: { $0.is(UnresolvedTernaryExprSyntax.self) })
        else { return nil }
        let rest = elements[(last + 1)...]
        let lastBranch = rest.count == 1
            ? Array(rest)
            : [ExprSyntax(SequenceExprSyntax(elements: ExprListSyntax(Array(rest))))]
        return elements.compactMap { $0.as(UnresolvedTernaryExprSyntax.self)?.thenExpression } + lastBranch
    }

    /// The values in this tuple, when it is one of two or more, as `(0, 1)`; one is only a value in parentheses.
    private var elementsOfATuple: [ExprSyntax]? {
        guard let elements = self.as(TupleExprSyntax.self)?.elements, elements.count > 1 else { return nil }
        return elements.map(\.expression)
    }

    /// Whether this is an operator that gives a Bool whatever is on either side of it. Each binds less tightly than
    /// `??`, so in a fallback it is in parentheses, in a sequence that isn't folded, as a ternary is.
    private var alwaysGivesABool: Bool {
        guard let name = self.as(BinaryOperatorExprSyntax.self)?.operator.text else { return false }
        return ["==", "!=", "<", "<=", ">", ">=", "===", "!==", "~=", "&&", "||"].contains(name)
    }

    /// The expression inside any parentheses, `try`, `await` and `unsafe` (`withoutParenthesesOrMarkers`), and inside
    /// any `try?` too, whose optional has no type either when what it covers has none, as in `try? .load()`.
    private var withoutParenthesesOrAnyMarker: ExprSyntax {
        var core = withoutParenthesesOrMarkers
        while let attempted = core.as(TryExprSyntax.self)?.expression {
            core = attempted.withoutParenthesesOrMarkers
        }
        return core
    }

    /// Whether this is an implicit member, as `.zero`, or a call, subscript or member of one, as `.init(1)` or
    /// `.make().value`.
    var isRootedInAnImplicitMember: Bool {
        var expression = self
        while true {
            if let member = expression.as(MemberAccessExprSyntax.self) {
                guard let base = member.base else { return true }
                expression = base
            } else if let call = expression.as(FunctionCallExprSyntax.self) {
                expression = call.calledExpression
            } else if let subscriptCall = expression.as(SubscriptCallExprSyntax.self) {
                expression = subscriptCall.calledExpression
            } else if let unwrap = expression.as(ForceUnwrapExprSyntax.self) {
                expression = unwrap.expression
            } else if let chain = expression.as(OptionalChainingExprSyntax.self) {
                expression = chain.expression
            } else if let postfix = expression.as(PostfixOperatorExprSyntax.self) {
                expression = postfix.expression
            } else {
                return false
            }
        }
    }

    /// Whether this holds a call, a subscript, a macro or a member with a base, which may throw or wait, that isn't
    /// all inside `removed`.
    func holdsACallOrMember(outside removed: Range<AbsolutePosition>) -> Bool {
        var stack: [Syntax] = [Syntax(self)]
        while let node = stack.popLast() {
            let mayThrowOrWait = node.is(FunctionCallExprSyntax.self) || node.is(SubscriptCallExprSyntax.self)
                || node.is(MacroExpansionExprSyntax.self) || node.as(MemberAccessExprSyntax.self)?.base != nil
            let isRemoved = removed.lowerBound <= node.positionAfterSkippingLeadingTrivia
                && node.endPositionBeforeTrailingTrivia <= removed.upperBound
            if mayThrowOrWait, !isRemoved {
                return true
            }
            stack.append(contentsOf: node.children(viewMode: .sourceAccurate))
        }
        return false
    }
}

private extension DictionaryExprSyntax {
    /// Whether no key, or no value, has a type of its own (`ExprSyntax.hasNoTypeOfItsOwn`), as in an empty one.
    func hasNoTypeOfItsOwn(unlessIn hasOne: (ExprSyntax) -> Bool) -> Bool {
        guard let elements = content.as(DictionaryElementListSyntax.self) else { return true }
        return elements.allSatisfy { $0.key.hasNoTypeOfItsOwn(unlessIn: hasOne) }
            || elements.allSatisfy { $0.value.hasNoTypeOfItsOwn(unlessIn: hasOne) }
    }
}
