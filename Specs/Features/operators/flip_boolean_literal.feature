# Living documentation of what SwiftMutator does, run as tests by muterSpecs: see Specs/README.md.
# Every Then below was checked against the code on 2026-12-23 by running it, including the scenarios no XCTest pins.

@operator:FlipBooleanLiteral
Feature: FlipBooleanLiteral turns true into false, and false into true

  The mutant survives unless some test notices the value: what a function returns, the setting it passes on, or the
  default a caller gets.

  Rule: Each literal becomes the other

    Scenario Outline: <before> becomes <after>
      Given the Swift file:
        """swift
        func isReady() -> Bool {
            return <before>
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before   | after   | description                 |
        | 2    | <before> | <after> | changed <before> to <after> |
      And the mutated code is:
        | return <after> |

      Examples:
        | before | after |
        | true   | false |
        | false  | true  |

    Scenario: Each literal of a statement gets a mutant of its own, with the others unchanged
      Given the Swift file:
        """swift
        func f() {
            g([true, false], animated: true)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the mutated code is:
        | g([false, false], animated: true) |
        | g([true, true], animated: true)   |
        | g([true, false], animated: false) |

    Scenario Outline: A literal that is <place> is flipped
      Given the Swift file:
        """swift
        <code>
        """
      When FlipBooleanLiteral looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | place                     | code                                      | mutated                       |
        | a one-line body           | func f() -> Bool { true }                 | false                         |
        | an argument               | func f() { g(x: true) }                   | g(x: false)                   |
        | an assigned value         | func f() { x = true }                     | x = false                     |
        | a local let's value       | func f() { let x = true }                 | let x = false                 |
        | a stored property's value | struct S { var x = true }                 | false                         |
        | a global's value          | let x = true                              | false                         |
        | a default argument        | func f(x: Bool = true) { }                | false                         |
        | a closure's value         | func f() { xs.filter { _ in true } }      | false                         |
        | a dictionary's value      | func f() { x = ["a": true] }              | x = ["a": false]              |
        | a ?? fallback             | func f() { x = a ?? true }                | x = a ?? false                |
        | an operand of ==          | func f() { x = a == true }                | x = a == false                |
        | an operand of &&          | func f() { x = a && true }                | x = a && false                |
        | a ternary's branch        | func f() { x = a ? true : b }             | x = a ? false : b             |
        | a ternary's condition     | func f() { x = true ? a : b }             | x = false ? a : b             |
        | a switch's subject        | func f() { switch true { default: g() } } | switch false { default: g() } |
        | a for-in loop's filter    | func f() { for x in xs where true { } }   | for x in xs where false { }   |

    Scenario: The words true and false are flipped only as literals
      Given the Swift file:
        """swift
        func f() {
            g("true") // false
            g(x.true, `false`)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then there are no mutants

  Rule: A literal that is a whole condition, or a whole clause of one, is left alone

    To the compiler `while true` never ends and `if true` is always taken, so the code after them can go without a
    return or a value it needs, and wouldn't compile with the literal flipped. Nor does such a literal test anything.

    Scenario Outline: <code> is left alone
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When FlipBooleanLiteral looks for mutants
      Then there are no mutants

      Examples:
        | code                              |
        | if true { g() }                   |
        | if false { g() } else { h() }     |
        | if a { g() } else if true { h() } |
        | guard true else { return }        |
        | while true { g() }                |
        | repeat { g() } while true         |
        | if (true) { g() }                 |
        | while ((true)) { g() }            |
        | repeat { g() } while (true)       |
        | if a, true { g() }                |
        | guard let a, true else { return } |
        | while true, a { g() }             |
        | x = if true { 1 } else { 2 }      |

    # The compiler sees through these markers too, so these should be left alone as well. Today they are flipped:
    # https://github.com/Joseph-Cursio/SwiftMutator/issues/457. An await does the same.
    @wip
    Scenario Outline: <code> is left alone, whatever marker is in front of the literal
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When FlipBooleanLiteral looks for mutants
      Then there are no mutants

      Examples:
        | code                               |
        | while unsafe true { g() }          |
        | while try true { g() }             |
        | repeat { g() } while unsafe (true) |

    Scenario Outline: The literal in <code> is only part of a condition, so it is flipped
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When FlipBooleanLiteral looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | code                                  | mutated                                |
        | if a == true { g() }                  | if a == false { g() }                  |
        | if h(true) { g() }                    | if h(false) { g() }                    |
        | if (a && true) { g() }                | if (a && false) { g() }                |
        | guard let a = h(true) else { return } | guard let a = h(false) else { return } |
        | while a ?? true { g() }               | while a ?? false { g() }               |

    # The compiler sees through these to a loop that never ends or a branch that is always taken, so where the code
    # after it relies on that, the mutant doesn't compile, and is left out of the run as a build error.
    Scenario Outline: <code> is flipped, though the compiler knows its condition
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When FlipBooleanLiteral looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | code                            | mutated                          |
        | if !false { g() }               | if !true { g() }                 |
        | while !false { g() }            | while !true { g() }              |
        | repeat { g() } while !false     | repeat { g() } while !true       |
        | let on = true; while on { g() } | let on = false; while on { g() } |

  Rule: A literal in a pattern is left alone, and one beside the pattern isn't

    Flipping the `true` of `case true:` leaves two `case false:`, and a `switch` that isn't exhaustive. Every other
    pattern is left alone with it, though the mutant would compile where a `default` follows, or in an `if case`, a
    `guard case` or a `for case`.

    Scenario Outline: The pattern in <code> is left alone
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When FlipBooleanLiteral looks for mutants
      Then there are no mutants

      Examples:
        | code                                                |
        | switch a { case true: g(); case false: h() }        |
        | switch (a, b) { case (true, _): g(); default: h() } |
        | switch a { case .on(true): g(); default: h() }      |
        | switch a { case true, nil: g(); default: h() }      |
        | if case true = a { g() }                            |
        | guard case true = a else { return }                 |
        | for case true in xs { g() }                         |

    Scenario: What a case runs, and its where filter, are flipped
      Given the Swift file:
        """swift
        func f() {
            switch a {
            case true where g(false):
                h(true)
            default:
                h(false)
            }
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before | after |
        | 3    | false  | true  |
        | 4    | true   | false |
        | 6    | false  | true  |

    Scenario: What a pattern is matched against is flipped
      Given the Swift file:
        """swift
        func f() {
            if case true = g(false) { h() }
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the mutated code is:
        | if case true = g(true) { h() } |

    Scenario: A closure in a pattern is code of its own, and its literals are flipped
      Given the Swift file:
        """swift
        func f() {
            switch a {
            case g({ true }): h()
            default: break
            }
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the mutated code is:
        | false |

  Rule: The condition of a #if or #elseif is left alone, and the code inside its clauses isn't

    # A mutant of one would change which clause compiles, and code for another platform may not build.
    Scenario: The literals of each clause's code are flipped, and those of the conditions aren't
      Given the Swift file:
        """swift
        func f() {
            #if true
            g(true)
            #elseif DEBUG && !(false)
            g(false)
            #else
            g(true)
            #endif
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 3    | true   |
        | 5    | false  |
        | 7    | true   |

  Rule: It flips a literal whatever the other operators do with the code around it

    Scenario: In a run, no other operator mutates a literal returned as a Bool
      Given the Swift file:
        """swift
        func f() -> Bool {
            return true
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | FlipBooleanLiteral |

    # false, and nil.
    Scenario: In a run, a literal returned as an optional Bool gets a flip beside ReplaceReturnValue's nil
      Given the Swift file:
        """swift
        func f() -> Bool? {
            return true
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | FlipBooleanLiteral |
        | ReplaceReturnValue |

    # x == false, true and false: no two of them give the same results.
    Scenario: In a run, a comparison with a literal gets a flip beside RelationalOperatorReplacement's two constants
      Given the Swift file:
        """swift
        func f() {
            y = x == true
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | FlipBooleanLiteral            |
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |

    # x ?? false, and true, whatever x holds.
    Scenario: In a run, a literal that is a ?? fallback gets a flip beside ReplaceNilCoalescing's mutant
      Given the Swift file:
        """swift
        func f() {
            y = x ?? true
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | FlipBooleanLiteral   |
        | ReplaceNilCoalescing |

  Rule: A report places the mutant at the literal, and leaves out a comment beside it

    Scenario: A literal on a line of its own is reported on that line, and its comments stay in the code
      Given the Swift file:
        """swift
        func f() {
            g(x: // why
                /* on */ true /* for now */)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before | after | description           |
        | 3    | true   | false | changed true to false |
      And the mutated code is:
        | g(x: // why /* on */ false /* for now */) |

  Rule: A muter: comment leaves a literal out

    Scenario: muter:disable leaves out what follows it, until a muter:enable
      Given the Swift file:
        """swift
        func f() {
            // muter:disable
            g(true)
            // muter:enable
            g(false)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 5    | false  |

    Scenario: A muter:disable on the line above a literal, inside a call, leaves the literal out
      Given the Swift file:
        """swift
        func f() {
            g(true,
              // muter:disable
              false)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 2    | true   |

    Scenario: muter:disable-next-line inside a call leaves out the literals of the next line alone
      Given the Swift file:
        """swift
        func f() {
            g(true,
              // muter:disable-next-line
              false, true,
              true)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 2    | true   |
        | 5    | true   |
