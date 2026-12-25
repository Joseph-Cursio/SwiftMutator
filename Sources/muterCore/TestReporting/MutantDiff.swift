import Foundation

/// The line a mutant changes, as its original file holds it and as the mutant makes it (`MutantDiff.change`). The
/// JSON report holds it as `{line, before, after?}`.
struct SourceChange: Codable, Equatable {
    /// From 1.
    let line: Int
    let before: String
    /// nil for a removed statement that leaves nothing but spaces on its line.
    let after: String?

    /// "-12:     return a ? b : c" and "+12:     return a ? c : b"; a line removed whole has no `+` line.
    var lines: [String] {
        ["-\(line): \(before)"] + (after.map { ["+\(line): \($0)"] } ?? [])
    }
}

/// The lines that show what a mutant changes, which a run of one mutant (`--mutant`) prints.
enum MutantDiff {
    /// How many lines above its own a mutant's change is looked for: a mutant placed at the end of what it changes
    /// is on that code's last line.
    static let linesAbove = 5

    /// "-12:     return a ? b : c" and "+12:     return a ? c : b": `change`'s line before and after, which a run of
    /// one mutant prints. A removed statement's line has no `+` line if nothing but spaces is left of it. nil when
    /// `change` finds none.
    static func lines(
        original: String,
        snapshot: MutationOperator.Snapshot,
        mutationOperatorId: MutationOperator.Id,
        line: Int,
        column: Int
    ) -> [String]? {
        change(
            original: original,
            snapshot: snapshot,
            mutationOperatorId: mutationOperatorId,
            line: line,
            column: column
        )?.lines
    }

    /// The line of `original`, the original file's text, that holds the code the mutant changes, and that line as the
    /// mutant changes it: for a comparison's or a logical operator's swap, the operator at its place or, when it starts
    /// a line, below it (`operatorChange`), and for any other, as `nearestChange` finds it. `sourceLines` are
    /// `original`'s, for a caller that asks of many mutants in one file.
    static func change(
        original: String,
        snapshot: MutationOperator.Snapshot,
        mutationOperatorId: MutationOperator.Id,
        line: Int,
        column: Int,
        atItsPlaceOnly: Bool = false,
        sourceLines: SourceLines? = nil
    ) -> SourceChange? {
        if isAnOperatorSwap(snapshot, by: mutationOperatorId) {
            return operatorChange(
                in: sourceLines ?? SourceLines(original),
                snapshot: snapshot,
                mutationOperatorId: mutationOperatorId,
                line: line,
                column: column
            )
        }
        return nearestChange(
            original: original,
            snapshot: snapshot,
            mutationOperatorId: mutationOperatorId,
            line: line,
            column: column,
            atItsPlaceOnly: atItsPlaceOnly
        )
    }

    /// Whether the mutant swaps a comparison or logical operator, which it is placed before, ahead of any line break
    /// and comment between (`TokenAwareVisitor`): never after it, so the code on a line above isn't its own.
    static func isAnOperatorSwap(
        _ snapshot: MutationOperator.Snapshot,
        by mutationOperatorId: MutationOperator.Id
    ) -> Bool {
        SourceLines.keepsCommentsBeside(mutationOperatorId) && !isAConstant(snapshot, by: mutationOperatorId)
    }

    /// The line that holds the operator a swap changes, which keeps any comment beside it. nil when the operator isn't
    /// at the mutant's place, nor on a line below with only spaces and comments between, as in a file that isn't the
    /// one the mutant was found in.
    private static func operatorChange(
        in lines: SourceLines,
        snapshot: MutationOperator.Snapshot,
        mutationOperatorId: MutationOperator.Id,
        line: Int,
        column: Int
    ) -> SourceChange? {
        guard let placeLine = lines.line(line), column - 1 <= placeLine.utf8.count,
              let span = lines.span(of: snapshot.before, placedAt: line, utf8Column: column, by: mutationOperatorId),
              span.start.line == span.end.line,
              span.start.line > line || span.start.column == lines.utf16Column(ofUTF8Column: column, onLine: line),
              let text = lines.line(span.start.line)
        else { return nil }
        let operatorStart = text.utf16.index(text.startIndex, offsetBy: span.start.column - 1)
        let operatorEnd = text.utf16.index(text.startIndex, offsetBy: span.end.column - 1)
        return SourceChange(
            line: span.start.line,
            before: text,
            after: text.replacingCharacters(in: operatorStart..<operatorEnd, with: snapshot.after)
        )
    }

    /// The line of `original` that holds the mutant's `snapshot.before`, and that line as the mutant changes it. The
    /// change is the one that starts at the mutant's column, or else the only one on the nearest line, from the
    /// mutant's own up to `linesAbove` above it, unless `atItsPlaceOnly`: that line could be another, in a file that
    /// may have changed since. nil when there is no such change: a line that holds `before` more than once, or code
    /// that spans lines, which `before` gives on one line, or a file that isn't the one the mutant was found in.
    ///
    /// For an operator's swap (`isAnOperatorSwap`) that starts a line, this is the line of another operator above it,
    /// or nil, so no report shows it. But it is the line that triage labels and baselines hold for such a mutant, and
    /// are matched by, so it stays as it was (`ReportSources.matchedLine`).
    static func nearestChange(
        original: String,
        snapshot: MutationOperator.Snapshot,
        mutationOperatorId: MutationOperator.Id,
        line: Int,
        column: Int,
        atItsPlaceOnly: Bool = false
    ) -> SourceChange? {
        let needle = Array(snapshot.before.utf8)
        let fileLines = Array(original.utf8)
            .split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
            .map { $0.last == UInt8(ascii: "\r") ? Array($0.dropLast()) : Array($0) }
        guard !needle.isEmpty, line >= 1, line <= fileLines.count else { return nil }

        var found: (line: Int, offset: Int)?
        if occurrences(of: needle, in: fileLines[line - 1]).contains(column - 1) {
            found = (line, column - 1)
        } else if !atItsPlaceOnly, !isPlacedWhereItsChangeStarts(mutationOperatorId) {
            // A replaced Bool's or comparison's `false` is placed where it ends, on the line that holds it if it's on
            // one.
            let isOnItsOwnLine = isAConstant(snapshot, by: mutationOperatorId)
                || isALaterLinkOfATernaryChain(mutationOperatorId, at: column - 1, in: fileLines[line - 1])
            for number in stride(from: line, through: isOnItsOwnLine ? line : max(line - linesAbove, 1), by: -1) {
                let offsets = occurrences(of: needle, in: fileLines[number - 1])
                guard !offsets.isEmpty else { continue }
                guard offsets.count == 1 else { return nil }
                found = (number, offsets[0])
                break
            }
        }
        guard let found else { return nil }

        let text = fileLines[found.line - 1]
        let rest = text[(found.offset + needle.count)...]
        // `if(a)` becomes `if !((a))`, with a space the operator adds, as `if!(` doesn't parse; and `return(a < b)`
        // becomes `return true`, as a replaced Bool, comparison or return value is kept apart from a name or keyword
        // it would touch. A coalescing's fallback is kept apart only when it starts with a name too, as in
        // `return(a) ?? b`; one that would join an operator comes in the parentheses its `after` holds.
        let replaced = Array(replacement(snapshot, mutationOperatorId).utf8)
        let isKeptApart = isAConstant(snapshot, by: mutationOperatorId) || mutationOperatorId == .replaceReturnValue
        let touchesAName = text[..<found.offset].last.map(isPartOfAName) == true
        let isTouching = switch mutationOperatorId {
        case .negateConditional:
            text[..<found.offset].last.map { !Character(UnicodeScalar($0)).isWhitespace } == true

        case .replaceNilCoalescing:
            touchesAName && replaced.first.map(isPartOfAName) == true

        default:
            isKeptApart && touchesAName
        }
        let isTouchingAfter = isKeptApart && rest.first.map(isPartOfAName) == true
        let changed = Array(text[..<found.offset]) + (isTouching ? [UInt8(ascii: " ")] : []) + replaced
            + (isTouchingAfter ? [UInt8(ascii: " ")] : []) + Array(rest)
        let after = String(lossyUTF8: changed)
        return SourceChange(
            line: found.line,
            before: String(lossyUTF8: text),
            after: after.trimmingCharacters(in: .whitespaces).isEmpty ? nil : after
        )
    }

    /// "- a ? b : c" and "+ a ? c : b": the change as the mutant's snapshot gives it, on one line each, for when
    /// `lines` finds none. A removed statement has no `+` line.
    static func fallback(snapshot: MutationOperator.Snapshot, mutationOperatorId: MutationOperator.Id) -> [String] {
        let before = "- " + snapshot.before
        let after = replacement(snapshot, mutationOperatorId)
        return after.isEmpty ? [before] : [before, "+ " + after]
    }

    /// Whether the mutant replaces code with `true` or `false`, placed where that code starts for `true` and where it
    /// ends for `false`: a replaced Bool's, and a comparison's constant, whose `after` is a literal, where a swap's is
    /// an operator.
    static func isAConstant(_ snapshot: MutationOperator.Snapshot, by mutationOperatorId: MutationOperator.Id) -> Bool {
        isAConstant(after: snapshot.after, by: mutationOperatorId)
    }

    /// Whether a mutant of `mutationOperatorId` that puts `after` in place of its code replaces it with a constant
    /// (`isAConstant(_:by:)`).
    static func isAConstant(after: String, by mutationOperatorId: MutationOperator.Id) -> Bool {
        mutationOperatorId == .replaceBooleanValue || mutationOperatorId == .ror && ["true", "false"].contains(after)
    }

    /// Whether `byte` can be part of a name or a keyword, which a replaced value next to it would join.
    private static func isPartOfAName(_ byte: UInt8) -> Bool {
        let character = Character(UnicodeScalar(byte))
        return character.isLetter || character.isNumber || character == "_" || character == "$"
    }

    /// Whether an operator's mutants are placed at the start of what they change, so a copy on a line above is never
    /// their own: a condition or a return value over several lines isn't found at its place, as `before` gives it on
    /// one line.
    private static func isPlacedWhereItsChangeStarts(_ mutationOperatorId: MutationOperator.Id) -> Bool {
        [
            .negateConditional, .flipBooleanLiteral, .arithmeticOperator, .replaceReturnValue, .replaceNilCoalescing,
            .swapRange,
        ]
        .contains(mutationOperatorId)
    }

    /// Whether a swapped ternary is placed at a `?`, as only a later link of a chain is. A first link is placed where
    /// its whole expression ends, which a `?` can't follow. A later link's `?` is inside what it changes, so a copy on
    /// a line above is never its own.
    private static func isALaterLinkOfATernaryChain(
        _ mutationOperatorId: MutationOperator.Id,
        at offset: Int,
        in line: [UInt8]
    ) -> Bool {
        mutationOperatorId == .swapTernary && line.indices.contains(offset) && line[offset] == UInt8(ascii: "?")
    }

    /// What the mutant puts in place of `snapshot.before`: nothing for a removed statement, whose snapshot says
    /// "removed line".
    static func replacement(
        _ snapshot: MutationOperator.Snapshot,
        _ mutationOperatorId: MutationOperator.Id
    ) -> String {
        mutationOperatorId == .removeSideEffects ? "" : snapshot.after
    }

    /// Where each copy of `needle` starts in `line`, by its UTF-8 offset.
    private static func occurrences(of needle: [UInt8], in line: [UInt8]) -> [Int] {
        guard line.count >= needle.count else { return [] }
        return (0...(line.count - needle.count)).filter { start in
            line[start..<(start + needle.count)].elementsEqual(needle)
        }
    }
}
