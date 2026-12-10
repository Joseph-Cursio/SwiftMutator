@testable import Gherkin
import Testing

/// Reading a step's table, and the failures the expectation helpers throw.
struct DataTableTests {
    @Test
    func hashesKeyEachRowByTheHeader() throws {
        let table = DataTable(rows: [["line", "after"], ["2", "<="], ["3", ">"]])
        #expect(table.header == ["line", "after"])
        #expect(try table.hashes() == [["line": "2", "after": "<="], ["line": "3", "after": ">"]])
    }

    @Test
    func aHeaderAloneHasNoHashes() throws {
        #expect(try DataTable(rows: [["line"]]).hashes().isEmpty)
    }

    @Test
    func hashesNeedAHeaderNamingEachColumnOnce() {
        #expect(throws: StepFailure("The table is empty, so it has no header row.")) {
            try DataTable(rows: []).hashes()
        }
        #expect(throws: StepFailure("The table's header names a column twice: line, line.")) {
            try DataTable(rows: [["line", "line"], ["1", "2"]]).hashes()
        }
    }

    @Test
    func aSingleColumnGivesEachRowsCell() throws {
        #expect(try DataTable(rows: [["a"], ["b"]]).singleColumn() == ["a", "b"])
        #expect(throws: StepFailure(#"Expected a table of one column, but a row has 2 cells: ["a", "b"]."#)) {
            try DataTable(rows: [["a", "b"]]).singleColumn()
        }
    }

    @Test
    func expectThrowsItsMessageWhenTheConditionDoesntHold() throws {
        try expect(true, "never seen")
        #expect(throws: StepFailure("seen")) {
            try expect(false, "seen")
        }
    }

    @Test
    func expectEqualNamesWhatDiffers() throws {
        try expectEqual(1, 1, what: "The counts")
        #expect(throws: StepFailure("The counts: not what the feature says.\n  expected: 2\n  actual:   1")) {
            try expectEqual(1, 2, what: "The counts")
        }
    }

    @Test
    func expectEqualRowsShowsEachRowThatDiffersAsATable() throws {
        try expectEqual(rows: [["a"]], [["a"]], what: "The rows")
        let failure = #expect(throws: StepFailure.self) {
            try expectEqual(
                rows: [["2", "<"], ["5", ">="]],
                [["2", "<"], ["3", ">"], ["9", "<="]],
                what: "The changes",
                header: ["line", "after"]
            )
        }
        #expect(failure?.message == """
            The changes: the feature has 3 rows, and the result has 2 rows. - is the feature's row, + the actual one.
                | line | after |
                | 2    | <     |
              - | 3    | >     |
              + | 5    | >=    |
              - | 9    | <=    |
            """)
    }

    /// With as many rows on each side, only what is in them differs, so counting them says nothing.
    @Test
    func expectEqualRowsSaysOnlyThatTheRowsDifferWhenThereAreAsMany() {
        let failure = #expect(throws: StepFailure.self) {
            try expectEqual(rows: [["2", "<="]], [["2", "<"]], what: "The changes")
        }
        #expect(failure?.message == """
            The changes: the rows differ. - is the feature's row, + the actual one.
              - | 2 | <  |
              + | 2 | <= |
            """)
    }
}
