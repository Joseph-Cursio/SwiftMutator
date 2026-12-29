import SwiftSyntax

extension CodeBlockItemListSyntax {
    /// The signature of the closures that can switch this list's mutants (`MutationSwitch.inClosures`), so that each
    /// copy of the list is compiled as a function of its own; nil where that can't be told safe from the syntax, and
    /// the list keeps an `if`/`else if` chain whose copies all share the function's stack frame (#291).
    ///
    /// The closures return what the list returns, so the list has to leave by a `return` on every path. It is the body,
    /// or a block that ends in `return`, of a function or a getter, with nothing in it that a closure would change:
    /// - Not an initializer, `deinit`, observer, other accessor, closure or top-level code. A closure in an initializer
    ///   can't initialize `self`, and a property's own observers run again when a closure sets it.
    /// - Not a result builder's body, whose `return` would turn the builder off, nor a block in a `do` that catches
    ///   what it throws, nor in a `defer`, a `#if` or a closure.
    /// - A result type a closure can spell: not `some`, not `!`. A signature that copies the function's `throws`, so
    ///   that typed throws and `rethrows` keep their errors, and no `try` warns.
    /// - No `consuming`, `sending` or `isolated` parameter or `consuming` function, and no `consume`, `discard` or
    ///   `yield`: a closure captures what it uses, and can't consume it.
    /// - No variable of a `some` type with a getter, whose type the compiler can't work out in a closure.
    /// - No `await`, `async` or task: a value sent from a closure to another isolation domain is a data race to the
    ///   Swift 6 compiler where the same code in the function isn't.
    /// - No `break`, `continue` or `fallthrough` aimed outside the list, which a closure can't leave by.
    /// - In a block, no assignment to a variable declared outside it without a value, which a closure can't
    ///   initialize.
    ///
    /// What the syntax can't tell, such as a builder a protocol gives a getter, or a value a call sends, fails to
    /// compile in the closures, and `CompileRecovery` switches the list in a chain again.
    var closureDispatchSignature: MutationSwitch.ClosureSignature? {
        guard count >= 2, let parent, parent.is(CodeBlockSyntax.self) || parent.is(SwitchCaseSyntax.self)
            || parent.is(AccessorBlockSyntax.self),
            let owner = DispatchOwner(around: self),
            let signature = owner.signature,
            endsInAReturn || owner.returnsVoid && owner.body?.id == id,
            !containsSyntaxAClosureChanges,
            !declaresAnOpaqueGetter,
            !containsControlFlowLeavingIt,
            owner.body?.id == id || !assignsALaterInitializedVariable(of: owner)
        else { return nil }
        return signature
    }

    private var endsInAReturn: Bool {
        last?.item.is(ReturnStmtSyntax.self) == true
    }

    private var containsSyntaxAClosureChanges: Bool {
        let tasks: Set<String> = [
            "Task", "detached", "addTask", "addTaskUnlessCancelled", "addDiscardingTask",
            "addDiscardingTaskUnlessCancelled",
        ]
        return tokens(viewMode: .sourceAccurate).contains { token in
            switch token.tokenKind {
            case .keyword(.await), .keyword(.async):
                true

            case .keyword(.consume), .keyword(.discard), .keyword(.yield):
                token.parent?.is(ConsumeExprSyntax.self) == true || token.parent?.is(DiscardStmtSyntax.self) == true
                    || token.parent?.is(YieldStmtSyntax.self) == true

            case let .identifier(name):
                tasks.contains(name)

            default:
                false
            }
        }
    }

    /// Whether a `break`, `continue` or `fallthrough` in the list, outside its closures and functions, leaves it.
    private var containsControlFlowLeavingIt: Bool {
        tokens(viewMode: .sourceAccurate).contains { token in
            guard let statement = token.parent, statement.firstToken(viewMode: .sourceAccurate)?.id == token.id else {
                return false
            }
            if let breakStatement = statement.as(BreakStmtSyntax.self) {
                return !holdsTheTarget(of: Syntax(breakStatement), label: breakStatement.label?.text) { node in
                    node.is(ForStmtSyntax.self) || node.is(WhileStmtSyntax.self)
                        || node.is(RepeatStmtSyntax.self) || node.is(SwitchExprSyntax.self)
                }
            }
            if let continueStatement = statement.as(ContinueStmtSyntax.self) {
                return !holdsTheTarget(of: Syntax(continueStatement), label: continueStatement.label?.text) { node in
                    node.is(ForStmtSyntax.self) || node.is(WhileStmtSyntax.self) || node.is(RepeatStmtSyntax.self)
                }
            }
            if statement.is(FallThroughStmtSyntax.self) {
                return !holdsTheTarget(of: statement, label: nil) { $0.is(SwitchCaseSyntax.self) }
            }
            return false
        }
    }

    /// Whether what `statement` leaves, the statement labelled `label` or else the nearest `isATarget` takes, is in
    /// the list. A statement in a closure or a function of the list leaves nothing of it.
    private func holdsTheTarget(of statement: Syntax, label: String?, isATarget: (Syntax) -> Bool) -> Bool {
        var ancestor = statement.parent
        while let node = ancestor, node.id != id {
            if node.is(ClosureExprSyntax.self) || node.is(FunctionDeclSyntax.self) || node.is(AccessorDeclSyntax.self) {
                return true
            }
            if let label {
                if node.as(LabeledStmtSyntax.self)?.label.text == label { return true }
            } else if isATarget(node) {
                return true
            }
            ancestor = node.parent
        }
        return false
    }

    /// Whether the list names a variable that its owner declares outside it without a value.
    private func assignsALaterInitializedVariable(of owner: DispatchOwner) -> Bool {
        guard let body = owner.body else { return true }
        let names = Set(body.tokens(viewMode: .sourceAccurate).compactMap { token -> String? in
            guard case .identifier = token.tokenKind, token.parent?.is(IdentifierPatternSyntax.self) == true,
                  let binding = token.bindingItDeclares,
                  binding.initializer == nil, binding.accessorBlock == nil,
                  !binding.position.isIn(self)
            else { return nil }
            return token.text
        })
        guard !names.isEmpty else { return false }
        return tokens(viewMode: .sourceAccurate).contains { token in
            if case .identifier = token.tokenKind { names.contains(token.text) } else { false }
        }
    }
}

private extension TokenSyntax {
    /// The binding whose pattern, or a tuple pattern in it, this token names.
    var bindingItDeclares: PatternBindingSyntax? {
        var ancestor = parent
        while let node = ancestor {
            if let binding = node.as(PatternBindingSyntax.self) { return binding }
            guard node.is(PatternSyntax.self) || node.is(TuplePatternElementSyntax.self)
                || node.is(TuplePatternElementListSyntax.self)
            else { return nil }
            ancestor = node.parent
        }
        return nil
    }
}

private extension AbsolutePosition {
    func isIn(_ node: some SyntaxProtocol) -> Bool {
        node.position <= self && self < node.endPosition
    }
}
