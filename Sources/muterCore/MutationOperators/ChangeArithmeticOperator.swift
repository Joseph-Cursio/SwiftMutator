import SwiftSyntax

/// Swaps an arithmetic operator for one at the same precedence: `+` and `-`, `*` and `/`, and `%` becomes `*`. Their
/// assignment forms change in the same way.
///
/// `+` and `+=` also join strings and arrays, which `-` can't take apart, and a syntax tree has no types. On
/// SwiftProjectLint so many of those mutants failed to compile that a run reached its limit of failed builds and
/// stopped. So `+` and `+=` get a mutant only with a sign that their operands are numbers
/// (`ExprListSyntax.showsNumbers(around:)`). The other operators are numbers' almost everywhere, and a mutant of one
/// that doesn't compile is left out at the cost of a rebuild.
enum ChangeArithmeticOperator {
    final class Visitor: TokenAwareVisitor {
        convenience init(
            sourceCodeInfo: SourceCodeInfo,
            configuration: MuterConfiguration? = nil,
            coverage: FileCoverage = .empty
        ) {
            self.init(
                sourceCodeInfo: sourceCodeInfo,
                mutationOperatorId: .arithmeticOperator,
                coverage: coverage,
                configuration: configuration
            )

            oppositeOperatorMapping = Self.changes
            tokensToDiscover = Self.changes.keys.map { .binaryOperator($0) }
        }

        private static let changes = [
            "+": "-",
            "-": "+",
            "*": "/",
            "/": "*",
            "%": "*",
            "+=": "-=",
            "-=": "+=",
            "*=": "/=",
            "/=": "*=",
            "%=": "*=",
        ]

        override func canMutate(_ node: BinaryOperatorExprSyntax) -> Bool {
            guard let list = node.parent?.as(ExprListSyntax.self),
                  let index = list.firstIndex(where: { $0.id == node.id })
            else {
                return false
            }

            let name = node.operator.text
            let next = list.index(after: index)
            let right = next < list.endIndex ? list[next] : nil
            return !list.holdsAStringOrArrayLiteral(around: index)
                && (!["+", "+="].contains(name) || list.showsNumbers(around: index))
                && !(right.map { isUnchangedOrInvalid(name, rightOperand: $0) } == true
                    && list.isWholeRightOperand(next, of: name))
                && !wouldJoinAComment(node.operator)
        }

        /// `x + 0` is `x - 0` and `x * 1` is `x / 1`, as is `x * -1` to `x / -1`, so a mutant of one gives the same
        /// value. And `x / 0` doesn't compile for an integer, though `x / 0.0` does for a float.
        private func isUnchangedOrInvalid(_ name: String, rightOperand: ExprSyntax) -> Bool {
            guard let value = rightOperand.numericLiteralValue else { return false }
            switch name {
            case "+", "-", "+=", "-=":
                return value == 0

            case "*", "*=":
                return abs(value) == 1 || (value == 0 && rightOperand.isAnIntegerLiteral)

            case "/", "/=":
                return abs(value) == 1

            default:
                return false
            }
        }

        /// `a */* why */ b` as `a //* why */ b` is a comment to the end of the line, and takes `b` with it.
        private func wouldJoinAComment(_ token: TokenSyntax) -> Bool {
            guard token.text == "*" else { return false }
            switch token.trailingTrivia.first {
            case .lineComment, .blockComment, .docLineComment, .docBlockComment:
                return true

            default:
                return false
            }
        }
    }
}

private extension ExprListSyntax {
    /// Whether the literal at `index`, right after the operator `name`, is all that operator takes. An assignment takes
    /// all that follows. A shift binds tighter than `*` and `/`, so `a * 1 << n` is `a * (1 << n)`. It binds tighter
    /// than `+` and `-` too, but their literal is a zero, which is still zero once shifted.
    func isWholeRightOperand(_ index: Index, of name: String) -> Bool {
        let following = self.index(after: index)
        guard following < endIndex else { return true }
        if name.hasSuffix("=") {
            return false
        }
        let nextOperator = self[following].as(BinaryOperatorExprSyntax.self)?.operator.text
        return !["*", "/"].contains(name) || !["<<", ">>", "&<<", "&>>"].contains(nextOperator)
    }

    /// Whether the run of arithmetic around `index` holds a number: a numeric literal, a name that counts something,
    /// or an operator that only numbers take, as `-` in `a - b + c` or `<<` in `a + b << c`. Any other operator ends
    /// the run, so the `1` of `a + b == 1` says nothing about `a + b`.
    ///
    /// An assignment takes all that follows, so the `count` of `text += count == 1 ? "" : "s"` isn't its operand. What
    /// follows it is a sign only if the run reaches the end.
    func showsNumbers(around index: Index) -> Bool {
        let before = self[..<index].reversed().prefix(while: \.isInAnArithmeticRun)
        if before.contains(where: \.showsANumber) {
            return true
        }
        let rest = self[self.index(after: index)...]
        let after = rest.prefix(while: \.isInAnArithmeticRun)
        let isAnAssignment = self[index].as(BinaryOperatorExprSyntax.self)?.operator.text == "+="
        return (!isAnAssignment || after.count == rest.count) && after.contains(where: \.showsANumber)
    }

    /// Whether the run around `index` can't be numbers', as in `"Total: " + count` or a path's `dir / name + ".swift"`.
    func holdsAStringOrArrayLiteral(around index: Index) -> Bool {
        self[..<index].reversed().prefix(while: \.isInAnArithmeticRun).contains(where: \.showsAStringOrArray)
            || self[self.index(after: index)...].prefix(while: \.isInAnArithmeticRun)
            .contains(where: \.showsAStringOrArray)
    }
}

private extension ExprSyntax {
    /// The operators that hardly anything but numbers takes, and that give a number: the arithmetic ones, but for `+`,
    /// and those only integers take, on their bits or wrapping on overflow.
    private static let numbersOperators: Set = {
        let operators = ["-", "*", "/", "%", "<<", ">>", "&<<", "&>>", "&", "|", "^", "&+", "&-", "&*"]
        return Set(operators + operators.map { $0 + "=" })
    }()

    /// An operand, or an operator that works out an operand. In an unfolded expression, operands and operators take
    /// turns, and an `as`, `is`, `=` or ternary is an element of its own.
    var isInAnArithmeticRun: Bool {
        if let binaryOperator = self.as(BinaryOperatorExprSyntax.self) {
            let name = binaryOperator.operator.text
            return ["+", "+="].contains(name) || Self.numbersOperators.contains(name)
        }
        return !self.is(AssignmentExprSyntax.self) && !self.is(UnresolvedTernaryExprSyntax.self)
            && !self.is(UnresolvedAsExprSyntax.self) && !self.is(UnresolvedIsExprSyntax.self)
    }

    /// Whether this element of a run shows that the run is numbers'.
    var showsANumber: Bool {
        if let binaryOperator = self.as(BinaryOperatorExprSyntax.self) {
            return Self.numbersOperators.contains(binaryOperator.operator.text)
        }
        if self.is(IntegerLiteralExprSyntax.self) || self.is(FloatLiteralExprSyntax.self) {
            return true
        }
        if let prefix = self.as(PrefixOperatorExprSyntax.self) {
            return ["-", "~"].contains(prefix.operator.text)
        }
        if let wrapped {
            return wrapped.showsANumber
        }
        if let sequence = self.as(SequenceExprSyntax.self) {
            // All of it arithmetic: the `1` of `"item" + (n == 1 ? "" : "s")` says nothing about the `+`.
            return sequence.elements.allSatisfy(\.isInAnArithmeticRun)
                && sequence.elements.contains(where: \.showsANumber)
        }
        if let unwrap = self.as(ForceUnwrapExprSyntax.self) {
            return unwrap.expression.showsANumber
        }
        return isACount
    }

    /// Whether this is a string or array literal, or a calculation that holds one, as in `dir / (name + ".swift")`.
    var showsAStringOrArray: Bool {
        if let wrapped {
            return wrapped.showsAStringOrArray
        }
        if let sequence = self.as(SequenceExprSyntax.self) {
            return sequence.elements.allSatisfy(\.isInAnArithmeticRun)
                && sequence.elements.contains(where: \.showsAStringOrArray)
        }
        return self.is(StringLiteralExprSyntax.self) || self.is(ArrayExprSyntax.self)
    }

    /// What is in the parentheses, or after the `try`, `await` or `unsafe`, if this is one of those.
    private var wrapped: ExprSyntax? {
        onlyElementInParentheses ?? self.as(TryExprSyntax.self)?.expression
            ?? self.as(AwaitExprSyntax.self)?.expression ?? self.as(UnsafeExprSyntax.self)?.expression
    }

    /// `items.count`, `count` or `lineCount`.
    private var isACount: Bool {
        let name = self.as(MemberAccessExprSyntax.self)?.declName.baseName.text
            ?? self.as(DeclReferenceExprSyntax.self)?.baseName.text
        return name == "count" || name?.hasSuffix("Count") == true
    }

    private var onlyElementInParentheses: ExprSyntax? {
        guard let tuple = self.as(TupleExprSyntax.self), tuple.elements.count == 1 else { return nil }
        return tuple.elements.first?.expression
    }

    var isAnIntegerLiteral: Bool {
        if let prefix = self.as(PrefixOperatorExprSyntax.self), prefix.operator.text == "-" {
            return prefix.expression.isAnIntegerLiteral
        }
        return onlyElementInParentheses?.isAnIntegerLiteral ?? self.is(IntegerLiteralExprSyntax.self)
    }

    /// What a literal gives, whatever its radix and however it's parenthesized, as in `1_000`, `0b0`, `(1)` or `-1`;
    /// nil for anything else.
    var numericLiteralValue: Double? {
        if let only = onlyElementInParentheses {
            return only.numericLiteralValue
        }
        if let prefix = self.as(PrefixOperatorExprSyntax.self), prefix.operator.text == "-" {
            return prefix.expression.numericLiteralValue.map { -$0 }
        }
        return self.as(IntegerLiteralExprSyntax.self)?.representedLiteralValue.map(Double.init)
            ?? self.as(FloatLiteralExprSyntax.self)?.representedLiteralValue
    }
}
