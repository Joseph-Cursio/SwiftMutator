import SwiftSyntax

/// The code of a closure, a function or a getter.
struct CodeBody {
    let statements: CodeBlockItemListSyntax
    /// The type of the value it gives, as written; nil when none is.
    let type: TypeSyntax?
    /// Whether it, or the property or subscript it is the getter of, has an attribute whose name ends in `Builder`.
    let isMarkedAsABuilders: Bool

    /// Whether its type is written, and is neither `Void` nor `Never`.
    var givesAValue: Bool {
        guard let type else { return false }
        return !type.isVoid && !["Never", "Swift.Never"].contains(type.trimmedDescription)
    }

    /// The code of `owner`, as `CodeBlockItemListSyntax.owner` gives it; nil if it is any other declaration's.
    init?(of owner: Syntax) {
        if let closure = owner.as(ClosureExprSyntax.self) {
            statements = closure.statements
            type = closure.signature?.returnClause?.type
            isMarkedAsABuilders = false
            return
        }
        if let function = owner.as(FunctionDeclSyntax.self) {
            guard let body = function.body else { return nil }
            statements = body.statements
            type = function.signature.returnClause?.type
            isMarkedAsABuilders = function.attributes.containsResultBuilder
            return
        }
        let block: AccessorBlockSyntax?
        if let accessorBlock = owner.as(AccessorBlockSyntax.self), case let .getter(code) = accessorBlock.accessors {
            statements = code
            block = accessorBlock
        } else if let accessor = owner.as(AccessorDeclSyntax.self), let body = accessor.body,
                  accessor.accessorSpecifier.tokenKind == .keyword(.get) {
            statements = body.statements
            block = accessor.parent?.parent?.as(AccessorBlockSyntax.self)
        } else {
            return nil
        }
        if let subscriptDecl = block?.parent?.as(SubscriptDeclSyntax.self) {
            type = subscriptDecl.returnClause.type
            isMarkedAsABuilders = subscriptDecl.attributes.containsResultBuilder
        } else {
            let binding = block?.parent?.as(PatternBindingSyntax.self)
            type = binding?.typeAnnotation?.type
            isMarkedAsABuilders = binding?.parent?.parent?.as(VariableDeclSyntax.self)?
                .attributes.containsResultBuilder == true
        }
    }
}
