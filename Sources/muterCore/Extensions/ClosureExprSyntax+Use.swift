import SwiftSyntax

extension FunctionCallExprSyntax {
    /// The name of what is called: the last part of `SwiftUI.VStack`, and the type's in `VStack<Text>` or
    /// `VStack.init`.
    var calledName: String? {
        var callee = calledExpression
        while true {
            if let specialized = callee.as(GenericSpecializationExprSyntax.self) {
                callee = specialized.expression
            } else if let member = callee.as(MemberAccessExprSyntax.self) {
                guard member.declName.baseName.tokenKind == .keyword(.`init`), let base = member.base else {
                    return member.declName.baseName.text
                }
                callee = base
            } else {
                return callee.as(DeclReferenceExprSyntax.self)?.baseName.text
            }
        }
    }
}

extension ClosureExprSyntax {
    /// The call this closure is an argument of, and its label there, if it has one.
    private var use: (call: FunctionCallExprSyntax, label: String?)? {
        var label: String?
        var ancestor = parent
        while let current = ancestor {
            if let call = current.as(FunctionCallExprSyntax.self) {
                return call.calledExpression.id == ExprSyntax(self).id ? nil : (call, label)
            }
            if let argument = current.as(LabeledExprSyntax.self) {
                label = argument.label?.text
            } else if let closure = current.as(MultipleTrailingClosureElementSyntax.self) {
                label = closure.label.text
            } else {
                let isAList = current.is(LabeledExprListSyntax.self)
                    || current.is(MultipleTrailingClosureElementListSyntax.self)
                guard isAList else { return nil }
            }
            ancestor = current.parent
        }
        return nil
    }

    /// The call this closure is an argument of.
    var callItIsPassedTo: ExprSyntax? { use.map { ExprSyntax($0.call) } }

    /// The capitalized name this closure is an argument of a call to, as a type's initializer is.
    var typeItIsPassedTo: String? {
        guard let name = use?.call.calledName, name.first?.isUppercase == true else { return nil }
        return name
    }

    /// Whether this closure is an argument of a call, and names no result type, as a result builder's is and does.
    var isAnArgumentOfNoWrittenType: Bool {
        signature?.returnClause == nil && use != nil
    }

    /// Whether this closure is one of those, and what it is passed to likely takes a result builder's: a type, or a
    /// method of SwiftUI's that does.
    var mayBeABuilders: Bool {
        guard isAnArgumentOfNoWrittenType, !isAnAction else { return false }
        return typeItIsPassedTo != nil || use?.call.calledName.map(ClosureNames.buildersMethods.contains) == true
    }

    /// Whether this closure is run for what it does or for a value that is no view, by how SwiftUI and others name such
    /// closures, and so can't be a result builder's. A name that a project gives a builder's closure too is left out,
    /// as a mutant in one of those breaks the build, where one that isn't known for an action is only dropped.
    var isAnAction: Bool {
        guard let (call, label) = use, let name = call.calledName else { return false }
        guard let label else {
            return name == "Button" ? call.isAButtonOfItsAction : ClosureNames.actionsCallees.contains(name)
        }
        switch label {
        // A view of a project's own can take a view by this label, for its button.
        case "action": return name.hasSuffix("Button") || name.first?.isLowercase == true
        case "get", "set": return name == "Binding"
        default: return ClosureNames.actionsLabels.contains(label)
        }
    }

    /// Whether this closure is passed as a builder's is, but returns its value, as a `GeometryReader`'s may. The
    /// `return` turns a builder off: the closure's type is then the one type of all it returns.
    var returnsAValueAsABuildersMay: Bool {
        mayBeABuilders && returnsAValue
    }

    /// Whether this closure is called on the spot for the value of a property of an opaque type.
    var givesAnOpaqueValue: Bool {
        guard signature?.returnClause == nil,
              let call = parent?.as(FunctionCallExprSyntax.self), call.calledExpression.id == ExprSyntax(self).id,
              let binding = call.parent?.as(InitializerClauseSyntax.self)?.parent?.as(PatternBindingSyntax.self)
        else {
            return false
        }
        return binding.typeAnnotation?.type.holdsAnOpaqueType == true
    }
}

private extension FunctionCallExprSyntax {
    /// Whether this call of a `Button` is SwiftUI's with its action last, `Button("Save", role: .cancel) { … }`. The
    /// closure of `Button(action: act) { … }`, `Button(intent: save) { … }` or a project's own may be its label.
    var isAButtonOfItsAction: Bool {
        var callee = calledExpression
        if let member = callee.as(MemberAccessExprSyntax.self),
           member.declName.baseName.tokenKind == .keyword(.`init`), let base = member.base {
            callee = base
        }
        return ["Button", "SwiftUI.Button"].contains(callee.trimmedDescription)
            && arguments.allSatisfy { ["role", "systemImage", "image", nil].contains($0.label?.text) }
    }
}
