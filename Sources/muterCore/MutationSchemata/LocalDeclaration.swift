import SwiftSyntax

/// Names that a list of statements declares, but for its types' and those of a `some` type.
struct LocalDeclaration {
    /// The standard library's types that are often written without their arguments, for a literal to give them.
    static let genericTypes: Set = ["Array", "Dictionary", "KeyValuePairs", "Set"]

    let names: Set<String>
    let type: TypeSyntax?
    let value: ExprSyntax?

    /// What the names' type can depend on: the type written, and the value when none is, or when the type leaves some
    /// of it out, as in `let row: VStack = VStack { … }` and `let rows: Set = [row]`.
    func typeSources(with declared: TypeSourceFinder.Declared) -> Set<TypeSourceFinder.Use> {
        let ofTheType = type.map { TypeSourceFinder.uses(in: $0, with: declared) } ?? []
        guard let value else { return ofTheType }
        let ofTheValue = TypeSourceFinder.uses(in: value, with: declared)
        if let type {
            let open = Set(type.namesWithoutArguments)
            guard !open.isDisjoint(with: Self.genericTypes) || ofTheValue.contains(where: { open.contains($0.name) })
            else { return ofTheType }
        }
        return ofTheType.union(ofTheValue)
    }
}
