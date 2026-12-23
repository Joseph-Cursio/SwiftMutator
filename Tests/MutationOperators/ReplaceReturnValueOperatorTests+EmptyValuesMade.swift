import XCTest

/// An empty value that isn't written as a literal, #471.
extension ReplaceReturnValueOperatorTests {
    // That mutant would change nothing. Each was compiled, and equals the literal.
    func test_aValueMadeEmptyByItsTypesInitializer_isLeftAlone() throws {
        for (type, values) in [
            ("[Int]", ["[Int]()", "[Int].init()", "Array()", "Array<Int>()", "Swift.Array<Int>()", ".init()"]),
            ("Array<Int>", ["Array.init()"]),
            ("[[Int]]", ["[[Int]]()"]),
            ("[(Int, Int?)]", ["[(Int, Int?)]()"]),
            ("Set<Int>", ["Set()", "Set<Int>()", ".init()", "([])", "(Set())"]),
            ("[String: [Int]]", ["[String: [Int]]()", "Dictionary()", "Dictionary<String, [Int]>()", ".init()"]),
            ("String", ["String()", "String.init()", "Swift.String()", ".init()", "unsafe String()"]),
            ("Substring", ["Substring()", ".init()"]),
            ("Int", ["Int()", ".init()", "Int.init()", "try Int()"]),
            ("CGFloat", ["CGFloat()"]),
        ] {
            for value in values {
                XCTAssertEqual(try self.values(in: "func f() -> \(type) { return \(value) }"), [], "\(value), \(type)")
            }
        }
    }

    func test_zeroByItsName_isLeftAlone() throws {
        for (type, value) in [
            ("Double", ".zero"), ("Double", "Double.zero"), ("Int", "Int.zero"), ("CGFloat", "CGFloat.zero"),
            ("Float", "Swift.Float.zero"), ("Double", "-Double.zero"), ("Int", "(.zero)"), ("UInt8", ".zero"),
        ] {
            XCTAssertEqual(try values(in: "func f() -> \(type) { return \(value) }"), [], "\(value), \(type)")
        }
    }

    // For an optional, `.init()` and `.zero` are the wrapped type's, not nil. An argument, a closure or another type's
    // name may give any value.
    func test_aValueNotKnownToBeEmpty_isReplaced() throws {
        for (type, value) in [
            ("Int?", ".init()"), ("Int?", ".zero"), ("[Int]?", "[Int]()"), ("String?", "String()"),
            ("[Int]", "Array(xs)"), ("[Int]", "[Int](xs)"), ("[Int]", "Array(repeating: 0, count: n)"),
            ("[Int]", "[Int]([1])"), ("[Int]", ".init(xs)"), ("[Int]", "Array { 1 }"), ("[Int]", "makeArray()"),
            ("String", "String(n)"), ("String", "Names.String()"), ("String", "name()"), ("Int", "Int(n)"),
            ("Int", "Row.zero"), ("Int", ".max"), ("Int", "Int.max"), ("Double", "Row.Double.zero"), ("Int", "zero"),
            ("Int", "zero()"), ("Int", "makes[0]()"), ("[String: Int]", "Dictionary(uniqueKeysWithValues: ps)"),
        ] {
            XCTAssertEqual(try values(in: "func f() -> \(type) { return \(value) }"), [value], "\(value), \(type)")
        }
    }

    // `Int` in the file is its own type, whose `zero` may be anything.
    func test_aNameTheFileDeclares_isNotTheStandardLibrarys() throws {
        XCTAssertEqual(
            try values(in: """
            enum Int { static let zero: Swift.Int = 7 }
            func f() -> Swift.Int { return Int.zero }
            func g() -> Swift.Int { return Swift.Int.zero }
            """),
            ["Int.zero"]
        )
        XCTAssertEqual(
            try values(in: """
            struct Double { static let zero: Swift.Double = -7 }
            func f() -> Swift.Double { return -Double.zero }
            """),
            ["-Double.zero"]
        )
    }

    // `~0` is -1.
    func test_onlyASignBeforeAZero_leavesItAZero() throws {
        for value in ["+0", "-0", "+Int.zero"] {
            XCTAssertEqual(try values(in: "func f() -> Int { return \(value) }"), [], value)
        }
        for value in ["~0", "~Int.zero"] {
            XCTAssertEqual(try values(in: "func f() -> Int { return \(value) }"), [value], value)
        }
    }
}
