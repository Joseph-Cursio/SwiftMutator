@testable import muterCore
import XCTest

/// SwapRangeOperator turns `...` into `..<` and back, only where Swift takes either range.
/// GeneratedCodeShapesTests+Ranges.swift compiles most of those places with both.
final class SwapRangeOperatorTests: MuterTestCase {
    func test_eachRangeOperator_becomesTheOther() throws {
        let mutants = try mutants(of: """
        func load(_ pageCount: Int) {
            for page in 1...pageCount { print(page) }
            for index in 0..<pageCount { print(index) }
        }
        """)

        XCTAssertEqual(mutants.map(\.position.line), [2, 3])
        XCTAssertEqual(mutants.map(\.mutationOperatorId), [.swapRange, .swapRange])
        XCTAssertEqual(mutants.map(\.snapshot), [
            .init(before: "...", after: "..<", description: "changed ... to ..<"),
            .init(before: "..<", after: "...", description: "changed ..< to ..."),
        ])
        XCTAssertTrue(mutants[0].syntaxMutation.description.contains("for page in 1..<pageCount"))
        XCTAssertTrue(mutants[0].syntaxMutation.description.contains("for index in 0..<pageCount"))
        XCTAssertTrue(mutants[1].syntaxMutation.description.contains("for page in 1...pageCount"))
        XCTAssertTrue(mutants[1].syntaxMutation.description.contains("for index in 0...pageCount"))
    }

    func test_aRangeIsSwapped_whereEitherCompiles() throws {
        for code in [
            "for index in 0 OP count {}",
            "for index in 0 OP count where index > 1 {}",
            "for index in 0 OP count - 1 {}",
            "for index in (0 OP count) {}",
            "for index in (0 OP count).reversed() {}",
            "_ = items[0 OP count]",
            "_ = items[(0 OP count)]",
            "_ = items[start + 1 OP items.count - 1]",
            "items[0 OP count] = []",
            "_ = (0 OP count).contains(1)",
            "_ = ((0 OP count)).map { $0 }",
            "_ = try (0 OP limit()).map { $0 }",
            "switch count { case 0 OP 9: break; default: break }",
            "switch count { case (0 OP 9): break; default: break }",
            "switch (count, 1) { case (0 OP 9, _): break; default: break }",
            "switch reply { case .failed(400 OP 499): break; default: break }",
            "switch reply { case Reply.failed(400 OP 499, _): break; default: break }",
            "switch reply { case .failed((400 OP 499, _)): break; default: break }",
            "if case 0 OP 9 = count {}",
            "guard case .failed(400 OP 499) = reply else { return }",
            "do {} catch Reply.failed(400 OP 499) {}",
            "switch saved { case (0 OP 9)?: break; default: break }",
            "switch reply { case .code((0 OP 9)?): break; default: break }",
            "_ = 0 OP 9 ~= count",
            "_ = (0 OP 9) ~= count",
            "_ = isOn && ((0 OP 9)) ~= count",
            "_ = isOff || 0 OP 9 ~= count",
            "_ = isOn && 0 OP 9 ~= count || isOff",
            "isDigit = 0 OP 9 ~= count",
            "_ = isOn ? 0 OP 9 ~= count : false",
            "_ = Array(0 OP count)",
            "_ = Array<Int>(0 OP count)",
            "_ = Swift.Array(0 OP count)",
            "_ = ContiguousArray(0 OP count)",
            "_ = Set(0 OP count)",
            "_ = zip(0 OP count, items)",
            "_ = zip(items, 0 OP count)",
            "items.append(contentsOf: 0 OP count)",
            "items.replaceSubrange(0 OP count, with: [])",
            "removeSubrange(0 OP count)",
            "_ = IndexSet(integersIn: 0 OP count)",
            "_ = NSRange(start OP end, in: text)",
        ] {
            try assertSwaps(1, in: code)
        }
    }

    // They end the range at what they work out, so they don't take the range itself.
    func test_aRangeWhoseEndIsCalculated_isSwapped() throws {
        for calculation in ["+", "-", "*", "/", "%", "&", "|", "^", "<<", ">>", "&+", "&-", "&*", "&<<", "&>>"] {
            try assertSwaps(1, in: "for index in 0 OP count \(calculation) 2 {}")
            try assertSwaps(1, in: "for index in 1 \(calculation) 2 OP count {}")
        }
    }

    // An operator before the range takes it, wherever the whole is.
    func test_aRangeAnotherOperatorTakes_isLeftAlone_whereARangeAloneIsSwapped() throws {
        for code in [
            "for index in range ?? 0 OP count {}",
            "for index in isOn ? 0 OP 1 : 0 OP 2 {}",
            "_ = items[isOn ? 0 OP 1 : 0 OP 2]",
            "_ = (range ?? 0 OP 9).contains(1)",
            "_ = Array(0 OP count as Range<Int>)",
            "_ = (range ?? (0 OP 9)).contains(1)",
            "_ = range ?? (0 OP 9) ~= count",
            "_ = range == (0 OP 9)",
        ] {
            try assertSwaps(0, in: code)
        }
    }

    // Each would compile with one of the two operators only, or is left alone for the reason beside it.
    func test_aRangeIsLeftAlone_whereASwapMayNotCompile() throws {
        for code in [
            "let range = 0 OP count",
            "let range: Range<Int> = 0 OP count",
            "range = 0 OP count",
            "return 0 OP count",
            "return (0 OP count)",
            "_ = items.map { 0 OP $0 }",
            "_ = [0 OP count]",
            "_ = (0 OP count, 1)",
            "_ = (range: 0 OP count)",
            "_ = range == 0 OP count",
            "_ = 0 OP count == range",
            "_ = isOn ? 0 OP 1 : 0 OP 2",
            "_ = range ?? 0 OP count",
            "_ = range ?? 0 OP 9 ~= count",
            "_ = range <> 0 OP 9 ~= count",
            "_ = 0 OP count as Range<Int>",
            "_ = 0 OP count <> range",
            "_ = count ~= 0 OP 9",
            "Slider(value: value, in: 0 OP 1)",
            "text.lineLimit(2 OP 4)",
            "ForEach(0 OP 8) { _ in }",
            "print(0 OP 9)",
            "items.append(0 OP 9)",
            "_ = IndexSet(0 OP 9)",
            "_ = pages[in: 0 OP 9]",
            "_ = pages[0 OP 9, 1]",
            "switch pages(0 OP 9) { default: break }",
            "for page in pages(0 OP 9) {}",
            "for page in pages where range == 0 OP 9 {}",
            "_ = (0 OP 9).clamped(to: range)",
            "_ = (start OP end).formatted()",
        ] {
            try assertSwaps(0, in: code)
        }
    }

    // Its bounds are the same whichever operator made it, so no test could tell the mutant apart.
    func test_aRangeAskedForItsBounds_isLeftAlone() throws {
        try assertSwaps(0, in: "_ = (0 OP 9).upperBound")
        try assertSwaps(0, in: "_ = (0 OP 9).lowerBound")
    }

    // A run's verdict on such a mutant would be chance.
    func test_aRangeForARandomValue_isLeftAlone() throws {
        try assertSwaps(0, in: "_ = Int.random(in: 0 OP 9)")
        try assertSwaps(0, in: "_ = (0 OP 9).randomElement()")
    }

    func test_aRangeWithOneEnd_andAVariadicParameter_areLeftAlone() throws {
        let mutants = try mutants(of: """
        func pick(_ items: [Int], _ more: Int...) {
            use(items[2...], items[..<2], items[...2], items[...])
        }
        """)

        XCTAssertEqual(mutants.count, 0)
    }

    func test_eachRangeInAStatement_getsAMutantOfItsOwn() throws {
        let mutants = try mutants(of: """
        func pick(_ items: [Int]) -> [Int] {
            items[0..<(1...3).count]
        }
        """)

        XCTAssertEqual(
            mutants.map(\.syntaxMutation.description.trimmed).sorted(),
            ["items[0...(1...3).count]", "items[0..<(1..<3).count]"]
        )
    }

    // As ChangeArithmeticOperator does; `TokenAwareVisitorTests` has how the older operators differ.
    func test_aMutantIsPlacedAtItsOperator_andNamesItWithoutTheCommentBesideIt() throws {
        let mutant = try XCTUnwrap(mutants(of: """
        func pick(_ items: [Int]) {
            use(items[0
                /* before */ ..< /* the end */ 3])
        }
        """).first)

        XCTAssertEqual([mutant.position.line, mutant.position.column], [3, 22])
        XCTAssertEqual(mutant.snapshot.description, "changed ..< to ...")
        XCTAssertTrue(mutant.syntaxMutation.description.contains("/* before */ ... /* the end */ 3"))
    }

    // Whether `code`, whose `OP` stands for the operator, gets `count` mutants with each of the two.
    private func assertSwaps(_ count: Int, in code: String, file: StaticString = #filePath, line: UInt = #line) throws {
        for (before, after) in [("...", "..<"), ("..<", "...")] {
            let mutants = try mutants(of: "func check() throws {\n    \(code.replacing("OP", with: before))\n}")
                .filter { $0.snapshot.before == before && $0.snapshot.after == after }
            XCTAssertEqual(mutants.count, count, "\(before) in \(code)", file: file, line: line)
        }
    }

    private func mutants(of code: String) throws -> [MutationSchema] {
        let source = try sourceCode(code)
        let visitor = SwapRangeOperator.Visitor(sourceCodeInfo: .init(path: "/path/to/file", code: source))
        visitor.walk(source)
        return visitor.schemataMappings.mutationSchemata.sorted { $0.position.utf8Offset < $1.position.utf8Offset }
    }
}
