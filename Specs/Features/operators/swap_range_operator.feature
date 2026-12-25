# Living documentation of what SwiftMutator does, run as tests by muterSpecs: see Specs/README.md.

@operator:SwapRangeOperator
Feature: SwapRangeOperator moves the end of a range by one value

  `0...5` includes its end and `0..<5` stops before it. Each mutant turns one into the other, so the code does one step
  too many or one too few. The mutant survives unless some test notices where the range ends.

  Rule: Each range operator becomes the other

    Scenario Outline: <original> becomes <mutated>
      Given the Swift file:
        """swift
        func load(_ pageCount: Int) {
            for page in 1<original>pageCount { show(page) }
        }
        """
      When SwapRangeOperator looks for mutants
      Then the changes are:
        | line | before     | after     | description                     |
        | 2    | <original> | <mutated> | changed <original> to <mutated> |
      And the mutated code is:
        | for page in 1<mutated>pageCount { show(page) } |

      Examples:
        | original | mutated |
        | ...      | ..<     |
        | ..<      | ...     |

    Scenario: Each range in an expression gets a mutant of its own
      Given the Swift file:
        """swift
        func isDate(_ month: Int, _ day: Int) -> Bool {
            return (1...12).contains(month) && (1..<32).contains(day)
        }
        """
      When SwapRangeOperator looks for mutants
      Then the mutated code is:
        | return (1..<12).contains(month) && (1..<32).contains(day) |
        | return (1...12).contains(month) && (1...32).contains(day) |

    Scenario Outline: <case> has no second operator to become
      Given the Swift file:
        """swift
        func f(items: [Int], numbers: Int...) {
            use(<code>)
        }
        """
      When SwapRangeOperator looks for mutants
      Then there are no mutants

      Examples:
        | case                               | code        |
        | A range with no end                | items[2...] |
        | A range with no start              | items[...2] |
        | A range that stops before its end  | items[..<2] |
        | A parameter that takes many values | numbers     |

  Rule: A range is swapped only where Swift takes either kind

    The two operators make different types, `ClosedRange` and `Range`, and SwiftMutator reads code without knowing its
    types. So it goes by where the range is.

    Scenario Outline: Swapped in <place>
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When SwapRangeOperator looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples: Loops, subscripts and members
        | place                                 | code                                        | mutated                                     |
        | what a loop goes through              | for day in 0..<7 { show(day) }              | for day in 0...7 { show(day) }              |
        | what a loop goes through, up to a sum | for day in 0..<count + 1 { show(day) }      | for day in 0...count + 1 { show(day) }      |
        | a loop that goes backwards            | for day in (0..<7).reversed() { show(day) } | for day in (0...7).reversed() { show(day) } |
        | a subscript                           | show(items[0..<3])                          | show(items[0...3])                          |
        | a subscript that is assigned to       | items[0..<3] = []                           | items[0...3] = []                           |
        | what contains is called on            | show((1...5).contains(level))               | show((1..<5).contains(level))               |
        | what map is called on                 | let names = (0..<3).map(name)               | let names = (0...3).map(name)               |

      Examples: Patterns
        | place                | code                                           | mutated                                        |
        | an if case           | if case 200..<300 = code { accept() }          | if case 200...300 = code { accept() }          |
        | an enum case's value | if case .failed(400...499) = reply { retry() } | if case .failed(400..<499) = reply { retry() } |
        | a tuple's pattern    | if case (0...9, _) = pair { accept() }         | if case (0..<9, _) = pair { accept() }         |
        | an optional          | if case (0..<5)? = saved { accept() }          | if case (0...5)? = saved { accept() }          |
        | a match with ~=      | let isTeen = 13..<20 ~= age                    | let isTeen = 13...20 ~= age                    |
        | one in parentheses   | let isTeen = (13..<20) ~= age                  | let isTeen = (13...20) ~= age                  |

      Examples: The calls it knows take either
        | place                 | code                                         | mutated                                      |
        | an Array made from it | let days = Array(1...31)                     | let days = Array(1..<31)                     |
        | a Set made from it    | let days = Set(1...31)                       | let days = Set(1..<31)                       |
        | zip                   | for pair in zip(1...3, names) { show(pair) } | for pair in zip(1..<3, names) { show(pair) } |
        | append(contentsOf:)   | items.append(contentsOf: 0..<3)              | items.append(contentsOf: 0...3)              |
        | replaceSubrange       | items.replaceSubrange(0..<3, with: [])       | items.replaceSubrange(0...3, with: [])       |
        | removeSubrange        | items.removeSubrange(0..<3)                  | items.removeSubrange(0...3)                  |

    Scenario: A switch's case is swapped, and the others stay as they are
      Given the Swift file:
        """swift
        func size(_ count: Int) -> String {
            switch count {
            case 0...9: return "small"
            default: return "large"
            }
        }
        """
      When SwapRangeOperator looks for mutants
      Then the changes are:
        | line | before | after |
        | 3    | ...    | ..<   |

    Scenario Outline: Left alone as <place>
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When SwapRangeOperator looks for mutants
      Then there are no mutants

      Examples: Its type may matter, so the mutant may not compile
        | place                          | code                             |
        | a value with a type written    | let valid: Range<Int> = 0..<5    |
        | a value with no type written   | let valid = 0..<5                |
        | a value that is returned       | return 0..<5                     |
        | a value that is assigned       | valid = 0..<5                    |
        | one side of ==                 | show(valid == 0..<5)             |
        | the fallback of a ??           | show(valid ?? 0..<5)             |
        | a branch of a ternary          | show(isShort ? 0..<5 : 0..<9)    |
        | an element of an array         | show([0..<5])                    |
        | the argument of any other call | text.lineLimit(2...4)            |
        | what clamped(to:) is called on | show((0..<5).clamped(to: valid)) |

      Examples: No test could tell, or only by chance
        | place                          | code                          |
        | what upperBound is asked of    | show((0..<5).upperBound)      |
        | the range of a random number   | show(Int.random(in: 0..<5))   |
        | what randomElement is asked of | show((0..<5).randomElement()) |

  Rule: Other operators change the ends, and this one the operator between them

    Scenario: A calculated end gets a mutant from each
      Given the Swift file:
        """swift
        func f(count: Int) {
            for index in 0..<count - 1 { show(index) }
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ChangeArithmeticOperator |
        | RemoveSideEffects        |
        | SwapRangeOperator        |

  Rule: A report names the operator alone, at its own place

    # As ChangeArithmeticOperator does, and the three older operators TokenAwareVisitor serves don't.
    Scenario: A comment beside the operator is no part of the change
      Given the Swift file:
        """swift
        func f(count: Int) {
            for index in 0
                /* stops before */ ..< count { show(index) }
        }
        """
      When SwapRangeOperator looks for mutants
      Then the changes are:
        | line | before | after | description        |
        | 3    | ..<    | ...   | changed ..< to ... |

  Rule: A muter: comment leaves a range out

    Scenario: muter:disable-next-line leaves out the next line's range
      Given the Swift file:
        """swift
        func f(count: Int) {
            // muter:disable-next-line
            for index in 0..<count { show(index) }
            for index in 1...count { show(index) }
        }
        """
      When SwapRangeOperator looks for mutants
      Then the changes are:
        | line | before | after |
        | 4    | ...    | ..<   |
