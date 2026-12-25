# Living documentation of what SwiftMutator does, run as tests by muterSpecs: see Specs/README.md.
# Every Then below was checked against the code on 2026-12-23 by running it, including the scenarios no XCTest pins.

@operator:ReplaceNilCoalescing
Feature: ReplaceNilCoalescing replaces a ?? b with its fallback, b

  The mutant survives unless some test gives the left side a value that differs from the fallback. A test that only
  ever leaves it nil sees the fallback either way.

  Rule: The code always takes the value on the right

    Scenario: The whole ?? becomes its fallback
      Given the Swift file:
        """swift
        func displayName() -> String {
            return user.nickname ?? user.fullName
        }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the changes are:
        | line | before                         | after         | description                               |
        | 2    | user.nickname ?? user.fullName | user.fullName | replaced the coalescing with its fallback |
      And the mutated code is:
        | return user.fullName |

    Scenario Outline: A ?? that is <place> is replaced
      Given the Swift file:
        """swift
        <code>
        """
      When ReplaceNilCoalescing looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | place                     | code                                | mutated         |
        | a one-line body           | func f() -> Int { a ?? b }          | b               |
        | an argument               | func f() { g(x: a ?? b) }           | g(x: b)         |
        | an assigned value         | func f() { y = a ?? b }             | y = b           |
        | added to a variable       | func f() { y += a ?? b }            | y += b          |
        | a local let's value       | func f() { let y = a ?? b }         | let y = b       |
        | a stored property's value | struct S { var y = a ?? b }         | b               |
        | a static's value          | struct S { static let y = a ?? b }  | b               |
        | a global's value          | let y = a ?? b                      | b               |
        | a default argument        | func f(x: Int = a ?? b) { }         | b               |
        | a closure's value         | func f() { xs.map { x in x ?? b } } | b               |
        | a condition               | func f() { if a ?? b { g() } }      | if b { g() }    |
        | a macro's argument        | func f() { #expect(a ?? b == c) }   | #expect(b == c) |

    Scenario: A ?? in a string's interpolation is replaced
      Given the Swift file:
        """swift
        func greeting() -> String {
            "Hello, \(name ?? stranger)!"
        }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the changes are:
        | before           | after    |
        | name ?? stranger | stranger |

    # Swift has no ??= of its own, so a project declares it, and a ?? passed by name has no fallback.
    Scenario Outline: <code> holds no ?? with a fallback to put in its place
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When ReplaceNilCoalescing looks for mutants
      Then there are no mutants

      Examples:
        | code    |
        | x ??= y |
        | g(??)   |

  Rule: Each link of a chain gets a mutant of its own

    # ?? groups to the right, so the first link's fallback is the rest of the chain.
    Scenario: Each link's mutant drops the value on its own left
      Given the Swift file:
        """swift
        func f() -> Int {
            return a ?? b ?? c ?? d
        }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the changes are:
        | before           | after       |
        | a ?? b ?? c ?? d | b ?? c ?? d |
        | b ?? c ?? d      | c ?? d      |
        | c ?? d           | d           |
      And the mutated code is:
        | return b ?? c ?? d |
        | return a ?? c ?? d |
        | return a ?? b ?? d |

    Scenario: Two on either side of another operator are two mutants, not a chain
      Given the Swift file:
        """swift
        func f() -> Bool {
            return a ?? b == c ?? d
        }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the mutated code is:
        | return b == c ?? d |
        | return a ?? b == d |

  Rule: What is replaced goes by Swift's precedence

    ?? binds tighter than a comparison, a connector, a ternary and an assignment, and looser than arithmetic and a cast.

    Scenario Outline: In <code>, <before> is replaced
      Given the Swift file:
        """swift
        func f() { y = <code> }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the changes are:
        | before   |
        | <before> |
      And the mutated code is:
        | y = <mutated> |

      Examples:
        | code               | before         | mutated    |
        | x ?? 0 + 1 < 5     | x ?? 0 + 1     | 0 + 1 < 5  |
        | a < b ?? c         | b ?? c         | a < c      |
        | a + b ?? c > 1     | a + b ?? c     | c > 1      |
        | x as? Int ?? 0 > 1 | x as? Int ?? 0 | 0 > 1      |
        | p && q ?? r        | q ?? r         | p && r     |
        | on ? a ?? b : c    | a ?? b         | on ? b : c |
        | on ? c : a ?? b    | a ?? b         | on ? c : b |
        | a ?? b ? c : d     | a ?? b         | b ? c : d  |
        | (a ?? b) * 2       | a ?? b         | (b) * 2    |

    # Only the standard operators' precedence is known, so where the ?? ends isn't, even when the file declares the
    # operator with its precedence.
    Scenario Outline: <code> is left alone, as +++ isn't one of Swift's own operators
      Given the Swift file:
        """swift
        <file>
        """
      When ReplaceNilCoalescing looks for mutants
      Then there are no mutants

      Examples:
        | code         | file                                                                  |
        | a ?? b +++ c | func f() { y = a ?? b +++ c }                                         |
        | a +++ b ?? c | infix operator +++: AdditionPrecedence; func f() { y = a +++ b ?? c } |

    Scenario: An operator that isn't Swift's own, inside parentheses, leaves the ?? outside them its mutant
      Given the Swift file:
        """swift
        func f() { y = a ?? (b +++ c) }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the mutated code is:
        | y = (b +++ c) |

  Rule: A fallback that takes its type from its place is replaced only where the place gives one

    `let y = x ?? 0` as `let y = 0` would make y an Int, whatever x held, and `let y = nil` doesn't compile. A regex
    literal has a type of its own, but is left alone with the other literals.

    Scenario Outline: <fallback> is left alone as the value of a let with no type written
      Given the Swift file:
        """swift
        func f() throws { let y = x ?? <fallback> }
        """
      When ReplaceNilCoalescing looks for mutants
      Then there are no mutants

      Examples:
        | fallback      |
        | nil           |
        | 0             |
        | -1            |
        | 0.5           |
        | ""            |
        | /a/           |
        | []            |
        | [1]           |
        | [:]           |
        | ["a": 1]      |
        | { 0 }         |
        | .zero         |
        | .init(1)      |
        | .make().value |
        | 0 + 1         |
        | (0)           |

    # try? makes an optional of what it covers, but gives it no type. The markers need parentheses there.
    Scenario Outline: <fallback> is left alone there too, whatever marker the parentheses hold
      Given the Swift file:
        """swift
        func f() throws { let y = x ?? <fallback> }
        """
      When ReplaceNilCoalescing looks for mutants
      Then there are no mutants

      Examples:
        | fallback       |
        | (unsafe 0)     |
        | -(unsafe 1)    |
        | (try! .load()) |
        | (try? .load()) |

    Scenario Outline: <fallback> has a type of its own, so it is put there
      Given the Swift file:
        """swift
        func f() { let y = x ?? <fallback> }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the mutated code is:
        | let y = <fallback> |

      Examples:
        | fallback      |
        | b             |
        | load()        |
        | Size.zero     |
        | [Int]()       |
        | (try? load()) |
        | true          |
        | (unsafe true) |
        | b + 1         |

    Scenario Outline: A place that gives no type, <place>, leaves <before> alone
      Given the Swift file:
        """swift
        <code>
        """
      When ReplaceNilCoalescing looks for mutants
      Then there are no mutants

      Examples:
        | place                     | before    | code                                                |
        | a local var               | x ?? 0    | func f() { var y = x ?? 0 }                         |
        | a let, in parentheses     | x ?? 0    | func f() { let y = (x ?? 0) }                       |
        | a stored property         | x ?? 0    | struct S { var y = x ?? 0 }                         |
        | a lazy property           | x ?? []   | struct S { lazy var y = x ?? [] }                   |
        | a static                  | x ?? ""   | struct S { static let y = x ?? "" }                 |
        | a global                  | x ?? .low | let y = x ?? .low                                   |
        | an if let                 | x ?? nil  | func f() { if let y = x ?? nil { g(y) } }           |
        | a guard let               | x ?? nil  | func f() { guard let y = x ?? nil else { return } } |
        | a while let               | x ?? nil  | func f() { while let y = x ?? nil { g(y) } }        |
        | a capture list            | x ?? 0    | func f() { g { [y = x ?? 0] in h(y) } }             |
        | what a for loop goes over | xs ?? []  | func f() { for x in xs ?? [] { g(x) } }             |

    Scenario Outline: A place that gives the type, <place>, has <before> replaced
      Given the Swift file:
        """swift
        <code>
        """
      When ReplaceNilCoalescing looks for mutants
      Then the changes are:
        | before   |
        | <before> |

      Examples:
        | place                       | before    | code                                           |
        | a let with its type written | x ?? 0    | func f() { let y: Double = x ?? 0 }            |
        | an if let with its type     | x ?? nil  | func f() { if let y: Int = x ?? nil { g(y) } } |
        | an argument                 | x ?? 0    | func f() { g(x ?? 0) }                         |
        | a return                    | x ?? .low | func f() -> Level { return x ?? .low }         |
        | a one-line body             | x ?? []   | func f() -> [Int] { x ?? [] }                  |
        | an assignment               | x ?? 0    | func f() { y = x ?? 0 }                        |
        | an operand                  | x ?? 0    | func f() { let y = (x ?? 0) * 2.5 }            |
        | a default argument          | x ?? ""   | func f(y: String = x ?? "") { }                |

    # The first link's fallback, `z ?? 0`, has z's type. The second's is 0, but `x ?? 0` has x's.
    Scenario: Each link of a chain is judged by its own fallback
      Given the Swift file:
        """swift
        func f() { let y = x ?? z ?? 0 }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the mutated code is:
        | let y = z ?? 0 |
        | let y = x ?? 0 |

    # Array's initializer is generic, so nothing says what `Array([])` holds, and the mutant is a build error where the
    # code after it needs to know. The code doesn't show that, so an argument always counts as giving the type.
    Scenario: A fallback passed to a generic initializer is replaced, though the place gives it no type
      Given the Swift file:
        """swift
        func f() { var y = Array(x ?? []) }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the mutated code is:
        | var y = Array([]) |

  Rule: A member's base and an untyped closure's value need only a fallback with some type of its own

    A number or string literal is an Int, a Double or a String there, but `.zero` has no type at all, and nothing may
    say what `[]` holds, as in `let y = ([]).sorted()`. Every such fallback is left alone, though some of the mutants
    would compile, as `([]).isEmpty` does.

    Scenario Outline: <code> is left alone
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When ReplaceNilCoalescing looks for mutants
      Then there are no mutants

      Examples:
        | code                                         |
        | g((x ?? []).sorted())                        |
        | g((x ?? []).isEmpty)                         |
        | g((x ?? [:]).keys)                           |
        | g((x ?? [])[0])                              |
        | g((x ?? .zero).width)                        |
        | g((x ?? -.infinity).rounded())               |
        | g((x ?? (unsafe [])).sorted())               |
        | g(xs.flatMap { x in x.names ?? [] })         |
        | g(xs.map { x in x.size ?? .zero })           |
        | g(xs.map { x in h(); return x.next ?? nil }) |

    Scenario Outline: <before> is replaced in <code>
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the changes are:
        | before   |
        | <before> |

      Examples:
        | before        | code                                        |
        | x ?? ""       | g((x ?? "").isEmpty)                        |
        | x ?? 0        | g((x ?? 0).description)                     |
        | x ?? [1]      | g((x ?? [1])[0])                            |
        | x ?? others   | g((x ?? others).sorted())                   |
        | x ?? 9        | g(xs.map { x in x ?? 9 })                   |
        | x.names ?? [] | g(xs.map { (x) -> [Int] in x.names ?? [] }) |

  Rule: A fallback made of several values has a type if one of them gives it

    Nothing gives `.zero` its type in `let y = on ? .zero : .unit` or in `[.zero].count`, so neither compiles. In
    `on ? .zero : size` or `[.zero, size]`, `size` does. A tuple's values each need their own. In a `let`, a number,
    string, array or dictionary literal doesn't count as having a type, so `on ? 0 : 1` is left alone there.

    Scenario Outline: <code> is left alone
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When ReplaceNilCoalescing looks for mutants
      Then there are no mutants

      Examples:
        | code                                          |
        | let y = x ?? (on ? .zero : .unit)             |
        | let y = x ?? (on ? .zero : off ? .unit : nil) |
        | let y = x ?? (on ? 0 : 1)                     |
        | let y = x ?? (.zero, size)                    |
        | g((x ?? (on ? .zero : .unit)).width)          |
        | g((x ?? [.zero]).count)                       |
        | g((x ?? [1: .zero]).count)                    |
        | g(xs.map { x in x.sizes ?? [.zero] })         |

    Scenario Outline: <before> is replaced in <code>
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the changes are:
        | before   |
        | <before> |

      Examples:
        | before                               | code                                         |
        | x ?? (on ? .zero : size)             | let y = x ?? (on ? .zero : size)             |
        | x ?? (on ? .zero : off ? size : nil) | let y = x ?? (on ? .zero : off ? size : nil) |
        | x ?? (on ? .zero : size)             | g((x ?? (on ? .zero : size)).width)          |
        | x ?? (on ? 0 : 1)                    | g((x ?? (on ? 0 : 1)).description)           |
        | x ?? [.zero, size]                   | g((x ?? [.zero, size]).count)                |
        | x ?? [1: .zero, 2: size]             | g((x ?? [1: .zero, 2: size]).count)          |

    # A comparison is a Bool, whatever it compares.
    Scenario: A comparison of literals has a type of its own
      Given the Swift file:
        """swift
        func f() { let y = x ?? ("\(state)" == "ready") }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the mutated code is:
        | let y = ("\(state)" == "ready") |

  Rule: A try or await stays, and the ?? is left alone where nothing would be left for it to cover

    `try load() ?? 0` as `try 0` makes the compiler warn that nothing in the try throws.

    Scenario Outline: In <code>, the marker still covers something
      Given the Swift file:
        """swift
        func f() async throws { y = <code> }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the mutated code is:
        | y = <mutated> |

      Examples:
        | code                        | mutated         |
        | try load() ?? backup()      | try backup()    |
        | try! load() ?? backup()     | try! backup()   |
        | try? load() ?? backup()     | try? backup()   |
        | try load() ?? cache.value   | try cache.value |
        | try load() ?? cache[0]      | try cache[0]    |
        | try a() ?? 0 < b()          | try 0 < b()     |
        | try g(a() ?? 0)             | try g(0)        |
        | await g(a() ?? 0)           | await g(0)      |
        | await a() ?? 0 == b()       | await 0 == b()  |
        | unsafe p.pointee ?? q.value | unsafe q.value  |

    Scenario Outline: In <code>, the marker goes with its own side
      Given the Swift file:
        """swift
        func f() async throws { y = <code> }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the mutated code is:
        | y = <mutated> |

      Examples:
        | code                    | mutated       |
        | (try? load()) ?? 0      | 0             |
        | (await load()) ?? 0     | 0             |
        | cached ?? (try! load()) | (try! load()) |

    # The fallback is in the ??'s autoclosure, which can't wait, so an await was never for it.
    Scenario Outline: <code> is left alone
      Given the Swift file:
        """swift
        func f() async throws { y = <code> }
        """
      When ReplaceNilCoalescing looks for mutants
      Then there are no mutants

      Examples:
        | code                         |
        | try load() ?? 0              |
        | try load() ?? fallback       |
        | try! load() ?? 0             |
        | try? load() ?? 0             |
        | try (load() ?? 0)            |
        | try 1 + (load() ?? 0)        |
        | unsafe load() ?? 0           |
        | await load() ?? 0            |
        | await load() ?? backup()     |
        | try await load() ?? backup() |

  Rule: A fallback that is what the expression is assigned to is left alone

    A merge keeps what it had with `one = other.one ?? one`, and Swift won't assign a variable to itself.

    Scenario Outline: <code> is left alone
      Given the Swift file:
        """swift
        func f() throws { <code> }
        """
      When ReplaceNilCoalescing looks for mutants
      Then there are no mutants

      Examples:
        | code                                   |
        | one = other.one ?? one                 |
        | self.one = other.one ?? self.one       |
        | one = (other.one ?? (one))             |
        | self.one = try other.one() ?? self.one |
        | one = other.one ?? (unsafe one)        |

    # `b.one = b.one` compiles where b is itself a property. Where b is a local, a parameter or a global, it is a build
    # error.
    Scenario Outline: <code> is replaced, as Swift can take <mutated>
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | code                          | mutated          |
        | b.one = other.one ?? b.one    | b.one = b.one    |
        | xs[0] = other ?? xs[0]        | xs[0] = xs[0]    |
        | one += other.one ?? one       | one += one       |
        | one = (other.one ?? one) + 1  | one = (one) + 1  |
        | one = other.one ?? (try? one) | one = (try? one) |

    Scenario: A property set from a parameter of its name is replaced, as the two aren't the same variable
      Given the Swift file:
        """swift
        func f(one: Int) { self.one = other.one ?? one }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the mutated code is:
        | self.one = one |

  Rule: The only use of a closure's highest $ argument is left alone

    `{ $0.nick ?? fallback }` as `{ fallback }` takes no argument, and doesn't compile where one is passed.

    Scenario Outline: <code> is left alone
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When ReplaceNilCoalescing looks for mutants
      Then there are no mutants

      Examples:
        | code                           |
        | xs.map { $0.nick ?? fallback } |
        | pairs.map { $1 ?? $0 }         |

    Scenario Outline: <code> still has its arguments, so it is replaced
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | code                          | mutated  |
        | xs.map { $0.nick ?? $0.name } | $0.name  |
        | pairs.map { $0 ?? $1 }        | $1       |
        | xs.map { x in x ?? fallback } | fallback |

  Rule: A file that declares a ?? of its own is left alone

    # Any ?? in it may be that one, whose fallback needn't be what it gives: a Binding<Int> from 0.
    Scenario: No ?? of such a file is replaced
      Given the Swift file:
        """swift
        func ?? <T>(lhs: Binding<T?>, rhs: T) -> Binding<T> { lhs.map { $0 ?? rhs } }
        func f() -> Int {
            return a ?? b
        }
        """
      When ReplaceNilCoalescing looks for mutants
      Then there are no mutants

  Rule: The other operators leave it a value that its fallback already is

    Scenario Outline: In a run, a returned <code> gets one mutant, not another <fallback> from ReplaceReturnValue
      Given the Swift file:
        """swift
        func f() -> <type> {
            return <code>
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ReplaceNilCoalescing |
      And the mutated code is:
        | return <fallback> |

      Examples:
        | type   | code            | fallback   |
        | Int    | n ?? 0          | 0          |
        | String | s ?? ""         | ""         |
        | [Int]  | xs ?? []        | []         |
        | Int?   | n ?? nil        | nil        |
        | Int    | n ?? (unsafe 0) | (unsafe 0) |

    Scenario: In a run, another fallback is a mutant beside ReplaceReturnValue's
      Given the Swift file:
        """swift
        func f() -> Int {
            return n ?? 1
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ReplaceNilCoalescing |
        | ReplaceReturnValue   |

    # In this order, ReplaceBooleanValue's, this operator's and FlipBooleanLiteral's. ReplaceBooleanValue's own false
    # would be the second one again.
    Scenario: In a run, a Bool's fallback stands for one of ReplaceBooleanValue's pair
      Given the Swift file:
        """swift
        func f() -> Bool {
            return on ?? false
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | FlipBooleanLiteral   |
        | ReplaceBooleanValue  |
        | ReplaceNilCoalescing |
      And the mutated code is:
        | return true       |
        | return false      |
        | return on ?? true |

  Rule: A report places the mutant where the ?? starts, and gives the code on one line

    Scenario: Each link of a chain over several lines is reported on the line it starts on
      Given the Swift file:
        """swift
        func f() -> Int {
            return first(
                of: items
            )
                ?? b
                ?? c
        }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the changes are:
        | line | before                       | after  |
        | 2    | first( of: items ) ?? b ?? c | b ?? c |
        | 5    | b ?? c                       | c      |

    Scenario: A comment beside the ?? stays where it was
      Given the Swift file:
        """swift
        func f() {
            g(/* why */ a ?? b /* because */)
        }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the changes are:
        | before | after |
        | a ?? b | b     |
      And the mutated code is:
        | g(/* why */ b /* because */) |

    # Unspaced, =- and <- would each be one operator, and Swift doesn't take an = straight before a dot. A space keeps
    # two names apart, and parentheses the rest. return.b needs neither: it returns .b.
    Scenario Outline: <code> becomes <mutated>
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the changes are:
        | after   |
        | <after> |
      And the mutated code is:
        | <mutated> |

      Examples:
        | code            | after  | mutated   |
        | return(a) ?? b  | b      | return b  |
        | return(a) ?? .b | .b     | return.b  |
        | x=a ?? b        | b      | x=b       |
        | x=a ?? -1       | (-1)   | x=(-1)    |
        | g(x<a ?? -1)    | (-1)   | g(x<(-1)) |
        | x=a ?? .low     | (.low) | x=(.low)  |

  Rule: A muter: comment leaves a ?? out, and being in a #if doesn't by itself

    Scenario: muter:disable leaves out what follows it, until a muter:enable
      Given the Swift file:
        """swift
        func f() {
            // muter:disable
            g(a ?? b)
            // muter:enable
            g(c ?? d)
        }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the changes are:
        | line | before |
        | 5    | c ?? d |

    Scenario Outline: A muter:disable-next-line <place> leaves the ?? out
      Given the Swift file:
        """swift
        func f() -> Int {
            // <first>
            return a
                // <second>
                ?? b
        }
        """
      When ReplaceNilCoalescing looks for mutants
      Then there are no mutants

      Examples:
        | place                      | first                   | second                  |
        | above where it starts      | muter:disable-next-line | why                     |
        | above the line with its ?? | why                     | muter:disable-next-line |

    # Otherwise nothing would give the value's 0.
    Scenario: In a run, a comment that leaves out only the line with the ?? gives the value back to ReplaceReturnValue
      Given the Swift file:
        """swift
        func f() -> Int {
            return a
                // muter:disable-next-line
                ?? 0
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ReplaceReturnValue |

    # A run then drops the mutants in the clauses its build doesn't compile.
    Scenario: The ?? of each clause's code is replaced
      Given the Swift file:
        """swift
        func f() {
            #if DEBUG
            g(a ?? b)
            #else
            g(c ?? d)
            #endif
        }
        """
      When ReplaceNilCoalescing looks for mutants
      Then the changes are:
        | line | before |
        | 3    | a ?? b |
        | 5    | c ?? d |
