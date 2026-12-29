import SwiftSyntax

extension CodeBlockItemListSyntax {
    /// Whether the type of the value these statements give can depend on a type declared among them: a `struct` or the
    /// like, or the hidden type of a function or a variable declared as `some …`. Each copy of the statements declares
    /// a type of its own, so in a body of a `some` type the branches of a switch then give different types.
    ///
    /// It follows the names: those of the declarations, of the variables made from them, and so on, to the value
    /// (`TypeSourceFinder`). A variable whose type is written has that type, whatever it is made from.
    var givesATypeDeclaredInIt: Bool {
        let finder = LocalNameFinder(in: self)
        guard !finder.typed.isEmpty || !finder.namespaces.isEmpty else { return false }
        let declared = finder.declared
        var names = finder.typed
        let isLocal = { (use: TypeSourceFinder.Use) in
            names.contains(use.name) || !use.isOnlyForAMember && finder.namespaces[use.name] != nil
        }
        let others = finder.others.map { ($0.names, $0.typeSources(with: declared)) }
            + finder.namespaces.map { ([$0], TypeSourceFinder.everyName(in: $1)) }
        var count = -1
        while count != names.count {
            count = names.count
            for (declaredNames, sources) in others where sources.contains(where: isLocal) {
                names.formUnion(declaredNames)
            }
        }
        let values = finder.returned.isEmpty ? last.map { [Syntax($0)] } ?? [] : finder.returned.map { Syntax($0) }
        return values.contains { TypeSourceFinder.uses(in: $0, with: declared).contains(where: isLocal) }
    }

    /// Whether the value these statements help to give may have to be of another value's type too: `body`, which holds
    /// them, returns more than one, or they're in a part of a ternary, an array, or an `if` or `switch`, or in a
    /// statement that isn't the one that gives the value, such as `let row = Stack { … }`.
    func mayShareItsType(in body: CodeBlockItemListSyntax) -> Bool {
        let returned = LocalNameFinder(in: body).returned
        guard returned.count <= 1 else { return true }
        var ancestor = parent
        while let node = ancestor, node.id != body.id {
            if node.is(SequenceExprSyntax.self) || node.is(ArrayElementListSyntax.self)
                || node.is(DictionaryElementListSyntax.self) || node.is(IfExprSyntax.self)
                || node.is(SwitchExprSyntax.self) {
                return true
            }
            if let item = node.as(CodeBlockItemSyntax.self), item.parent?.id == body.id {
                return returned.isEmpty ? item.id != body.last?.id : !item.item.is(ReturnStmtSyntax.self)
            }
            ancestor = node.parent
        }
        return false
    }

    /// Whether a variable of a `some` type with a getter is declared among these statements, outside their closures and
    /// functions. The compiler can't work out its type in a closure.
    var declaresAnOpaqueGetter: Bool {
        LocalNameFinder(in: self).hasAnOpaqueGetter
    }
}
