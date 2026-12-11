# Living documentation of what SwiftMutator does, run as tests by muterSpecs: see Specs/README.md.
# Every Then below was checked against the code on 2026-12-10 by running it.

@operator:RelationalOperatorReplacement
Feature: RelationalOperatorReplacement asks for a test on each side of a comparison

  Tests that kill an ordering comparison's mutants have seen it both true and false, and checked the values on
  either side of it. Of the seven ways to change `a < b`, Kaminski, Ammann and Offutt showed three are enough:
  `a <= b`, which RelationalBoundary gives, and `a != b` and `false`, which this operator gives. An equality check
  gets `true` and `false`, which ask for one test where its sides are equal and one where they differ: the paper's
  `<=` and `>=` for `==` don't compile on a type that is only `Equatable`, and the syntax tree has no types to tell.

  Rule: An ordering comparison gets its operator swapped, and is replaced with the value it has when its sides are equal

    So `<` and `>` are replaced with `false`, and `<=` and `>=` with `true`. Each constant is wrong only where the
    comparison isn't what it is at equality, as `false` in place of `a < b` is wrong only where `a < b`.

    Scenario Outline: <original> becomes <swapped>, or false
      Given the Swift file:
        """swift
        func isInRange(_ value: Int) -> Bool {
            return value <original> 10
        }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the changes are:
        | line | before              | after     | description                        |
        | 2    | <original>          | <swapped> | changed <original> to <swapped>    |
        | 2    | value <original> 10 | false     | replaced the comparison with false |
      And the mutated code is:
        | return value <swapped> 10 |
        | return false              |

      Examples:
        | original | swapped |
        | <        | !=      |
        | >        | !=      |

    Scenario Outline: <original> becomes <swapped>, or true
      Given the Swift file:
        """swift
        func isInRange(_ value: Int) -> Bool {
            return value <original> 10
        }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the changes are:
        | line | before              | after     | description                       |
        | 2    | value <original> 10 | true      | replaced the comparison with true |
        | 2    | <original>          | <swapped> | changed <original> to <swapped>   |
      And the mutated code is:
        | return true               |
        | return value <swapped> 10 |

      Examples:
        | original | swapped |
        | <=       | ==      |
        | >=       | ==      |

  Rule: An equality check is replaced with true and with false, and its operator is left alone

    Scenario Outline: <original> becomes true, or false
      Given the Swift file:
        """swift
        func isExact(_ value: Int) -> Bool {
            return value <original> 10
        }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the changes are:
        | line | before              | after | description                        |
        | 2    | value <original> 10 | true  | replaced the comparison with true  |
        | 2    | value <original> 10 | false | replaced the comparison with false |

      Examples:
        | original |
        | ==       |
        | !=       |

    Scenario: An identity check is left alone
      Given the Swift file:
        """swift
        func isSame(_ lhs: AnyObject, _ rhs: AnyObject) -> Bool {
            return lhs === rhs && lhs !== rhs
        }
        """
      When RelationalOperatorReplacement looks for mutants
      Then there are no mutants

  Rule: A constant replaces the whole comparison, as the standard library's operators bind

    Scenario: Arithmetic on either side goes with the comparison
      Given the Swift file:
        """swift
        func fits(_ count: Int, _ limit: Int) -> Bool {
            return count + 1 < limit
        }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the mutated code is:
        | return count + 1 != limit |
        | return false              |

    Scenario: A comparison beside && is replaced alone
      Given the Swift file:
        """swift
        func isReady(_ count: Int, _ limit: Int, _ open: Bool) -> Bool {
            return count < limit && open
        }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the mutated code is:
        | return count != limit && open |
        | return false && open          |

    Scenario: A try that covers the comparison alone goes with it
      Given the Swift file:
        """swift
        func isSmall() throws -> Bool {
            return try load() < 1
        }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the changes are:
        | before         | after |
        | <              | !=    |
        | try load() < 1 | false |

    Scenario: An await that covers the comparison alone goes with it
      Given the Swift file:
        """swift
        func isSmall() async -> Bool {
            return await load() < 1
        }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the changes are:
        | before           | after |
        | <                | !=    |
        | await load() < 1 | false |

    Scenario: A comment beside the comparison stays where it was
      Given the Swift file:
        """swift
        func isEmpty(_ count: Int) -> Bool {
            return count == 0 // nothing left
        }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the mutated code is:
        | return true // nothing left  |
        | return false // nothing left |

  Rule: Where a constant can't stand, the operator is swapped instead, == and != too

    Scenario Outline: <case> keeps its swap alone
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | case                                           | code                        | mutated          |
        | An assertion library's comparison              | expect(x) == 1              | expect(x) != 1   |
        | A function's one statement, with no return type | count == 0                  | count != 0       |
        | A closure's only use of its $0                 | _ = items.filter { $0 > 1 } | $0 != 1          |
        | A comparison beside an unknown operator        | _ = a <~> b == c            | _ = a <~> b != c |

    Scenario: A try that covers more than the comparison leaves it its swap alone
      Given the Swift file:
        """swift
        func isSmall() throws -> Bool {
            return try load() < 1 && check()
        }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the mutated code is:
        | return try load() != 1 && check() |

    Scenario: A try that covers a ternary leaves its condition its swap alone
      Given the Swift file:
        """swift
        func pick() throws -> Int {
            return try load() > 1 ? 2 : 3
        }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the mutated code is:
        | return try load() != 1 ? 2 : 3 |

    Scenario: A comparison under try? keeps its swap alone
      Given the Swift file:
        """swift
        func isSmall() -> Bool {
            return (try? load() < 1) ?? false
        }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the mutated code is:
        | return (try? load() != 1) ?? false |

    Scenario: A closure that names its parameter gets its constant
      Given the Swift file:
        """swift
        func f(items: [Int]) -> [Int] { items.filter { item in item > 1 } }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the mutated code is:
        | item != 1 |
        | false     |

    Scenario: The one statement of a function that writes its return type is its value, and gets its constants
      Given the Swift file:
        """swift
        func isEmpty(_ count: Int) -> Bool { count == 0 }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the mutated code is:
        | true  |
        | false |

    Scenario: The one statement of a getter is its value, and gets its constants
      Given the Swift file:
        """swift
        struct Stack {
            var count: Int
            var isEmpty: Bool { count == 0 }
        }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the mutated code is:
        | true  |
        | false |

  Rule: A loop's condition gets no constant that would keep the loop going

    A loop whose condition is always true runs until the time limit, and a timeout counts as a survivor.

    Scenario Outline: <case>
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | case                                  | code                                | mutated                            |
        | while a <= b keeps its swap alone     | while a <= b { a = next(a) }        | while a == b { a = next(a) }       |
        | while a != b keeps false alone        | while a != b { a = next(a) }        | while false { a = next(a) }        |
        | repeat-while a == b keeps false alone | repeat { a = next(a) } while a == b | repeat { a = next(a) } while false |
        | while !(a < b) keeps its swap alone   | while !(a < b) { a = next(a) }      | while !(a != b) { a = next(a) }    |

    Scenario: Beside || the comparison can still keep the loop going, so it keeps false alone
      Given the Swift file:
        """swift
        func f() { while a == b || done { a = next(a) } }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the changes are:
        | before | after |
        | a == b | false |

    Scenario: Beside && the rest of the condition can end the loop, so both constants stay
      Given the Swift file:
        """swift
        func f() { while a == b && ok { a = next(a) } }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the mutated code is:
        | while true && ok { a = next(a) }  |
        | while false && ok { a = next(a) } |

    Scenario: Beside another condition after a comma, both constants stay
      Given the Swift file:
        """swift
        func f() { while a == b, ok { a = next(a) } }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the mutated code is:
        | while true, ok { a = next(a) }  |
        | while false, ok { a = next(a) } |

    Scenario: An if keeps both constants
      Given the Swift file:
        """swift
        func f() { if a == b { run() } }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the mutated code is:
        | if true { run() }  |
        | if false { run() } |

  Rule: Only an operator in an expression is a comparison

    Scenario: An operator's declaration is left alone, and the comparison in its body is not
      Given the Swift file:
        """swift
        func == (lhs: Version, rhs: Version) -> Bool {
            return lhs.major == rhs.major
        }
        """
      When RelationalOperatorReplacement looks for mutants
      Then the changes are:
        | line | after |
        | 2    | true  |
        | 2    | false |

    Scenario: A generic constraint is left alone
      Given the Swift file:
        """swift
        func sum<T: Sequence>(_ items: T) -> Int where T.Element == Int {
            return items.reduce(0, +)
        }
        """
      When RelationalOperatorReplacement looks for mutants
      Then there are no mutants

  Rule: NegateConditional and ReplaceBooleanValue leave a condition or value that is one comparison to it

    Its constants stand for the comparison's negation, and for ReplaceBooleanValue's `true` and `false`. Under a `!`
    too: a `!` only swaps which constant is wrong where.

    Scenario: In a run, a condition that is one comparison gets its mutants from it and RelationalBoundary
      Given the Swift file:
        """swift
        func f(a: Int, b: Int) {
            guard a < b else { return }
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | RelationalBoundary            |
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |

    Scenario: In a run, a value that is one comparison gets its mutants from it alone
      Given the Swift file:
        """swift
        func f(a: Int, b: Int) -> Bool { return a == b }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |

    # ReplaceBooleanValue never mutates a condition: this one pins NegateConditional's side of the rule.
    Scenario: In a run, a condition that is one comparison under a ! gets its mutants from it and RelationalBoundary
      Given the Swift file:
        """swift
        func f(a: Int, b: Int) {
            guard !(a < b) else { return }
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | RelationalBoundary            |
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |

    Scenario: In a run, a value that is one comparison under a ! gets its mutants from it alone
      Given the Swift file:
        """swift
        func f(a: Int, b: Int) -> Bool { return !(a == b) }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |

  Rule: A muter: comment that leaves out any of a comparison's mutants leaves out all of them

    Scenario: muter:disable-next-line leaves out the next line
      Given the Swift file:
        """swift
        func f(_ value: Int) -> Bool {
            // muter:disable-next-line
            return value == 10
        }
        """
      When RelationalOperatorReplacement looks for mutants
      Then there are no mutants

    # The swap is on line 2, which no comment leaves out. Only the false constant, placed where the comparison ends, is
    # on the line left out, and that is enough to leave out the swap too.
    Scenario: Leaving out the line where the comparison ends leaves out the swap on the line before
      Given the Swift file:
        """swift
        func f(_ count: Int, _ limit: Int) -> Bool {
            return count <
                // muter:disable-next-line
                limit
        }
        """
      When RelationalOperatorReplacement looks for mutants
      Then there are no mutants

    # NegateConditional steps back only for a comparison that keeps all its mutants, and its negation is placed where
    # the condition starts, on line 2, which no comment leaves out.
    Scenario: In a run, leaving out a comparison's mutants brings back NegateConditional's negation
      Given the Swift file:
        """swift
        func f(count: Int, limit: Int) {
            if count
                // muter:disable-next-line
                == limit { return }
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | NegateConditional |
