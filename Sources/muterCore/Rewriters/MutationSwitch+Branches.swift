import SwiftSyntax

extension MutationSwitch {
    /// The statements of each mutant's branch: its copy of `original`, without the copy's `#sourceLocation`
    /// directives.
    ///
    /// Each mutant's branch holds a copy of the list and the original's branch holds the list, so the compiler
    /// read each of the list's directives once per branch. It takes a directive that opens a location again, but
    /// not a `#sourceLocation()` that closes one when none is open: after the first branch closed it, every later
    /// branch failed to compile, the original's among them, which fails the build every mutant shares. Without
    /// the copies' directives the compiler reads the list's directives once, in the original's branch, which
    /// starts in the location the original does. Code after a dropped directive in a mutant's branch takes the
    /// location in effect where the switch starts, so `#fileID` or `#line` there can differ from the original's.
    static func branches(
        switchingOn schemata: MutationSchemata,
        of original: CodeBlockItemListSyntax
    ) -> [CodeBlockItemListSyntax] {
        let copies = schemata.map(\.syntaxMutation)
        let tokens = original.tokens(viewMode: .sourceAccurate)
        guard tokens.contains(where: { $0.tokenKind == .poundSourceLocation }) else {
            return copies
        }
        return copies.map { SourceLocationRemover().rewrite($0).cast(CodeBlockItemListSyntax.self) }
    }
}
