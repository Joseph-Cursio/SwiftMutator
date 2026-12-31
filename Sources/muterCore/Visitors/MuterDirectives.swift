import SwiftSyntax

/// What a file's directives leave out, for each operator, worked out once from the whole file.
struct MuterDirectives {
    private struct Effect {
        let position: AbsolutePosition
        let disables: Bool
        let operators: Set<MutationOperator.Id>
    }

    /// Code left out for `operators` alone.
    private struct LeftOutCode {
        let range: Range<AbsolutePosition>
        let operators: Set<MutationOperator.Id>
    }

    /// Each `disable` and `enable`'s effect on what follows, in order. One beside code starts after that code.
    private let effects: [Effect]
    /// The code a `disable` beside it leaves out.
    private let disabledCode: [LeftOutCode]
    /// The code `disable-next-line` and `disable-declaration` leave out.
    private let ranges: [LeftOutCode]
    /// The words that look like misspelled operators' names, and where each one's comment starts.
    let misspellings: [(position: AbsolutePosition, word: MuterDirective.Misspelling)]

    init(in root: Syntax, converter: SourceLocationConverter) {
        var foundEffects: [Effect] = []
        var foundCode: [LeftOutCode] = []
        var foundRanges: [LeftOutCode] = []
        var foundMisspellings: [(position: AbsolutePosition, word: MuterDirective.Misspelling)] = []
        for token in root.tokens(viewMode: .sourceAccurate) {
            for (isLeading, trivia, start) in [
                (true, token.leadingTrivia, token.position),
                (false, token.trailingTrivia, token.endPositionBeforeTrailingTrivia),
            ] {
                let (disabled, enabled) = Self.switches(in: trivia)
                if !enabled.isEmpty {
                    foundEffects.append(Effect(position: start, disables: false, operators: enabled))
                }
                if !disabled.isEmpty {
                    foundEffects.append(Effect(position: start, disables: true, operators: disabled))
                    if !isLeading {
                        let node = Self.outermostNode(endingWith: token)
                        let code = node.positionAfterSkippingLeadingTrivia ..< start
                        foundCode.append(LeftOutCode(range: code, operators: disabled))
                    }
                }
                var position = start
                for piece in trivia {
                    let end = position.advanced(by: piece.sourceLength.utf8Length)
                    defer { position = end }
                    guard let directive = MuterDirective(piece) else { continue }
                    if let misspelling = directive.misspelling {
                        foundMisspellings.append((position, misspelling))
                    }
                    if directive.word == .disableNextLine {
                        let line = Self.line(after: end, converter: converter)
                        foundRanges.append(LeftOutCode(range: line, operators: directive.operators))
                    } else if directive.word == .disableDeclaration {
                        let first = isLeading ? token : Self.firstToken(onTheLineOf: token, converter: converter)
                        let node = Self.declaration(startingWith: first)
                        let code = node.positionAfterSkippingLeadingTrivia ..< node.endPositionBeforeTrailingTrivia
                        foundRanges.append(LeftOutCode(range: code, operators: directive.operators))
                    }
                }
            }
        }
        self.effects = foundEffects
        self.disabledCode = foundCode
        self.ranges = foundRanges
        self.misspellings = foundMisspellings
    }

    /// Whether `id`'s mutant of what starts at `position` is left out by a `disable`: one that is still on there, or
    /// one beside the code that holds it, whatever that code turns back on inside.
    func isSwitchedOff(at position: AbsolutePosition, for id: MutationOperator.Id) -> Bool {
        effects.last { $0.position <= position && $0.operators.contains(id) }?.disables == true
            || Self.leavesOut(position, for: id, in: disabledCode)
    }

    /// Whether `position` is in a line or declaration a directive leaves out for `id`.
    func isLeftOut(_ position: AbsolutePosition, for id: MutationOperator.Id) -> Bool {
        Self.leavesOut(position, for: id, in: ranges)
    }

    private static func leavesOut(
        _ position: AbsolutePosition,
        for id: MutationOperator.Id,
        in code: [LeftOutCode]
    ) -> Bool {
        code.contains { $0.range.contains(position) && $0.operators.contains(id) }
    }

    /// The operators the `disable`s and `enable`s in `trivia` turn off, and those they turn on: for each operator, the
    /// last one about it decides.
    private static func switches(
        in trivia: Trivia
    ) -> (disabled: Set<MutationOperator.Id>, enabled: Set<MutationOperator.Id>) {
        var disabled: Set<MutationOperator.Id> = []
        var enabled: Set<MutationOperator.Id> = []
        for directive in trivia.compactMap(MuterDirective.init) {
            switch directive.word {
            case .disable:
                disabled.formUnion(directive.operators)
                enabled.subtract(directive.operators)

            case .enable:
                enabled.formUnion(directive.operators)
                disabled.subtract(directive.operators)

            case .disableNextLine, .disableDeclaration:
                continue
            }
        }
        return (disabled, enabled)
    }

    /// The statement, member, case, element or argument that ends with `token`.
    private static func outermostNode(endingWith token: TokenSyntax) -> Syntax {
        var node = Syntax(token)
        while let parent = node.parent,
              !parent.isAListOfOthers || parent.endsItsStatement,
              parent.lastToken(viewMode: .sourceAccurate)?.id == token.id {
            node = parent
        }
        return node
    }

    /// The whole of the line after the one `position` is on, which is empty after the file's last line.
    private static func line(
        after position: AbsolutePosition,
        converter: SourceLocationConverter
    ) -> Range<AbsolutePosition> {
        let line = converter.location(for: position).line + 1
        let start = converter.position(ofLine: line, column: 1)
        let end = converter.position(ofLine: line + 1, column: 1)
        return start ..< max(start, end)
    }

    /// The first token of the line `token`'s code ends on. A line that goes on with a string literal from an earlier
    /// line, as a multi-line one's closing `"""` does, starts where the literal's first line does.
    private static func firstToken(onTheLineOf token: TokenSyntax, converter: SourceLocationConverter) -> TokenSyntax {
        func lineNumber(of position: AbsolutePosition) -> Int {
            converter.location(for: position).line
        }
        var line = lineNumber(of: token.endPositionBeforeTrailingTrivia)
        var first = token
        while true {
            while let previous = first.previousToken(viewMode: .sourceAccurate),
                  lineNumber(of: previous.positionAfterSkippingLeadingTrivia) == line {
                first = previous
            }
            guard let literal = first.ancestorOrSelf(mapping: { $0.as(StringLiteralExprSyntax.self) }),
                  let opening = literal.firstToken(viewMode: .sourceAccurate),
                  lineNumber(of: opening.positionAfterSkippingLeadingTrivia) < line
            else {
                return first
            }
            first = opening
            line = lineNumber(of: opening.positionAfterSkippingLeadingTrivia)
        }
    }

    /// The declaration `token` starts, past its attributes and modifiers, as a function's `func` keyword does. If it
    /// starts none, the statement, member, case, element or argument it starts.
    private static func declaration(startingWith token: TokenSyntax) -> Syntax {
        if let declaration = declaration(holding: token),
           token.position <= Self.endOfAttributesAndModifiers(of: declaration) {
            return Syntax(declaration)
        }
        var node = Syntax(token)
        while let parent = node.parent,
              !parent.isAListOfOthers,
              parent.firstToken(viewMode: .sourceAccurate)?.id == token.id {
            node = parent
        }
        return node
    }

    /// The innermost declaration that holds `token`. A `#if` among a declaration's attributes is one too, so the
    /// declaration whose attributes hold it is taken instead.
    private static func declaration(holding token: TokenSyntax) -> DeclSyntax? {
        var found = token.parent?.ancestorOrSelf { $0.as(DeclSyntax.self) }
        while let ifConfig = found?.as(IfConfigDeclSyntax.self), ifConfig.parent?.is(AttributeListSyntax.self) == true {
            found = ifConfig.parent?.ancestorOrSelf { $0.as(DeclSyntax.self) }
        }
        return found
    }

    /// Where a declaration's keyword starts: after its modifiers, or its attributes when it has none.
    private static func endOfAttributesAndModifiers(of declaration: DeclSyntax) -> AbsolutePosition {
        if let modifiers = declaration.asProtocol(WithModifiersSyntax.self)?.modifiers, !modifiers.isEmpty {
            return modifiers.endPosition
        }
        if let attributes = declaration.asProtocol(WithAttributesSyntax.self)?.attributes, !attributes.isEmpty {
            return attributes.endPosition
        }
        return declaration.position
    }
}

private extension Syntax {
    /// Whether this is a list, of statements, members, cases, elements or arguments, that holds others beside the one a
    /// comment is meant for. The terms of `a && b` are a list too, but of the parts of one expression.
    var isAListOfOthers: Bool {
        kind.isSyntaxCollection && kind != .exprList
    }

    /// Whether this list ends the one statement or expression that all of it is part of, so a comment after the last
    /// one covers the others with it: a `do`'s `catch` clauses, a call's further trailing closures, the parts of a key
    /// path or of a type, and a declaration's one binding. Of several bindings, each is an element of its own.
    var endsItsStatement: Bool {
        switch kind {
        case .catchClauseList, .multipleTrailingClosureElementList, .keyPathComponentList, .compositionTypeElementList:
            true

        case .patternBindingList:
            children(viewMode: .sourceAccurate).count == 1

        default:
            false
        }
    }
}
