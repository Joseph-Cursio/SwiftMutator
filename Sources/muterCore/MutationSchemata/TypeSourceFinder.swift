import SwiftSyntax

/// The names in some code that its type can depend on. It leaves out those in code whose type is the same whatever they
/// are: a string, a comparison, a condition, an `AnyView`, and a member such as `isEmpty`.
final class TypeSourceFinder: SyntaxAnyVisitor {
    /// A name where it's used.
    struct Use: Hashable {
        let name: String
        /// Whether only a member of it is used, as `Layout` is in `Layout.width`.
        let isOnlyForAMember: Bool
    }

    /// What the declarations of a list say of the names in its code.
    struct Declared {
        /// The functions and types that aren't generic. A call of one has its own type, whatever it's given.
        var plainCallees: Set<String> = []
        /// The members of the list's types whose own type is none of the list's.
        var plainMembers: Set<String> = []
        /// The other members of the list's types.
        var otherMembers: Set<String> = []
    }

    /// Members of the standard library's types that are a `Bool`, an `Int` or a `String`, or as good as one.
    private static let plainMembers: Set = [
        "allSatisfy", "contains", "count", "description", "hashValue", "isEmpty", "rawValue",
    ]

    private let declared: Declared
    private var uses: Set<Use> = []

    private init(declared: Declared) {
        self.declared = declared
        super.init(viewMode: .sourceAccurate)
    }

    static func uses(in node: some SyntaxProtocol, with declared: Declared) -> Set<Use> {
        let finder = TypeSourceFinder(declared: declared)
        finder.walk(node)
        return finder.uses
    }

    /// Every name in the node, whatever the code there does with it.
    static func everyName(in node: some SyntaxProtocol) -> Set<Use> {
        Set(node.tokens(viewMode: .sourceAccurate).map { Use(name: $0.text, isOnlyForAMember: false) })
    }

    override func visitAny(_ node: Syntax) -> SyntaxVisitorContinueKind {
        guard !node.isABoolOrAString, !node.decidesABranch, !node.keepsItsTypeToItself else { return .skipChildren }
        if let reference = node.as(DeclReferenceExprSyntax.self) {
            add(reference)
        } else if let type = node.as(IdentifierTypeSyntax.self) {
            uses.insert(Use(name: type.name.text, isOnlyForAMember: false))
        } else if let member = node.as(MemberAccessExprSyntax.self), isPlain(member) {
            return .skipChildren
        } else if let called = node.as(FunctionCallExprSyntax.self)?.calledExpression.as(DeclReferenceExprSyntax.self),
                  declared.plainCallees.contains(called.baseName.text) {
            add(called)
            return .skipChildren
        } else if let sequence = node.as(SequenceExprSyntax.self), let results = sequence.resultsOfItsTernaries {
            results.forEach { walk($0) }
            return .skipChildren
        }
        return .visitChildren
    }

    private func add(_ reference: DeclReferenceExprSyntax) {
        let member = reference.parent?.as(MemberAccessExprSyntax.self)
        // `title` in `self.title` is a member's name.
        guard member?.declName.id != reference.id else { return }
        let isOnlyForAMember = member.map { !["self", "init"].contains($0.declName.baseName.text) } ?? false
        // `$tab` is the projected value of a wrapped `tab`.
        let name = reference.baseName.text.drop { $0 == "$" }
        uses.insert(Use(name: String(name), isOnlyForAMember: isOnlyForAMember))
    }

    private func isPlain(_ member: MemberAccessExprSyntax) -> Bool {
        let name = member.declName.baseName.text
        // `padding` in `row.padding(4)` is a modifier's name, though `row` may have a property of that name.
        let isCalled = member.parent?.as(FunctionCallExprSyntax.self)?.calledExpression.id == member.id
        return Self.plainMembers.contains(name) && !declared.otherMembers.contains(name)
            || declared.plainMembers.contains(name) && !isCalled
    }
}

private extension SequenceExprSyntax {
    /// What the ternaries of this sequence give, without their conditions; nil if it has none.
    var resultsOfItsTernaries: [ExprSyntax]? {
        let elements = Array(elements)
        guard let last = elements.lastIndex(where: { $0.is(UnresolvedTernaryExprSyntax.self) }) else { return nil }
        return elements.compactMap { $0.as(UnresolvedTernaryExprSyntax.self)?.thenExpression }
            + elements[(last + 1)...]
    }
}

private extension Syntax {
    /// Whether this is a string, a comparison, or comparisons joined by `&&`, `||` or `!`.
    var isABoolOrAString: Bool {
        if self.is(StringLiteralExprSyntax.self) || self.as(PrefixOperatorExprSyntax.self)?.operator.text == "!" {
            return true
        }
        guard let sequence = self.as(SequenceExprSyntax.self), sequence.resultsOfItsTernaries == nil else {
            return false
        }
        return sequence.elements.contains { element in
            let name = element.as(BinaryOperatorExprSyntax.self)?.operator.text ?? ""
            return ROROperator.comparisons.contains(name) || ["&&", "||"].contains(name)
        }
    }

    /// Whether this is a condition of an `if` or a `guard`, or what a `switch` looks at or for.
    var decidesABranch: Bool {
        self.is(ConditionElementListSyntax.self) || self.is(SwitchCaseLabelSyntax.self)
            || parent?.as(SwitchExprSyntax.self)?.subject.id == id
    }
}
