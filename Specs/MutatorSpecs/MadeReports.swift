import Foundation
@testable import muterCore

/// The reports of one run, each as SwiftMutator writes it but without colour codes, and what each shows, read from its
/// own text.
struct MadeReports {
    /// A report's name, and what it shows; nil if it doesn't show it.
    typealias Shown = (report: String, text: String?)

    let scoreLine: String
    let plain: String
    let html: String
    let markdown: String
    let xcode: String
    let json: String
    let summary: String

    /// The run's score, as a percent or "none", which the JSON files say by leaving it out.
    var scores: [Shown] {
        [
            ("plain", Self.after("Mutation Score of Test Suite: ", in: plain)),
            ("HTML", Self.after("<p class=\"small\">Mutation Score</p><h1>", in: html, upTo: "</h1>")),
            ("Markdown", Self.after("**Mutation score: ", in: markdown)
                .flatMap { $0.split { " ,".contains($0) }.first.map(String.init) }),
            ("Xcode", Self.after("Mutation score: ", in: xcode).map { $0 == "none" ? $0 : "\($0)%" }),
            ("JSON", Self.score("globalMutationScore", inJSON: json)),
            ("summary.json", Self.score("mutationScore", inJSON: summary)),
        ]
    }

    /// How many mutants came to each outcome, in words.
    var counts: [Shown] {
        [
            ("plain", Self.after("By outcome: ", in: plain)),
            ("HTML", Self.after("By outcome: ", in: html, upTo: ".</p>")),
            ("Markdown", markdownCounts),
            ("Xcode", Self.after("Mutants by outcome: ", in: xcode)),
            ("JSON", Self.tally(inJSON: json)),
            ("summary.json", Self.tally(inJSON: summary)),
        ]
    }

    /// The line a run that saves its report prints, and the one in bold under the Markdown report's heading.
    var scoreLines: [Shown] {
        [("printed", scoreLine), ("Markdown", Self.after("## Mutation testing\n\n**", in: markdown, upTo: "**"))]
    }

    /// The verdict on the score in the Markdown report's section of checks: every paragraph there that is on no other
    /// check, with a verdict's mark or without; nil if it has none.
    var markdownVerdict: String? {
        Self.lines(markdownChecks.filter { !$0.contains(Self.baselineFile) && !Self.isOnTheDoubtfulKills($0) })
    }

    /// The verdict there on the score against the baseline file's; nil if it has none.
    var markdownScoreDropVerdict: String? {
        Self.lines(markdownChecks.filter(Self.isOnTheScoreDrop))
    }

    /// Whether the paragraph before the one on the score drop is the one on new survivors.
    var markdownScoreDropFollowsTheSurvivors: Bool {
        guard let place = markdownChecks.firstIndex(where: Self.isOnTheScoreDrop), place > 0 else { return false }
        return markdownChecks[place - 1].contains(Self.baselineFile)
    }

    /// The verdict there on the doubtful kills; nil if it has none.
    var markdownDoubtfulKillsVerdict: String? {
        Self.lines(markdownChecks.filter(Self.isOnTheDoubtfulKills))
    }

    var markdownDoubtfulKillsComeLast: Bool {
        markdownChecks.last.map(Self.isOnTheDoubtfulKills) ?? false
    }

    /// What every verdict on a baseline file calls it, and no other verdict says.
    private static let baselineFile = "the baseline file"

    /// The paragraphs of the Markdown report's section of checks, but for its tables and how many more rows each would
    /// have, without the backslashes that keep Markdown from reading a character as its own.
    private var markdownChecks: [String] {
        let section = Self.after("\n### Checks\n\n", in: markdown + "\n#", upTo: "\n#") ?? ""
        return section.split(separator: "\n")
            .filter { line in !["|", "…and "].contains { line.hasPrefix($0) } }
            .map { String($0.replacing(#/\\([^\w\s])/#) { $0.output.1 }) }
    }

    /// Whether a paragraph on the baseline file is on its score, not on its survivors, by how it starts after its mark:
    /// the file's path, which both give, can hold any word.
    private static func isOnTheScoreDrop(_ paragraph: String) -> Bool {
        let words = paragraph.drop { !$0.isLetter }
        return paragraph.contains(baselineFile)
            && ["Mutation score", "The score isn't compared with"].contains { words.hasPrefix($0) }
    }

    /// `texts`, a line each; nil without any. A check says one, so a second shows as a line too many.
    static func lines(_ texts: [String]) -> String? {
        texts.isEmpty ? nil : texts.joined(separator: "\n")
    }

    /// What summary.json says of the check under `name`, each key's value as JSON writes it; nil if it has none.
    func summarised(_ name: String) -> [String: String]? {
        (Self.object(summary)?[name] as? [String: Any])?.mapValues { value in
            if let text = value as? String { return text }
            let options: JSONSerialization.WritingOptions = [.fragmentsAllowed, .withoutEscapingSlashes]
            let data = (try? JSONSerialization.data(withJSONObject: value, options: options)) ?? Data()
            return Self.shortest(String(bytes: data, encoding: .utf8) ?? "")
        }
    }

    /// `json`, or for a number with decimals, the fewest digits that say it, as summary.json has them: Foundation can
    /// write 89.9 back as 89.900000000000006.
    private static func shortest(_ json: String) -> String {
        guard Int(json) == nil, let number = Double(json) else { return json }
        return "\(number)"
    }

    /// What follows `prefix` in `text`, up to `end`, or without one to the end of its line; nil if `text` doesn't hold
    /// them.
    static func after(_ prefix: String, in text: String, upTo end: String? = nil) -> String? {
        guard let start = text.range(of: prefix)?.upperBound else { return nil }
        guard let end else { return String(text[start...].prefix { !$0.isNewline }) }
        return text.range(of: end, range: start ..< text.endIndex).map { String(text[start ..< $0.lowerBound]) }
    }

    static func object(_ json: String) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any]
    }

    private static func score(_ key: String, inJSON json: String) -> String? {
        object(json).map { keys in keys[key].map { "\($0)%" } ?? "none" }
    }

    /// The Markdown report's table of counts, in the words of the others; "no mutants" without one, which it leaves out
    /// when there are none. It follows the verdict of a run that has one, so it can be under that heading. nil if its
    /// total isn't the sum of its counts, or it names no such outcome.
    private var markdownCounts: String? {
        // A check's table, as of the doubtful kills, can come before it.
        let rows = markdownRows(under: "**Mutation score: ", passing: "### Checks")
        let table = Array(rows.drop { $0.last != "Total" })
        guard let header = table.first, let numbers = table.last?.compactMap(Int.init), table.count == 2 else {
            return rows.isEmpty ? "no mutants" : nil
        }
        let parts = zip(header, numbers).dropLast().compactMap { title, count in
            MutantVerdict.allCases.first { $0.words(2) == title.lowercased() }.map { "\(count) \($0.words(count))" }
        }
        let isWhole = parts.count == header.count - 1 && numbers.dropLast().reduce(0, +) == numbers.last
        return isWhole ? parts.joined(separator: ", ") : nil
    }

    /// The counts, read back as SwiftMutator reads a report, which fails if one is missing.
    private static func tally(inJSON json: String) -> String? {
        guard let byOutcome = object(json)?["mutantsByOutcome"],
              let data = try? JSONSerialization.data(withJSONObject: byOutcome)
        else { return nil }
        return (try? JSONDecoder().decode(OutcomeCounts.self, from: data))?.tally
    }
}
