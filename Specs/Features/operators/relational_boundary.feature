# Living documentation of what SwiftMutator does, run as tests by muterSpecs: see Specs/README.md.
# Every Then below was checked against the code on 2026-12-10 by running it, including the scenarios no XCTest pins.

@operator:RelationalBoundary
Feature: RelationalBoundary moves an ordering comparison's boundary by one value

  Turning `<` into `<=` changes the result only where the two sides are equal, so the mutant survives unless some
  test uses the edge value. It is the third of Kaminski, Ammann and Offutt's sufficient set for an ordering
  comparison, beside RelationalOperatorReplacement's two. Equality has no boundary, so `==` and `!=` are left to
  RelationalOperatorReplacement.

  Rule: Each ordering operator becomes its neighbour, and equality is left alone

    Scenario Outline: <original> becomes <mutated>
      Given the Swift file:
        """swift
        func isInRange(_ value: Int) -> Bool {
            return value <original> 10
        }
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line | before     | after     | description                     |
        | 2    | <original> | <mutated> | changed <original> to <mutated> |
      And the mutated code is:
        | return value <mutated> 10 |

      Examples:
        | original | mutated |
        | <        | <=      |
        | <=       | <       |
        | >        | >=      |
        | >=       | >       |

    Scenario: Equality has no boundary to move
      Given the Swift file:
        """swift
        func isExact(_ value: Int) -> Bool {
            return value == 10 && value != 11
        }
        """
      When RelationalBoundary looks for mutants
      Then there are no mutants

    Scenario: Each comparison in an expression gets a mutant of its own
      Given the Swift file:
        """swift
        func isBetween(_ value: Int) -> Bool {
            return value > 0 && value <= 10
        }
        """
      When RelationalBoundary looks for mutants
      Then the mutated code is:
        | return value >= 0 && value <= 10 |
        | return value > 0 && value < 10   |

  Rule: Only an operator in an expression is a comparison

    Scenario: An operator's declaration is left alone, and the comparison in its body is not
      Given the Swift file:
        """swift
        func < (lhs: Version, rhs: Version) -> Bool {
            return lhs.major < rhs.major
        }
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line | before | after |
        | 2    | <      | <=    |

    Scenario: A generic parameter's angle brackets are not comparisons
      Given the Swift file:
        """swift
        func largest<T: Comparable>(_ items: [T]) -> T? {
            return items.max()
        }
        """
      When RelationalBoundary looks for mutants
      Then there are no mutants

    # Pinned by no XCTest. The header of RelationalBoundaryOperatorTests.swift says "never in ... a `where` clause",
    # which holds for a generic constraint but not for a loop's filter.
    Scenario: A for-in loop's where filter is mutated
      Given the Swift file:
        """swift
        func f(xs: [Int]) { for x in xs where x > 1 { use(x) } }
        """
      When RelationalBoundary looks for mutants
      Then the mutated code is:
        | for x in xs where x >= 1 { use(x) } |

    Scenario: A #if condition is never mutated, and the code inside its clause is
      Given the Swift file:
        """swift
        func f(a: Int, b: Int) {
            #if !(VALUE < 1)
            run(a < b)
            #endif
        }
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line | before | after |
        | 3    | <      | <=    |

  Rule: It still mutates the comparisons RelationalOperatorReplacement gives no constant

    RelationalOperatorReplacement leaves out its constant for a comparison that is a statement of its own, one that
    keeps a loop going, and one that holds a closure's only use of its highest `$` argument. RelationalBoundary has no
    such exceptions, so those comparisons get two mutants in a run, not the three Docs/mutation_operators.md promises
    for each ordering operator.

    # Pinned by no XCTest.
    Scenario Outline: <case>
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When RelationalBoundary looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | case                               | code                          | mutated                |
        | An assertion library's comparison  | expect(x) < 1                 | expect(x) <= 1         |
        | A loop's condition                 | while a <= b { a += 1 }       | while a < b { a += 1 } |
        | A closure's only use of its $0     | _ = items.filter { $0 > 1 }   | $0 >= 1                |

    Scenario Outline: In a run, <case> gets two mutants
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | RelationalBoundary            |
        | RelationalOperatorReplacement |

      Examples:
        | case                               | code                               |
        | an assertion library's comparison  | expect(x) < 1                      |
        | a loop's condition                 | while a <= b { a = next(a) }       |
        | a closure's only use of its $0     | let big = items.filter { $0 > 1 }  |

    Scenario: Beside RelationalOperatorReplacement, an ordering comparison gets three mutants
      Given the Swift file:
        """swift
        func f(a: Int, b: Int) -> Bool { return a < b }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | RelationalBoundary            |
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |

  Rule: A report names the change by the operator's own text

    # The older operators keep a comment beside the operator in the change's text, as recorded results and triage
    # labels compare with it (TokenAwareVisitor.swift:19-24). ChangeArithmeticOperator doesn't. TokenAwareVisitorTests
    # pins it for each.
    Scenario: A comment beside the operator is part of the change's text
      Given the Swift file:
        """swift
        func f() -> Bool {
            return count < /* edge */ 10
        }
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line | before       | after | description                |
        | 2    | < /* edge */ | <=    | changed < /* edge */ to <= |
      And the mutated code is:
        | return count <= /* edge */ 10 |

  Rule: A muter: comment leaves a comparison out

    Scenario: muter:disable leaves out what follows it
      Given the Swift file:
        """swift
        func f() -> Bool {
            // muter:disable
            return count < 10
        }
        """
      When RelationalBoundary looks for mutants
      Then there are no mutants

    Scenario: muter:disable-next-line leaves out the next line
      Given the Swift file:
        """swift
        func f() -> Bool {
            // muter:disable-next-line
            return count < 10
        }
        """
      When RelationalBoundary looks for mutants
      Then there are no mutants

    # A tag on a line of its own before the operator was missed until 2026-12-10, for every operator TokenAwareVisitor
    # serves. DisableTagTests pins it for each of them.
    Scenario: A muter:disable between the left operand and the operator leaves the comparison out
      Given the Swift file:
        """swift
        func f() -> Bool {
            return count
                // muter:disable
                < 10
        }
        """
      When RelationalBoundary looks for mutants
      Then there are no mutants

    Scenario: A muter:enable between the left operand and the operator turns the comparison back on
      Given the Swift file:
        """swift
        func f() -> Bool {
            // muter:disable
            return count
                // muter:enable
                < 10
        }
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line | after |
        | 3    | <=    |
