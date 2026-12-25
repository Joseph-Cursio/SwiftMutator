# Living documentation of what SwiftMutator does, run as tests by muterSpecs: see Specs/README.md.
# Every Then below was checked against the code on 2026-12-18 by running it, including the scenarios no XCTest pins.

@operator:ReplaceBooleanValue
Feature: ReplaceBooleanValue replaces a Bool value with true, and in a second mutant with false

  The pair survives unless the tests see the value both ways. A value such as `items.isEmpty` holds no comparison,
  connector or literal, so no other operator mutates it.

  Rule: Each Bool value gets two mutants, true and false

    Scenario: A returned Bool becomes true, and in a second mutant false
      Given the Swift file:
        """swift
        func isIdle() -> Bool {
            return items.isEmpty
        }
        """
      When ReplaceBooleanValue looks for mutants
      Then the changes are:
        | line | before        | after | description                  |
        | 2    | items.isEmpty | true  | replaced the Bool with true  |
        | 2    | items.isEmpty | false | replaced the Bool with false |
      And the mutated code is:
        | return true  |
        | return false |

    Scenario: In a run, no other operator mutates a value that holds no operator and no literal
      Given the Swift file:
        """swift
        func isIdle() -> Bool {
            return items.isEmpty
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ReplaceBooleanValue |
        | ReplaceBooleanValue |

  Rule: A value is what a body returns, or what a let or var starts as

    Scenario Outline: <value> counts as the value of <place>
      Given the Swift file:
        """swift
        <code>
        """
      When ReplaceBooleanValue looks for mutants
      Then the changes are:
        | before  | after |
        | <value> | true  |
        | <value> | false |

      Examples:
        | place                          | value    | code                                                                  |
        | a return                       | check()  | func f() -> Bool { log(); return check() }                            |
        | a function's one expression    | check()  | func f() -> Bool { check() }                                          |
        | a getter's one expression      | isOn     | struct S { var isReady: Bool { isOn } }                               |
        | a return in a getter           | isOn     | struct S { var isReady: Bool { log(); return isOn } }                 |
        | a get accessor, not its setter | isOn     | struct S { var isReady: Bool { get { isOn } set { isOn = !isOff } } } |
        | a subscript                    | items[i] | struct S { subscript(i: Int) -> Bool { items[i] } }                   |
        | a closure that writes its type | check(x) | func f() { items.filter { (x: Int) -> Bool in check(x) } }            |
        | a local let                    | check()  | func f() { let ok: Bool = check() }                                   |
        | a local var                    | check()  | func f() { var ok: Bool = check() }                                   |
        | a stored property              | check()  | struct S { var ok: Bool = check() }                                   |
        | a static property              | check()  | struct S { static let ok: Bool = check() }                            |
        | a global                       | check()  | let ok: Bool = check()                                                |

    Scenario: Each return of a body gets its own pair
      Given the Swift file:
        """swift
        func f() -> Bool {
            if isFull { return check(a) }
            return check(b)
        }
        """
      When ReplaceBooleanValue looks for mutants
      Then the changes are:
        | line | before   | after |
        | 2    | check(a) | true  |
        | 2    | check(a) | false |
        | 3    | check(b) | true  |
        | 3    | check(b) | false |

    Scenario: Each name of a let that starts as a Bool gets its own pair
      Given the Swift file:
        """swift
        func f() {
            let isSmall = a < b, size = c, isHidden = !isVisible
        }
        """
      When ReplaceBooleanValue looks for mutants
      Then the changes are:
        | before     | after |
        | a < b      | true  |
        | a < b      | false |
        | !isVisible | true  |
        | !isVisible | false |

    Scenario: A return belongs to the innermost function or closure around it
      Given the Swift file:
        """swift
        func f() -> Bool {
            let found = items.filter { item in
                return item.isReady
            }
            func count() -> Int { return items.count }
            return found.isEmpty
        }
        """
      When ReplaceBooleanValue looks for mutants
      Then the changes are:
        | line | before        | after |
        | 6    | found.isEmpty | true  |
        | 6    | found.isEmpty | false |

    Scenario Outline: <case> is left alone
      Given the Swift file:
        """swift
        <code>
        """
      When ReplaceBooleanValue looks for mutants
      Then there are no mutants

      Examples:
        | case                             | code                                                 |
        | a condition                      | func f() { if a < b { work() } }                     |
        | an if let                        | func f() { if let x = a < b { work() } }             |
        | a guard let                      | func f() { guard let x = a < b else { return } }     |
        | a case let                       | func f() { if case let x = a < b { work() } }        |
        | a tuple of names                 | func f() { let (x, y) = (a < b, c) }                 |
        | an underscore                    | func f() { let _ = a < b }                           |
        | an assignment                    | func f() { x = a < b }                               |
        | an argument                      | func f() { work(a < b) }                             |
        | a default argument               | func f(x: Bool = a < b) {}                           |
        | a last expression with no return | func f() -> Bool { log(); stop() }                   |
        | what an initializer returns      | struct S { init?() { return nil } }                  |
        | what a didSet holds              | struct S { var x: Bool { didSet { isOn = a < b } } } |

    # Mostly predicates passed to filter, sorted or contains, each of which would add a pair.
    Scenario Outline: A closure that doesn't write its return type is left alone, as in <code>
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When ReplaceBooleanValue looks for mutants
      Then there are no mutants

      Examples:
        | code                                       |
        | items.filter { $0 > 1 }                    |
        | items.filter { x in return x > 1 }         |
        | items.sorted { (a: Int, b: Int) in a < b } |

    # The closure itself isn't replaced, but the value that calls it is.
    Scenario: A call given such a closure is still a value
      Given the Swift file:
        """swift
        func f() -> Bool { items.contains { $0.isReady } }
        """
      When ReplaceBooleanValue looks for mutants
      Then the mutated code is:
        | true  |
        | false |

    # Pinned by no XCTest. By itself the mutant's closure would take no argument, and not compile where one is passed.
    # In a run it builds, as the switch keeps the original line, and its $0, in the closure beside it.
    Scenario: A let that holds a closure's only $0 gets its pair
      Given the Swift file:
        """swift
        func f() {
            items.map { let isBig = $0 > 1; return isBig }
        }
        """
      When ReplaceBooleanValue looks for mutants
      Then the mutated code is:
        | let isBig = true; return isBig  |
        | let isBig = false; return isBig |

  Rule: The code has to show that the value is a Bool

    SwiftMutator reads the syntax, which has no types. So either the type is written as `Bool`, or the last thing the
    value works out is a comparison, `&&`, `||` or `!`.

    Scenario Outline: Under a type written as <type>, a value needs no operator to count
      Given the Swift file:
        """swift
        func f() -> <type> { check() }
        """
      When ReplaceBooleanValue looks for mutants
      Then the mutated code is:
        | true  |
        | false |

      Examples:
        | type       |
        | Bool       |
        | Swift.Bool |
        | (Bool)     |

    Scenario Outline: Under <type>, a value with no operator doesn't count
      Given the Swift file:
        """swift
        func f() -> <type> { check() }
        """
      When ReplaceBooleanValue looks for mutants
      Then there are no mutants

      Examples:
        | type           |
        | Bool?          |
        | Optional<Bool> |
        | some Equatable |
        | Flag           |
        | Int            |

    Scenario: With no type written, a value with no operator doesn't count
      Given the Swift file:
        """swift
        func f() { let isIdle = items.isEmpty }
        """
      When ReplaceBooleanValue looks for mutants
      Then there are no mutants

    Scenario Outline: With no type written, <value> counts
      Given the Swift file:
        """swift
        func f() { let x = <value> }
        """
      When ReplaceBooleanValue looks for mutants
      Then the changes are:
        | before  | after |
        | <value> | true  |
        | <value> | false |

      Examples:
        | value      |
        | a == b     |
        | a != b     |
        | a < b      |
        | a <= b     |
        | a > b      |
        | a >= b     |
        | a === b    |
        | a !== b    |
        | a && b     |
        | !isVisible |
        | a + 1 < b  |
        | a < b + 1  |

    # In a scenario of its own, as || ends a table's cell.
    Scenario: With no type written, a || b counts
      Given the Swift file:
        """swift
        func f() { let x = a || b }
        """
      When ReplaceBooleanValue looks for mutants
      Then the mutated code is:
        | let x = true  |
        | let x = false |

    Scenario Outline: With no type written, <value> doesn't count, as the last thing it works out isn't one of those
      Given the Swift file:
        """swift
        func f() { let x = <value> }
        """
      When ReplaceBooleanValue looks for mutants
      Then there are no mutants

      Examples:
        | value           |
        | a < b ? c : d   |
        | isOn ?? (a < b) |
        | check(a < b)    |
        | a + b           |
        | -a              |
        | value as Bool   |

    # The precedence of <=> isn't known, so nor is what is worked out last.
    Scenario: A value with an operator the standard library doesn't have counts only under a type written as Bool
      Given the Swift file:
        """swift
        func f() {
            let x = a == b <=> c
            let y: Bool = a == b <=> c
        }
        """
      When ReplaceBooleanValue looks for mutants
      Then the changes are:
        | line | before       | after |
        | 3    | a == b <=> c | true  |
        | 3    | a == b <=> c | false |

    Scenario Outline: A comparison counts under <type>, as an optional can hold its Bool
      Given the Swift file:
        """swift
        func f() { let x: <type> = a < b }
        """
      When ReplaceBooleanValue looks for mutants
      Then the changes are:
        | before | after |
        | a < b  | true  |
        | a < b  | false |

      Examples:
        | type           |
        | Bool?          |
        | Bool!          |
        | Optional<Bool> |

    # The operator is then an overload that gives that type, as a query builder's == does, and true isn't one.
    Scenario Outline: A comparison doesn't count under <type>
      Given the Swift file:
        """swift
        func f() -> <type> { a == b }
        """
      When ReplaceBooleanValue looks for mutants
      Then there are no mutants

      Examples:
        | type             |
        | Int              |
        | SQLExpression    |
        | Expression<Bool> |

    Scenario Outline: <marker> doesn't hide the operator after it
      Given the Swift file:
        """swift
        func f() async throws { let x = <marker> load() < b }
        """
      When ReplaceBooleanValue looks for mutants
      Then the mutated code is:
        | let x = true  |
        | let x = false |

      Examples:
        | marker    |
        | try       |
        | try!      |
        | await     |
        | try await |
        | unsafe    |

    Scenario: unsafe before parentheses doesn't hide the operator inside them
      Given the Swift file:
        """swift
        func f() { let x = unsafe (a && b) }
        """
      When ReplaceBooleanValue looks for mutants
      Then the mutated code is:
        | let x = true  |
        | let x = false |

    Scenario: try? hides the operator after it, as it gives an optional
      Given the Swift file:
        """swift
        func f() { let x = try? load() < b }
        """
      When ReplaceBooleanValue looks for mutants
      Then there are no mutants

  Rule: A literal, and an if or switch that gives a value, are left alone

    FlipBooleanLiteral flips a literal, and the one inside a constant such as !true or Bool(false). That does what one
    of this operator's pair would, and the other would change nothing, so no test could kill it.

    Scenario Outline: <value> is left alone
      Given the Swift file:
        """swift
        func f() -> Bool { return <value> }
        """
      When ReplaceBooleanValue looks for mutants
      Then there are no mutants

      Examples:
        | value                              |
        | true                               |
        | (false)                            |
        | try true                           |
        | unsafe true                        |
        | !true                              |
        | Bool(false)                        |
        | .init(true)                        |
        | Bool(!false)                       |
        | if a { b } else { c }              |
        | switch a { case 1: b; default: c } |

    Scenario Outline: In a run, <value> gets one mutant, which flips its literal
      Given the Swift file:
        """swift
        func f() -> Bool { return <value> }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | FlipBooleanLiteral |
      And the mutated code is:
        | return <mutated> |

      Examples:
        | value       | mutated    |
        | !true       | !false     |
        | Bool(false) | Bool(true) |

    Scenario: A return inside an if statement is replaced
      Given the Swift file:
        """swift
        func f() -> Bool {
            if isFull { return check() } else { return false }
        }
        """
      When ReplaceBooleanValue looks for mutants
      Then the changes are:
        | before  | after |
        | check() | true  |
        | check() | false |

  Rule: The whole value is replaced, and what is around it stays

    Scenario: The try and await before a value go with it
      Given the Swift file:
        """swift
        func f() async throws -> Bool {
            return try await load()
        }
        """
      When ReplaceBooleanValue looks for mutants
      Then the mutated code is:
        | return true  |
        | return false |

    Scenario: Comments on either side of a value stay
      Given the Swift file:
        """swift
        func f() -> Bool {
            return /* why */ a < b // because
        }
        """
      When ReplaceBooleanValue looks for mutants
      Then the mutated code is:
        | return /* why */ true // because  |
        | return /* why */ false // because |

    # return(a < b) would otherwise become returntrue.
    Scenario: A value that touches the keyword before it gets a space
      Given the Swift file:
        """swift
        func f() -> Bool { return(a < b) }
        """
      When ReplaceBooleanValue looks for mutants
      Then the mutated code is:
        | return true  |
        | return false |

  Rule: While RelationalOperatorReplacement is on, a value that is one comparison is left to it

    Its mutants of the comparison stand for the pair, so a comparison it gives no constant keeps the pair, and so does
    one in a run without that operator. relational_operator_replacement.feature shows the rule for a bare comparison,
    and for one under a `!`.

    Scenario Outline: In a run, <value> gets no pair
      Given the Swift file:
        """swift
        func f() async throws -> Bool { <value> }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |

      Examples:
        | value           |
        | (a != b)        |
        | try a == b      |
        | await (a == b)  |
        | unsafe (a == b) |
        | try !(a == b)   |

    Scenario: In a run, a let that starts as a comparison gets no pair either
      Given the Swift file:
        """swift
        func f() { let isSame = a == b }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |

    Scenario Outline: In a run, <value> keeps its pair, as no other operator mutates it
      Given the Swift file:
        """swift
        func f() -> Bool { <value> }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ReplaceBooleanValue |
        | ReplaceBooleanValue |

      Examples:
        | value      |
        | a === b    |
        | !(a !== b) |
        | !isVisible |

    Scenario Outline: In a run, <value> keeps its pair, as it isn't one comparison
      Given the Swift file:
        """swift
        func f() -> Bool { <value> }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ChangeLogicalConnector        |
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |
        | ReplaceBooleanValue           |
        | ReplaceBooleanValue           |

      Examples:
        | value          |
        | a == b && c    |
        | !(a == b && c) |

    Scenario Outline: In a run, a comparison no constant can replace keeps its pair, as with <case>
      Given the Swift file:
        """swift
        <code>
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | RelationalOperatorReplacement |
        | ReplaceBooleanValue           |
        | ReplaceBooleanValue           |

      Examples:
        | case                       | code                                                        |
        | an unknown operator        | func f() -> Bool { a <~> b == c }                           |
        | a closure's only use of $0 | let g: (Int) -> Void = { let isOne = $0 == 1; use = isOne } |

    # The swap of an operator that starts a line goes at the end of the line above, here after `x]`, the one line the
    # comment reaches. That leaves out all of the comparison's mutants. The value starts and ends on other lines.
    Scenario: In a run, a comparison whose mutants a comment leaves out keeps its pair
      Given the Swift file:
        """swift
        func f() -> Bool {
            return load[
                // muter:disable-next-line
                x]
                < b
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ReplaceBooleanValue |
        | ReplaceBooleanValue |

  Rule: Bool() is false already, so it gets only true, and !Bool() only false

    A second mutant would change nothing, and no test could kill it. FlipBooleanLiteral flips only literals, so the
    first is kept.

    Scenario Outline: <value> becomes only true
      Given the Swift file:
        """swift
        func f() -> Bool { return <value> }
        """
      When ReplaceBooleanValue looks for mutants
      Then the changes are:
        | before  | after |
        | <value> | true  |

      Examples:
        | value        |
        | Bool()       |
        | Swift.Bool() |
        | Bool.init()  |
        | .init()      |
        | (Bool())     |

    Scenario: !Bool() becomes only false
      Given the Swift file:
        """swift
        func f() -> Bool { return !Bool() }
        """
      When ReplaceBooleanValue looks for mutants
      Then the changes are:
        | before  | after |
        | !Bool() | false |

    Scenario Outline: <value> becomes true, and in a second mutant false
      Given the Swift file:
        """swift
        func f() -> Bool { return <value> }
        """
      When ReplaceBooleanValue looks for mutants
      Then the changes are:
        | before  | after |
        | <value> | true  |
        | <value> | false |

      Examples:
        | value         |
        | Bool(flag)    |
        | Bool(text)!   |
        | Bool.random() |

  Rule: While ReplaceNilCoalescing is on and mutates a value's ??, the literal it falls back on is left to it

    That operator's mutant of `b() ?? false` is `false`, the same code. Its mutant of `b() ?? Bool()` is `Bool()`, which
    is false as well.

    Scenario: In a run, a value that falls back on false gets only true
      Given the Swift file:
        """swift
        func f() -> Bool { return b() ?? false }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | FlipBooleanLiteral   |
        | ReplaceBooleanValue  |
        | ReplaceNilCoalescing |
      And the mutated code is:
        | return true        |
        | return false       |
        | return b() ?? true |

    # Pinned by no XCTest.
    Scenario: In a run, a value that falls back on true gets only false
      Given the Swift file:
        """swift
        func f() -> Bool { return b() ?? true }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | FlipBooleanLiteral   |
        | ReplaceBooleanValue  |
        | ReplaceNilCoalescing |
      And the mutated code is:
        | return true         |
        | return b() ?? false |
        | return false        |

    # Pinned by no XCTest.
    Scenario: In a run, parentheses around the literal make no difference
      Given the Swift file:
        """swift
        func f() -> Bool { return (b() ?? (false)) }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | FlipBooleanLiteral   |
        | ReplaceBooleanValue  |
        | ReplaceNilCoalescing |
      And the mutated code is:
        | return true            |
        | return ((false))       |
        | return (b() ?? (true)) |

    Scenario Outline: In a run, <marker> on the literal makes no difference
      Given the Swift file:
        """swift
        func f() throws -> Bool { return b() ?? (<marker> false) }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | FlipBooleanLiteral   |
        | ReplaceBooleanValue  |
        | ReplaceNilCoalescing |
      And the mutated code is:
        | return true                   |
        | return (<marker> false)       |
        | return b() ?? (<marker> true) |

      Examples:
        | marker |
        | try    |
        | unsafe |

    Scenario: By itself, ReplaceBooleanValue gives both
      Given the Swift file:
        """swift
        func f() -> Bool { return b() ?? false }
        """
      When ReplaceBooleanValue looks for mutants
      Then the changes are:
        | before       | after |
        | b() ?? false | true  |
        | b() ?? false | false |

    Scenario: In a run, a value that falls back on Bool() gets only true
      Given the Swift file:
        """swift
        func f() -> Bool { return b() ?? Bool() }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ReplaceBooleanValue  |
        | ReplaceNilCoalescing |
      And the mutated code is:
        | return true   |
        | return Bool() |

    # Pinned by no XCTest.
    Scenario: In a run, a fallback that isn't a literal leaves the pair as it was
      Given the Swift file:
        """swift
        func f() -> Bool { return b() ?? isOn }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ReplaceBooleanValue  |
        | ReplaceBooleanValue  |
        | ReplaceNilCoalescing |

    # Only unsafe is pinned by an XCTest. Without the call, the try would be left over `false`, where nothing throws.
    Scenario Outline: In a run, a ?? after <marker> that ReplaceNilCoalescing leaves alone keeps the pair
      Given the Swift file:
        """swift
        func f() async throws -> Bool { return <marker> load() ?? false }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | FlipBooleanLiteral  |
        | ReplaceBooleanValue |
        | ReplaceBooleanValue |

      Examples:
        | marker |
        | try    |
        | await  |
        | unsafe |

    # Pinned by no XCTest. ReplaceNilCoalescing mutates no ?? in such a file.
    Scenario: In a run, a file that declares a ?? of its own keeps the pair
      Given the Swift file:
        """swift
        func ?? (lhs: Query, rhs: Bool) -> Query { lhs }
        func f() -> Bool { return b() ?? false }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | FlipBooleanLiteral  |
        | ReplaceBooleanValue |
        | ReplaceBooleanValue |

    # Pinned by no XCTest. The comment reaches the ?? and its literal, but not the parentheses the value starts and ends
    # with.
    Scenario: In a run, a ?? whose mutant a comment leaves out keeps the pair
      Given the Swift file:
        """swift
        func f() -> Bool {
            return (
                // muter:disable-next-line
                b() ?? false
            )
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ReplaceBooleanValue |
        | ReplaceBooleanValue |

  Rule: A report places true where the value starts, and false where it ends

    Scenario: A value on a line of its own is reported on that line
      Given the Swift file:
        """swift
        var isIdle: Bool {
            queue.isEmpty
        }
        """
      When ReplaceBooleanValue looks for mutants
      Then the changes are:
        | line | before        | after |
        | 2    | queue.isEmpty | true  |
        | 2    | queue.isEmpty | false |

    Scenario: A value over several lines is reported on its first and last, and shown on one line
      Given the Swift file:
        """swift
        func f() -> Bool {
            return isValid &&
                hasRoom
        }
        """
      When ReplaceBooleanValue looks for mutants
      Then the changes are:
        | line | before             | after |
        | 2    | isValid && hasRoom | true  |
        | 3    | isValid && hasRoom | false |

  Rule: A muter: comment that leaves out either of a value's mutants leaves out both

    Scenario: muter:disable leaves out what follows it, until a muter:enable
      Given the Swift file:
        """swift
        func f() {
            // muter:disable
            let isSmall = a < b
            // muter:enable
            let isLarge = a > b
        }
        """
      When ReplaceBooleanValue looks for mutants
      Then the changes are:
        | line | after |
        | 5    | true  |
        | 5    | false |

    Scenario: A muter:disable between return and its value leaves the value out
      Given the Swift file:
        """swift
        func f() -> Bool {
            return
                // muter:disable
                a < b
        }
        """
      When ReplaceBooleanValue looks for mutants
      Then there are no mutants

    Scenario: muter:disable-next-line before a value's last line leaves out both
      Given the Swift file:
        """swift
        func f() -> Bool {
            return isValid &&
                // muter:disable-next-line
                hasRoom
        }
        """
      When ReplaceBooleanValue looks for mutants
      Then there are no mutants

    # Pinned by no XCTest.
    Scenario: muter:disable-next-line before a value's first line leaves out both
      Given the Swift file:
        """swift
        func f() -> Bool {
            // muter:disable-next-line
            return isValid &&
                hasRoom
        }
        """
      When ReplaceBooleanValue looks for mutants
      Then there are no mutants
