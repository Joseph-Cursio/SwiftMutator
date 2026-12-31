import SwiftSyntax

/// A comment that tells SwiftMutator what to leave out: `muter:` and a word, first in a comment of any kind, as
/// `// muter:disable` or `/* muter:enable */`. A comment that only mentions one, as `// see muter:disable`, isn't one.
/// Operators' names after the word, as in `// muter:disable SwapTernary, RemoveSideEffects: a log`, make it about their
/// mutants alone. The names end at a colon, or at the first word that isn't one, and the rest is a reason.
struct MuterDirective {
    enum Word: String {
        /// Leaves out what follows, until a `muter:enable` or the end of the file.
        case disable = "muter:disable"
        case enable = "muter:enable"
        /// Leaves out the line after the comment's.
        case disableNextLine = "muter:disable-next-line"
        /// Leaves out the declaration the comment is above or beside: a function, type, extension, property and the
        /// like.
        case disableDeclaration = "muter:disable-declaration"
    }

    /// A word that ends a directive's names and is no operator's, though it is close to one's.
    struct Misspelling {
        /// The most letters an operator's name can be off by, in any case. The names have 11 letters or more, so a
        /// word that starts a reason isn't taken for one.
        private static let mostEdits = 2

        let written: String
        let closest: MutationOperator.Id

        /// Nil if `word` is close to no operator's name.
        init?(_ word: String) {
            let lowercased = word.lowercased()
            let near = MutationOperator.Id.allCases.first { id in
                let name = id.rawValue.lowercased()
                return abs(name.count - lowercased.count) <= Self.mostEdits
                    && UnknownConfigurationKey.editDistance(lowercased, name) <= Self.mostEdits
            }
            guard let near else { return nil }
            written = word
            closest = near
        }
    }

    let word: Word
    /// The operators it names, or every one if it names none.
    let operators: Set<MutationOperator.Id>
    let misspelling: Misspelling?

    /// The directive `piece` is, if it's a comment that starts with one's word alone.
    init?(_ piece: TriviaPiece) {
        let text: Substring
        switch piece {
        case let .lineComment(comment):
            text = comment.dropFirst(2)

        case let .docLineComment(comment):
            text = comment.dropFirst(3)

        case let .blockComment(comment):
            text = comment.dropFirst(2).dropLast(2)

        case let .docBlockComment(comment):
            text = comment.dropFirst(3).dropLast(2)

        default:
            return nil
        }
        let body = text.drop(while: \.isWhitespace)
        let first = body.prefix { !$0.isWhitespace }
        guard let directiveWord = Word(rawValue: String(first)) else { return nil }

        var named: Set<MutationOperator.Id> = []
        var unknown: Misspelling?
        for item in body.dropFirst(first.count).split(whereSeparator: { $0.isWhitespace || $0 == "," }) {
            let name = String(item.prefix { $0 != ":" })
            guard let id = MutationOperator.Id(rawValue: name) else {
                unknown = Misspelling(name)
                break
            }
            named.insert(id)
            // A colon after it ends the names.
            if name.count < item.count { break }
        }
        word = directiveWord
        operators = named.isEmpty ? Set(MutationOperator.Id.allCases) : named
        misspelling = unknown
    }
}
