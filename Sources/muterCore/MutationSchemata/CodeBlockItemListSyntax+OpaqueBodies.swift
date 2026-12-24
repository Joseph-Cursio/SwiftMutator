import SwiftSyntax

/// Every statement list in a file, in source order.
final class CodeBlockListCollector: SyntaxVisitor {
    private var lists: [CodeBlockItemListSyntax] = []

    static func lists(in source: SourceFileSyntax) -> [CodeBlockItemListSyntax] {
        let collector = CodeBlockListCollector(viewMode: .sourceAccurate)
        collector.walk(source)
        return collector.lists
    }

    override func visit(_ node: CodeBlockItemListSyntax) -> SyntaxVisitorContinueKind {
        lists.append(node)
        return .visitChildren
    }
}

extension CodeBlockItemListSyntax {
    /// The stored property's, global's or parameter's value this list is in, when a switch around these statements
    /// could change the value's type: it's in a closure passed to what looks like a type's initializer, `VStack { … }`,
    /// and what's written of the type leaves it open.
    var valueWhoseTypeCanDependOnIt: ExprSyntax? {
        let reached = typeChange(
            upTo: { $0.as(InitializerClauseSyntax.self)?.isADeclarationsValue == true },
            through: { $0.typeItIsPassedTo != nil }
        )
        guard let reached, let clause = reached.end.as(InitializerClauseSyntax.self) else { return nil }
        let types = reached.closures.compactMap(\.typeItIsPassedTo)
        return clause.leavesItsTypeOpen(toInitializersOf: types) ? clause.value : nil
    }

    /// Whether a switch around these statements could change the type of a value `outer`, a list around them, gives.
    ///
    /// In a closure that returns its value, most closures are not builders', as the one in `items.filter { … }`, so
    /// there only one that `mayBeABuilders` counts.
    func canChangeTheType(of outer: CodeBlockItemListSyntax) -> Bool {
        let around = outer.wholeBody.parent?.as(ClosureExprSyntax.self)
        let onlyLikelyOnesCount = around?.returnsAValueAsABuildersMay == true
        let change = typeChange(
            upTo: { $0.id == outer.id },
            through: { onlyLikelyOnesCount ? $0.mayBeABuilders : $0.isAnArgumentOfNoWrittenType }
        )
        return change != nil
    }

    /// The node around this list that `isTheEnd` picks, if a switch around these statements could change the type of
    /// what it holds, with the closures between the two, the innermost first.
    ///
    /// It can when they are in a closure that `counts`, which may be a result builder's: the builder makes another type
    /// of an `if`. The code of an `if`, a loop or a `do` gives the same type with a switch and without, and so does a
    /// closure that returns its value, as a `return` turns the builder off. A type that is only used, by a call that is
    /// a statement of its own, isn't the type of what is around it. Nor is one that `keepsItsTypeToItself`, unless the
    /// code there needs it to be another value's type too, as the two values of a ternary have one.
    private func typeChange(
        upTo isTheEnd: (Syntax) -> Bool,
        through counts: (ClosureExprSyntax) -> Bool
    ) -> (end: Syntax, closures: [ClosureExprSyntax])? {
        var closures: [ClosureExprSyntax] = []
        var isInOneThatCounts = false
        var isAnothersTypeToo = false
        // The statement that holds the outermost closure so far, once it is reached.
        var statement: CodeBlockItemSyntax?
        var ancestor = parent
        while let current = ancestor {
            let isOnlyUsed = !isAnothersTypeToo && closures.last.map { statement?.isACallOfItsOwn(with: $0) } == true
            if isTheEnd(current) {
                return isInOneThatCounts && !isOnlyUsed ? (current, closures) : nil
            }
            guard isAnothersTypeToo || !current.keepsItsTypeToItself else { return nil }
            if let closure = current.as(ClosureExprSyntax.self) {
                if closure.returnsAValue {
                    guard !closures.isEmpty, !isOnlyUsed else { return nil }
                } else if counts(closure) {
                    isInOneThatCounts = true
                }
                closures.append(closure)
                statement = nil
            } else if current.is(SequenceExprSyntax.self) || current.is(ArrayElementListSyntax.self) {
                isAnothersTypeToo = isAnothersTypeToo || closures.last?.typeItIsPassedTo != nil
            } else if statement == nil {
                statement = current.as(CodeBlockItemSyntax.self)
            }
            ancestor = current.parent
        }
        return nil
    }

    /// Whether these are the statements of a body whose result type is opaque, or a closure's own, and that is not a
    /// result builder, or of an `if`, a loop or the like in one that give its value. Each branch of a switch around
    /// them then has to give one type.
    var isInAnOpaqueNonBuilderBody: Bool {
        guard isAWholeBody || isABranchOfAValue || parent?.is(IfConfigClauseSyntax.self) == true
            || ValueReturnFinder.findsAValueReturn(in: Syntax(self))
        else {
            return false
        }
        return wholeBody.isOpaqueNonBuilderBody
    }

    /// All the statements of the closure, the function or the like these are in, through an `if`, a loop or a `#if`.
    private var wholeBody: CodeBlockItemListSyntax {
        var list = self
        while !list.isAWholeBody,
              let outer = list.parent?.ancestorOrSelf(mapping: { $0.as(CodeBlockItemListSyntax.self) }) {
            list = outer
        }
        return list
    }

    /// Whether these are all the statements of a closure, a function, an accessor or the like, or a file's.
    private var isAWholeBody: Bool {
        guard let parent else { return true }
        return parent.is(ClosureExprSyntax.self) || parent.is(AccessorBlockSyntax.self)
            || parent.is(SourceFileSyntax.self)
            || parent.is(CodeBlockSyntax.self) && parent.parent?.is(DeclSyntax.self) == true
    }

    private var isOpaqueNonBuilderBody: Bool {
        guard let parent else {
            return false
        }
        if let closure = parent.as(ClosureExprSyntax.self) {
            return closure.givesAnOpaqueValue || closure.returnsAValueAsABuildersMay
        }
        // A `return` of a value turns a builder off.
        let returnsAValue = ValueReturnFinder.findsAValueReturn(in: Syntax(self))
        if let function = parent.parent?.as(FunctionDeclSyntax.self) {
            return function.signature.returnClause?.type.holdsAnOpaqueType == true
                && (returnsAValue || !function.isAResultBuilder)
        }
        // `var x: some View { … }`: the getter's statements sit directly in the accessor block. In
        // `var x: some View { get { … } }`, they are the accessor's.
        guard parent.is(AccessorBlockSyntax.self) || parent.parent?.is(AccessorDeclSyntax.self) == true,
              let block = parent.ancestorOrSelf(mapping: { $0.as(AccessorBlockSyntax.self) })
        else {
            return false
        }
        if let subscriptDecl = block.parent?.as(SubscriptDeclSyntax.self) {
            return subscriptDecl.returnClause.type.holdsAnOpaqueType
                && (returnsAValue || !subscriptDecl.attributes.containsResultBuilder)
        }
        guard let binding = block.parent?.as(PatternBindingSyntax.self) else {
            return false
        }
        return binding.typeAnnotation?.type.holdsAnOpaqueType == true && (returnsAValue || !binding.isAResultBuilder)
    }
}

private extension SyntaxProtocol {
    /// Whether the type of code in this can't be a part of the type of the code around it: a function's, a type's or a
    /// getter's own code, what is in an `AnyView` or a condition, and a closure that is run for what it does.
    var keepsItsTypeToItself: Bool {
        if let closure = self.as(ClosureExprSyntax.self) {
            return closure.isAnAction
        }
        if let call = self.as(FunctionCallExprSyntax.self) {
            return call.calledName == "AnyView"
        }
        if case .expression = self.as(ConditionElementSyntax.self)?.condition { return true }
        return self.is(AccessorBlockSyntax.self)
            || self.is(DeclSyntax.self) && !self.is(VariableDeclSyntax.self) && !self.is(IfConfigDeclSyntax.self)
            && !self.is(MacroExpansionDeclSyntax.self)
    }
}

private extension CodeBlockItemSyntax {
    /// Whether this is a call given `closure`, whose value, if any, isn't used: a statement that isn't its code's value
    /// on its own. A closure in one of the call's arguments, as in `rows.append(HStack { … })`, gives a value that is.
    func isACallOfItsOwn(with closure: ClosureExprSyntax) -> Bool {
        guard case var .expr(expression) = item, let list = parent?.as(CodeBlockItemListSyntax.self) else {
            return false
        }
        while let marked = expression.as(TryExprSyntax.self)?.expression
            ?? expression.as(AwaitExprSyntax.self)?.expression {
            expression = marked
        }
        // The one expression of a `#if` clause may be the value of the body around the `#if`.
        let isAClausesOnlyOne = list.count == 1 && list.parent?.is(IfConfigClauseSyntax.self) == true
        return !list.isAValueOnItsOwn && !isAClausesOnlyOne && expression.id == closure.callItIsPassedTo.map(\.id)
    }
}

private extension InitializerClauseSyntax {
    /// Whether the declaration this is the value of names no type, an opaque one, or one that may be generic, by the
    /// name of a type in `types` or of a generic parameter.
    func leavesItsTypeOpen(toInitializersOf types: [String]) -> Bool {
        let type: TypeSyntax
        if let binding = parent?.as(PatternBindingSyntax.self) {
            guard let annotation = binding.typeAnnotation else { return true }
            type = annotation.type
        } else if let parameter = parent?.as(FunctionParameterSyntax.self) {
            type = parameter.type
        } else {
            return false
        }
        // `let row: VStack = VStack { … }` leaves out the type of what the stack holds, and so does `VStack?`.
        return type.holdsAnOpaqueType || type.namesWithoutArguments.contains { name in
            types.contains(name) || isInTheScopeOfAGenericParameter(named: name)
        }
    }

    private func isInTheScopeOfAGenericParameter(named name: String) -> Bool {
        var ancestor = parent
        while let current = ancestor {
            if let generic = current.asProtocol(WithGenericParametersSyntax.self),
               generic.genericParameterClause?.parameters.contains(where: { $0.name.text == name }) == true {
                return true
            }
            ancestor = current.parent
        }
        return false
    }
}

private extension FunctionDeclSyntax {
    /// SwiftUI's protocols whose `makeBody(configuration:)` is a result builder's.
    static let styles: Set = [
        "ButtonStyle", "ControlGroupStyle", "DatePickerStyle", "DisclosureGroupStyle", "FormStyle", "GaugeStyle",
        "GroupBoxStyle", "LabelStyle", "LabeledContentStyle", "MenuStyle", "NavigationSplitViewStyle",
        "PrimitiveButtonStyle", "ProgressViewStyle", "TextEditorStyle", "ToggleStyle",
    ]

    /// Whether a result builder makes this function's value, unless it has a `return`: it is marked `@…Builder`, or is
    /// the `body(content:)` of a `ViewModifier` or the `makeBody(configuration:)` of one of SwiftUI's styles, which
    /// their protocols make one. A project's own protocol may not, so the type around it has to name one of these.
    var isAResultBuilder: Bool {
        guard !attributes.containsResultBuilder else { return true }
        let labels = signature.parameterClause.parameters.map(\.firstName.text)
        switch (name.text, labels) {
        case ("body", ["content"]): return protocolsTheTypeAroundItNames.contains("ViewModifier")
        case ("makeBody", ["configuration"]): return !protocolsTheTypeAroundItNames.isDisjoint(with: Self.styles)
        default: return false
        }
    }
}

private extension PatternBindingSyntax {
    /// Whether a result builder makes this property's value, unless it has a `return`: it is marked `@…Builder`, or is
    /// the `body` of a `View` or the `previews` of a `PreviewProvider`, which their protocols make one. A `body` is
    /// taken for a `View`'s, unless its type is a widget's.
    var isAResultBuilder: Bool {
        if parent?.parent?.as(VariableDeclSyntax.self)?.attributes.containsResultBuilder == true { return true }
        switch pattern.as(IdentifierPatternSyntax.self)?.identifier.text {
        case "body": return typeAnnotation?.type.namesWithoutArguments.contains("WidgetConfiguration") != true
        case "previews": return protocolsTheTypeAroundItNames.contains("PreviewProvider")
        default: return false
        }
    }
}

private extension SyntaxProtocol {
    /// The names after the colon of the type or extension this is a member of, `SwiftUI.` and the like left out.
    var protocolsTheTypeAroundItNames: Set<String> {
        let group = parent?.ancestorOrSelf { $0.asProtocol(DeclGroupSyntax.self) }
        return Set(group?.inheritanceClause?.inheritedTypes.flatMap(\.type.namesWithoutArguments) ?? [])
    }
}

extension TypeSyntax {
    /// Whether the type is `some …`.
    var isOpaque: Bool {
        self.as(SomeOrAnyTypeSyntax.self)?.someOrAnySpecifier.tokenKind == .keyword(.some)
    }

    /// The names of the types this is made of that are written with no generic arguments, or with `_` for one, each
    /// without the module or type it is in: `VStack` in `SwiftUI.VStack?`.
    var namesWithoutArguments: [String] {
        let node = Syntax(self)
        if let member = node.as(MemberTypeSyntax.self) {
            return member.genericArgumentClause.leavesOneOut ? [member.name.text] : []
        }
        if let named = node.as(IdentifierTypeSyntax.self), named.genericArgumentClause.leavesOneOut {
            return [named.name.text]
        }
        return node.children(viewMode: .sourceAccurate).flatMap(\.typeNamesWithoutArguments)
    }

    /// Whether the type is `some …` or holds one, as `(some View)?` does.
    var holdsAnOpaqueType: Bool {
        tokens(viewMode: .sourceAccurate).contains { $0.tokenKind == .keyword(.some) }
    }
}

extension AttributeListSyntax {
    /// Whether one of the attributes is a result builder, by a name that ends in `Builder`, as `@ViewBuilder` does.
    var containsResultBuilder: Bool {
        contains { element in
            element.as(AttributeSyntax.self)?.attributeName.trimmedDescription.hasSuffix("Builder") == true
        }
    }
}

private extension Syntax {
    /// `TypeSyntax.namesWithoutArguments` of the types in this.
    var typeNamesWithoutArguments: [String] {
        self.as(TypeSyntax.self)?.namesWithoutArguments
            ?? children(viewMode: .sourceAccurate).flatMap(\.typeNamesWithoutArguments)
    }
}

private extension GenericArgumentClauseSyntax? {
    /// Whether there are no generic arguments, or one is `_`.
    var leavesOneOut: Bool {
        self?.tokens(viewMode: .sourceAccurate).contains { $0.tokenKind == .wildcard } ?? true
    }
}
