import SwiftSyntax

extension CodeBlockItemListSyntax {
    /// Whether these, the statements of code that gives a value without a `return` of one, can't be a result builder's:
    /// they end in what never returns, or hold a statement that no builder takes, as a loop other than `for`.
    var isNoBuildersBody: Bool {
        endsInWhatNeverReturns || contains { item in
            var statement = Syntax(item.item)
            if let labeled = statement.as(LabeledStmtSyntax.self) {
                statement = Syntax(labeled.statement)
            }
            return statement.is(WhileStmtSyntax.self) || statement.is(RepeatStmtSyntax.self)
                || statement.is(GuardStmtSyntax.self) || statement.is(DeferStmtSyntax.self)
                || statement.is(ReturnStmtSyntax.self)
                || statement.as(DoStmtSyntax.self)?.catchClauses.isEmpty == false
        }
    }

    /// Whether the last of these is a `throw`, a call of a function known to never return, or an `if` or `switch` each
    /// of whose branches ends in one of these. A project's own such function isn't known.
    var endsInWhatNeverReturns: Bool {
        guard let last = lastStatement?.item else {
            return false
        }
        if last.is(ThrowStmtSyntax.self) {
            return true
        }
        let expression = last.as(ExpressionStmtSyntax.self)?.expression ?? last.as(ExprSyntax.self)
        if let call = expression?.as(FunctionCallExprSyntax.self) {
            return call.isKnownToNeverReturn
        }
        if let ifExpr = expression?.as(IfExprSyntax.self) {
            return ifExpr.neverReturns
        }
        return expression?.as(SwitchExprSyntax.self)?.cases.allSatisfy { element in
            element.as(SwitchCaseSyntax.self)?.statements.endsInWhatNeverReturns == true
        } ?? false
    }
}

private extension FunctionCallExprSyntax {
    /// Whether it calls one of the system's functions that never return, by its name alone or after its module's: a
    /// type's own `Stage.exit("yard")` may be a builder's part.
    var isKnownToNeverReturn: Bool {
        let name = RemoveSideEffectsOperator.Visitor.name(of: calledExpression).split(separator: ".")
        let isTheSystems = name.count == 1
            || name.count == 2 && ["Swift", "Foundation", "Darwin", "Glibc", "Musl"].contains(name[0])
        return isTheSystems && name.last.map {
            ["fatalError", "preconditionFailure", "exit", "_exit", "abort", "pthread_exit"].contains($0)
        } == true
    }
}

private extension IfExprSyntax {
    /// Whether it has an `else`, and each of its branches ends in what never returns.
    var neverReturns: Bool {
        guard body.statements.endsInWhatNeverReturns else { return false }
        switch elseBody {
        case let .ifExpr(next): return next.neverReturns
        case let .codeBlock(block): return block.statements.endsInWhatNeverReturns
        case nil: return false
        }
    }
}
