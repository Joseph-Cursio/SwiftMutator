/// What a step body throws when what it checks doesn't hold. Its message is what the scenario reports.
public struct StepFailure: Error, Sendable, Hashable, CustomStringConvertible {
    /// Why the step failed, in words a reader of the feature can follow.
    public var message: String

    /// The message.
    public var description: String {
        message
    }

    /// A failure that says `message`.
    public init(_ message: String) {
        self.message = message
    }
}

/// Throws a `StepFailure` saying `message` unless `condition` holds.
public func expect(_ condition: Bool, _ message: @autoclosure () -> String) throws {
    if !condition {
        throw StepFailure(message())
    }
}

/// Throws a `StepFailure` unless `actual` equals `expected`, naming `what` was compared.
public func expectEqual<Value: Equatable>(_ actual: Value, _ expected: Value, what: String) throws {
    if actual != expected {
        throw StepFailure("\(what): not what the feature says.\n  expected: \(expected)\n  actual:   \(actual)")
    }
}

/// Throws a `StepFailure` unless the rows of `actual` equal those of `expected`, naming `what` was compared. The
/// message lists the rows as a table, each that differs as `-` the expected row and `+` the actual one, under the
/// `header` row if there is one.
public func expectEqual(rows actual: [[String]], _ expected: [[String]], what: String, header: [String]? = nil) throws {
    guard actual != expected else {
        return
    }
    let table = [header].compactMap(\.self) + expected + actual
    let widths = (0..<(table.map(\.count).max() ?? 0)).map { column in
        table.map { $0.indices.contains(column) ? $0[column].count : 0 }.max() ?? 0
    }
    func render(_ row: [String]) -> String {
        let cells = row.enumerated().map { column, cell in cell.padded(to: widths[column]) }
        return "| " + cells.joined(separator: " | ") + " |"
    }
    var lines = header.map { ["    " + render($0)] } ?? []
    for index in 0..<max(actual.count, expected.count) {
        let wanted = expected.indices.contains(index) ? expected[index] : nil
        let got = actual.indices.contains(index) ? actual[index] : nil
        if wanted == got, let wanted {
            lines.append("    " + render(wanted))
            continue
        }
        lines += [wanted.map { "  - " + render($0) }, got.map { "  + " + render($0) }].compactMap(\.self)
    }
    let counts = expected.count == actual.count
        ? "the rows differ"
        : "the feature has \(rows(expected.count)), and the result has \(rows(actual.count))"
    throw StepFailure(
        "\(what): \(counts). - is the feature's row, + the actual one.\n" + lines.joined(separator: "\n")
    )
}

/// `count` rows, in words: "1 row", "2 rows".
private func rows(_ count: Int) -> String {
    count == 1 ? "1 row" : "\(count) rows"
}

extension String {
    /// The string with spaces after it up to `length` characters.
    func padded(to length: Int) -> String {
        self + String(repeating: " ", count: max(0, length - count))
    }
}
