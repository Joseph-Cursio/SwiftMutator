import SwiftSyntax

/// Swaps the two range operators, `...` and `..<`, so a range ends one value later or earlier. Such a mutant survives
/// unless some test notices where the range ends.
///
/// The two make different types, `ClosedRange` and `Range`, and a syntax tree has no types. So a range is swapped only
/// where Swift takes either: what a loop goes through, a subscript, a pattern, what a member such as `contains` is
/// called on, and the few calls in `callsThatTakeEither`. Most other code takes just one of them, as
/// `lineLimit(2...4)` does, and its mutant wouldn't compile.
enum SwapRangeOperator {
    final class Visitor: TokenAwareVisitor {
        convenience init(
            sourceCodeInfo: SourceCodeInfo,
            configuration: MuterConfiguration? = nil,
            coverage: FileCoverage = .empty
        ) {
            self.init(
                sourceCodeInfo: sourceCodeInfo,
                mutationOperatorId: .swapRange,
                coverage: coverage,
                configuration: configuration
            )

            tokensToDiscover = [.binaryOperator("..."), .binaryOperator("..<")]
            oppositeOperatorMapping = ["...": "..<", "..<": "..."]
        }

        override func canMutate(_ node: BinaryOperatorExprSyntax) -> Bool {
            guard let list = node.parent?.as(ExprListSyntax.self),
                  let sequence = list.parent?.as(SequenceExprSyntax.self)
            else {
                return false
            }

            // With no other operator to take the range, it is all of the expression.
            return list.contains(where: \.takesAWholeRange)
                ? ExprSyntax(node).isMatchedAsAPattern
                : ExprSyntax(sequence).isWhereEitherRangeCompiles
        }
    }
}

private extension ExprSyntax {
    private static let rangeOperators: Set = ["...", "..<"]

    /// The operators that bind more tightly than a range's, so `0..<count + 1` ends at `count + 1`.
    private static let tighterThanARange: Set = [
        "+", "-", "*", "/", "%", "&", "|", "^", "<<", ">>", "&+", "&-", "&*", "&<<", "&>>",
    ]

    /// The calls whose argument can be either range, by the function's name and the argument's label.
    private static let callsThatTakeEither: Set = [
        "Array(_:)", "ContiguousArray(_:)", "Set(_:)", "zip(_:)", "append(contentsOf:)", "replaceSubrange(_:)",
        "removeSubrange(_:)", "IndexSet(integersIn:)", "NSRange(_:)",
    ]

    /// The members of a range that a swap doesn't suit. Its bounds are the same either way, so no test could tell.
    /// `clamped(to:)` and `formatted()` need a range of one type. And what `randomElement()` gives is chance, so the
    /// mutant would be killed in one run and survive in the next.
    private static let membersLeftAlone: Set = [
        "lowerBound", "upperBound", "clamped", "formatted", "randomElement",
    ]

    /// Whether this element of an unfolded expression is an operator that takes a range beside it whole, as `==`, `??`,
    /// `=` and `?:` do, and not a part of one of its ends. One the project declares may.
    var takesAWholeRange: Bool {
        if let name = self.as(BinaryOperatorExprSyntax.self)?.operator.text {
            return !Self.tighterThanARange.contains(name) && !Self.rangeOperators.contains(name)
        }
        return self.is(AssignmentExprSyntax.self) || self.is(UnresolvedTernaryExprSyntax.self)
            || self.is(UnresolvedAsExprSyntax.self) || self.is(UnresolvedIsExprSyntax.self)
    }

    /// Whether this range, by its operator or in parentheses, is what a `~=` matches a value with: `0...9 ~= digit`
    /// asks what `(0...9).contains(digit)` does.
    var isMatchedAsAPattern: Bool {
        guard let list = parent?.as(ExprListSyntax.self), let index = list.firstIndex(where: { $0.id == id }) else {
            return false
        }
        let before = list[..<index].last(where: \.takesAWholeRange)
        let after = list[list.index(after: index)...].first(where: \.takesAWholeRange)
        return after?.isAPatternMatch == true && before?.bindsMoreTightlyThanAPatternMatch != true
    }

    private var isAPatternMatch: Bool {
        self.as(BinaryOperatorExprSyntax.self)?.operator.text == "~="
    }

    /// Whether this operator, before a range that a `~=` follows, takes the range from it, as `??` does in
    /// `limits ?? 0...9 ~= digit`. One the project declares may.
    private var bindsMoreTightlyThanAPatternMatch: Bool {
        guard let name = self.as(BinaryOperatorExprSyntax.self)?.operator.text else {
            return false
        }
        return !["&&", "||"].contains(name) && !isAssignment
    }

    /// Whether this range, or one in parentheses, is where Swift takes a `Range` and a `ClosedRange` alike.
    var isWhereEitherRangeCompiles: Bool {
        if let loop = parent?.as(ForStmtSyntax.self) {
            return loop.sequence.id == id
        }
        if let member = parent?.as(MemberAccessExprSyntax.self) {
            return !Self.membersLeftAlone.contains(member.declName.baseName.text)
        }
        guard let argument = parent?.as(LabeledExprSyntax.self), let owner = argument.parent?.parent else {
            return isInAPattern
        }
        if let subscripted = owner.as(SubscriptCallExprSyntax.self) {
            return subscripted.arguments.count == 1 && argument.label == nil
        }
        if let tuple = owner.as(TupleExprSyntax.self), tuple.elements.count == 1, argument.label == nil {
            return ExprSyntax(tuple).isMatchedAsAPattern || ExprSyntax(tuple).isWhereEitherRangeCompiles
        }
        if let call = owner.as(FunctionCallExprSyntax.self), let name = call.calledName {
            return Self.callsThatTakeEither.contains("\(name)(\(argument.label?.text ?? "_"):)") || isInAPattern
        }
        return isInAPattern
    }

    /// Whether this is a pattern, or a part of one, as in `case 200..<300`, `case (0...9, _)`, `case (0...9)?` and
    /// `case .failed(400...499)`. A pattern matches a value in the range.
    private var isInAPattern: Bool {
        if parent?.is(ExpressionPatternSyntax.self) == true {
            return true
        }
        if let optional = parent?.as(OptionalChainingExprSyntax.self) {
            return ExprSyntax(optional).isInAPattern
        }
        guard let owner = parent?.as(LabeledExprSyntax.self)?.parent?.parent else {
            return false
        }
        let isAnEnumCase = owner.as(FunctionCallExprSyntax.self)?.calledExpression.is(MemberAccessExprSyntax.self)
        guard isAnEnumCase == true || owner.is(TupleExprSyntax.self) else {
            return false
        }
        return ExprSyntax(owner)?.isInAPattern == true
    }
}
