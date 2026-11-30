/// The project's folder as a recorded session had it and as this run has it, when they differ: a results file from
/// another Mac or a CI runner, or from before the project moved. A configuration names paths into the project by their
/// absolute path, as an `executable` that is a script in it, and those are the same files wherever the project is, so
/// a resume, a reuse or a merge compares them as moved with it. The project's files themselves are recorded relative
/// to it, and compared by their SHA-256 anyway; a path outside the project isn't moved, so a toolchain installed
/// elsewhere still differs.
struct ProjectMove: Equatable {
    let from: String
    let to: String

    /// Nil when the folders are the same, or either is unknown.
    init?(from recorded: String, to current: String) {
        let source = Self.withoutTrailingSlash(recorded)
        let destination = Self.withoutTrailingSlash(current)
        guard !source.isEmpty, !destination.isEmpty, source != destination else { return nil }
        from = source
        to = destination
    }

    /// `text` with every path into `from` made a path into `to`: `from` itself, and wherever it is followed by
    /// anything that can't continue a folder's name, as `/`, or `_` in the copy's `<project>_mutated.noindex`, so
    /// that `/code/App` doesn't move `/code/Apps`. It may be anywhere in the text, as in `--package-path=/code/App`.
    func applied(to text: String) -> String {
        var result = ""
        var rest = Substring(text)
        while let found = rest.range(of: from) {
            let next = rest[found.upperBound...].first
            result += rest[..<found.lowerBound]
            result += next.map(Self.continuesAName) == true ? from : to
            rest = rest[found.upperBound...]
        }
        return result + rest
    }

    /// A JSON value, from `JSONSerialization`, with every string's paths moved; anything else as it is.
    func applied(to value: Any) -> Any {
        switch value {
        case let text as String:
            return applied(to: text)

        case let array as [Any]:
            return array.map { applied(to: $0) }

        case let object as [String: Any]:
            return object.mapValues { applied(to: $0) }

        default:
            return value
        }
    }

    /// "executable names the project's folder, which was /Users/a/App and is /Users/b/App now: it is compared as moved
    /// with it.": what a resume says when only the move made `keys` the same.
    func notice(keys: [String]) -> String {
        let one = keys.count == 1
        let named = keys.count == 1 ? keys[0] : keys.dropLast().joined(separator: ", ") + " and " + keys[keys.count - 1]
        return "\(named) name\(one ? "s" : "") the project's folder, which was \(from) and is \(to) now: "
            + "\(one ? "it is" : "they are") compared as moved with it."
    }

    private static func continuesAName(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }

    private static func withoutTrailingSlash(_ path: String) -> String {
        path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }
}
