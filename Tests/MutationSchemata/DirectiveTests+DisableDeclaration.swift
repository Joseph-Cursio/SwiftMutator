@testable import muterCore
import XCTest

extension DirectiveTests {
    // MARK: - disable-declaration

    func test_disableDeclaration_leavesOutTheFunctionBelow_andNothingAfter() throws {
        let code = """
        // muter:disable-declaration
        func f() {
            g(true)
        }

        func h() {
            g(true)
        }
        """
        XCTAssertEqual(try lines(in: code), [7])
    }

    func test_disableDeclaration_seesPastDocCommentsAttributesAndModifiers() throws {
        for header in [
            "/// Does f.\n// muter:disable-declaration\n@MainActor public func f() {",
            "// muter:disable-declaration\n/// Does f.\n@MainActor public func f() {",
            "@MainActor\n// muter:disable-declaration\npublic func f() {",
            "@MainActor public\n// muter:disable-declaration\nfunc f() {",
        ] {
            let code = "\(header)\n    g(true)\n}\n\nfunc h() {\n    g(true)\n}"
            XCTAssertEqual(try changes(in: code).count, 1, header)
        }
    }

    func test_disableDeclaration_leavesOutATypesMembers() throws {
        let code = """
        // muter:disable-declaration
        struct S {
            var a = true
            func f() { g(true) }
        }
        extension S {
            func h() { g(true) }
        }
        """
        XCTAssertEqual(try lines(in: code), [7])
    }

    func test_disableDeclaration_leavesOutOneMember() throws {
        let code = """
        struct S {
            var a = true
            // muter:disable-declaration
            var b: Bool { g(true) }
            init() { g(true) }
            // muter:disable-declaration
            subscript(i: Int) -> Bool { g(true) }
        }
        """
        XCTAssertEqual(try lines(in: code), [2, 5])
    }

    func test_disableDeclaration_leavesOutOneAccessor() throws {
        for (accessors, expected) in [
            ("// muter:disable-declaration\n        get { g(true) }\n        set { g(true) }", [5]),
            ("get { g(true) }\n        // muter:disable-declaration\n        set { g(true) }", [3]),
            ("get { g(true) }\n        // muter:disable-declaration\n        nonmutating set { g(true) }", [3]),
            ("get { g(true) } // muter:disable-declaration\n        set { g(true) }", [4]),
        ] {
            let code = "struct S {\n    var a: Bool {\n        \(accessors)\n    }\n}"
            XCTAssertEqual(try lines(in: code), expected, accessors)
        }
    }

    func test_disableDeclaration_leavesOutOneObserver() throws {
        let code = """
        struct S {
            var b = false {
                // muter:disable-declaration
                willSet { g(true) }
                didSet { g(true) }
            }
        }
        """
        XCTAssertEqual(try lines(in: code), [2, 5])
    }

    func test_disableDeclaration_leavesOutOneEnumCase() throws {
        let code = """
        enum E {
            // muter:disable-declaration
            case a(flag: Bool = true)
            case b(flag: Bool = true)
        }
        """
        XCTAssertEqual(try lines(in: code), [4])
    }

    func test_disableDeclaration_leavesOutEveryCaseOfOneCaseDeclaration() throws {
        let code = """
        enum E {
            // muter:disable-declaration
            case a(flag: Bool = true), c(flag: Bool = true)
            case b(flag: Bool = true)
        }
        """
        XCTAssertEqual(try lines(in: code), [4])
    }

    func test_disableDeclaration_besideCode_leavesOutTheDeclarationOnThatLine() throws {
        let code = """
        func f() { // muter:disable-declaration
            g(true)
        }
        let a = true // muter:disable-declaration
        let b = true
        """
        XCTAssertEqual(try lines(in: code), [5])
    }

    func test_disableDeclaration_aboveALocalDeclaration_leavesOutThatOne() throws {
        let code = """
        func f() {
            // muter:disable-declaration
            let a = items.map { g(true) }
            g(true)
        }
        """
        XCTAssertEqual(try lines(in: code), [4])
    }

    func test_disableDeclaration_aboveAStatement_leavesOutThatStatement() throws {
        let code = """
        func f() {
            // muter:disable-declaration
            if a {
                g(true)
            }
            g(true)
        }
        """
        XCTAssertEqual(try lines(in: code), [6])
    }

    // The first term of an expression used to be all it left out, as the terms are a list.
    func test_disableDeclaration_onAStatementThatStartsWithAnOperand_leavesOutThatStatement() throws {
        for line in ["x = a && b", "_ = a && b", "a && b"] {
            let above = "func f() {\n    // muter:disable-declaration\n    \(line)\n    x = a && b\n}"
            XCTAssertEqual(try lines(in: above, by: .logicalOperator), [4], line)

            let beside = "func f() {\n    \(line) // muter:disable-declaration\n    x = a && b\n}"
            XCTAssertEqual(try lines(in: beside, by: .logicalOperator), [3], line)
        }
    }

    // The clause or closure starts there, and the ones after it don't.
    func test_disableDeclaration_onOneOfAStatementsBlocks_leavesOutThatBlockAlone() throws {
        for (first, second, third) in [
            ("catch A { g(true) }", "catch B { g(true) }", "catch { g(true) }"),
            ("one: { g(true) }", "two: { g(true) }", "three: { g(true) }"),
        ] {
            let opening = first.hasPrefix("catch") ? "do" : "h"
            let above = "// muter:disable-declaration"
            let start = "func f() {\n    \(opening) { g(true) }"
            XCTAssertEqual(try lines(in: "\(start)\n\(above)\n\(first)\n\(second)\n\(third)\n}"), [2, 5, 6], first)
            XCTAssertEqual(try lines(in: "\(start)\n\(first) \(above)\n\(second)\n\(third)\n}"), [2, 4, 5], first)
            XCTAssertEqual(try lines(in: "\(start)\n\(first)\n\(above)\n\(second)\n\(third)\n}"), [2, 3, 6], first)
        }
    }

    func test_disableDeclaration_aboveAnIfConfig_leavesOutAllOfIt() throws {
        let code = """
        // muter:disable-declaration
        #if os(macOS)
        func f() { g(true) }
        #else
        func f() { g(true) }
        #endif
        func h() { g(true) }
        """
        XCTAssertEqual(try lines(in: code), [7])
    }

    func test_aDisableInsideADisabledDeclaration_stillRunsToItsEnable() throws {
        let code = """
        // muter:disable-declaration
        func f() {
            // muter:disable
            g(true)
        }
        func h() { g(true) }
        // muter:enable
        func k() { g(true) }
        """
        XCTAssertEqual(try lines(in: code), [8])
    }

    func test_disableDeclaration_coversEveryOperator() throws {
        let code = """
        // muter:disable-declaration
        func f(a: Int, b: Bool) -> Int {
            if a == 1 && b { work() }
            let c = b ? a + 1 : a - 1
            return c
        }
        """
        for id in MutationOperator.Id.allCases {
            XCTAssertEqual(try changes(in: code, by: id), [], "\(id)")
        }
    }
}
