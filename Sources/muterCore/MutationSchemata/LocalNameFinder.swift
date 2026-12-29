import SwiftSyntax

/// What a list of statements declares, outside its closures and functions, and the values it returns.
final class LocalNameFinder: SyntaxAnyVisitor {
    private struct Member {
        let binding: PatternBindingSyntax
        let isInAGenericType: Bool

        var names: Set<String> { binding.pattern.boundNames }

        /// Whether the type is written, or is a literal's, and is none of `localTypes`. A generic type's member can
        /// have a type it's given.
        func isPlain(besides localTypes: Set<String>) -> Bool {
            guard let type = binding.typeAnnotation?.type else {
                return binding.initializer?.value.isAPlainLiteral == true
            }
            return !isInAGenericType && !type.holdsAnOpaqueType
                && TypeSourceFinder.uses(in: type, with: .init()).allSatisfy { !localTypes.contains($0.name) }
        }
    }

    /// Names whose type is one more in each copy of the list: a type's, and a function's or a variable's of a `some`
    /// type.
    private(set) var typed: Set<String> = []
    /// The types with nothing but constants and the like in them, which count only when they're used themselves, or
    /// when what is in them, here by the type's name, has one of the other types.
    private(set) var namespaces: [String: MemberBlockSyntax] = [:]
    private(set) var others: [LocalDeclaration] = []
    private(set) var returned: [ExprSyntax] = []
    private(set) var hasAnOpaqueGetter = false
    /// Types often made from a value of another, which aren't generic.
    private static let plainTypes: Set = ["Bool", "CGFloat", "Color", "Double", "Int", "String", "Text"]
    /// Names a member of a type can share with a collection's, whose type depends on its elements'.
    private static let collectionsMembers: Set = ["first", "indices", "keys", "last", "values"]

    private var functions: Set<String> = []
    private var genericFunctions: Set<String> = []
    /// The variables in the types.
    private var members: [Member] = []
    /// The names of the types in the types.
    private var nestedTypes: Set<String> = []

    init(in list: CodeBlockItemListSyntax) {
        super.init(viewMode: .sourceAccurate)
        walk(list)
    }

    var declared: TypeSourceFinder.Declared {
        let ofTheList = others.reduce(into: typed.union(namespaces.keys).union(nestedTypes).union(["Self"])) {
            $0.formUnion($1.names)
        }
        var plainMembers: Set<String> = []
        var otherMembers: Set<String> = []
        for member in members {
            if member.isPlain(besides: ofTheList) {
                plainMembers.formUnion(member.names)
            } else {
                otherMembers.formUnion(member.names)
            }
        }
        return .init(
            plainCallees: functions.subtracting(genericFunctions).union(Self.plainTypes.subtracting(ofTheList)),
            plainMembers: plainMembers.subtracting(otherMembers).subtracting(Self.collectionsMembers),
            otherMembers: otherMembers
        )
    }

    override func visitAny(_ node: Syntax) -> SyntaxVisitorContinueKind {
        if let returnStatement = node.as(ReturnStmtSyntax.self) {
            returned += returnStatement.expression.map { [$0] } ?? []
            return .skipChildren
        }
        if let function = node.as(FunctionDeclSyntax.self) {
            add(function)
        } else if let alias = node.as(TypeAliasDeclSyntax.self) {
            add([alias.name.text], type: alias.initializer.value)
        } else if let type = node.asProtocol(DeclGroupSyntax.self) {
            add(type)
        } else if let binding = node.as(PatternBindingSyntax.self) {
            let type = binding.typeAnnotation?.type
            hasAnOpaqueGetter = hasAnOpaqueGetter || binding.accessorBlock != nil && type?.holdsAnOpaqueType == true
            add(binding.pattern.boundNames, type: type, value: binding.initializer?.value)
        } else if let binding = node.as(OptionalBindingConditionSyntax.self) {
            add(binding.pattern.boundNames, type: binding.typeAnnotation?.type, value: binding.initializer?.value)
        } else if let match = node.as(MatchingPatternConditionSyntax.self) {
            add(match.pattern.boundNames, type: nil, value: match.initializer.value)
        } else if let loop = node.as(ForStmtSyntax.self) {
            add(loop.pattern.boundNames, type: loop.typeAnnotation?.type, value: loop.sequence)
        } else if let expression = node.as(SwitchExprSyntax.self) {
            add(expression.namesItsCasesBind, type: nil, value: expression.subject)
        }
        let isOtherCode = node.is(ClosureExprSyntax.self) || node.is(AccessorBlockSyntax.self)
            || node.is(DeclSyntax.self) && !node.is(VariableDeclSyntax.self) && !node.is(IfConfigDeclSyntax.self)
        return isOtherCode ? .skipChildren : .visitChildren
    }

    private func add(_ names: Set<String>, type: TypeSyntax?, value: ExprSyntax? = nil) {
        if type?.holdsAnOpaqueType == true {
            typed.formUnion(names)
        } else {
            others.append(LocalDeclaration(names: names, type: type, value: value))
        }
    }

    private func add(_ function: FunctionDeclSyntax) {
        let name = function.name.text
        add([name], type: function.signature.returnClause?.type)
        if function.genericParameterClause == nil {
            functions.insert(name)
        } else {
            genericFunctions.insert(name)
        }
    }

    private func add(_ type: some DeclGroupSyntax) {
        guard let name = type.asProtocol(NamedDeclSyntax.self)?.name.text else { return }
        if type.isANamespace(named: name) {
            namespaces[name] = type.memberBlock
        } else {
            typed.insert(name)
        }
        let isGeneric = type.asProtocol(WithGenericParametersSyntax.self)?.genericParameterClause != nil
        nestedTypes.formUnion(type.memberBlock.typeNames)
        for member in type.memberBlock.members {
            for binding in member.decl.as(VariableDeclSyntax.self)?.bindings ?? [] {
                members.append(Member(binding: binding, isInAGenericType: isGeneric))
            }
        }
    }
}

private extension MemberBlockSyntax {
    /// The names of the types declared here, and in those.
    var typeNames: Set<String> {
        members.reduce(into: []) { names, member in
            if let alias = member.decl.as(TypeAliasDeclSyntax.self) {
                names.insert(alias.name.text)
            } else if let type = member.decl.asProtocol(DeclGroupSyntax.self) {
                names.formUnion(type.memberBlock.typeNames)
                names.formUnion(type.asProtocol(NamedDeclSyntax.self).map { [$0.name.text] } ?? [])
            }
        }
    }
}

private extension ExprSyntax {
    /// Whether this is a number, a string or a Boolean.
    var isAPlainLiteral: Bool {
        self.is(IntegerLiteralExprSyntax.self) || self.is(FloatLiteralExprSyntax.self)
            || self.is(StringLiteralExprSyntax.self) || self.is(BooleanLiteralExprSyntax.self)
    }
}

private extension DeclGroupSyntax {
    /// Whether the type called `name` is only a place for constants and the like: it conforms to nothing, and each of
    /// its members is `static` and gives no value of its type, nor of a `some` type, or is another such place.
    func isANamespace(named name: String) -> Bool {
        guard inheritanceClause == nil else { return false }
        return memberBlock.members.allSatisfy { member in
            if let nested = member.decl.asProtocol(DeclGroupSyntax.self) {
                return nested.asProtocol(NamedDeclSyntax.self).map { nested.isANamespace(named: $0.name.text) } ?? false
            }
            guard !member.decl.is(InitializerDeclSyntax.self) else { return true }
            let modifiers = member.decl.as(VariableDeclSyntax.self)?.modifiers
                ?? member.decl.as(FunctionDeclSyntax.self)?.modifiers
            return modifiers?.contains { $0.name.tokenKind == .keyword(.static) } == true
                && !member.decl.tokens(viewMode: .sourceAccurate).contains { token in
                    token.tokenKind == .keyword(.some) || token.tokenKind == .keyword(.Self) || token.text == name
                }
        }
    }
}

private extension SwitchExprSyntax {
    var namesItsCasesBind: Set<String> {
        Set(cases.flatMap { element -> [String] in
            guard case let .case(label) = element.as(SwitchCaseSyntax.self)?.label else { return [] }
            return label.caseItems.flatMap(\.pattern.boundNames)
        })
    }
}

private extension PatternSyntax {
    /// The names this declares: each in a tuple or an `enum` case's pattern.
    var boundNames: Set<String> {
        Set(tokens(viewMode: .sourceAccurate).compactMap { token in
            token.parent?.is(IdentifierPatternSyntax.self) == true ? token.text : nil
        })
    }
}
