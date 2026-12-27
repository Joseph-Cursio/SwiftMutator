import XCTest

/// A `??` that is a branch or an element of a value, and the places that count only for a fallback with no type of its
/// own (#540). Which of these compile once replaced, and which don't, was checked with Swift 6.4.
extension ReplaceNilCoalescingOperatorTests {
    func test_aFallbackWithNoTypeOfItsOwn_inASwitchAPatternOrADestructuringBinding_isLeftAlone() throws {
        for code in [
            "func f() { switch mode ?? .fast { default: break } }",
            "func f() { switch (mode ?? .fast) { default: break } }",
            "func f() throws { switch try mode() ?? .make() { default: break } }",
            "func f() { let y = switch mode ?? .fast { default: 1 } }",
            "func f() { let (a, b) = pair ?? (nil, nil) }",
            "func f() { var (a, _) = pair ?? (.fast, 1) }",
            "func f() { let _ = mode ?? .fast }",
            "func f() { if case .fast = mode ?? .fast { use() } }",
            "func f() { guard case .fast = mode ?? .fast else { return } }",
            "func f() { while case .fast = mode ?? .fast { use() } }",
            "func f() { if case .fast? = mode ?? nil { use() } }",
            "func f() { if case let q? = mode ?? nil { use(q) } }",
            "func f() { if case .some(let q) = mode ?? nil { use(q) } }",
            "func f() { if case (.fast, 1) = (mode ?? .fast, count) { use() } }",
        ] {
            XCTAssertEqual(try values(in: code), [], code)
        }
    }

    func test_aFallbackWithATypeOfItsOwn_inASwitchAPatternOrADestructuringBinding_isReplaced() throws {
        for (code, value) in [
            ("func f() { switch count ?? 0 { default: break } }", "count ?? 0"),
            (#"func f() { switch name ?? "a" { default: break } }"#, #"name ?? "a""#),
            ("func f() { switch mode ?? other { default: break } }", "mode ?? other"),
            ("func f() { switch (count ?? 0, mode) { default: break } }", "count ?? 0"),
            ("func f() { let (a, b) = pair ?? (0, 1) }", "pair ?? (0, 1)"),
            ("func f() { let (a, b): (Int?, Int?) = pair ?? (nil, nil) }", "pair ?? (nil, nil)"),
            ("func f() { if case 0 = count ?? 0 { use() } }", "count ?? 0"),
            // The pattern, the loop or the binding gives the type.
            ("func f() { if case Mode.fast = mode ?? .fast { use() } }", "mode ?? .fast"),
            ("func f() { if case other = mode ?? .fast { use() } }", "mode ?? .fast"),
            ("func f() { if case (Mode.fast, 1) = (mode ?? .fast, count) { use() } }", "mode ?? .fast"),
            ("func f() { if case let q: Mode = mode ?? .fast { use(q) } }", "mode ?? .fast"),
            ("func f() { for y: Mode in modes ?? [] { use(y) } }", "modes ?? []"),
            ("func f() { for y: Mode in [mode ?? .fast] { use(y) } }", "mode ?? .fast"),
            ("func f() { for case Mode.fast in [mode ?? .fast] { use() } }", "mode ?? .fast"),
            ("struct S { @Modes var y = [mode ?? .fast] }", "mode ?? .fast"),
            // In a case, not the subject.
            ("func f() { switch mode { default: use(mode ?? .fast) } }", "mode ?? .fast"),
        ] {
            XCTAssertEqual(try values(in: code), [value], code)
        }
    }

    func test_aBranchOrAnElement_whoseOthersHaveNoTypeEither_isLeftAlone() throws {
        for value in [
            "on ? mode ?? .fast : .slow", "on ? .slow : mode ?? .fast", "on ? (mode ?? .fast) : .slow",
            "(on ? mode ?? .fast : .slow)", "on ? .slow : off ? mode ?? .fast : .slow",
            "on ? mode ?? .fast : off ? .slow : .fast", "on ? .slow : (off ? .slow : (mode ?? .fast))",
            "[mode ?? .fast]", "[mode ?? .fast, .slow]", "[.slow, (mode ?? .fast)]", "[[mode ?? .fast], []]",
            "[1: mode ?? .fast]", "[key: mode ?? .fast, other: .slow]", "[mode ?? .fast: 1, .slow: other]",
            "(mode ?? .fast, 1)", "(other, mode ?? .fast)", "(a: mode ?? .fast, b: other)",
            "[on ? mode ?? .fast : .slow]", "on ? [mode ?? .fast] : []", "[(mode ?? .fast, 1)]",
        ] {
            for code in Self.places(for: value) {
                XCTAssertEqual(try values(in: code), [], code)
            }
        }
    }

    /// Code with `value` in each of the places that give a part of it no type.
    private static func places(for value: String) -> [String] {
        [
            "func f() { let y = \(value) }",
            "func f() { let (a, b) = \(value) }",
            "func f() { if let y = \(value) { use(y) } }",
            "func f() { if case let y? = \(value) { use(y) } }",
            "func f() { switch \(value) { default: break } }",
            "func f() { for y in \(value) { use(y) } }",
            "func f() { run { [y = \(value)] in use(y) } }",
        ]
    }

    // One branch or element with a type gives it to the others, as `other` does here.
    func test_aBranchOrAnElement_besideOneThatHasAType_isReplaced() throws {
        for value in [
            "on ? mode ?? .fast : other", "on ? other : mode ?? .fast", "on ? .slow : off ? mode ?? .fast : other",
            "on ? mode ?? .fast : off ? other : .slow", "on ? other : (off ? .slow : (mode ?? .fast))",
            "[mode ?? .fast, other]", "[other, mode ?? .fast]", "[[mode ?? .fast], [other]]",
            "[1: mode ?? .fast, 2: other]", "[mode ?? .fast: 1, other: 2]", "[on ? mode ?? .fast : .slow, other]",
            "on ? [mode ?? .fast] : [other]", "[(mode ?? .fast, 1), (other, 2)]", "([mode ?? .fast, other], 1)",
            // Each part gives a type to the one in its own place.
            "[(mode ?? .fast, last), (other, nil)]", "[[mode ?? .fast: 1], [other: nil]]",
            "on ? (mode ?? .fast, last) : (other, nil)",
        ] {
            for code in Self.places(for: value) {
                XCTAssertEqual(try values(in: code), ["mode ?? .fast"], code)
            }
        }
        // Each gives the other its type, as only one is replaced at a time.
        XCTAssertEqual(
            try values(in: "func f() { let y = [mode ?? .fast, other ?? .slow] }"),
            ["mode ?? .fast", "other ?? .slow"]
        )
        XCTAssertEqual(
            try values(in: "func f() { let y = on ? mode ?? .fast : other ?? .slow }"),
            ["mode ?? .fast", "other ?? .slow"]
        )
    }

    // `let y = x ?? 0` is left alone, as `y` may have been a Double, but here the literal is only a part.
    func test_aLiteralWithATypeOfItsOwn_asABranchOrAnElement_isReplaced() throws {
        for value in ["on ? x ?? 0 : 1", "[x ?? 0]", "[1: x ?? 0]", "(x ?? 0, 1)"] {
            for code in Self.places(for: value) {
                XCTAssertEqual(try values(in: code), ["x ?? 0"], code)
            }
        }
        XCTAssertEqual(try values(in: "func f() { let (a, b) = (x ?? 0, y ?? 0) }"), ["x ?? 0", "y ?? 0"])
    }

    // `let y = [{}]` compiles.
    func test_aClosure_asABranchOrAnElementOrBesideOne_isReplaced() throws {
        for (value, term) in [
            ("[tap ?? {}]", "tap ?? {}"), ("(tap ?? {}, 1)", "tap ?? {}"), ("on ? tap ?? {} : nil", "tap ?? {}"),
            ("on ? tap ?? nil : { use() }", "tap ?? nil"),
        ] {
            for code in Self.places(for: value) {
                XCTAssertEqual(try values(in: code), [term], code)
            }
        }
        XCTAssertEqual(try values(in: "func f() { let _ = tap ?? {} }"), ["tap ?? {}"])
    }

    // `[.fast, .slow].contains(other)` compiles, and so may what a closure gives.
    func test_aBranchOrAnElement_ofAMembersBaseOrOfWhatAClosureGives_isReplaced() throws {
        for code in [
            "func f() { use([mode ?? .fast, .slow].contains(other)) }",
            "func f() { use([mode ?? .fast, .slow][0]) }",
            "func f() { use((on ? mode ?? .fast : .slow).count) }",
            "func f() { use(items.map { item in (item, mode ?? .fast) }) }",
            "func f() { use(items.map { item in use(item); return [mode ?? .fast] }) }",
        ] {
            XCTAssertEqual(try values(in: code), ["mode ?? .fast"], code)
        }
    }

    func test_aBranchOrAnElement_whereItsTypeIsGiven_isReplaced() throws {
        for code in [
            "func f() { let y: Mode = on ? mode ?? .fast : .slow }",
            "func f() { let y: [Mode] = [mode ?? .fast] }",
            "func f() { let y = [mode ?? .fast] as [Mode] }",
            "func f() { y = on ? mode ?? .fast : .slow }",
            "func f() { use([mode ?? .fast]) }",
            "func f() -> [Mode] { [mode ?? .fast] }",
            "func f() { let y = [mode ?? .fast] == others }",
            "func f() { let y = (mode ?? .fast) == .slow ? 1 : 2 }",
            "func f() { let y = [use(mode ?? .fast)] }",
        ] {
            XCTAssertEqual(try values(in: code), ["mode ?? .fast"], code)
        }
    }
}
