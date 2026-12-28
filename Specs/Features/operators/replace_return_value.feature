# Living documentation of what SwiftMutator does, run as tests by muterSpecs: see Specs/README.md.
# Every Then below was checked against the code on 2026-12-23 by running it, including the scenarios no XCTest pins.

@operator:ReplaceReturnValue
Feature: ReplaceReturnValue replaces what a body returns with an empty value: nil, [], [:], "" or 0

  The mutant survives unless some test notices that the value isn't empty. A test that calls the function and never
  looks at what comes back doesn't, nor does one that only ever gets an empty value.

  Rule: Each returned value becomes the empty value of its written type

    Scenario: A returned array becomes []
      Given the Swift file:
        """swift
        func readyItems() -> [Item] {
            return items.filter { $0.isReady }
        }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | line | before                      | after | description                       |
        | 2    | items.filter { $0.isReady } | []    | replaced the return value with [] |
      And the mutated code is:
        | return [] |

    Scenario: In a run, a plain call that is returned gets a mutant from no other operator
      Given the Swift file:
        """swift
        func readyItems() -> [Item] {
            return items.sorted()
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ReplaceReturnValue |

    Scenario Outline: A value returned as <type> becomes <empty>
      Given the Swift file:
        """swift
        func f() -> <type> { load() }
        """
      When ReplaceReturnValue looks for mutants
      Then the mutated code is:
        | <empty> |

      Examples:
        | type                    | empty |
        | Item?                   | nil   |
        | Item!                   | nil   |
        | Optional<Item>          | nil   |
        | [Int]?                  | nil   |
        | Bool?                   | nil   |
        | (any Shape)?            | nil   |
        | [Int]                   | []    |
        | Array<Int>              | []    |
        | Set<String>             | []    |
        | [[String: Int]]         | []    |
        | [any Shape]             | []    |
        | [String: Int]           | [:]   |
        | Dictionary<String, Int> | [:]   |
        | [String: [Int]]         | [:]   |
        | String                  | ""    |
        | Substring               | ""    |
        | Int                     | 0     |
        | Int8                    | 0     |
        | Int16                   | 0     |
        | Int32                   | 0     |
        | Int64                   | 0     |
        | UInt                    | 0     |
        | UInt8                   | 0     |
        | UInt16                  | 0     |
        | UInt32                  | 0     |
        | UInt64                  | 0     |
        | Double                  | 0     |
        | Float                   | 0     |
        | CGFloat                 | 0     |
        | (Int)                   | 0     |
        | Swift.Int               | 0     |
        | Swift.Array<Int>        | []    |

  Rule: A type written in any other way gets no mutant

    SwiftMutator reads the syntax, which has no types, so it goes by how the return type is written.

    # Some of these have an empty value too, as ContiguousArray and Int128 do. The operator doesn't know them.
    Scenario Outline: A value returned as <type> is left alone
      Given the Swift file:
        """swift
        class Store {
            func f() -> <type> { load() }
        }
        """
      When ReplaceReturnValue looks for mutants
      Then there are no mutants

      Examples:
        | type                 |
        | Item                 |
        | Self                 |
        | any Sequence         |
        | some Collection      |
        | (Int, Int)           |
        | () -> Int            |
        | (Int) -> [Int]       |
        | Result<Int, Error>   |
        | ContiguousArray<Int> |
        | Character            |
        | Int128               |
        | Decimal              |
        | MyModule.Int         |

    Scenario: A value returned as Bool is left to ReplaceBooleanValue
      Given the Swift file:
        """swift
        func f() -> Bool { load() }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ReplaceBooleanValue |
        | ReplaceBooleanValue |

    Scenario: A typealias or a generic parameter is left alone, whatever it stands for
      Given the Swift file:
        """swift
        typealias Count = Int
        func f() -> Count { load() }
        func g<Value>() -> Value { load() }
        """
      When ReplaceReturnValue looks for mutants
      Then there are no mutants

    # An empty value says nothing of what the some is, so the mutant wouldn't compile.
    Scenario Outline: A value returned as <type> is left alone, as Swift works out the some from the value
      Given the Swift file:
        """swift
        func f() -> <type> { return load() }
        """
      When ReplaceReturnValue looks for mutants
      Then there are no mutants

      Examples:
        | type                 |
        | [some Shape]         |
        | [String: some Shape] |
        | (some Shape)?        |
        | Optional<some Shape> |

    # Int may mean that type at f, which may not take a 0. One declared in another file isn't seen, and its
    # mutant may not compile.
    Scenario Outline: In a file with <declaration>, Int is no longer known to be a number
      Given the Swift file:
        """swift
        <declaration>
        func f() -> Int { load() }
        """
      When ReplaceReturnValue looks for mutants
      Then there are no mutants

      Examples:
        | declaration                       |
        | struct Int { }                    |
        | typealias Int = Int32             |
        | protocol P { associatedtype Int } |
        | struct S { enum Int { } }         |
        | func g<Int>(x: Int) { }           |

    Scenario: Swift.Int and the [T] and T? of a file's own types still name the standard library's
      Given the Swift file:
        """swift
        struct Int { }
        struct Array<Element> { }
        func f() -> Swift.Int { load() }
        func g() -> [Int] { load() }
        func h() -> Int? { load() }
        func i() -> Array<Item> { load() }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | line | after |
        | 3    | 0     |
        | 4    | []    |
        | 5    | nil   |

  Rule: A value is what a body returns

    Scenario Outline: <value> counts as the value of <place>
      Given the Swift file:
        """swift
        <code>
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | before  | after   |
        | <value> | <empty> |

      Examples:
        | place                          | value        | empty | code                                                |
        | a return                       | load()       | 0     | func f() -> Int { log(); return load() }            |
        | a function's one expression    | load()       | 0     | func f() -> Int { load() }                          |
        | a getter's one expression      | first + last | ""    | struct S { var s: String { first + last } }         |
        | a return in a getter           | first        | ""    | struct S { var s: String { log(); return first } }  |
        | a get accessor, not its setter | name         | ""    | var s: String { get { name } set { log() } }        |
        | a subscript                    | rows[i]      | nil   | struct S { subscript(i: Int) -> Item? { rows[i] } } |
        | a global's getter              | load()       | 0     | var total: Double { load() }                        |
        | a closure called on the spot   | count        | 0     | let n = { () -> Int in count }()                    |
        | a closure that writes its type | name(x)      | ""    | let f = { (x: Int) -> String in name(x) }           |

    Scenario: Each return of a body gets a mutant of its own
      Given the Swift file:
        """swift
        func f() -> Int {
            if isFull { return limit }
            return items.count
        }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | line | before      | after |
        | 2    | limit       | 0     |
        | 3    | items.count | 0     |

    Scenario: A return belongs to the innermost function or closure around it
      Given the Swift file:
        """swift
        func f() -> [Int] {
            let found = items.first { item in
                return item.isReady
            }
            func count() -> Int { return items.count }
            return [count()]
        }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | line | before      | after |
        | 5    | items.count | 0     |
        | 6    | [count()]   | []    |

    # A body of more than one statement returns only what a return gives, so stop() isn't a value.
    Scenario Outline: <case> is left alone
      Given the Swift file:
        """swift
        <code>
        """
      When ReplaceReturnValue looks for mutants
      Then there are no mutants

      Examples:
        | case                                  | code                                         |
        | an initial value                      | func f() { let x: Int = load() }             |
        | a stored property's value             | struct S { var x: [Int] = load() }           |
        | a default argument                    | func f(x: Int = load()) { }                  |
        | a last expression with no return      | func f() -> Int { log(); stop() }            |
        | what a function with no type returns  | func f() { return load() }                   |
        | a closure that doesn't write its type | func f() { items.map { x in return x * 2 } } |

    # The function returns it, but the operator looks only at a body's own one expression.
    Scenario: An expression that is a #if clause's only line is left alone without a return
      Given the Swift file:
        """swift
        func f() -> String {
            #if DEBUG
            debugName
            #else
            name
            #endif
        }
        """
      When ReplaceReturnValue looks for mutants
      Then there are no mutants

  Rule: A value that already is the empty one is left alone, as its mutant would change nothing

    Scenario Outline: <value>, returned as <type>, is left alone
      Given the Swift file:
        """swift
        func f() -> <type> { return <value> }
        """
      When ReplaceReturnValue looks for mutants
      Then there are no mutants

      Examples:
        | type          | value         |
        | Int?          | nil           |
        | Int?          | .none         |
        | Int?          | Optional.none |
        | [Int]         | []            |
        | Set<Int>      | []            |
        | [String: Int] | [:]           |
        | String        | ""            |
        | String        | #""#          |
        | Int           | 0             |
        | Int           | -0            |
        | Int           | 0x0           |
        | Int           | 0_0           |
        | Double        | 0.0           |
        | Double        | 0e5           |
        | Int           | (0)           |
        | Int           | try 0         |
        | Int           | unsafe 0      |

    # An empty array isn't nil, and nor is a none that the wrapped type declares.
    Scenario Outline: <value>, returned as <type>, is replaced with <empty>
      Given the Swift file:
        """swift
        func f() -> <type> { return <value> }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | before  | after   |
        | <value> | <empty> |

      Examples:
        | type    | value     | empty |
        | Int?    | 0         | nil   |
        | [Int]?  | []        | nil   |
        | String? | ""        | nil   |
        | [Int]   | [0]       | []    |
        | Double  | 0.5       | 0     |
        | String  | " "       | ""    |
        | Mode?   | Mode.none | nil   |

    # The standard library's types all start empty, or at zero.
    Scenario Outline: <value>, returned as <type>, is left alone, though it isn't a literal
      Given the Swift file:
        """swift
        func f() -> <type> { return <value> }
        """
      When ReplaceReturnValue looks for mutants
      Then there are no mutants

      Examples:
        | type          | value           |
        | [Int]         | [Int]()         |
        | [Int]         | Array<Int>()    |
        | [Int]         | .init()         |
        | Set<Int>      | Set()           |
        | [String: Int] | [String: Int]() |
        | String        | String()        |
        | Int           | Int()           |
        | Double        | .zero           |
        | Double        | Double.zero     |

    # For an optional, .zero and .init() are the wrapped type's, which isn't nil.
    Scenario Outline: <value>, returned as <type>, isn't known to be empty, so it is replaced with <empty>
      Given the Swift file:
        """swift
        func f() -> <type> { return <value> }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | before  | after   |
        | <value> | <empty> |

      Examples:
        | type   | value        | empty |
        | [Int]  | Array(items) | []    |
        | Int    | Row.zero     | 0     |
        | Int?   | .zero        | nil   |
        | Int?   | .init()      | nil   |
        | [Int]? | [Int]()      | nil   |

    Scenario: A file's own Int may have any zero, so it is replaced
      Given the Swift file:
        """swift
        enum Int { static let zero: Swift.Int = 7 }
        func f() -> Swift.Int { return Int.zero }
        func g() -> Swift.Int { return Swift.Int.zero }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | line | before   | after |
        | 2    | Int.zero | 0     |

  Rule: An if or switch that gives a value, and a value under try?, are left alone

    # nil in place of a try? would compile. It is left alone as ReplaceBooleanValue leaves it.
    Scenario Outline: <value> is left alone, and so is each value inside it
      Given the Swift file:
        """swift
        func f() -> Int? { return <value> }
        """
      When ReplaceReturnValue looks for mutants
      Then there are no mutants

      Examples:
        | value                              |
        | if a { b } else { c }              |
        | switch a { case 1: b; default: c } |
        | try? load()                        |
        | (try? load())                      |

    Scenario: A return inside an if or switch statement is replaced
      Given the Swift file:
        """swift
        func f() -> Int {
            if a { return b }
            switch c {
            case 1: return d
            default: return e
            }
        }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | line | before | after |
        | 2    | b      | 0     |
        | 4    | d      | 0     |
        | 5    | e      | 0     |

  Rule: The one expression of a body a result builder may build is left alone

    A builder takes the expression as one part of what it builds, and may not take an empty value. The syntax doesn't
    say which attribute is a builder, so every one but those known not to be, such as @inlinable, counts as a
    possible builder. A return turns a builder off.

    # The parameter a closure is passed to may be declared with a builder, in another file.
    Scenario Outline: The one expression of <case> is left alone
      Given the Swift file:
        """swift
        <code>
        """
      When ReplaceReturnValue looks for mutants
      Then there are no mutants

      Examples:
        | case                           | code                                                         |
        | a function marked @Lines       | @Lines func f() -> [String] { load() }                       |
        | a property marked @Lines       | struct S { @Lines var x: [String] { load() } }               |
        | a getter marked @Lines         | struct S { var x: [String] { @Lines get { load() } } }       |
        | a subscript marked @Lines      | struct S { @Lines subscript(i: Int) -> [String] { load() } } |
        | a trailing closure             | func f() { lines { () -> [String] in load() } }              |
        | a closure given as an argument | func f() { lines(make: { () -> [String] in load() }) }       |

    Scenario Outline: With a return, the value of <case> is replaced
      Given the Swift file:
        """swift
        <code>
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | before | after |
        | load() | []    |

      Examples:
        | case                     | code                                                   |
        | a function marked @Lines | @Lines func f() -> [String] { return load() }          |
        | a trailing closure       | func f() { lines { () -> [String] in return load() } } |

    Scenario Outline: <attribute> is known not to be a builder, so the value is replaced
      Given the Swift file:
        """swift
        public class Store {
            <attribute> public func f() -> Int { load() }
        }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | before | after |
        | load() | 0     |

      Examples:
        | attribute               |
        | @discardableResult      |
        | @inlinable              |
        | @available(macOS 14, *) |
        | @objc                   |
        | @MainActor              |

    # It is written as a builder is, though the mutant would compile.
    Scenario: A project's own global actor on a function counts as a possible builder
      Given the Swift file:
        """swift
        @DatabaseActor func count() -> Int { rows.count }
        """
      When ReplaceReturnValue looks for mutants
      Then there are no mutants

    # Swift takes no builder there.
    Scenario: An attribute in a closure's signature isn't a builder
      Given the Swift file:
        """swift
        let count = { @DatabaseActor () -> Int in rows.count }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | before     | after |
        | rows.count | 0     |

    Scenario: An attribute in a #if counts as a possible builder, whatever it is
      Given the Swift file:
        """swift
        #if DEBUG
        @inlinable
        #endif
        public func f() -> String { load() }
        """
      When ReplaceReturnValue looks for mutants
      Then there are no mutants

    # Swift gives lines its requirement's builder. If the protocol is in another file, that isn't seen, and the mutant
    # doesn't compile where the builder can't take the empty value.
    Scenario: A member with the name of a requirement that has a builder is left alone
      Given the Swift file:
        """swift
        protocol Report {
            @Lines var lines: [String] { get }
            @MainActor var title: String { get }
        }
        struct Daily: Report {
            var lines: [String] { load() }
            var title: String { name }
        }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | line | before | after |
        | 7    | name   | ""    |

    Scenario: A requirement in a #if of the protocol counts too
      Given the Swift file:
        """swift
        protocol Report {
            #if DEBUG
            @Lines var lines: [String] { get }
            #endif
        }
        struct Daily: Report {
            var lines: [String] { load() }
        }
        """
      When ReplaceReturnValue looks for mutants
      Then there are no mutants

  Rule: A closure's value with a try or await in it is left alone, and a function's isn't

    Without its try the closure may no longer throw, and a call that rethrows, as map does, would have a try with
    nothing under it that throws. The compiler warns of that where the call is copied with the mutant, as in a stored
    property's value. An await is treated the same. A function that is written to throw and doesn't gets no warning.

    # A try! doesn't make the closure throw, but is taken as any other try.
    Scenario Outline: A closure's value with <marker> in it is left alone
      Given the Swift file:
        """swift
        let f = { (x: Int) -> Int in return <value> }
        """
      When ReplaceReturnValue looks for mutants
      Then there are no mutants

      Examples:
        | marker               | value             |
        | a try                | try load(x)       |
        | an await             | await load(x)     |
        | a try in parentheses | a + (try load(x)) |
        | a try!               | try! load(x)      |

    Scenario: A nested closure's try doesn't count
      Given the Swift file:
        """swift
        let f = { (x: Int) -> Int in return run { try load(x) } }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | before              | after |
        | run { try load(x) } | 0     |

    Scenario Outline: A function's value goes with its <marker>
      Given the Swift file:
        """swift
        func f() async throws -> [Int] {
            return <marker> load()
        }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | before          | after |
        | <marker> load() | []    |
      And the mutated code is:
        | return [] |

      Examples:
        | marker    |
        | try       |
        | try!      |
        | await     |
        | try await |
        | unsafe    |

  Rule: The whole value is replaced, and what is around it stays

    Scenario: Comments on either side of a value stay
      Given the Swift file:
        """swift
        func f() -> [Int] {
            return /* why */ items.sorted() // because
        }
        """
      When ReplaceReturnValue looks for mutants
      Then the mutated code is:
        | return /* why */ [] // because |

    # return(x) would otherwise become return0.
    Scenario Outline: A value that touches the keyword before it gets a space
      Given the Swift file:
        """swift
        func f() -> <type> { return(x) }
        """
      When ReplaceReturnValue looks for mutants
      Then the mutated code is:
        | return <empty> |

      Examples:
        | type  | empty |
        | Int   | 0     |
        | Int?  | nil   |
        | [Int] | []    |

  Rule: While ReplaceNilCoalescing is on and mutates a value's ??, one that falls back on the empty value is left to it

    That operator's mutant of n() ?? 0 is 0, the same code.

    Scenario Outline: In a run, <value> gets one mutant from the two operators
      Given the Swift file:
        """swift
        func f() -> <type> { return <value> }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ReplaceNilCoalescing |

      Examples:
        | type   | value             |
        | Int    | n() ?? 0          |
        | Int    | (n() ?? (0))      |
        | Int?   | n() ?? nil        |
        | [Int]  | n() ?? []         |
        | [Int]  | n() ?? [Int]()    |
        | String | n() ?? ""         |
        | Int    | n() ?? (unsafe 0) |

    Scenario: In a run, a fallback that isn't the empty value gets a mutant from each
      Given the Swift file:
        """swift
        func f() -> Int { return n() ?? m() }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ReplaceNilCoalescing |
        | ReplaceReturnValue   |
      And the mutated code is:
        | return m() |
        | return 0   |

    Scenario Outline: In a run, <case> keeps the mutant, as ReplaceNilCoalescing leaves the ?? alone
      Given the Swift file:
        """swift
        <code>
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ReplaceReturnValue |

      Examples:
        | case                   | code                                                                           |
        | a try on the left      | func f() throws -> Int { return try n() ?? 0 }                                 |
        | a ?? the file declares | func ?? (a: Query, b: Int) -> Query { a }; func f() -> Int { return n() ?? 0 } |

    Scenario: In a run, a ?? whose mutant a comment leaves out keeps ReplaceReturnValue's
      Given the Swift file:
        """swift
        func f() -> Int {
            return n()
                // muter:disable-next-line
                ?? 0
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ReplaceReturnValue |

    Scenario: By itself, ReplaceReturnValue replaces a value that falls back on the empty one
      Given the Swift file:
        """swift
        func f() -> Int { return n() ?? 0 }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | before   | after |
        | n() ?? 0 | 0     |

  Rule: A report places the mutant where the value starts

    Scenario: A value over several lines is reported on its first, and shown on one line
      Given the Swift file:
        """swift
        func f() -> String {
            return first +
                // the second
                second
        }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | line | before                       | after |
        | 2    | first + // the second second | ""    |
      And the mutated code is:
        | return "" |

    Scenario: A value on the line after its return is reported on its own line
      Given the Swift file:
        """swift
        func f() -> Int {
            return
                items.count
        }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | line | before      |
        | 3    | items.count |

  Rule: A muter: comment leaves a value out, and being in a #if doesn't by itself

    Scenario: muter:disable leaves out what follows it, until a muter:enable
      Given the Swift file:
        """swift
        func f() -> Int {
            // muter:disable
            if a { return b }
            // muter:enable
            return c
        }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | line | before |
        | 5    | c      |

    Scenario: A muter:disable between return and its value leaves the value out
      Given the Swift file:
        """swift
        func f() -> Int {
            return
                // muter:disable
                items.count
        }
        """
      When ReplaceReturnValue looks for mutants
      Then there are no mutants

    Scenario: A muter:disable-next-line above the line a value starts on leaves it out
      Given the Swift file:
        """swift
        func f() -> Int {
            // muter:disable-next-line
            if a { return b }
            return c
        }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | line | before |
        | 4    | c      |

    Scenario: A muter:disable-next-line above a value's last line leaves nothing out
      Given the Swift file:
        """swift
        func f() -> Int {
            return b
                // muter:disable-next-line
                + c
        }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | line | before                           |
        | 2    | b // muter:disable-next-line + c |

    # A run then drops the mutants in the clauses its build doesn't compile.
    Scenario: The returns of each #if clause are replaced
      Given the Swift file:
        """swift
        func f() -> String {
            #if DEBUG
            return debugName
            #else
            return name
            #endif
        }
        """
      When ReplaceReturnValue looks for mutants
      Then the changes are:
        | line | before    |
        | 3    | debugName |
        | 5    | name      |
