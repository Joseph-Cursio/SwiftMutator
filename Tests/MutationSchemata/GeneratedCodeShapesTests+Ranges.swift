@testable import muterCore
import XCTest

extension GeneratedCodeShapesTests {
    /// Each kind of place SwapRangeOperator swaps a range in, one to a line, all compiled together. Some are run too,
    /// each switched on by itself.
    func test_theGeneratedCodeBuildsForSwappedRanges() throws {
        leftOutOperators = MutationOperatorList.allOperators.filter { $0 != .swapRange }
        let main = driver("""
        everyWay([1, 2, 3, 4], "range", 2)
        print(total([5, 10, 20], first: 2), middle("range"), kind(9), status(.failed(499, "")), isTeen(20),
              Limits.digits.count, Limits().first, counted())
        """)
        let compiled = try compileMutated(["Ranges.swift": Self.rangesCode], plain: ["main.swift": main])

        let ranges = Self.rangesCode.split(separator: "\n").filter { $0.contains("...") || $0.contains("..<") }
        XCTAssertEqual(compiled.mutants(in: "Ranges.swift").count, ranges.count, "each line's range")

        let original = ["15", "ang", "digit", "client", "false", "10", "3", "4"]
        let printed = { (output: String) in output.split { $0 == " " || $0 == "\n" }.map(String.init) }
        XCTAssertEqual(try printed(run(compiled.program).output), original, "no mutant named")
        for (index, (text, value)) in [
            ("in 0..<count", "35"), ("[start..<end]", "ange"), ("case 0...9:", "other"),
            ("case .failed(400...499, _)", "unknown"), ("13..<20 ~= age", "true"), ("static let digits", "11"),
            ("var first", "2"), ("limit: Int", "5"),
        ].enumerated() {
            let schema = try XCTUnwrap(compiled.mutants(in: "Ranges.swift", onTheLineHolding: text).first, text)
            var expected = original
            expected[index] = value
            XCTAssertEqual(try printed(run(compiled.program, switchingOn: schema.id).output), expected, text)
        }
    }

    private static let rangesCode = """
    import Foundation

    enum Reply { case failed(Int, String), done }

    struct Limits {
        static let digits = Array(0..<10)
        var first = Set(1...3).count
    }

    func total(_ prices: [Int], first count: Int) -> Int {
        var sum = 0
        for index in 0..<count { sum += prices[index] }
        return sum
    }

    func middle(_ text: String) -> Substring {
        let start = text.index(after: text.startIndex)
        let end = text.index(before: text.endIndex)
        return text[start..<end]
    }

    func kind(_ value: Int) -> String {
        switch value {
        case 0...9: return "digit"
        default: return "other"
        }
    }

    func status(_ reply: Reply) -> String {
        if case .failed(400...499, _) = reply { return "client" }
        return "unknown"
    }

    func isTeen(_ age: Int) -> Bool {
        13..<20 ~= age
    }

    func counted(_ limit: Int = (0..<4).count) -> Int { limit }

    func everyWay(_ items: [Int], _ text: String, _ count: Int) {
        var copy = items
        for index in (0..<count).reversed() where index > 9 { copy[index] = 0 }
        copy[0..<count] = [7]
        copy.append(contentsOf: 0..<count)
        copy.replaceSubrange(0..<count, with: [])
        copy.removeSubrange(0..<count)
        _ = Data([1, 2, 3])[0..<count]
        _ = items.withUnsafeBufferPointer { buffer in buffer[0..<count].count }
        _ = (0.0...1.0).contains(0.5)
        _ = ("a"..."z").contains(text)
        _ = (0..<count).overlaps(copy.indices)
        _ = (0..<count).lazy.map { $0 + 1 }.first
        _ = ContiguousArray(0..<count)
        _ = zip(items, 0..<count)
        _ = IndexSet(integersIn: 0..<count)
        _ = NSRange(text.startIndex..<text.index(after: text.startIndex), in: text)
        _ = (0..<count) ~= 1
        if case (0..<9)? = items.first { copy = [] }
        guard case 0...9 = count else { return }
        switch (count, items.count) {
        case (0...1, _): break
        case (_, (8...9)): break
        default: break
        }
    }
    """
}
