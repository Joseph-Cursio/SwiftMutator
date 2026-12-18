# Living documentation of what SwiftMutator does, run as tests by muterSpecs: see Specs/README.md.
# Every Then below was checked against the code on 2026-12-18 by running it, including the scenarios no XCTest pins.

@operator:NegateConditional
Feature: NegateConditional sends the code down the other branch

  Wrapping a condition in `!( )` takes the branch the code wouldn't have taken, so the mutant survives unless some
  test tells the two branches apart. It needs no operator in the condition, so it covers `if isValid`, which no
  operator that changes a comparison or a connector does.

  Rule: Each expression that is a condition of an if, guard or while is negated whole

    Scenario Outline: The condition of <statement> is negated
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When NegateConditional looks for mutants
      Then the changes are:
        | line | before  | after      | description           |
        | 2    | isReady | !(isReady) | negated the condition |
      And the mutated code is:
        | <mutated> |

      Examples:
        | statement | code                          | mutated                          |
        | an if     | if isReady { work() }         | if !(isReady) { work() }         |
        | a guard   | guard isReady else { return } | guard !(isReady) else { return } |
        | a while   | while isReady { work() }      | while !(isReady) { work() }      |

    Scenario: A condition joined by && is negated as one
      Given the Swift file:
        """swift
        func f() {
            if isValid && !isEmpty { work() }
        }
        """
      When NegateConditional looks for mutants
      Then the changes are:
        | line | before              | after                  | description           |
        | 2    | isValid && !isEmpty | !(isValid && !isEmpty) | negated the condition |

    Scenario: Each condition of a list gets a mutant of its own
      Given the Swift file:
        """swift
        func f() {
            if isValid, hasRoom { work() }
        }
        """
      When NegateConditional looks for mutants
      Then the mutated code is:
        | if !(isValid), hasRoom { work() } |
        | if isValid, !(hasRoom) { work() } |

    Scenario: A condition that is already negated is wrapped too
      Given the Swift file:
        """swift
        func f() {
            if !isEmpty { work() }
        }
        """
      When NegateConditional looks for mutants
      Then the changes are:
        | line | before   | after       |
        | 2    | !isEmpty | !(!isEmpty) |

    Scenario: An else if has a condition of its own
      Given the Swift file:
        """swift
        func f() {
            if isFull { stop() } else if isReady { work() }
        }
        """
      When NegateConditional looks for mutants
      Then the mutated code is:
        | if !(isFull) { stop() } else if isReady { work() } |
        | if isFull { stop() } else if !(isReady) { work() } |

    Scenario: An if that gives a value has its condition negated
      Given the Swift file:
        """swift
        func f() {
            let size = if isLarge { 10 } else { 1 }
        }
        """
      When NegateConditional looks for mutants
      Then the mutated code is:
        | let size = if !(isLarge) { 10 } else { 1 } |

  Rule: A condition that isn't an expression is left alone, and one beside it isn't

    Scenario Outline: <condition> is left alone
      Given the Swift file:
        """swift
        func f() {
            if <condition> { work() }
        }
        """
      When NegateConditional looks for mutants
      Then there are no mutants

      Examples:
        | condition               |
        | let value = optional    |
        | case .some = optional   |
        | #available(macOS 14, *) |

    Scenario: An expression after an if let is negated
      Given the Swift file:
        """swift
        func f() {
            if let value = optional, value.isReady { work() }
        }
        """
      When NegateConditional looks for mutants
      Then the mutated code is:
        | if let value = optional, !(value.isReady) { work() } |

    # It parses as an expression, but it can only be a condition itself.
    Scenario: #_hasSymbol is left alone, and another macro isn't
      Given the Swift file:
        """swift
        func f() {
            if #_hasSymbol(work) { work() }
            if #isReady { work() }
        }
        """
      When NegateConditional looks for mutants
      Then the changes are:
        | line | before   | after       |
        | 3    | #isReady | !(#isReady) |

  Rule: The literals true and false are left alone

    To the compiler `while true` never ends, so a function can end without a `return` after it. Negated, the loop can
    end, and the function no longer compiles.

    Scenario Outline: <code> is left alone
      Given the Swift file:
        """swift
        func f() async throws {
            <code>
        }
        """
      When NegateConditional looks for mutants
      Then there are no mutants

      Examples:
        | code                         |
        | while true { work() }        |
        | if false { work() }          |
        | guard (true) else { return } |
        | if !true { work() }          |
        | while try (true) { work() }  |
        | if await (true) { work() }   |

  Rule: Only an if, guard or while has a condition it negates

    Scenario Outline: The condition of <code> is left alone
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When NegateConditional looks for mutants
      Then there are no mutants

      Examples:
        | code                                                           |
        | repeat { work() } while isReady                                |
        | let size = isLarge ? 10 : 1                                    |
        | switch value { case 1 where isReady: work(); default: stop() } |

    # Pinned by no XCTest. RelationalBoundary and RelationalOperatorReplacement do mutate a comparison there.
    Scenario: A for-in loop's where filter is left alone
      Given the Swift file:
        """swift
        func f() {
            for item in items where item.isReady { work(item) }
        }
        """
      When NegateConditional looks for mutants
      Then there are no mutants

  Rule: The !( ) goes where the code still parses, with its comments where they were

    A few negated conditions still don't compile, as when the compiler had worked out that the loop never ends, and are
    left out as build errors. Docs/mutation_operators.md lists them.

    Scenario Outline: <marker> stays inside the parentheses
      Given the Swift file:
        """swift
        func f() async throws {
            if <marker> check() { work() }
        }
        """
      When NegateConditional looks for mutants
      Then the mutated code is:
        | if !(<marker> check()) { work() } |

      Examples:
        | marker |
        | try    |
        | await  |

    # `if!(a)` doesn't parse: touching the keyword before it, the `!` reads as a force unwrap. After a comma it would
    # parse, but gets the space too.
    Scenario Outline: A condition that touches what is before it gets a space, in <code>
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When NegateConditional looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | code                                     | mutated                                      |
        | if(isReady) { work() }                   | if !((isReady)) { work() }                   |
        | while(isReady) { work() }                | while !((isReady)) { work() }                |
        | guard(isReady) else { return }           | guard !((isReady)) else { return }           |
        | if case .some = value,isReady { work() } | if case .some = value, !(isReady) { work() } |

    # The table shows the code on one line. The `else` is on the line after the comment.
    Scenario: A comment after the condition stays outside the parentheses
      Given the Swift file:
        """swift
        func f() {
            guard isReady // not yet
            else { return }
        }
        """
      When NegateConditional looks for mutants
      Then the changes are:
        | line | before  | after      |
        | 2    | isReady | !(isReady) |
      And the mutated code is:
        | guard !(isReady) // not yet else { return } |

    # Nothing can follow `#endif` on its line, so the `)` would have no place.
    Scenario: A condition that ends in #endif is left alone
      Given the Swift file:
        """swift
        func f() {
            if value
                #if DEBUG
                .isReady
                #endif
            { work() }
        }
        """
      When NegateConditional looks for mutants
      Then there are no mutants

  Rule: While RelationalOperatorReplacement is on, a condition that is one comparison is left to it

    Its constant is wrong only where the negation is wrong too, so a test that kills the constant kills the negation.
    A run without that operator negates the comparison, whichever others it has.
    relational_operator_replacement.feature shows it for a bare comparison, for one under a `!`, and for one whose
    mutants a `muter:` comment leaves out, which brings the negation back.

    Scenario Outline: In a run, <code> gets no negation
      Given the Swift file:
        """swift
        func f() async throws {
            <code>
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |

      Examples:
        | code                           |
        | if a == b { return }           |
        | guard (a != b) else { return } |
        | if try a == b { return }       |
        | if await (a == b) { return }   |

    # RelationalOperatorReplacement leaves out the constant that would keep the loop going. What it keeps is wrong only
    # where the negation is too.
    Scenario: In a run, a loop's condition gets no negation, though it gets one constant fewer
      Given the Swift file:
        """swift
        func f() { while a != b { a = next(a) } }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | RelationalOperatorReplacement |

    Scenario: In a run, a loop's condition left with a swap alone gets no negation either
      Given the Swift file:
        """swift
        func f() { while a <= b { a = next(a) } }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | RelationalBoundary            |
        | RelationalOperatorReplacement |

    Scenario: By itself, NegateConditional negates a comparison
      Given the Swift file:
        """swift
        func f() {
            if a == b { return }
        }
        """
      When NegateConditional looks for mutants
      Then the changes are:
        | line | before | after     |
        | 2    | a == b | !(a == b) |

    Scenario: In a run, a comparison beside && is negated with the rest of its condition
      Given the Swift file:
        """swift
        func f() {
            if a == b && isReady { return }
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ChangeLogicalConnector        |
        | NegateConditional             |
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |

    Scenario: In a run, a comparison beside another condition after a comma is left alone, and the other isn't
      Given the Swift file:
        """swift
        func f() {
            if a == b, isReady { return }
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | NegateConditional             |
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |

    Scenario: In a run, an identity check is negated, as no other operator changes it
      Given the Swift file:
        """swift
        func f() {
            if a === b { return }
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | NegateConditional |

    Scenario Outline: In a run, a comparison no constant can replace is negated, as with <case>
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | NegateConditional             |
        | RelationalOperatorReplacement |

      Examples:
        | case                       | code                                             |
        | a closure's only use of $0 | let g: (Int) -> Void = { if $0 == 1 { return } } |
        | an unknown operator        | if a <~> b == c { return }                       |

    # Pinned by no XCTest. NegateConditional looks inside parentheses after a `try` or an `await`, but not after an
    # `unsafe`, so here its negation comes beside the two constants that stand for it. `if unsafe a == b` gets none.
    # Should this one?
    @undecided
    Scenario: In a run, a comparison in parentheses after unsafe gets a negation beside its constants
      Given the Swift file:
        """swift
        func f() {
            if unsafe (a == b) { return }
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | NegateConditional             |
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |

  Rule: A report places the mutant where the condition starts

    Scenario: A condition on a line of its own is reported on that line
      Given the Swift file:
        """swift
        func f() {
            if isValid,
               hasRoom {
                work()
            }
        }
        """
      When NegateConditional looks for mutants
      Then the changes are:
        | line | before  | after      |
        | 2    | isValid | !(isValid) |
        | 3    | hasRoom | !(hasRoom) |

    Scenario: A condition over several lines is reported on its first, and shown on one line
      Given the Swift file:
        """swift
        func f() {
            if isValid &&
                hasRoom {
                work()
            }
        }
        """
      When NegateConditional looks for mutants
      Then the changes are:
        | line | before             | after                 |
        | 2    | isValid && hasRoom | !(isValid && hasRoom) |

  Rule: A muter: comment leaves a condition out

    Scenario: muter:disable leaves out what follows it, until a muter:enable
      Given the Swift file:
        """swift
        func f() {
            // muter:disable
            if isValid { work() }
            // muter:enable
            if hasRoom { work() }
        }
        """
      When NegateConditional looks for mutants
      Then the changes are:
        | line | before  |
        | 5    | hasRoom |

    # Pinned by no XCTest.
    Scenario: muter:disable-next-line inside a list leaves out the condition on the next line alone
      Given the Swift file:
        """swift
        func f() {
            if isValid,
               // muter:disable-next-line
               hasRoom,
               isOpen { work() }
        }
        """
      When NegateConditional looks for mutants
      Then the changes are:
        | line | before  |
        | 2    | isValid |
        | 5    | isOpen  |

    Scenario: A muter:disable on a line of its own inside a list leaves out the conditions after it
      Given the Swift file:
        """swift
        func f() {
            if isValid,
               // muter:disable
               hasRoom { work() }
        }
        """
      When NegateConditional looks for mutants
      Then the changes are:
        | line | before  |
        | 2    | isValid |

    Scenario: A muter:disable after a condition's comma leaves out that condition and the rest
      Given the Swift file:
        """swift
        func f() {
            if isValid, // muter:disable
               hasRoom { work() }
        }
        """
      When NegateConditional looks for mutants
      Then there are no mutants
