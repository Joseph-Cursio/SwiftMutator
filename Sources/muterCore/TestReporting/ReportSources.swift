import Foundation

/// The original files the reports show mutants' lines from, each read once, and none that has changed since it was
/// tested: a mutant's line is found by its place, which an edit since would move.
struct ReportSources {
    private let read: ReadFile
    /// Each file's SHA-256 as it was tested, by its path relative to the project; nil when not recorded. A file whose
    /// hash isn't known, as one the tree doesn't hold or records as a symbolic link (`ProjectTree.linkPrefix`), may be
    /// as it was: its change is taken only where it starts at the mutant's place, or is an operator just below it.
    private let digests: [String: String]?
    private var sources: [String: Source?] = [:]

    private struct Source {
        let text: String
        let lines: SourceLines
        /// Whether its hash is the one recorded.
        let verified: Bool
    }

    init(read: @escaping ReadFile, digests: [String: String]?) {
        self.read = read
        self.digests = digests
    }

    /// The line `mutation` changes, before and after; nil when its file can't be read, has changed since it was
    /// tested, or doesn't hold the change on one line.
    mutating func change(of mutation: MutationTestOutcome.Mutation) -> SourceChange? {
        guard let source = source(at: mutation.originalProjectPath, relativePath: mutation.relativePath) else {
            return nil
        }
        return MutantDiff.change(
            original: source.text,
            snapshot: mutation.snapshot,
            mutationOperatorId: mutation.point.mutationOperatorId,
            line: mutation.point.position.line,
            column: mutation.point.position.column,
            atItsPlaceOnly: !source.verified,
            sourceLines: source.lines
        )
    }

    /// The line a triage label or a baseline holds for `mutation`, and is matched with it by, as the overload below
    /// gives it: not always the line of `change(of:)`, and nil for some that have one.
    mutating func matchedLine(of mutation: MutationTestOutcome.Mutation) -> String? {
        matchedLine(
            in: mutation.originalProjectPath,
            relativePath: mutation.relativePath,
            snapshot: mutation.snapshot,
            mutationOperatorId: mutation.point.mutationOperatorId,
            at: mutation.point.position
        )
    }

    /// The line a triage label or a baseline holds for a mutant that replaces `snapshot` at the line and column of
    /// `position` in the original file at `path`, `relativePath` in the project. It is the line the mutant changes but
    /// for a comparison or logical operator that starts a line, which keeps the line it has always been saved with, one
    /// above or none, so that the labels and baselines saved so far still match (`MutantDiff.nearestChange`).
    mutating func matchedLine(
        in path: String,
        relativePath: String,
        snapshot: MutationOperator.Snapshot,
        mutationOperatorId: MutationOperator.Id,
        at position: MutationPosition
    ) -> String? {
        guard let source = source(at: path, relativePath: relativePath) else { return nil }
        return MutantDiff.nearestChange(
            original: source.text,
            snapshot: snapshot,
            mutationOperatorId: mutationOperatorId,
            line: position.line,
            column: position.column,
            atItsPlaceOnly: !source.verified
        )?.before
    }

    /// Whether the original file at `path`, `relativePath` in the project, can be read, as it was tested: a change
    /// it doesn't find there isn't on one line.
    mutating func reads(_ path: String, relativePath: String) -> Bool {
        source(at: path, relativePath: relativePath) != nil
    }

    /// The original file at `path`, `relativePath` in the project; nil when it can't be read, isn't UTF-8, or has
    /// another hash than the one recorded.
    private mutating func source(at path: String, relativePath: String) -> Source? {
        if let source = sources[path] {
            return source
        }
        let source = read(path).flatMap { data -> Source? in
            let recorded = (digests?[relativePath]
                ?? digests?[relativePath.precomposedStringWithCanonicalMapping])
                .flatMap { $0.hasPrefix(ProjectTree.linkPrefix) ? nil : $0 }
            if let recorded, recorded != FileDigest.sha256(of: data) {
                return nil
            }
            return String(data: data, encoding: .utf8).map {
                Source(text: $0, lines: SourceLines($0), verified: recorded != nil)
            }
        }
        sources[path] = .some(source)
        return source
    }
}
