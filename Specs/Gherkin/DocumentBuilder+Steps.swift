import Foundation

/// Steps, and the tables and doc strings that follow them.
extension DocumentBuilder {
    mutating func readStep(keyword: String, type: StepKeyword, text: String) throws {
        try requireFeature()
        // A header without its colon reads as description, so the step after it seems to be in no scenario. That
        // header is the line to fix.
        let misreadHeader = zip(descriptionLineNumbers, descriptionLines).first { _, text in
            Self.headerKeyword(mistypedIn: text) != nil
        }
        closeDescription()
        if examples != nil {
            throw failure("A step can't follow Examples: put the outline's steps before them.")
        }
        let step = Step(line: lineNumber, keyword: keyword, keywordType: type, text: text, argument: nil)
        if scenario != nil {
            scenario?.steps.append(step)
        } else if background != nil {
            background?.steps.append(step)
        } else if case let (line, header)? = misreadHeader {
            throw failure(
                "\"\(header)\" looks like a keyword without its colon, so the step on line \(lineNumber) is in no "
                    + "Scenario or Background.",
                line
            )
        } else {
            throw failure("A step must be in a Scenario or a Background.")
        }
    }

    mutating func readTableRow(_ text: String) throws {
        try requireFeature()
        closeDescription()
        let row = TableRow(line: lineNumber, cells: try TableCells.parse(text, line: lineNumber, uri: uri))
        if let open = examples {
            try checkWidth(of: row, against: open.table.first?.cells.count)
            examples?.table.append(row)
            return
        }
        var step = try lastStep(needing: "A table row must follow a step or Examples.")
        switch step.argument {
        case nil:
            step.argument = .dataTable(DataTable(rows: [row.cells]))

        case var .dataTable(table):
            try checkWidth(of: row, against: table.rows.first?.count)
            table.rows.append(row.cells)
            step.argument = .dataTable(table)

        case .docString:
            throw failure("A step has a doc string or a table, not both.")
        }
        replaceLastStep(with: step)
    }

    /// Reads the doc string that opens on this line, and moves on to its closing line.
    mutating func readDocString() throws {
        try requireFeature()
        closeDescription()
        if examples != nil {
            throw failure("A doc string can't follow Examples: put it under its step, before the Examples.")
        }
        let opening = lines[index]
        let indent = opening.prefix { $0 == " " || $0 == "\t" }.count
        let text = opening.trimmingCharacters(in: .whitespaces)
        let delimiter = text.hasPrefix("```") ? "```" : "\"\"\""
        let mediaType = text.dropFirst(delimiter.count).trimmingCharacters(in: .whitespaces)
        guard let closing = lines[(index + 1)...].firstIndex(where: {
            $0.trimmingCharacters(in: .whitespaces) == delimiter
        }) else {
            throw failure("The doc string that opens here is never closed with \(delimiter).")
        }
        let escapedDelimiter = delimiter.map { "\\\($0)" }.joined()
        let content = lines[(index + 1)..<closing]
            .map { Self.dropping(indent, from: $0).replacingOccurrences(of: escapedDelimiter, with: delimiter) }
            .joined(separator: "\n")
        let docString = DocString(content: content, mediaType: mediaType.isEmpty ? nil : mediaType)
        var step = try lastStep(needing: "A doc string must follow a step.")
        if step.argument != nil {
            throw failure("A step has one doc string or table, and this one has one already.")
        }
        step.argument = .docString(docString)
        replaceLastStep(with: step)
        index = closing
    }

    private func checkWidth(of row: TableRow, against width: Int?) throws {
        guard let width, row.cells.count != width else {
            return
        }
        // Extra cells most often come from a bar in the text, such as `||`.
        let hint = row.cells.count > width ? " Write \\| for a bar inside a cell." : ""
        throw failure("This row has \(row.cells.count) cells, but the table's first row has \(width).\(hint)")
    }

    /// The last step of the open scenario, or of the open background, or a failure saying `message`.
    private func lastStep(needing message: String) throws -> Step {
        // A scenario's steps, once it is open, even before it has any: a background's are behind it.
        guard let step = (scenario?.steps ?? background?.steps ?? []).last else {
            throw failure(message)
        }
        return step
    }

    private mutating func replaceLastStep(with step: Step) {
        if let count = scenario?.steps.count {
            scenario?.steps[count - 1] = step
        } else if let count = background?.steps.count {
            background?.steps[count - 1] = step
        }
    }

    /// `line` without up to `count` whitespace characters at its start: a doc string's indentation is relative to
    /// its opening delimiter.
    private static func dropping(_ count: Int, from line: String) -> String {
        var dropped = 0
        return String(line.drop { character in
            guard dropped < count, character == " " || character == "\t" else {
                return false
            }
            dropped += 1
            return true
        })
    }
}
