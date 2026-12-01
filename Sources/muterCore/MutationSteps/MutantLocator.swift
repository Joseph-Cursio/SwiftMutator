import Foundation
import SwiftParser
import SwiftSyntax

/// Where the compiler's errors are in a rewritten file, which `MutationSwitch` and `MuterRewriter` wrote.
struct MutantLocator {
    enum Place: Equatable {
        /// In a mutant's branch, which holds no other switch: nested switches are all in final `else`s.
        case branch(String, chain: [String])
        /// In the condition of a switch's branch, which SwiftMutator wrote.
        case condition
        /// On a chain's `if` or `else`, or in its final `else`: not one branch's.
        case wholeSwitch(chain: [String])
        /// On the code `MutationSwitch.inClosures` wrote around the copies of a list, which a guard switches, or in
        /// the closure after it that holds the original list: the closures may be at fault, not any mutant. The
        /// guard's mutants.
        case inClosures([String])
        /// In the environment cache SwiftMutator appends to the file.
        case environmentCache
        /// In an `import`, which no mutant changes, and which SwiftMutator's own `import Foundation` is one of.
        case importDeclaration
        /// In no switch.
        case outside
    }

    private let tree: SourceFileSyntax
    private let converter: SourceLocationConverter
    private let cacheName: String

    init(rewritten code: String, filePath: String) {
        tree = Parser.parse(source: code)
        converter = SourceLocationConverter(fileName: filePath, tree: tree)
        cacheName = MuterRewriter.environmentCacheName(forFileAt: filePath)
    }

    /// Who `error` is blamed on, and how widely: nil for an error in the code SwiftMutator wrote that every mutant
    /// shares, where it isn't any mutant's. That used to stop the run, and must still: taking the mutants out would
    /// make the file compile, and hide a bug that loses every mutant. nil too for an error in an `import`, which is the
    /// project's, however its next build goes. `removals` are the mutants that remove a statement.
    func mutantsAt(
        _ error: CompilerError,
        everyMutant: [String],
        afterFailedBuilds failedBuilds: Int,
        removals: Set<String> = []
    ) -> (blame: LeftOutMutant.Blame, ids: [String])? {
        let place = place(line: error.line, column: error.column)
        let closely: (LeftOutMutant.Blame, [String])
        switch place {
        case .condition, .environmentCache, .importDeclaration:
            return nil

        case let .branch(id, chain):
            // The compiler reports this on the first branch of a differing type, whichever mutants are at fault.
            closely = error.message.contains("branches have mismatching types") ? (.itsSwitch, chain) : (.itself, [id])

        case let .wholeSwitch(chain), let .inClosures(chain):
            closely = (.itsSwitch, chain)

        case .outside:
            closely = removalsAround(error, removals: removals) ?? around(error, everyMutant: everyMutant)
        }
        switch (failedBuilds - 1) / CompileRecovery.buildsPerWidening {
        case 0: return closely
        case 1: return around(error, everyMutant: everyMutant)
        default: return (.itsFile, everyMutant)
        }
    }

    /// The mutants around `error` that remove a statement, if any. A missing `return`, a `guard` that falls through and
    /// a use before initialization come of a statement that is gone, and are reported on code around it, so these are
    /// the ones to take out first: every other mutant around them may be innocent. If the error stays, they are gone,
    /// and the next build's blame is the others'.
    private func removalsAround(_ error: CompilerError, removals: Set<String>) -> (LeftOutMutant.Blame, [String])? {
        let around = mutantsInEnclosingBody(line: error.line, column: error.column).filter(removals.contains)
        guard !around.isEmpty else { return nil }
        return (around.count == 1 ? .itself : .itsEnclosingCode, around)
    }

    private func around(_ error: CompilerError, everyMutant: [String]) -> (LeftOutMutant.Blame, [String]) {
        let around = mutantsInEnclosingBody(line: error.line, column: error.column)
        return around.isEmpty ? (.itsFile, everyMutant) : (.itsEnclosingCode, around)
    }

    /// Whether `error` says that a result builder can't take an `if`, as one without `buildEither` can't take one with
    /// an `else`, which every switch has (#206).
    static func saysABuilderCantTakeASwitch(_ error: CompilerError) -> Bool {
        error.message.contains("control flow statement cannot be used with result builder")
    }

    /// A mutant of the switch on whose `if` `error` says a result builder can't take it, when the switch is all of a
    /// closure's statements, and they can go in a closure called on the spot instead
    /// (`CodeBlockItemListSyntax.canBeSwitchedInAClosure`); nil otherwise. A switch in such a closure already holds
    /// `return`s, so it is never one.
    func switchABuilderCantTake(_ error: CompilerError) -> String? {
        guard Self.saysABuilderCantTakeASwitch(error),
              let token = token(line: error.line, column: error.column), token.tokenKind == .keyword(.if),
              var head = token.parent?.as(IfExprSyntax.self), let id = mutantID(of: head)
        else { return nil }
        while let previous = head.parent?.as(IfExprSyntax.self), previous.elseBody?.id == head.id {
            head = previous
        }
        var statement = Syntax(head)
        if let expressionStatement = statement.parent?.as(ExpressionStmtSyntax.self) {
            statement = Syntax(expressionStatement)
        }
        guard let list = statement.parent?.as(CodeBlockItemSyntax.self)?.parent?.as(CodeBlockItemListSyntax.self),
              list.count == 1, let closure = list.parent?.as(ClosureExprSyntax.self)
        else { return nil }
        // The final `else` holds the closure's statements as they were.
        var last = head
        while case let .ifExpr(next)? = last.elseBody {
            last = next
        }
        guard case let .codeBlock(original)? = last.elseBody,
              original.statements.canBeSwitchedInAClosure(of: closure)
        else { return nil }
        return id
    }

    func place(line: Int, column: Int) -> Place {
        guard let token = token(line: line, column: column) else { return .outside }
        var node = Syntax(token)
        // The nearest final `else`, or code after a guard, around the token.
        var around: Place?
        while let parent = node.parent {
            defer { node = parent }
            if parent.as(EnumDeclSyntax.self)?.name.text == cacheName { return .environmentCache }
            if parent.is(ImportDeclSyntax.self) { return .importDeclaration }
            if let guardIf = parent.as(IfExprSyntax.self), let guarded = guardedMutants(of: guardIf) {
                return .inClosures(guarded)
            }
            around = around ?? guardedMutants(before: node, in: parent).map(Place.inClosures)
            guard let link = parent.as(IfExprSyntax.self), let id = mutantID(of: link) else { continue }
            if node.id == link.conditions.id { return .condition }
            if node.id == link.body.id { return .branch(id, chain: chain(around: link)) }
            if node.id == link.elseBody?.id {
                around = around ?? .wholeSwitch(chain: chain(around: link))
                continue
            }
            // The `if` or `else` of a link in a guard's closure is the guard's.
            return guardAround(Syntax(link)).map(Place.inClosures) ?? .wholeSwitch(chain: chain(around: link))
        }
        return around ?? .outside
    }

    /// Of `errors`, those that the closures `MutationSwitch.inClosures` wrote may be at fault for, not a mutant, each
    /// with the IDs of mutants whose lists are to be switched in a chain instead, one a list
    /// (`SchemataMutationMapping.switchInAChain(theListOf:)`). A list is switched in a chain for an error:
    /// - on the code written around its copies, or in the closure that holds its original code, nested switches
    ///   there included: an error the closures cause comes of the list's own code, which that closure holds;
    /// - around a function or getter that holds guards, as a missing `return` or an opaque type that doesn't match,
    ///   which switches each of its lists in a chain.
    ///
    /// Every other error in such a list, in its copies too, goes with it, and waits for the next build: the closures'
    /// error is in every copy as well, where it is no mutant's. An error in a copy of a list that stays in closures is
    /// its mutant's, which is taken out.
    func listsToSwitchInAChain(for errors: [CompilerError]) -> [CompilerError: [String]] {
        var lists: [CompilerError: [String]] = [:]
        for error in errors {
            guard let token = token(line: error.line, column: error.column) else { continue }
            if let guarded = guardHoldingTheOriginal(of: token) {
                lists[error] = Array(guarded.prefix(1))
            } else if place(line: error.line, column: error.column) == .outside {
                let guards = guardsInEnclosingDeclaration(line: error.line, column: error.column)
                if !guards.isEmpty { lists[error] = guards }
            }
        }
        let chained = Set(lists.values.joined())
        guard !chained.isEmpty else { return lists }
        for error in errors where lists[error] == nil {
            guard let token = token(line: error.line, column: error.column) else { continue }
            if let id = listAround(token, amongThoseOf: chained) { lists[error] = [id] }
        }
        return lists
    }

    /// The mutants of the innermost guard whose written code, or whose closure of the original code, holds `token`;
    /// nil if `token` is in a mutant's copy first, which is that mutant's.
    private func guardHoldingTheOriginal(of token: TokenSyntax) -> [String]? {
        var node = Syntax(token)
        while let parent = node.parent {
            defer { node = parent }
            if let link = parent.as(IfExprSyntax.self), mutantID(of: link) != nil, node.id == link.body.id {
                return nil
            }
            if let guardIf = parent.as(IfExprSyntax.self), let guarded = guardedMutants(of: guardIf) {
                return guarded
            }
            if let guarded = guardedMutants(before: node, in: parent) {
                return guarded
            }
        }
        return nil
    }

    /// The first mutant of the guard, among `guards`, whose list holds `token`, in its copies or its original code.
    private func listAround(_ token: TokenSyntax, amongThoseOf guards: Set<String>) -> String? {
        var node = Syntax(token)
        while let parent = node.parent {
            defer { node = parent }
            guard let list = parent.as(CodeBlockItemListSyntax.self) else { continue }
            for item in list {
                let guardIf = item.item.as(IfExprSyntax.self)
                    ?? item.item.as(ExpressionStmtSyntax.self)?.expression.as(IfExprSyntax.self)
                if let first = guardIf.flatMap(guardedMutants(of:))?.first, guards.contains(first) {
                    return first
                }
            }
        }
        return nil
    }

    /// A mutant of each guard in the function, accessor or subscript around a place.
    private func guardsInEnclosingDeclaration(line: Int, column: Int) -> [String] {
        var ancestor = token(line: line, column: column)?.parent
        while let node = ancestor {
            if node.is(FunctionDeclSyntax.self) || node.is(AccessorDeclSyntax.self) || node.is(SubscriptDeclSyntax.self)
                || node.is(PatternBindingSyntax.self) {
                return node.tokens(viewMode: .sourceAccurate).compactMap { token in
                    guard token.tokenKind == .keyword(.if), let guardIf = token.parent?.as(IfExprSyntax.self) else {
                        return nil
                    }
                    return guardedMutants(of: guardIf)?.first
                }
            }
            ancestor = node.parent
        }
        return []
    }

    /// Every mutant in the nearest function, accessor, initializer, closure, initial value or parameter around a
    /// place that has any. A missing `return`, a `guard` that falls through, a use before initialization and opaque
    /// types that don't match are all reported on code around the switch at fault.
    func mutantsInEnclosingBody(line: Int, column: Int) -> [String] {
        var ancestor = token(line: line, column: column)?.parent
        while let node = ancestor {
            if node.is(ClosureExprSyntax.self) || node.is(FunctionDeclSyntax.self)
                || node.is(InitializerDeclSyntax.self) || node.is(AccessorDeclSyntax.self)
                || node.is(PatternBindingSyntax.self) || node.is(SubscriptDeclSyntax.self)
                || node.is(FunctionParameterSyntax.self) || node.is(EnumCaseParameterSyntax.self) {
                let mutants = node.tokens(viewMode: .sourceAccurate).compactMap { token -> String? in
                    guard token.tokenKind == .keyword(.if), let link = token.parent?.as(IfExprSyntax.self) else {
                        return nil
                    }
                    return mutantID(of: link)
                }
                if !mutants.isEmpty { return mutants }
            }
            ancestor = node.parent
        }
        return []
    }

    /// The compiler counts columns in UTF-8 bytes, as this does, and in its default style its line breaks are this
    /// one's. With `-diagnostic-style=llvm` it doesn't count a lone carriage return as one, so an error after one in a
    /// file is looked for too early, where it can blame other mutants: they are still build errors, and said to be.
    private func token(line: Int, column: Int) -> TokenSyntax? {
        tree.token(at: converter.position(ofLine: line, column: column))
    }

    /// `<cache>.environment["<id>"] != nil`, the first of the two conditions `MutationSwitch` writes; nil for a
    /// project's own `if`.
    private func mutantID(of link: IfExprSyntax) -> String? {
        guard link.conditions.count == 2,
              case let .expression(condition)? = link.conditions.first?.condition,
              let lookup = condition.as(SequenceExprSyntax.self)?.elements.first
        else { return nil }
        return mutantID(lookedUpBy: lookup)
    }

    /// The mutant `<cache>.environment["<id>"]` looks up.
    private func mutantID(lookedUpBy expression: ExprSyntax) -> String? {
        guard let call = expression.as(SubscriptCallExprSyntax.self),
              let member = call.calledExpression.as(MemberAccessExprSyntax.self),
              member.declName.baseName.text == "environment",
              member.base?.as(DeclReferenceExprSyntax.self)?.baseName.text == cacheName,
              let literal = call.arguments.first?.expression.as(StringLiteralExprSyntax.self)
        else { return nil }
        return literal.segments.first?.as(StringSegmentSyntax.self)?.content.text
    }

    /// The mutants a guard that `MutationSwitch.inClosures` wrote switches, by its one condition, `<cache>.mutantsOn0`,
    /// and the mutants' own `if`s in its closure; nil for any other `if`.
    private func guardedMutants(of guardIf: IfExprSyntax) -> [String]? {
        guard guardIf.conditions.count == 1, guardIf.elseBody == nil,
              case let .expression(condition)? = guardIf.conditions.first?.condition,
              let member = condition.as(MemberAccessExprSyntax.self),
              member.base?.as(DeclReferenceExprSyntax.self)?.baseName.text == cacheName,
              member.declName.baseName.text.hasPrefix(MutationSwitch.guardNamePrefix)
        else { return nil }
        return guardIf.body.tokens(viewMode: .sourceAccurate).compactMap { token in
            guard token.tokenKind == .keyword(.if), let link = token.parent?.as(IfExprSyntax.self) else { return nil }
            return mutantID(of: link)
        }
    }

    /// The mutants of the last guard before `node`, when it is an item of the list `parent`: it is in the closure that
    /// holds the list's original code.
    private func guardedMutants(before node: Syntax, in parent: Syntax) -> [String]? {
        guard let list = parent.as(CodeBlockItemListSyntax.self), node.is(CodeBlockItemSyntax.self) else { return nil }
        return list.prefix { $0.id != node.id }.reversed().lazy.compactMap { previous -> [String]? in
            let guardIf = previous.item.as(IfExprSyntax.self)
                ?? previous.item.as(ExpressionStmtSyntax.self)?.expression.as(IfExprSyntax.self)
            return guardIf.flatMap(guardedMutants(of:))
        }.first
    }

    /// The mutants of the guard whose closures hold `node`, if any.
    private func guardAround(_ node: Syntax) -> [String]? {
        var ancestor = node.parent
        while let current = ancestor {
            if let guardIf = current.as(IfExprSyntax.self), let guarded = guardedMutants(of: guardIf) {
                return guarded
            }
            ancestor = current.parent
        }
        return nil
    }

    /// The mutants of the chain of `else if`s that `link` is one of.
    private func chain(around link: IfExprSyntax) -> [String] {
        var head = link
        while let previous = head.parent?.as(IfExprSyntax.self), previous.elseBody?.id == head.id {
            head = previous
        }
        return sequence(first: head) { $0.elseBody?.as(IfExprSyntax.self) }.compactMap(mutantID)
    }
}
