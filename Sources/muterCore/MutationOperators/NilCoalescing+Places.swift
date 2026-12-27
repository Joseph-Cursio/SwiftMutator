import SwiftOperators
import SwiftSyntax

// Where a term is, which decides whether its fallback alone would build there.
extension NilCoalescing {
    /// Whether the term is the whole value assigned to what its fallback names, as in `one = other.one ?? one`, a
    /// merge's way to keep what it had. As `one = one` that doesn't compile: Swift won't assign a variable to itself,
    /// nor `self.one` to `self.one`. Only those two shapes, written alike on both sides, count: `self.one = one` may
    /// assign a parameter that hides the property, and `b.v = b.v`, `a.b.c = a.b.c` and a subscript may compile.
    var assignsItsTargetToItself: Bool {
        guard let kept = fallback.selfAssignedName else { return false }
        var value = ExprSyntax(coalescing)
        while let parent = value.parent?.as(ExprSyntax.self), parent.isAnEffectMarker {
            value = parent
        }
        if let assignment = value.parent?.as(InfixOperatorExprSyntax.self) {
            return assignment.operator.is(AssignmentExprSyntax.self) && assignment.rightOperand.id == value.id
                && assignment.leftOperand.selfAssignedName == kept
        }
        guard value.id == folded.id else { return false }
        // In parentheses, as in `one = (other.one ?? one)`, the assignment is in the sequence around them, which only
        // the file's tree holds.
        var written = Syntax(sequence)
        while let parent = written.parent {
            if let element = parent.as(LabeledExprSyntax.self), element.label == nil,
               let tuple = element.parent?.parent?.as(TupleExprSyntax.self), tuple.elements.count == 1 {
                written = Syntax(tuple)
            } else if parent.as(ExprSyntax.self)?.isAnEffectMarker == true {
                written = parent
            } else {
                break
            }
        }
        guard written.id != sequence.id, let terms = written.parent?.as(ExprListSyntax.self), terms.count == 3,
              terms.last?.id == written.id, terms.dropFirst().first?.is(AssignmentExprSyntax.self) == true
        else { return false }
        return terms.first?.selfAssignedName == kept
    }

    /// Whether the term is the whole value, inside any parentheses, `try`, `await` and `unsafe`, of a place that
    /// gives it no type: a `let` or `var` of one name with no type written, an `if let`, `guard let` or `while let`
    /// with none, a capture list's `[y = x ?? 0]`, or what a `for` loop with none goes over; for a fallback with no
    /// type of its own (`hasNoTypeOfItsOwn`), a member's or a subscript's base too, as `(x ?? []).sorted()`, and what a
    /// closure that writes no return type gives, as its one expression or a `return`; or, for one that isn't a closure
    /// either, any of those in `isWithoutATypeInAWiderPlace`.
    var isTheWholeValueOfAPlaceThatGivesNoType: Bool {
        guard let whole = wholeValue, let place = whole.node.parent else { return false }
        if whole.isOfMoreThanTheTerm {
            return isWithoutATypeInAWiderPlace(place, whole)
        }
        if let loop = place.as(ForStmtSyntax.self) {
            return loop.sequence.id == whole.node.id && loop.typeAnnotation == nil
        }
        // A member's or a subscript's base, as in `(x ?? []).sorted()`, where `[].sorted()` has no element type, and
        // what a closure that writes no return type gives, as in `{ item in item.names ?? [] }`, whose type comes from
        // it. A number or string literal has a type of its own there, `Int` or `String`, so only a fallback with none
        // counts: `(name ?? "").isEmpty` and `{ item in item ?? 0 }` compile.
        if let member = place.as(MemberAccessExprSyntax.self) {
            return member.base?.id == whole.node.id && fallback.hasNoTypeOfItsOwn
        }
        if let subscriptCall = place.as(SubscriptCallExprSyntax.self) {
            return subscriptCall.calledExpression.id == whole.node.id && fallback.hasNoTypeOfItsOwn
        }
        if let item = place.as(CodeBlockItemSyntax.self), let items = item.parent?.as(CodeBlockItemListSyntax.self),
           items.count == 1, let closure = items.parent?.as(ClosureExprSyntax.self) {
            return closure.signature?.returnClause == nil && fallback.hasNoTypeOfItsOwn
        }
        if place.is(ReturnStmtSyntax.self) {
            return place.isInAClosureThatWritesNoReturnType && fallback.hasNoTypeOfItsOwn
        }
        if let owner = place.as(InitializerClauseSyntax.self)?.parent {
            if let binding = owner.as(PatternBindingSyntax.self), binding.pattern.is(IdentifierPatternSyntax.self) {
                return binding.typeAnnotation == nil
            }
            if let condition = owner.as(OptionalBindingConditionSyntax.self) {
                return condition.typeAnnotation == nil
            }
            if owner.is(ClosureCaptureSyntax.self) {
                return true
            }
        }
        return isWithoutATypeInAWiderPlace(place, whole)
    }

    /// Whether the fallback has no type of its own, and gets none in `whole`, the term or what it is a part of, nor
    /// from `place`, which has that as its value: a `switch`'s subject, an `if case`, a `let` or `var` of any pattern
    /// or attribute, as `let (a, b)`; and for a part, an `if let`, a capture and a `for` loop too. A mutant left alone
    /// that would have compiled is lost without a word, and one that doesn't is only a build error, so where a type
    /// may come from something else, it is replaced: from a pattern that names one, as `if case Mode.fast = …`, from a
    /// property's wrapper, and, for a part, from the member called on the whole, as `[x ?? .low, .high].contains(y)`,
    /// or from where a closure gives it.
    private func isWithoutATypeInAWiderPlace(_ place: Syntax, _ whole: WholeValue) -> Bool {
        // `{}` compiles alone, and so do most closures.
        guard fallback.hasNoTypeOfItsOwn(unlessIn: { $0.is(ClosureExprSyntax.self) }),
              whole.others.allSatisfy(\.givesNoTypeToThoseBesideIt)
        else { return false }
        if let choice = place.as(SwitchExprSyntax.self) {
            return choice.subject.id == whole.node.id
        }
        if let loop = place.as(ForStmtSyntax.self) {
            return loop.sequence.id == whole.node.id && loop.typeAnnotation == nil && loop.pattern.namesNoType
        }
        guard let owner = place.as(InitializerClauseSyntax.self)?.parent else { return false }
        if let binding = owner.as(PatternBindingSyntax.self) {
            let variable = binding.parent?.parent?.as(VariableDeclSyntax.self)
            return binding.typeAnnotation == nil && variable?.attributes.isEmpty == true
        }
        if let condition = owner.as(MatchingPatternConditionSyntax.self) {
            return condition.typeAnnotation == nil && condition.pattern.namesNoType
        }
        if let condition = owner.as(OptionalBindingConditionSyntax.self) {
            return condition.typeAnnotation == nil
        }
        return owner.is(ClosureCaptureSyntax.self)
    }

    /// The widest expression whose type is only what its parts give it, from the term out: through parentheses, `try`,
    /// `await` and `unsafe`, and from a ternary's branch, or an element of an array, a dictionary or a tuple, to the
    /// whole of it.
    private struct WholeValue {
        /// The expression, in the file's tree.
        var node: Syntax
        /// Whether it is more than the term, inside any parentheses and markers.
        var isOfMoreThanTheTerm = false
        /// The parts beside the term, any of which gives it a type when it has one: `other` in `[x ?? .zero, other]`
        /// and in `isOn ? x ?? .zero : other`. A tuple's other elements don't, as each has a type of its own.
        var others: [ExprSyntax] = []

        /// Goes from `term` out to the whole of `folded`, the folded sequence that holds it, or gives false when it is
        /// an operand there, or a ternary's condition.
        mutating func goOut(from term: ExprSyntax, to folded: ExprSyntax) -> Bool {
            var term = term
            while term.id != folded.id {
                guard let parent = term.parent?.as(ExprSyntax.self) else { return false }
                if let ternary = parent.as(TernaryExprSyntax.self), ternary.condition.id != term.id {
                    let isFirst = ternary.thenExpression.id == term.id
                    others.append(isFirst ? ternary.elseExpression : ternary.thenExpression)
                    isOfMoreThanTheTerm = true
                } else if !parent.isAnEffectMarker {
                    return false
                }
                term = parent
            }
            return true
        }

        /// Goes out to the array, dictionary or tuple that `parent`, an element, is in, or gives false when it isn't
        /// one.
        mutating func goOut(toWhatHolds parent: Syntax) -> Bool {
            if let element = parent.as(LabeledExprSyntax.self),
               let tuple = element.parent?.parent?.as(TupleExprSyntax.self) {
                isOfMoreThanTheTerm = isOfMoreThanTheTerm || tuple.elements.count > 1
                node = Syntax(tuple)
            } else if let element = parent.as(ArrayElementSyntax.self),
                      let array = element.parent?.parent?.as(ArrayExprSyntax.self) {
                others += array.elements.filter { $0.id != element.id }.map(\.expression)
                isOfMoreThanTheTerm = true
                node = Syntax(array)
            } else if let element = parent.as(DictionaryElementSyntax.self),
                      let elements = element.parent?.as(DictionaryElementListSyntax.self),
                      let dictionary = elements.parent?.as(DictionaryExprSyntax.self) {
                let isAKey = element.key.id == node.id
                others += elements.filter { $0.id != element.id }.map { isAKey ? $0.key : $0.value }
                isOfMoreThanTheTerm = true
                node = Syntax(dictionary)
            } else {
                return false
            }
            return true
        }
    }

    /// The `WholeValue` that the term is, or is a part of; nil when it is an operand.
    private var wholeValue: WholeValue? {
        var whole = WholeValue(node: Syntax(sequence))
        guard whole.goOut(from: ExprSyntax(coalescing), to: folded) else { return nil }
        while let parent = whole.node.parent {
            // A ternary's first branch is inside its `? … :`, and its last is an element of the sequence.
            let ternary = parent.as(UnresolvedTernaryExprSyntax.self).map(Syntax.init)
            if let outer = (ternary?.parent ?? parent).parent?.as(SequenceExprSyntax.self) {
                guard let foldedOuter = try? OperatorTable.standardOperators.foldSingle(outer),
                      let term = Self.counterpart(of: whole.node, from: outer, in: foldedOuter)?.as(ExprSyntax.self),
                      whole.goOut(from: term, to: foldedOuter)
                else { return nil }
                whole.node = Syntax(outer)
            } else if parent.as(ExprSyntax.self)?.isAnEffectMarker == true {
                whole.node = parent
            } else if !whole.goOut(toWhatHolds: parent) {
                break
            }
        }
        return whole
    }

    /// The node of `folded`, `outer` once folded, that has the place in it that `element` has in `outer`, and is of its
    /// kind: a sequence and the list of its terms have one place. The folded tree holds the same tokens at the same
    /// offsets from its start.
    static func counterpart(
        of element: Syntax,
        from outer: SequenceExprSyntax,
        in folded: ExprSyntax
    ) -> Syntax? {
        let start = element.positionAfterSkippingLeadingTrivia
        let length = start.distance(to: element.endPositionBeforeTrailingTrivia)
        guard let token = Comparison.token(at: start, from: outer, in: folded) else { return nil }
        let startInFolded = token.positionAfterSkippingLeadingTrivia
        var node = Syntax(token)
        while node.kind != element.kind || node.positionAfterSkippingLeadingTrivia != startInFolded
            || startInFolded.distance(to: node.endPositionBeforeTrailingTrivia) != length {
            guard let parent = node.parent else { return nil }
            node = parent
        }
        return node
    }
}
