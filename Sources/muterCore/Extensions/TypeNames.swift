import SwiftSyntax

/// What the names of types mean at a place in a file, as far as the file's own declarations say. Only a file's top
/// level and its types' members are looked at, not what a function's body declares, nor what a type inherits. A path
/// that starts with a module's name, or goes through an alias of a type, isn't followed.
struct TypeNames {
    /// The declarations around the place, the innermost first.
    private let enclosing: [Syntax]
    /// What the file declares at its top level, in the clauses of a `#if` too.
    private let topLevel: [DeclSyntax]

    init(around place: Syntax) {
        enclosing = Array(sequence(first: place, next: \.parent))
        topLevel = place.root.as(SourceFileSyntax.self)?.statements.declarations ?? []
    }

    /// The typealiases that `path`, `["S", "Act"]` for `S.Act`, names here: those of the nearest scope that declares
    /// its first name. Several when the clauses of a `#if` each declare it, and none when it's something else, such as
    /// a generic parameter.
    func aliases(named path: [String]) -> [TypeAliasDeclSyntax] {
        guard let first = path.first, let last = path.last else { return [] }
        for scope in enclosing {
            if scope.hasAGenericParameter(named: first) { return [] }
            let group = scope.asProtocol(DeclGroupSyntax.self)
            guard group != nil || scope.is(SourceFileSyntax.self) else { continue }
            let scopePath = group.map(self.path) ?? []
            if first == "Self", group != nil {
                return aliases(named: last, in: scopePath + path.dropFirst().dropLast())
            }
            if declarations(ofTypeAt: scopePath).contains(where: { $0.hasAGenericParameter(named: first) }) {
                return []
            }
            if members(at: scopePath).contains(where: { $0.typeName == first }) {
                return aliases(named: last, in: scopePath + path.dropLast())
            }
        }
        return []
    }

    private func aliases(named name: String, in path: [String]) -> [TypeAliasDeclSyntax] {
        members(at: path).compactMap { $0.as(TypeAliasDeclSyntax.self) }.filter { $0.name.plainName == name }
    }

    /// The names that lead to a type or an extension from the file's top level.
    private func path(of group: any DeclGroupSyntax) -> [String] {
        var path: [String] = []
        for scope in sequence(first: Syntax(group), next: \.parent) {
            if let extended = scope.as(ExtensionDeclSyntax.self)?.extendedType {
                return extended.extendedNamePath + path
            }
            if scope.isProtocol(DeclGroupSyntax.self), let name = scope.as(DeclSyntax.self)?.typeName {
                path.insert(name, at: 0)
            }
        }
        return path
    }

    /// What the type at `path` declares, in its extensions too, or what the file does for an empty path.
    private func members(at path: [String]) -> [DeclSyntax] {
        guard !path.isEmpty else { return topLevel }
        return declarations(ofTypeAt: path).flatMap {
            $0.asProtocol(DeclGroupSyntax.self)?.memberBlock.members.declarations ?? []
        }
    }

    /// The declaration of the type at `path`, and its extensions.
    private func declarations(ofTypeAt path: [String]) -> [DeclSyntax] {
        guard let name = path.last else { return [] }
        let types = members(at: path.dropLast()).filter {
            $0.typeName == name && $0.isProtocol(DeclGroupSyntax.self)
        }
        return types + topLevel.filter { $0.as(ExtensionDeclSyntax.self)?.extendedType.extendedNamePath == path }
    }
}

extension TypeSyntax {
    /// The names in this type, `["S", "Act"]` for `S.Act`, without their generic arguments; none if it isn't a name.
    var namePath: [String] {
        if let identifier = self.as(IdentifierTypeSyntax.self) {
            return [identifier.name.plainName]
        }
        guard let member = self.as(MemberTypeSyntax.self) else { return [] }
        let base = member.baseType.namePath
        return base.isEmpty ? [] : base + [member.name.plainName]
    }
}

private extension TypeSyntax {
    /// The names of the type an extension of this extends, `["Array"]` for `[Int]`.
    var extendedNamePath: [String] {
        if self.is(ArrayTypeSyntax.self) { return ["Array"] }
        if self.is(DictionaryTypeSyntax.self) { return ["Dictionary"] }
        return self.is(OptionalTypeSyntax.self) ? ["Optional"] : namePath
    }
}

private extension SyntaxProtocol {
    func hasAGenericParameter(named name: String) -> Bool {
        asProtocol(WithGenericParametersSyntax.self)?.genericParameterClause?.parameters
            .contains { $0.name.plainName == name } == true
    }
}

private extension DeclSyntax {
    /// The name of the type, protocol, typealias or associated type this declares, if it is one.
    var typeName: String? {
        guard isProtocol(DeclGroupSyntax.self) || self.is(TypeAliasDeclSyntax.self)
            || self.is(AssociatedTypeDeclSyntax.self)
        else { return nil }
        return asProtocol(NamedDeclSyntax.self)?.name.plainName
    }

    /// This declaration, or, for a `#if`, what each of its clauses declares.
    var orThoseOfItsClauses: [DeclSyntax] {
        guard let ifConfig = self.as(IfConfigDeclSyntax.self) else { return [self] }
        return ifConfig.clauses.flatMap { clause -> [DeclSyntax] in
            switch clause.elements {
            case let .statements(statements): statements.declarations
            case let .decls(members): members.declarations
            default: []
            }
        }
    }
}

private extension CodeBlockItemListSyntax {
    var declarations: [DeclSyntax] {
        flatMap { $0.item.as(DeclSyntax.self)?.orThoseOfItsClauses ?? [] }
    }
}

private extension MemberBlockItemListSyntax {
    var declarations: [DeclSyntax] {
        flatMap(\.decl.orThoseOfItsClauses)
    }
}
