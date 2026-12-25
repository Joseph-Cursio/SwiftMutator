import SwiftSyntax

/// A Bool that the code gives as a constant, as `false`, `!false`, `Bool(false)` and `Bool()` do.
struct ConstantBool: Equatable {
    let value: Bool
    /// Whether it is worked out from a literal, which FlipBooleanLiteral flips. `Bool()` holds none.
    let isFromALiteral: Bool
}

extension ExprSyntax {
    /// The Bool this always gives, or nil when the code doesn't show one: a literal; a call of `Bool`'s initializer
    /// with no arguments, which makes `false`, or with one of these as its one argument; or a `!` of one of these. Each
    /// can be inside parentheses, `try`, `await` and `unsafe`. `.init()` is taken for `Bool`'s, so ask only where a
    /// Bool is expected.
    var constantBool: ConstantBool? {
        let core = withoutParenthesesOrMarkers
        if let literal = core.as(BooleanLiteralExprSyntax.self) {
            return ConstantBool(value: literal.literal.tokenKind == .keyword(.true), isFromALiteral: true)
        }
        if let prefix = core.as(PrefixOperatorExprSyntax.self), prefix.operator.text == "!" {
            return prefix.expression.constantBool.map {
                ConstantBool(value: !$0.value, isFromALiteral: $0.isFromALiteral)
            }
        }
        guard let call = core.as(FunctionCallExprSyntax.self), call.trailingClosure == nil,
              call.calledExpression.isBoolsInitializer
        else { return nil }
        guard let argument = call.arguments.first else {
            return ConstantBool(value: false, isFromALiteral: false)
        }
        guard call.arguments.count == 1, argument.label == nil || argument.label?.text == "booleanLiteral" else {
            return nil
        }
        return argument.expression.constantBool
    }

    /// Whether calling this makes a Bool: `Bool`, `Bool.init`, or `.init`, which is that where a Bool is expected.
    private var isBoolsInitializer: Bool {
        if let member = self.as(MemberAccessExprSyntax.self),
           member.declName.baseName.tokenKind == .keyword(.`init`) {
            return member.base?.namesBool ?? true
        }
        return namesBool
    }

    /// Whether this is written as the type `Bool`: `Bool`, `Swift.Bool` or `Bool.self`, in parentheses or not, or
    /// `Self` in an extension of `Bool`.
    private var namesBool: Bool {
        let core = withoutParenthesesOrMarkers
        if let name = core.as(DeclReferenceExprSyntax.self)?.baseName {
            return name.tokenKind == .keyword(.Self) ? isInAnExtensionOfBool : name.plainName == "Bool"
        }
        guard let member = core.as(MemberAccessExprSyntax.self), let base = member.base else { return false }
        if member.declName.baseName.tokenKind == .keyword(.self) {
            return base.namesBool
        }
        return member.declName.baseName.plainName == "Bool" && base.trimmedDescription == "Swift"
    }

    /// Whether the innermost type or extension around this is an extension of `Bool`.
    private var isInAnExtensionOfBool: Bool {
        var ancestor = parent
        while let current = ancestor {
            if let declaration = current.asProtocol(DeclGroupSyntax.self) {
                let extended = declaration.as(ExtensionDeclSyntax.self)?.extendedType.trimmedDescription
                return extended == "Bool" || extended == "Swift.Bool"
            }
            ancestor = current.parent
        }
        return false
    }
}
