import SwiftParser
import SwiftSyntax

extension MutationSwitch {
    /// The signature each closure of a list's dispatch takes (`MutationSwitch.inClosures`), written as the closure
    /// writes it: `() throws -> Int`.
    struct ClosureSignature: Equatable {
        /// `throws` or `throws(E)`, or empty.
        let throwsClause: String
        let resultType: String

        var text: String {
            "()" + (throwsClause.isEmpty ? "" : " " + throwsClause) + " -> " + resultType
        }

        /// Whether a call of the closure needs `try`.
        var `throws`: Bool { !throwsClause.isEmpty }
    }

    /// How many mutants one guard of `inClosures` switches. Each mutant's `if` in the dispatching closure costs its
    /// frame the stack for its lookup and its call's result, about 250 bytes at `-Onone`, which a recursion with a
    /// mutant on pays at every level; each guard costs the function a little.
    static let mutantsPerGuard = 16

    /// Switches each mutant of `mutationSchemata` on in place of `list`, whose nested lists' switches `original` holds,
    /// with each mutant's copy of the list, and the original list, in a closure of its own, called on the spot:
    ///
    ///     if <cache>.mutantsOn0 { return try { () throws -> Int in
    ///         if <cache>.environment["a"] != nil, <cache>.ran { return try { () throws -> Int in <copy a> }() }
    ///         else if <cache>.environment["b"] != nil, <cache>.ran { return try { () throws -> Int in <copy b> }() }
    ///         else { Swift.fatalError() } }() }; return try { () throws -> Int in <original> }()
    ///
    /// all on the line the list starts on, but for the copies' and the original's own lines. In `apply`'s chain every
    /// copy's locals get slots in the function's one stack frame at `-Onone`, so a recursive function with many
    /// mutants overflowed its thread's stack in the baseline (#291). Here only the closure that runs takes its frame:
    /// the original's, or with a mutant on, the dispatching closure's and the copy's. The function's own frame holds
    /// the guards and the calls alone, so a level of a recursion costs about what the original did.
    ///
    /// Each mutant keeps its `if` with its two conditions, which `MutantLocator` and the activation marker read. The
    /// guard reads a `Bool` of the environment cache, `guardName(n)` for the list's `n`th guard, that says whether any
    /// of its mutants is on (`MuterRewriter.visit(_: SourceFileSyntax)`). Worked out once, it costs the function no
    /// stack for the lookups, and with no mutant on a call reads it alone rather than every mutant's variable.
    /// Gives the code and each guard's mutants; nil where the closures can't stand
    /// (`CodeBlockItemListSyntax.closureDispatchSignature`), or the code written doesn't parse as written, and the list
    /// keeps the chain.
    static func inClosures(
        mutationSchemata: MutationSchemata,
        of list: CodeBlockItemListSyntax,
        with original: CodeBlockItemListSyntax,
        readingEnvironmentFrom cache: String,
        guardName: (Int) -> String
    ) -> (code: CodeBlockItemListSyntax, guards: [[String]])? {
        guard !mutationSchemata.isEmpty, let signature = list.closureDispatchSignature else { return nil }
        let firstLineStart = { startOfTheFirstLine(of: list) }
        let copies = Array(zip(mutationSchemata, branches(switchingOn: mutationSchemata, of: original)))
        let call = (signature.throws ? "try " : "") + "{ " + signature.text + " in"

        var text = original.leadingTrivia.description
        var guards: [[String]] = []
        for start in stride(from: 0, to: copies.count, by: mutantsPerGuard) {
            let group = copies[start ..< min(start + mutantsPerGuard, copies.count)]
            text += (start == 0 ? "" : "; ") + "if \(cache).\(guardName(guards.count)) { return \(call) "
            guards.append(group.map(\.0.id))
            for (index, (schema, copy)) in group.enumerated() {
                let brace = closingBrace(of: copy, indentedLike: original, onALineStartingWith: firstLineStart())
                text += (index == 0 ? "" : " else ") + "if \(isOn(schema.id, cache)), \(cache).ran { return \(call)"
                    + afterIn(copy) + brace.description + "() }"
            }
            // Qualified, as a member of the type could be called `fatalError`.
            text += " else { Swift.fatalError() } }() }"
        }
        let brace = closingBrace(of: original, indentedLike: original, onALineStartingWith: firstLineStart())
        text += "; return \(call)" + afterIn(original) + brace.description + "()"

        let parsed = Parser.parse(source: text).statements
        guard !parsed.hasError, parsed.description == text else { return nil }
        return (parsed, guards)
    }

    /// `list`'s code after a closure's `in`. A list on the line of the `{` before it has no leading trivia, and its
    /// first token would touch `in`.
    private static func afterIn(_ list: CodeBlockItemListSyntax) -> String {
        (list.leadingTrivia.isEmpty ? " " : "") + list.description
    }

    private static func isOn(_ id: String, _ cache: String) -> String {
        "\(cache).environment[\"\(id)\"] != nil"
    }

    /// What the name of each guard's `Bool` in the environment cache starts with.
    static let guardNamePrefix = "mutantsOn"

    /// The name of a file's `n`th guard in its environment cache.
    static func guardName(_ number: Int) -> String {
        guardNamePrefix + String(number)
    }

    /// The `Bool` of the environment cache that a guard reads: whether any of `mutants` is on.
    static func guardDeclaration(_ number: Int, of mutants: [String]) -> String {
        let anyIsOn = mutants.map { "environment[\"\($0)\"] != nil" }.joined(separator: " || ")
        return "    @usableFromInline nonisolated static let \(guardName(number)): Bool = \(anyIsOn)\n"
    }
}
