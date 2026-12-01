import SwiftSyntax

/// The function or getter around a list, as `closureDispatchSignature` reads it.
struct DispatchOwner {
    /// The function's or getter's statements.
    let body: CodeBlockItemListSyntax?
    let resultType: TypeSyntax?
    let throwsClause: ThrowsClauseSyntax?
    /// Whether anything about the owner rules the closures out.
    let isRuledOut: Bool

    var returnsVoid: Bool {
        guard let resultType else { return true }
        return ReturnClauseSyntax(type: resultType).isReturningVoid
    }

    var signature: MutationSwitch.ClosureSignature? {
        guard !isRuledOut else { return nil }
        let resultText: String
        if let resultType {
            // A closure can't spell `some`, nor `!`; a `sending` result made in a closure isn't the function's to send.
            let unspellable: Set<TokenKind> = [.keyword(.some), .exclamationMark, .keyword(.sending)]
            guard !resultType.tokens(viewMode: .sourceAccurate).contains(where: { unspellable.contains($0.tokenKind) })
            else { return nil }
            resultText = resultType.trimmedDescription
        } else {
            resultText = "Void"
        }
        var throwsText = ""
        let thrown = throwsClause?.type?.trimmedDescription
        if let throwsClause, thrown != "Never", thrown != "Swift.Never" {
            // A closure can't be `rethrows`; a `throws` one called in the function throws only what the function's
            // own code does. A `try` of a closure that throws `Never` warns.
            throwsText = throwsClause.throwsSpecifier.tokenKind == .keyword(.rethrows)
                ? "throws"
                : throwsClause.trimmedDescription
        }
        return .init(throwsClause: throwsText, resultType: resultText)
    }

    /// The nearest function, accessor, initializer, closure or the like around `list`; nil for one that can't hold
    /// the closures, or with a `do`, `defer`, `#if` or closure between.
    init?(around list: CodeBlockItemListSyntax) {
        var node = Syntax(list)
        while let parent = node.parent {
            defer { node = parent }
            if parent.is(DoStmtSyntax.self) || parent.is(DeferStmtSyntax.self) || parent.is(IfConfigClauseSyntax.self)
                || parent.is(ClosureExprSyntax.self) || parent.is(InitializerDeclSyntax.self)
                || parent.is(DeinitializerDeclSyntax.self) || parent.is(SourceFileSyntax.self)
                || parent.is(MacroExpansionExprSyntax.self) || parent.is(MacroExpansionDeclSyntax.self) {
                return nil
            }
            if let function = parent.as(FunctionDeclSyntax.self) {
                self.init(function)
                return
            }
            if let accessor = parent.as(AccessorDeclSyntax.self) {
                self.init(accessor)
                return
            }
            if let block = parent.as(AccessorBlockSyntax.self), case let .getter(body) = block.accessors {
                self.init(getter: body, of: block)
                return
            }
        }
        return nil
    }

    private init(_ function: FunctionDeclSyntax) {
        body = function.body?.statements
        resultType = function.signature.returnClause?.type
        throwsClause = function.signature.effectSpecifiers?.throwsClause
        isRuledOut = function.attributes.containsResultBuilder || function.attributes.containsALifetime
            || function.modifiers.contains { ["consuming", "__consuming"].contains($0.name.text) }
            || function.signature.parameterClause.parameters.contains(where: \.isRuledOut)
            || function.signature.effectSpecifiers?.asyncSpecifier != nil
            || Self.takesAnIsolationAround(function)
    }

    private init(_ accessor: AccessorDeclSyntax) {
        let block = accessor.parent?.parent?.as(AccessorBlockSyntax.self)
        let owner = block.map(Self.resultTypeAndRules(of:))
        body = accessor.body?.statements
        resultType = owner?.resultType
        throwsClause = accessor.effectSpecifiers?.throwsClause
        isRuledOut = accessor.accessorSpecifier.tokenKind != .keyword(.get) || owner?.isRuledOut ?? true
            || accessor.attributes.containsALifetime || accessor.effectSpecifiers?.asyncSpecifier != nil
    }

    private init(getter body: CodeBlockItemListSyntax, of block: AccessorBlockSyntax) {
        let owner = Self.resultTypeAndRules(of: block)
        self.body = body
        resultType = owner.resultType
        throwsClause = nil
        isRuledOut = owner.isRuledOut
    }

    /// The type a property or a subscript gives its getter, and whether the property or subscript rules the closures
    /// out. A getter with no type it can read is ruled out.
    private static func resultTypeAndRules(
        of block: AccessorBlockSyntax
    ) -> (resultType: TypeSyntax?, isRuledOut: Bool) {
        if let subscriptDecl = block.parent?.as(SubscriptDeclSyntax.self) {
            let attributes = subscriptDecl.attributes
            return (
                subscriptDecl.returnClause.type,
                attributes.containsResultBuilder || attributes.containsALifetime
                    || subscriptDecl.parameterClause.parameters.contains(where: \.isRuledOut)
                    || takesAnIsolationAround(subscriptDecl)
            )
        }
        guard let binding = block.parent?.as(PatternBindingSyntax.self), let type = binding.typeAnnotation?.type else {
            return (nil, true)
        }
        let declaration = binding.parent?.parent?.as(VariableDeclSyntax.self)
        let declarationRulesOut = declaration.map {
            $0.attributes.containsResultBuilder || $0.attributes.containsALifetime
                || takesAnIsolationAround($0)
        }
        return (type, declarationRulesOut ?? true)
    }

    /// Whether a closure in `declaration` could run with another isolation than `declaration` itself. A closure that
    /// doesn't capture `self`, or an isolated parameter, isn't isolated to it, so a call in it that takes its caller's
    /// isolation by default, with `#isolation`, gets none, where the same call in the declaration gets the actor. So
    /// it is ruled out when it, or a function or closure around it, is `async` or has an `isolated` parameter, or
    /// when it is an instance member of an actor: one the file declares, `Actor` or `DistributedActor` themselves, or a
    /// protocol the file declares that refines them, or one whose extension requires `Self` to be an actor. A global
    /// actor's isolation is inherited, so it rules nothing out. An actor, or such a protocol, declared in another file
    /// can't be told from the syntax.
    static func takesAnIsolationAround(_ declaration: some SyntaxProtocol) -> Bool {
        var node = Syntax(declaration)
        while let parent = node.parent {
            defer { node = parent }
            if parent.is(ClosureExprSyntax.self) { return true }
            if let function = parent.as(FunctionDeclSyntax.self) {
                if function.signature.effectSpecifiers?.asyncSpecifier != nil
                    || function.signature.parameterClause.parameters.contains(where: \.isIsolated) {
                    return true
                }
            }
            if let member = parent.as(MemberBlockItemSyntax.self) {
                let modifiers = member.decl.asProtocol(WithModifiersSyntax.self)?.modifiers
                let isStatic = modifiers?.contains { ["static", "class"].contains($0.name.text) } ?? false
                return !isStatic && isAnActor(member)
            }
        }
        return false
    }

    /// Whether the type or extension whose member is `member` is an actor's, as far as its file shows.
    private static func isAnActor(_ member: MemberBlockItemSyntax) -> Bool {
        let owner = member.parent?.parent?.parent
        if owner?.is(ActorDeclSyntax.self) == true { return true }
        guard let extensionDecl = owner?.as(ExtensionDeclSyntax.self) else { return false }
        let actorNames: Set<String> = ["Actor", "DistributedActor", "AnyActor"]
        if extensionDecl.genericWhereClause?.tokens(viewMode: .sourceAccurate)
            .contains(where: { actorNames.contains($0.text) }) == true {
            return true
        }
        let extended = extensionDecl.extendedType
        let name = extended.as(IdentifierTypeSyntax.self)?.name.text
            ?? extended.as(MemberTypeSyntax.self)?.name.text
            ?? extended.trimmedDescription
        if actorNames.contains(name) { return true }
        return extensionDecl.root.tokens(viewMode: .sourceAccurate).contains { token in
            guard token.text == name else { return false }
            if token.parent?.as(ActorDeclSyntax.self)?.name.id == token.id { return true }
            guard let protocolDecl = token.parent?.as(ProtocolDeclSyntax.self), protocolDecl.name.id == token.id
            else { return false }
            return protocolDecl.inheritanceClause?.inheritedTypes
                .contains { actorNames.contains($0.type.trimmedDescription) } == true
        }
    }
}

private extension FunctionParameterSyntax {
    /// An `isolated` parameter, whose actor a nested function shares but a closure that doesn't capture it doesn't.
    var isIsolated: Bool {
        type.tokens(viewMode: .sourceAccurate).contains { $0.tokenKind == .keyword(.isolated) }
    }

    /// A parameter that a closure can't use as the function does: one it consumes or sends, or an isolated one.
    var isRuledOut: Bool {
        type.tokens(viewMode: .sourceAccurate).contains { token in
            ["consuming", "__owned", "sending", "isolated"].contains(token.text)
                && token.tokenKind != .identifier(token.text)
        }
    }
}

private extension AttributeListSyntax {
    /// Whether one of the attributes ties the result's lifetime to a parameter, which a closure's result can't be.
    var containsALifetime: Bool {
        contains { element in
            let name = element.as(AttributeSyntax.self)?.attributeName.trimmedDescription
            return name == "lifetime" || name == "_lifetime"
        }
    }
}
