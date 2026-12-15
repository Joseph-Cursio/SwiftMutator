@testable import muterCore
import XCTest

/// A logical operator that starts a line: the reports show its own line, and its labels and baselines keep the line
/// they have always been saved with, so those saved so far still match.
extension ReadableReportTests {
    private static let chain = "let c = a\n    && b\n    && d\n"

    /// The chain's two mutants, each at the end of the line above its operator.
    private var chainMutants: [MutationTestOutcome.Mutation] {
        chainKeys.map { key in
            .make(
                testSuiteOutcome: .passed,
                point: .make(
                    mutationOperatorId: key.mutationOperatorId,
                    filePath: "\(mutatedCopy.path)/\(key.path)",
                    position: MutationPosition(utf8Offset: 0, line: key.line, column: key.column)
                ),
                snapshot: .make(before: "&&", after: "||", description: "changed && to ||"),
                originalProjectDirectoryUrl: project,
                mutatedProjectDirectoryURL: mutatedCopy,
                key: key
            )
        }
    }

    private var chainKeys: [MutantKey] {
        [(line: 1, column: 10), (line: 2, column: 9)].map { place in
            MutantKey(
                path: "Sources/F.swift",
                mutationOperatorId: .logicalOperator,
                line: place.line,
                column: place.column,
                occurrence: 0
            )
        }
    }

    private func appliedOperators(digests: [String: String]?) -> [AppliedMutationOperator] {
        MuterTestReport(from: outcome(chainMutants, digests: digests)) { _ in Data(Self.chain.utf8) }
            .fileReports.flatMap(\.appliedOperators)
    }

    private static let digests = ["Sources/F.swift": FileDigest.sha256(of: Data(chain.utf8))]

    func test_anOperatorThatStartsALine_showsItsOwnLine_andKeepsTheLineLabelsHold() {
        let applied = appliedOperators(digests: Self.digests)

        XCTAssertEqual(applied.map(\.sourceChange), [
            SourceChange(line: 2, before: "    && b", after: "    || b"),
            SourceChange(line: 3, before: "    && d", after: "    || d"),
        ])
        XCTAssertEqual(applied.map(\.matchedLine), [nil, "&& b"])
    }

    // With no hash to check, its place still tells its line, as the operator is the code that follows it.
    func test_anOperatorThatStartsALine_showsItsLine_whereItsFilesHashIsUnknown() {
        let applied = appliedOperators(digests: nil)

        XCTAssertEqual(applied.map { $0.sourceChange?.line }, [2, 3])
        XCTAssertEqual(applied.map(\.matchedLine), [nil, nil])
    }

    // Compared with the line its mutant changes, `&& d`, the second's label would follow `&& b` to the first mutant.
    func test_aLabelOnAnOperatorThatStartsALine_staysOnItsMutant() {
        let entries = zip(chainKeys, [nil, "&& b"]).map { key, line in
            TriageEntry(mutant: key, label: .equivalent, before: "&&", after: "||", line: line)
        }
        let applied = appliedOperators(digests: Self.digests)

        for (index, entry) in entries.enumerated() {
            let matches = TriageMatches([entry], against: applied)
            XCTAssertEqual(matches.matches, [.init(entry: entry, index: index, moved: false)])
            XCTAssertEqual(matches.unmatched, [])
        }
    }

    // Lines taken out above it moved it: its label follows the line it holds to the same mutant.
    func test_aLabelOnAnOperatorThatStartsALine_followsTheLineItHolds() {
        let moved = MutantKey(
            path: "Sources/F.swift", mutationOperatorId: .logicalOperator, line: 9, column: 9, occurrence: 0
        )
        let entry = TriageEntry(mutant: moved, label: .equivalent, before: "&&", after: "||", line: "&& b")

        let matches = TriageMatches([entry], against: appliedOperators(digests: Self.digests))

        XCTAssertEqual(matches.matches, [.init(entry: entry, index: 1, moved: true)])
    }

    func test_aBaselinesLines_areThoseItHasAlwaysHeld() {
        let outcome = outcome(chainMutants, digests: Self.digests)

        let mutants = BaselineMatches.TestedMutant.all(of: outcome) { _ in Data(Self.chain.utf8) }

        XCTAssertEqual(mutants.map(\.line), [nil, "&& b"])
        XCTAssertEqual(mutants.map(\.lineUnread), [false, false])
    }
}
