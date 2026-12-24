import ArgumentParser
import Foundation

/// A mutant as a person names it: a place, `path:line[:column]`, then optionally its operator and its repeat, as
/// `MutantKey.description` prints a key. The path may be the end of the key's, down to the file name, as the progress
/// lines give it (`Bar.swift:12:9`), and the column may be left out, as the plain-text report does (`Bar.swift:12`).
/// What isn't given matches anything. An absolute path is whole, so it names that file alone.
struct MutantReference: Hashable, CustomStringConvertible {
    /// As given, without a leading `./`: relative to the mutated project's root, the end of such a path, or absolute.
    let path: String
    let line: Int
    let column: Int?
    let mutationOperatorId: MutationOperator.Id?
    /// Which of the mutants at one place with one operator, counting from 0 as a key does: ` (#3)` gives 2. Nil when
    /// none is given.
    let occurrence: Int?
    /// The paths this looks for in a key, each whole, once `relative(toFirstOf:)` has made an absolute
    /// path relative: `path`, and also that with the links in its folders resolved, when that differs. Empty when
    /// `path` may be the end of a key's.
    let wholePaths: [String]

    init(
        path: String,
        line: Int,
        column: Int? = nil,
        mutationOperatorId: MutationOperator.Id? = nil,
        occurrence: Int? = nil,
        wholePaths: [String] = []
    ) {
        self.path = path
        self.line = line
        self.column = column
        self.mutationOperatorId = mutationOperatorId
        self.occurrence = occurrence
        self.wholePaths = wholePaths
    }

    /// `path:line[:column]`, then ` Operator` and ` (#n)` when they were given: the text a key's description gives
    /// back exactly.
    var description: String {
        "\(path):\(line)"
            + (column.map { ":\($0)" } ?? "")
            + (mutationOperatorId.map { " \($0.rawValue)" } ?? "")
            + (occurrence.map { " (#\($0 + 1))" } ?? "")
    }

    /// The reference in `text`, read from its end, so that the path may hold spaces and colons. Around the text,
    /// spaces and line breaks are ignored.
    /// 1. A trailing ` (#n)`, with n 2 or more, is the repeat.
    /// 2. A last word of letters alone, after a space and a number, is the operator, which must be one SwiftMutator
    ///    has.
    /// 3. The last one or two `:` fields, whole numbers from 1, are the line and then the column.
    /// 4. The rest, which mustn't be empty, is the path, with any leading `./` dropped.
    static func parse(_ text: String) throws -> Self {
        var rest = Substring(text.trimmingCharacters(in: .whitespacesAndNewlines))

        let parsedOccurrence = try takingRepeat(from: &rest)

        var parsedOperator: MutationOperator.Id?
        if let space = rest.lastIndex(of: " "), trimmingTrailingSpaces(rest[..<space]).last?.isASCIIDigit == true {
            let word = rest[rest.index(after: space)...]
            if !word.isEmpty, word.allSatisfy({ ("a"..."z").contains($0) || ("A"..."Z").contains($0) }) {
                guard let id = MutationOperator.Id(rawValue: String(word)) else {
                    throw ValidationError("\(word) isn't an operator: give one of \(MutationOperator.Id.description).")
                }
                parsedOperator = id
                rest = trimmingTrailingSpaces(rest[..<space])
            }
        }

        var fields = rest.split(separator: ":", omittingEmptySubsequences: false)
        guard fields.count >= 2, let last = fields.popLast().flatMap(wholeNumber) else { throw usage }
        let parsedLine: Int
        var parsedColumn: Int?
        if fields.count >= 2, let lineBeforeColumn = fields.last.flatMap(wholeNumber) {
            fields.removeLast()
            parsedLine = lineBeforeColumn
            parsedColumn = last
        } else {
            parsedLine = last
        }
        guard parsedLine >= 1, parsedColumn.map({ $0 >= 1 }) ?? true else { throw usage }

        var filePath = Substring(fields.joined(separator: ":"))
        while filePath.hasPrefix("./") {
            filePath = filePath.dropFirst(2)
        }
        guard !filePath.isEmpty else { throw usage }

        return Self(
            path: String(filePath),
            line: parsedLine,
            column: parsedColumn,
            mutationOperatorId: parsedOperator,
            occurrence: parsedOccurrence
        )
    }

    /// The repeat a trailing ` (#n)` of `rest` gives, as an occurrence, counting from 0, which it takes off `rest`; nil
    /// when `rest` ends in none. n must be 2 or more.
    private static func takingRepeat(from rest: inout Substring) throws -> Int? {
        guard rest.hasSuffix(")"), let opening = rest.range(of: " (#", options: .backwards) else { return nil }
        let digits = rest[opening.upperBound ..< rest.index(before: rest.endIndex)]
        guard let repeatNumber = wholeNumber(digits) else { throw usage }
        guard repeatNumber >= 2 else {
            throw ValidationError("give a repeat as (#2) or above; the first mutant at a place has no (#n).")
        }
        rest = trimmingTrailingSpaces(rest[..<opening.lowerBound])
        return repeatNumber - 1
    }

    /// Whether `key` is this mutant, or one of the mutants this reference leaves open: its path and line match, and so
    /// do its column, operator and repeat where this reference gives them.
    func matches(_ key: MutantKey) -> Bool {
        matchesPath(key.path)
            && key.line == line
            && (column.map { $0 == key.column } ?? true)
            && (mutationOperatorId.map { $0 == key.mutationOperatorId } ?? true)
            && (occurrence.map { $0 == key.occurrence } ?? true)
    }

    /// Those of `items` this names, each by its `key`: every one it matches, but that one alone whose whole key it is,
    /// as reports and refusals print it. Otherwise the key of `Sources/A.swift` would also name the mutant at the same
    /// place in `Other/Sources/A.swift`, and one without a repeat every repeat, with no way to name the first alone.
    func named<Item>(among items: [Item], by key: (Item) -> MutantKey?) -> [Item] {
        let matching = items.filter { key($0).map(matches) ?? false }
        let whole = matching.filter { key($0).map(isWhole) ?? false }
        return whole.isEmpty ? matching : whole
    }

    /// Whether this is all of `key`, which has no repeat when it is the first at its place.
    private func isWhole(_ key: MutantKey) -> Bool {
        (key.path == path || wholePaths.contains(key.path))
            && line == key.line
            && column == key.column
            && mutationOperatorId == key.mutationOperatorId
            && (occurrence ?? 0) == key.occurrence
    }

    /// Whether `keyPath`, a key's path, is this reference's or ends with it after a `/`: `Bar.swift` names
    /// `Sources/Foo/Bar.swift`, and `ar.swift` doesn't. An absolute path names only its file.
    func matchesPath(_ keyPath: String) -> Bool {
        wholePaths.isEmpty
            ? keyPath == path || keyPath.hasSuffix("/" + path)
            : wholePaths.contains(keyPath)
    }

    /// This reference with its path made relative to the first of `roots` it is inside, as a key's is, so that an
    /// absolute path in the project or in its copy matches the keys of that file and no other; otherwise as it is.
    ///
    /// The path may go through a link to the project, as `/tmp` is `/private/tmp`: `getcwd()` gives the project's path
    /// resolved, and a shell's `$PWD` often doesn't. It may also go through a linked folder in the project, which a
    /// package's keys have resolved, and `--files-to-mutate` keeps as spelled, so the part of it in the project is
    /// taken both ways. A link is known only while it is on disk. The real path of a file whose key is spelled through
    /// a link isn't found. The file's own name isn't resolved, so a mutated file that is itself a link still names the
    /// link, as its key does.
    func relative(toFirstOf roots: [URL]) -> Self {
        guard path.hasPrefix("/") else { return self }
        let resolvedPath = ProjectTree.resolved(path.deletingLastPathComponent)
            .appendingPathComponent(path.lastPathComponent)
        let resolvedRoots = roots.map { URL(fileURLWithPath: ProjectTree.resolved($0.path)) }
        let spelled = resolvedRoots.lazy.compactMap { Self.rest(of: path, below: $0.path) }.first
        let resolved = Self.relative(resolvedPath, toFirstOf: resolvedRoots)
        let found = [spelled, resolved == spelled ? nil : resolved].compactMap(\.self)
        return found.first.map { with(path: $0, wholePaths: found) } ?? self
    }

    /// The part of `path` below the nearest of its folders that is `root`, a path with its links resolved, whatever
    /// link leads there, or nil when none is.
    private static func rest(of path: String, below root: String) -> String? {
        var folder = URL(fileURLWithPath: path).standardizedFileURL
        var rest: [String] = []
        while folder.path != "/" {
            rest.insert(folder.lastPathComponent, at: 0)
            folder.deleteLastPathComponent()
            if ProjectTree.resolved(folder.path) == root { return rest.joined(separator: "/") }
        }
        return nil
    }

    /// `path` relative to the first of `roots` it is inside, or nil when it is inside none.
    private static func relative(_ path: String, toFirstOf roots: [URL]) -> String? {
        roots.lazy
            .map { RepoRelativePath.of(path, under: $0) }
            .first { $0 != path }
    }

    /// This reference with `path` in place of its own, and `wholePaths`.
    private func with(path: String, wholePaths: [String]) -> Self {
        Self(
            path: path,
            line: line,
            column: column,
            mutationOperatorId: mutationOperatorId,
            occurrence: occurrence,
            wholePaths: wholePaths
        )
    }

    private static let usage = ValidationError(
        "give the mutant as path:line[:column] [Operator], such as 'Sources/Foo/Bar.swift:12:9 SwapTernary'."
    )

    /// The number `digits` spell in ASCII digits alone, nil for anything else.
    private static func wholeNumber(_ digits: Substring) -> Int? {
        guard !digits.isEmpty, digits.allSatisfy(\.isASCIIDigit) else { return nil }
        return Int(digits)
    }

    private static func trimmingTrailingSpaces(_ text: Substring) -> Substring {
        var text = text
        while text.hasSuffix(" ") {
            text = text.dropLast()
        }
        return text
    }
}

private extension Character {
    var isASCIIDigit: Bool {
        ("0"..."9").contains(self)
    }
}
