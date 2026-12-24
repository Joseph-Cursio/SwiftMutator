import Foundation
@testable import muterCore

/// The files and mutants the reports list, read from each one's own text.
extension MadeReports {
    /// A report's name, and the rows it lists, in its order.
    typealias Listed = (report: String, rows: [[String]])

    /// Each file, how many mutants it has, and its score as a percent, or the words shown in its place.
    var filesListed: [Listed] {
        let read = (try? JSONDecoder().decode(MuterTestReport.self, from: Data(json.utf8)))?.fileReports ?? []
        return [
            ("plain", plainRows(under: "# of Introduced Mutants").map(Self.withAPercent)),
            ("HTML", htmlRows(ofTable: "mutation-operators-per-file")
                .map { Self.withAPercent($0.map(Self.withoutTags)) }),
            ("Markdown", Array(markdownRows(under: "### Scores by file").dropFirst())),
            ("JSON", read.map { file in
                [file.relativePath, "\(file.mutantCount)", file.mutationScore.map { "\($0)%" } ?? file.scoreCell]
            }),
        ]
    }

    /// Each mutant listed as surviving: its file, its line, and whether it survived or timed out.
    var survivorsListed: [Listed] {
        let survived = MutantVerdict.survived.words(1)
        let timedOut = MutantVerdict.timedOut.words(1)
        return [
            ("plain", plainMutants(under: "Surviving Mutants")),
            ("HTML", htmlRows(ofTable: "survivors").map { cells in
                let words = cells.last.flatMap { Self.after("<title>", in: $0, upTo: "</title>") } ?? "no outcome"
                let outcome = TestSuiteOutcome.allCases.first { $0.asMutationTestOutcome == words }
                return Self.place(cells.first ?? "") + [outcome.map { MutantVerdict($0).words(1) } ?? words]
            }),
            ("Markdown", markdownMutants(under: "### Surviving mutants").map { mutant in
                mutant.dropLast() + mutant.suffix(1).map { $0.contains("(\(timedOut))") ? timedOut : survived }
            }),
        ]
    }

    /// Each mutant listed as not covered: its file and its line.
    var notCoveredListed: [Listed] {
        [
            ("plain", plainMutants(under: "Mutants Not Covered")),
            ("HTML", htmlRows(ofTable: "not-covered").map { Self.place($0.first ?? "") }),
            ("Markdown", markdownMutants(under: "### Mutants not covered").map { Array($0.dropLast()) }),
        ]
    }

    /// The rows of the Markdown report's first table after `text`, its header first, up to the next heading but
    /// `passed`.
    func markdownRows(under text: String, passing passed: String? = nil) -> [[String]] {
        Self.cells(of: Self.section(of: markdown, under: text) { $0.hasPrefix("#") && $0 != passed })
    }

    /// The rows of the Markdown report's table with this `header`, without it.
    func markdownRows(ofTable header: String) -> [[String]] {
        Self.cells(of: Self.section(of: markdown, under: header, upTo: \.isEmpty))
    }

    private static func cells(of lines: [String]) -> [[String]] {
        lines.filter { $0.hasPrefix("| ") }
            .map { line in
                line.split(separator: "|").map { $0.filter { $0 != "`" }.trimmingCharacters(in: .whitespaces) }
            }
            .filter { !$0.allSatisfy { $0.hasSuffix("---") || $0.hasSuffix("---:") } }
    }

    /// Each mutant in the Markdown report's list under `heading`: its file, its line, and what follows its place. An
    /// item that gives them another way is a row of its own text, which no table expects.
    private func markdownMutants(under heading: String) -> [[String]] {
        var file = ""
        return Self.section(of: markdown, under: heading) { $0.hasPrefix("#") }.compactMap { line in
            if line.hasPrefix("- `") {
                file = String(line.dropFirst(3).dropLast())
                return nil
            }
            guard line.hasPrefix("  - ") else { return nil }
            guard let item = line.wholeMatch(of: #/  - `(\d+:\d+)` (.+)/#) else { return [line, ""] }
            return Self.place("\(file):\(item.1)") + [String(item.2)]
        }
    }

    /// The rows of the plain report's table whose header holds `title`, without its header.
    private func plainRows(under title: String) -> [[String]] {
        Self.section(of: plain, under: title, upTo: \.isEmpty)
            .filter { !$0.hasPrefix("----") }
            .map { line in
                line.components(separatedBy: "  ")
                    .filter { !$0.isEmpty }
                    .map { $0.trimmingCharacters(in: .whitespaces) }
            }
    }

    /// Each mutant in the plain report's section under `title`: its file, its line, and any words between its place and
    /// its operator, as "survived". A line that gives them another way is a row of its own text, as above.
    private func plainMutants(under title: String) -> [[String]] {
        // The title is underlined, and the next section starts with a line of dashes. An indented line is a change.
        let section = Self.section(of: plain, under: title) { _ in false }
            .dropFirst()
            .prefix { !$0.hasPrefix("-----") }
        return section.drop { !$0.hasSuffix("By path, line and column:") }
            .dropFirst()
            .filter { !$0.isEmpty && !$0.hasPrefix("    ") }
            .map { line in
                guard let mutant = line.prefixMatch(of: #/(\S+:\d+:\d+)(?: ([a-z ]+))?: /#) else { return [line] }
                return Self.place(String(mutant.1)) + (mutant.2.map { [String($0)] } ?? [])
            }
    }

    /// The cells, with their tags, of each row in the body of the HTML report's table `identifier`.
    private func htmlRows(ofTable identifier: String) -> [[String]] {
        guard let table = Self.after("<table id=\"\(identifier)\">", in: html, upTo: "</table>"),
              let body = Self.after("<tbody>", in: table, upTo: "</tbody>")
        else { return [] }
        return body.components(separatedBy: "</tr>").dropLast().map { row in
            Array(row.components(separatedBy: "</td>").dropLast())
        }
    }

    /// The lines of `text` after the first that holds `heading`, up to one that `isTheEnd`.
    private static func section(
        of text: String,
        under heading: String,
        upTo isTheEnd: (String) -> Bool
    ) -> [String] {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let start = lines.firstIndex(where: { $0.contains(heading) }) else { return [] }
        return Array(lines[(start + 1)...].prefix { !isTheEnd($0) })
    }

    /// The file and the line of a mutant at `place`, as "Sources/Cart.swift:3:9".
    private static func place(_ place: String) -> [String] {
        Array(withoutTags(place).split(separator: ":").map(String.init).prefix(2))
    }

    /// `row` with a % after the bare number that ends it, as the plain and HTML reports give a file's score. One that
    /// already has it is marked, as it isn't what they give.
    private static func withAPercent(_ row: [String]) -> [String] {
        row.dropLast() + row.suffix(1).map { score in
            if Int(score) != nil { return "\(score)%" }
            return score.hasSuffix("%") ? "\(score), not a bare number" : score
        }
    }

    private static func withoutTags(_ cell: String) -> String {
        cell.replacing(#/<[^>]*>/#, with: "")
    }
}
