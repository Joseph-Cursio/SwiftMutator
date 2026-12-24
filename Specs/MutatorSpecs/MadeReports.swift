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

    /// The verdict in the Markdown report's section of checks, without the backslashes that keep Markdown from reading
    /// a character as its own; nil without that section.
    var markdownVerdict: String? {
        Self.after("\n### Checks\n\n", in: markdown)?.replacing(#/\\([^\w\s])/#) { $0.output.1 }
    }

    /// What summary.json says of the check on the score, each key's value as JSON writes it; nil if it has none.
    var gate: [String: String]? {
        (Self.object(summary)?["gate"] as? [String: Any])?.mapValues { value in
            if let text = value as? String { return text }
            let data = (try? JSONSerialization.data(withJSONObject: value, options: .fragmentsAllowed)) ?? Data()
            return String(bytes: data, encoding: .utf8) ?? ""
        }
    }

    /// What follows `prefix` in `text`, up to `end`, or without one to the end of its line; nil if `text` doesn't hold
    /// them.
    static func after(_ prefix: String, in text: String, upTo end: String? = nil) -> String? {
        guard let start = text.range(of: prefix)?.upperBound else { return nil }
        guard let end else { return String(text[start...].prefix { !$0.isNewline }) }
        return text.range(of: end, range: start ..< text.endIndex).map { String(text[start ..< $0.lowerBound]) }
    }

    private static func object(_ json: String) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any]
    }

    private static func score(_ key: String, inJSON json: String) -> String? {
        object(json).map { keys in keys[key].map { "\($0)%" } ?? "none" }
    }

    /// The Markdown report's table of counts, in the words of the others; "no mutants" without one, which it leaves out
    /// when there are none. It follows the verdict of a run that has one, so it can be under that heading. nil if its
    /// total isn't the sum of its counts, or it names no such outcome.
    private var markdownCounts: String? {
        let table = markdownRows(under: "**Mutation score: ", passing: "### Checks")
        guard let header = table.first, let numbers = table.last?.compactMap(Int.init), table.count == 2 else {
            return table.isEmpty ? "no mutants" : nil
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
