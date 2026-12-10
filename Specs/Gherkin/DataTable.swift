/// A step's table: rows of cells, every row as wide as the first.
public struct DataTable: Sendable, Hashable {
    /// Every row, the header first if the table has one.
    public var rows: [[String]]

    /// The first row, which names the columns of a header-keyed table.
    public var header: [String]? {
        rows.first
    }

    /// A table of `rows`.
    public init(rows: [[String]]) {
        self.rows = rows
    }

    /// Each row after the first, keyed by the first row's cells.
    public func hashes() throws -> [[String: String]] {
        guard let header else {
            throw StepFailure("The table is empty, so it has no header row.")
        }
        if Set(header).count != header.count {
            throw StepFailure("The table's header names a column twice: \(header.joined(separator: ", ")).")
        }
        return rows.dropFirst().map { row in
            Dictionary(uniqueKeysWithValues: zip(header, row))
        }
    }

    /// The cell of each row, for a table of one column.
    public func singleColumn() throws -> [String] {
        try rows.map { row in
            guard row.count == 1 else {
                throw StepFailure("Expected a table of one column, but a row has \(row.count) cells: \(row).")
            }
            return row[0]
        }
    }
}
