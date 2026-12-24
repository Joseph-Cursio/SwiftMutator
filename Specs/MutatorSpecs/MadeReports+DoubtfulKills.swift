/// What the reports say of the kills a run's own evidence leaves in doubt.
extension MadeReports {
    /// Whether a verdict in the Markdown report's section of checks is the one on the doubtful kills.
    static func isOnTheDoubtfulKills(_ paragraph: String) -> Bool {
        paragraph.contains(#/^\W*(No|\d+) doubtful kills?\b/#)
    }

    /// The kill `line` names, as its file, its line and why it is doubtful; the whole line if it names one another way.
    static func doubtfulKill(printed line: String) -> [String] {
        let format = #/  (\S+):(\d+):\d+ RelationalOperatorReplacement: < → <= \((.+)\)/#
        return line.wholeMatch(of: format).map { [String($0.1), String($0.2), String($0.3)] } ?? [line]
    }

    /// The kills in the Markdown report's table, each as above.
    var markdownDoubtfulKills: [[String]] {
        markdownRows(ofTable: "| Doubtful kill | Change | Why |").map { cells in
            cells.count == 3 ? Self.doubtfulKill(printed: "  \(cells[0]): \(cells[1]) (\(cells[2]))") : cells
        }
    }

    /// The kills summary.json lists, each as its file and its line, as it doesn't say why.
    var summarisedDoubtfulKills: [[String]] {
        let check = Self.object(summary)?["doubtfulKills"] as? [String: Any]
        return (check?["mutants"] as? [String] ?? []).map { mutant in
            mutant.wholeMatch(of: #/(\S+):(\d+):\d+ RelationalOperatorReplacement/#)
                .map { [String($0.1), String($0.2)] } ?? [mutant]
        }
    }
}
