# Living documentation of what SwiftMutator does, run as tests by muterSpecs: see Specs/README.md.
# Every Then below was checked against the code on 2026-12-23 by running it, including the scenarios no XCTest pins.

@operator:ChangeLogicalConnector
Feature: ChangeLogicalConnector swaps && and ||

  `a && b` and `a || b` differ only where one side is true and the other false. So tests that only ever see both
  true, or both false, can't tell them apart, unless running `b` where the original skips it does something they notice.

  Rule: && becomes ||, and || becomes &&

    Scenario: && becomes ||
      Given the Swift file:
        """swift
        func isValid(_ isLongEnough: Bool, _ matches: Bool) -> Bool {
            return isLongEnough && matches
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the changes are:
        | line | before | after | description        |
        | 2    | &&     | \|\|  | changed && to \|\| |
      And the mutated code is:
        | return isLongEnough \|\| matches |

    Scenario: || becomes &&
      Given the Swift file:
        """swift
        func isIdle(_ isPaused: Bool, _ isDone: Bool) -> Bool {
            return isPaused || isDone
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the changes are:
        | line | before | after | description        |
        | 2    | \|\|   | &&    | changed \|\| to && |
      And the mutated code is:
        | return isPaused && isDone |

    Scenario: Each connector of a chain gets a mutant of its own, with the others unchanged
      Given the Swift file:
        """swift
        func f() -> Bool {
            return a && b && c
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the mutated code is:
        | return a \|\| b && c |
        | return a && b \|\| c |

    # && binds tighter than ||, so the second mutant means a || (b && c), not (a || b) && c.
    Scenario: No parentheses are added, so the swapped connector can take other operands
      Given the Swift file:
        """swift
        func f() -> Bool {
            return a || b || c
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the mutated code is:
        | return a && b \|\| c |
        | return a \|\| b && c |

    Scenario: Connectors in parentheses and under a ! are swapped where they are
      Given the Swift file:
        """swift
        func f() -> Bool {
            return !(a && b) || c
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the mutated code is:
        | return !(a \|\| b) \|\| c |
        | return !(a && b) && c     |

    Scenario Outline: A connector in <place> is swapped
      Given the Swift file:
        """swift
        <code>
        """
      When ChangeLogicalConnector looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | place                  | code                                      | mutated                        |
        | a one-line body        | func f() -> Bool { a && b }               | a \|\| b                       |
        | an if's condition      | func f() { if a && b { g() } }            | if a \|\| b { g() }            |
        | a guard's condition    | func f() { guard a && b else { return } } | guard a \|\| b else { return } |
        | a loop's condition     | func f() { while a && b { g() } }         | while a \|\| b { g() }         |
        | a repeat's condition   | func f() { repeat { g() } while a && b }  | repeat { g() } while a \|\| b  |
        | a for-in loop's filter | func f() { for x in xs where a && x { } } | for x in xs where a \|\| x { } |
        | a ternary's condition  | func f() { let x = a && b ? 1 : 2 }       | let x = a \|\| b ? 1 : 2       |
        | an argument            | func f() { g(a && b) }                    | g(a \|\| b)                    |
        | a string               | func f() { g("\(a && b)") }               | g("\(a \|\| b)")               |
        | a closure              | func f() { xs.filter { $0.a && $0.b } }   | $0.a \|\| $0.b                 |
        | a default argument     | func f(x: Bool = a && b) { }              | a \|\| b                       |
        | a stored property      | struct S { let x = a && b }               | a \|\| b                       |
        | a global               | let x = a && b                            | a \|\| b                       |

    Scenario: A connector in a case's where filter is swapped
      Given the Swift file:
        """swift
        func f() {
            switch x {
            case 1 where a && b: g()
            default: h()
            }
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the changes are:
        | line | before | after |
        | 3    | &&     | \|\|  |

    # Pinned by ChangeLogicalConnectorOperatorTests, for a file with CRLF line endings too.
    Scenario: Text of more than one byte a character, earlier in the file, doesn't move the swap
      Given the Swift file:
        """swift
        func f() -> Bool {
            g("🙂🙂🙂🙂🙂🙂🙂🙂🙂🙂🙂🙂🙂🙂🙂🙂")
            return a && b
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the mutated code is:
        | g("🙂🙂🙂🙂🙂🙂🙂🙂🙂🙂🙂🙂🙂🙂🙂🙂") return a \|\| b |

  Rule: Only && and || between two operands are swapped

    Scenario: The commas of a condition list are left alone, and a connector in one of its conditions isn't
      Given the Swift file:
        """swift
        func f() {
            if a, let b = c, d || e { g() }
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the mutated code is:
        | if a, let b = c, d && e { g() } |

    Scenario Outline: <what> is left alone
      Given the Swift file:
        """swift
        <code>
        """
      When ChangeLogicalConnector looks for mutants
      Then there are no mutants

      Examples:
        | what                            | code                                              |
        | the bitwise &                   | func f() { let x = a & b }                        |
        | the bitwise ^                   | func f() { let x = a ^ b }                        |
        | the bitwise \|                  | func f() { let x = a \| b }                       |
        | a mask's .&                     | func f() { let x = a .& b }                       |
        | an operator that starts with && | func f() { let x = a &&& b }                      |
        | a ! by itself                   | func f() { let x = !a }                           |
        | && passed as a function         | func f() { let x = xs.reduce(true, &&) }          |
        | &&'s declaration                | func && (a: Rule, b: Rule) -> Rule { Rule(a, b) } |
        | && in a string's text           | func f() { g("a && b") }                          |
        | && in a comment                 | func f() { g() /* a && b */ }                     |

  Rule: The condition of a #if or #elseif is left alone, and the code inside its clauses isn't

    # A mutant of one would change which clause compiles, and code for another platform may not build.
    Scenario: The connectors of each clause's code are swapped, and those of the conditions aren't
      Given the Swift file:
        """swift
        func f() {
            #if !(os(iOS) && DEBUG)
            g(a && b)
            #elseif os(tvOS) || TEST
            g(c || d)
            #else
            g(e && f)
            #endif
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the changes are:
        | line | before | after |
        | 3    | &&     | \|\|  |
        | 5    | \|\|   | &&    |
        | 7    | &&     | \|\|  |

  Rule: It swaps a connector whatever the other operators do with the same code

    Scenario: In a run, a returned connector gets its swap beside ReplaceBooleanValue's pair
      Given the Swift file:
        """swift
        func f() -> Bool {
            return a && b
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ChangeLogicalConnector |
        | ReplaceBooleanValue    |
        | ReplaceBooleanValue    |

    Scenario: In a run, a connector in a condition gets its swap beside NegateConditional's negation
      Given the Swift file:
        """swift
        func f() {
            if a || b { return }
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ChangeLogicalConnector |
        | NegateConditional      |

    Scenario: In a run, a connector between comparisons gets its swap beside each comparison's mutants
      Given the Swift file:
        """swift
        func f() {
            g(a == b && c == d)
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ChangeLogicalConnector        |
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |
        | RemoveSideEffects             |

  Rule: A report places a connector that starts a line on the line above, and can name a comment beside it

    # It keeps the places and text that recorded results, baselines and triage entries name its mutants by.
    # TokenAwareVisitorTests pins the columns, and Docs/mutation_operators.md compares the operators.
    Scenario: A connector that starts a line is reported on the line above, and one that ends a line on its own
      Given the Swift file:
        """swift
        func f() -> Bool {
            return a
                && b ||
                c
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the changes are:
        | line | before | after | description        |
        | 2    | &&     | \|\|  | changed && to \|\| |
        | 3    | \|\|   | &&    | changed \|\| to && |

    Scenario: Past a blank line, a connector that starts a line is reported on the last line of code
      Given the Swift file:
        """swift
        func f() -> Bool {
            return a

                && b
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the changes are:
        | line | before |
        | 2    | &&     |

    Scenario: A comment after the connector is part of the change, and stays in the mutated code
      Given the Swift file:
        """swift
        func f() -> Bool {
            return a && /* both */ b
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the changes are:
        | before        | after | description                   |
        | && /* both */ | \|\|  | changed && /* both */ to \|\| |
      And the mutated code is:
        | return a \|\| /* both */ b |

    Scenario: A comment that starts the connector's line is part of the change, and the place is still the line above
      Given the Swift file:
        """swift
        func f() -> Bool {
            return a
                /* both */ && b
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the changes are:
        | line | before        | after | description                   |
        | 2    | /* both */ && | \|\|  | changed /* both */ && to \|\| |

    Scenario: A comment between the left operand and the connector on one line isn't part of the change
      Given the Swift file:
        """swift
        func f() -> Bool {
            return a /* both */ && b
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the changes are:
        | line | before | after | description        |
        | 2    | &&     | \|\|  | changed && to \|\| |
      And the mutated code is:
        | return a /* both */ \|\| b |

    Scenario Outline: A comment that ends the left operand's line isn't part of the change, as in <code>
      Given the Swift file:
        """swift
        func f() -> Bool {
            return <code>
                && b
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the changes are:
        | line | before | after | description        |
        | 2    | &&     | \|\|  | changed && to \|\| |

      Examples:
        | code        |
        | a // why    |
        | a /* why */ |

  Rule: A muter: comment leaves a connector out

    Scenario: muter:disable leaves out what follows it, until a muter:enable
      Given the Swift file:
        """swift
        func f() {
            // muter:disable
            let x = a && b
            // muter:enable
            let y = a || b
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the changes are:
        | line | before |
        | 5    | \|\|   |

    Scenario: A muter:disable after a connector leaves out that connector and the ones after it
      Given the Swift file:
        """swift
        func f() -> Bool {
            return a &&
                b && // muter:disable
                c &&
                d
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the changes are:
        | line | before |
        | 2    | &&     |

    # The comment covers the statement it ends, so it should leave out the connector before it too. Today it leaves out
    # only the b and what follows: https://github.com/Joseph-Cursio/SwiftMutator/issues/456. So do the operators that
    # change arithmetic, a comparison, a ?? or a ternary.
    @wip
    Scenario: A muter:disable at the end of a connector's line leaves the connector out
      Given the Swift file:
        """swift
        func f() -> Bool {
            return a && b // muter:disable
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then there are no mutants

    # It leaves out the mutants reported on the next line, beside those whose code starts there, and a connector that
    # starts a line is reported on the line above. ChangeArithmeticOperator places its mutants at the operator itself,
    # so there the comment leaves out one line's alone.
    Scenario: muter:disable-next-line leaves out the next line's connector, and one that starts the line after that
      Given the Swift file:
        """swift
        func f() -> Bool {
            return a
                // muter:disable-next-line
                && b
                || c
                || d
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the mutated code is:
        | return a // muter:disable-next-line && b \|\| c && d |

    Scenario: muter:disable-next-line above a line that ends in a connector leaves that one out alone
      Given the Swift file:
        """swift
        func f() -> Bool {
            // muter:disable-next-line
            return a &&
                b ||
                c
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the changes are:
        | line | before |
        | 4    | \|\|   |

    Scenario: A muter:disable in a #if's condition still leaves out the code after it
      Given the Swift file:
        """swift
        func f() {
            #if (os(iOS) || // muter:disable
                os(tvOS))
            g(a && b)
            #endif
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then there are no mutants

    Scenario: A muter:enable in a #if's condition still brings back the code after it
      Given the Swift file:
        """swift
        func f() {
            // muter:disable
            #if (os(iOS) || // muter:enable
                os(tvOS))
            g(a && b)
            #endif
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then the changes are:
        | line | before |
        | 5    | &&     |
