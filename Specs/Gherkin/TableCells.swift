import Foundation

/// The cells of a table row, as Gherkin writes them: between `|`s, trimmed, with `\|`, `\\` and `\n` unescaped.
enum TableCells {
    /// The cells of `text`, a trimmed line that starts with `|`, on `line` of `uri`.
    static func parse(_ text: String, line: Int, uri: String) throws -> [String] {
        var cells: [String] = []
        var cell = ""
        var characters = text.dropFirst().makeIterator()
        while let character = characters.next() {
            switch character {
            case "|":
                cells.append(cell.trimmingCharacters(in: .whitespaces))
                cell = ""

            case "\\":
                cell += unescaped(characters.next())

            default:
                cell.append(character)
            }
        }
        guard cell.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw GherkinError(uri: uri, line: line, message: "A table row must end with |.")
        }
        return cells
    }

    /// What a backslash and `next`, the character after it, stand for. A backslash before anything else is kept.
    private static func unescaped(_ next: Character?) -> String {
        switch next {
        case "|": "|"
        case "\\": "\\"
        case "n": "\n"
        case let other?: "\\" + String(other)
        case nil: "\\"
        }
    }
}
