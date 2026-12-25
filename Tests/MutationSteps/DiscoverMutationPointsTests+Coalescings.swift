@testable import muterCore
import XCTest

extension DiscoverMutationPointsTests {
    /// Values whose `??` fallback already is what ReplaceReturnValue or ReplaceBooleanValue puts in their place, so
    /// that ReplaceNilCoalescing's mutant is the same code, with where that mutant goes.
    private var coalescedValues: [(code: String, mutant: String)] {
        [
            ("func f(n: () -> Int?) -> Int { return n() ?? 0 }\n", "return 0"),
            ("func f(b: () -> Bool?) -> Bool { return b() ?? false }\n", "return false"),
            ("func f(s: String?) -> String { s ?? \"\" }\n", "\"\""),
            ("func f(n: () -> Int?) -> Int? { return n() ?? .none }\n", "return .none"),
            ("func f(a: () -> [Int]?) -> [Int] { return a() ?? [Int]() }\n", "return [Int]()"),
            ("func f(d: () -> Double?) -> Double { return d() ?? .zero }\n", "return .zero"),
            ("func f(b: () -> Bool?) -> Bool { return b() ?? Bool() }\n", "return Bool()"),
            ("func f(b: () -> Bool?) -> Bool { return b() ?? .init() }\n", "return .init()"),
            ("func f(b: () -> Bool?) -> Bool { return b() ?? Bool(false) }\n", "return Bool(false)"),
            ("func f(b: () -> Bool?) -> Bool { return b() ?? !false }\n", "return !false"),
            ("extension Bool { func f(b: () -> Bool?) -> Bool { return b() ?? Self() } }\n", "return Self()"),
        ]
    }

    /// The same, with a `try` or an `unsafe` on the fallback or around the whole `??`, which changes neither.
    private var markedCoalescedValues: [(code: String, mutant: String)] {
        [
            ("func f(n: () -> Int?) -> Int { return n() ?? (unsafe 0) }\n", "return (unsafe 0)"),
            ("func f(n: () -> Int?) throws -> Int { return n() ?? (try 0) }\n", "return (try 0)"),
            ("func f(n: () -> Int?) -> Int { return n() ?? (try! (unsafe 0)) }\n", "return (try! (unsafe 0))"),
            ("func f(n: () -> Int?) -> Int { return n() ?? -(unsafe 0) }\n", "return -(unsafe 0)"),
            // A member may be unsafe, so the marker isn't over nothing without the call.
            (
                "func f(n: () -> Int?) -> Int? { return unsafe (n() ?? Optional.none) }\n",
                "return unsafe (Optional.none)"
            ),
            ("func f(n: () -> Int?) -> Int? { unsafe n() ?? Optional.none }\n", "unsafe Optional.none"),
        ]
    }

    /// The Bools among them.
    private var markedCoalescedBools: [(code: String, mutant: String)] {
        [
            ("func f(b: () -> Bool?) -> Bool { return b() ?? (unsafe false) }\n", "return (unsafe false)"),
            ("func f(b: () -> Bool?) throws -> Bool { return b() ?? (try true) }\n", "return (try true)"),
            ("func f(b: () -> Bool?) -> Bool { return (b() ?? ((unsafe (false)))) }\n", "return (((unsafe (false))))"),
        ]
    }

    // ReplaceNilCoalescing's fallback stands for ReplaceReturnValue's empty value and ReplaceBooleanValue's literal
    // when they are the fallback, so each such value gets that mutant once; `b() ?? false` keeps its `true`, and
    // FlipBooleanLiteral's `b() ?? true`.
    func test_aCoalescingWhoseFallbackIsTheValuesReplacement_getsOneMutantOfIt() async throws {
        let expected: [[MutationOperator.Id]] = [
            [.replaceNilCoalescing],
            [.replaceNilCoalescing, .replaceBooleanValue, .flipBooleanLiteral],
            [.replaceNilCoalescing],
            [.replaceNilCoalescing],
            [.replaceNilCoalescing],
            [.replaceNilCoalescing],
            [.replaceNilCoalescing, .replaceBooleanValue],
            [.replaceNilCoalescing, .replaceBooleanValue],
            [.replaceNilCoalescing, .replaceBooleanValue, .flipBooleanLiteral],
            [.replaceNilCoalescing, .replaceBooleanValue, .flipBooleanLiteral],
            [.replaceNilCoalescing, .replaceBooleanValue],
        ]
        XCTAssertEqual(coalescedValues.count, expected.count)
        for ((code, mutant), operators) in zip(coalescedValues, expected) {
            let schemata = try await schemata(discoveredIn: code, by: .allOperators)
            XCTAssertEqual(
                schemata.map(\.mutationOperatorId).sorted { $0.rawValue < $1.rawValue },
                operators.sorted { $0.rawValue < $1.rawValue },
                code
            )
            XCTAssertEqual(schemata.filter { $0.syntaxMutation.trimmedDescription == mutant }.count, 1, code)
        }
    }

    // `Int` in this file is its own type, whose `zero` isn't known to be 0.
    func test_aCoalescingWhoseFallbackIsAMemberOfTheFilesOwnType_getsBothMutants() async throws {
        let schemata = try await schemata(
            discoveredIn: """
            enum Int { static let zero: Swift.Int = 7 }
            func f(n: () -> Swift.Int?) -> Swift.Int { return n() ?? Int.zero }

            """,
            by: .allOperators
        )
        XCTAssertEqual(
            schemata.map(\.syntaxMutation.trimmedDescription).sorted(),
            ["return 0", "return Int.zero"]
        )
    }

    func test_aCoalescingWhoseFallbackIsMarked_getsOneMutantOfTheValuesReplacement() async throws {
        let tables: [(values: [(code: String, mutant: String)], operators: Set<MutationOperator.Id>)] = [
            (markedCoalescedValues, [.replaceNilCoalescing]),
            (markedCoalescedBools, [.replaceNilCoalescing, .replaceBooleanValue, .flipBooleanLiteral]),
        ]
        for (values, operators) in tables {
            for (code, mutant) in values {
                let schemata = try await schemata(discoveredIn: code, by: .allOperators)
                XCTAssertEqual(schemata.count, operators.count, code)
                XCTAssertEqual(Set(schemata.map(\.mutationOperatorId)), operators, code)
                XCTAssertEqual(schemata.filter { $0.syntaxMutation.trimmedDescription == mutant }.count, 1, code)
            }
        }
    }

    // ReplaceNilCoalescing leaves these alone, as the marker would cover nothing, so there is nothing to leave to it.
    func test_aMarkedCoalescingThatGetsNoMutantOfItsOwn_keepsTheOthersMutants() async throws {
        let bools = try await schemata(
            discoveredIn: "func f(b: () -> Bool?) -> Bool { return unsafe (b() ?? false) }\n",
            by: .allOperators
        )
        XCTAssertEqual(
            bools.map(\.mutationOperatorId), [.replaceBooleanValue, .flipBooleanLiteral, .replaceBooleanValue]
        )
        let numbers = try await schemata(
            discoveredIn: "func f(n: () -> Int?) -> Int { return unsafe n() ?? 0 }\n",
            by: .allOperators
        )
        XCTAssertEqual(numbers.map(\.mutationOperatorId), [.replaceReturnValue])
    }

    // A comment on a line that starts with the `??` leaves out ReplaceNilCoalescing's mutant, though the term starts on
    // the line before, so nothing would stand for the value's own.
    func test_aCoalescingWhoseOperatorACommentLeavesOut_keepsTheOthersMutants() async throws {
        let comments = [
            (before: "// muter:disable-next-line", after: ""),
            (before: "// muter:disable", after: "// muter:enable"),
        ]
        for (before, after) in comments {
            for fallback in ["0", "(unsafe 0)", "7"] {
                let code = "func f() -> Int {\n    return n()\n        \(before)\n        "
                    + "?? \(fallback)\n    \(after)\n}\n"
                let schemata = try await schemata(discoveredIn: code, by: .allOperators)
                XCTAssertEqual(schemata.map(\.mutationOperatorId), [.replaceReturnValue], code)
                XCTAssertEqual(schemata.map(\.snapshot.after), ["0"], code)
            }
            for fallback in ["false", "(unsafe false)", "Bool()"] {
                let code = "func f() -> Bool {\n    return (\n        b()\n            \(before)\n            "
                    + "?? \(fallback)\n        \(after)\n    )\n}\n"
                let schemata = try await schemata(discoveredIn: code, by: .allOperators)
                XCTAssertEqual(schemata.map(\.mutationOperatorId), [.replaceBooleanValue, .replaceBooleanValue], code)
                XCTAssertEqual(schemata.map(\.snapshot.after), ["true", "false"], code)
            }
        }
    }

    // Without ReplaceNilCoalescing, as under `skipOperators`, the others keep their mutants.
    func test_aCoalescingWhoseFallbackIsTheValuesReplacement_keepsTheOthersMutantsWithoutReplaceNilCoalescing()
        async throws {
        let others = MutationOperatorList.allOperators.filter { $0 != .replaceNilCoalescing }
        let expected: [[MutationOperator.Id]] = [
            [.replaceReturnValue],
            [.replaceBooleanValue, .flipBooleanLiteral, .replaceBooleanValue],
            [.replaceReturnValue],
            [.replaceReturnValue],
            [.replaceReturnValue],
            [.replaceReturnValue],
            [.replaceBooleanValue, .replaceBooleanValue],
            [.replaceBooleanValue, .replaceBooleanValue],
            [.replaceBooleanValue, .flipBooleanLiteral, .replaceBooleanValue],
            [.replaceBooleanValue, .flipBooleanLiteral, .replaceBooleanValue],
            [.replaceBooleanValue, .replaceBooleanValue],
        ]
        XCTAssertEqual(coalescedValues.count, expected.count)
        for ((code, _), operators) in zip(coalescedValues, expected) {
            let schemata = try await schemata(discoveredIn: code, by: others)
            XCTAssertEqual(schemata.map(\.mutationOperatorId), operators, code)
        }
    }

    // A first `??` falls back on the second, not on the constant at the end, so no other mutant is just that constant.
    func test_aChainOfCoalescingsThatEndsInAConstantBool_keepsBothBools() async throws {
        for constant in ["false", "Bool()", "Self()"] {
            let code = "extension Bool { func f(b: () -> Bool?) -> Bool { return b() ?? b() ?? \(constant) } }\n"
            let schemata = try await schemata(discoveredIn: code, by: [.replaceNilCoalescing, .replaceBooleanValue])
            let bools = schemata.filter { $0.mutationOperatorId == .replaceBooleanValue }
            XCTAssertEqual(bools.map(\.snapshot.after), ["true", "false"], constant)
        }
    }

    // A fallback other than the value's replacement is a mutant of its own.
    func test_aCoalescingWithAnotherFallback_keepsBothMutants() async throws {
        let code = "func f(n: () -> Int?) -> Int { return n() ?? 1 }\n"
        let schemata = try await schemata(discoveredIn: code, by: .allOperators)
        XCTAssertEqual(
            Set(schemata.map(\.mutationOperatorId)),
            [.replaceNilCoalescing, .replaceReturnValue],
            code
        )
    }

    // `--mutant` discovers every operator, and must still find the mutant a run without ReplaceNilCoalescing reported.
    func test_aMutantNamed_findsTheReplacedValueOfACoalescing() async throws {
        let returned = try await mutants(named: "1:39 ReplaceReturnValue", in: coalescedValues[0].code)
        XCTAssertEqual(returned.map(\.mutationOperatorId), [.replaceReturnValue])
        XCTAssertEqual(returned.map(\.snapshot.after), ["0"])

        let replaced = try await mutants(named: "1:53 ReplaceBooleanValue", in: coalescedValues[1].code)
        XCTAssertEqual(replaced.map(\.mutationOperatorId), [.replaceBooleanValue])
        XCTAssertEqual(replaced.map(\.snapshot.after), ["false"])
    }

    /// The mutants discovery finds in `code` with `list`, in the order of the file.
    private func schemata(discoveredIn code: String, by list: MutationOperatorList) async throws -> [MutationSchema] {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).swift")
        try code.write(to: file, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }
        state.sourceFileCandidates = [file.path]
        state.mutationOperatorList = list
        state.apply(try await sut.run(with: state))
        return state.mutationMapping.flatMap(\.mutationSchemata)
    }
}
