# Living documentation of what SwiftMutator does, run as tests by muterSpecs: see Specs/README.md.
# Every Then below was checked against the code on 2026-12-23 by running it, including the scenarios no XCTest pins.

@operator:SwapTernary
Feature: SwapTernary swaps the two branches of a ternary

  The mutant survives unless some test tells the branches apart: it runs the ternary, and notices which of the two
  values it gave.

  Rule: Each branch takes the other's place, and the condition stays

    Scenario: The branches of a ternary change places
      Given the Swift file:
        """swift
        func label(isOn: Bool) -> String {
            return isOn ? "on" : "off"
        }
        """
      When SwapTernary looks for mutants
      Then the changes are:
        | line | before              | after               | description              |
        | 2    | isOn ? "on" : "off" | isOn ? "off" : "on" | swapped ternary operator |
      And the mutated code is:
        | return isOn ? "off" : "on" |

    # The swap puts a space after the branch it ends with, so that it can't join the word after it, as else.
    Scenario Outline: A ternary that is <place> is swapped
      Given the Swift file:
        """swift
        <code>
        """
      When SwapTernary looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | place                     | code                                       | mutated                       |
        | a one-line body           | func f() -> Int { a ? 1 : 2 }              | a ? 2 : 1                     |
        | an assigned value         | func f() { x = a ? 1 : 2 }                 | x = a ? 2 : 1                 |
        | added to a variable       | func f() { x += a ? 1 : 2 }                | x += a ? 2 : 1                |
        | a local let's value       | func f() { let x = a ? 1 : 2 }             | let x = a ? 2 : 1             |
        | a stored property's value | struct S { var x = a ? 1 : 2 }             | a ? 2 : 1                     |
        | a static's value          | struct S { static let x = a ? 1 : 2 }      | a ? 2 : 1                     |
        | a global's value          | let x = a ? 1 : 2                          | a ? 2 : 1                     |
        | a default argument        | func f(x: Int = a ? 1 : 2) { }             | a ? 2 : 1                     |
        | a closure's value         | func f() { xs.map { a ? $0 : 0 } }         | a ? 0 : $0                    |
        | an if's condition         | func f() { if a ? b : c { g() } }          | if a ? c : b { g() }          |
        | a loop's sequence         | func f() { for x in a ? xs : ys { g(x) } } | for x in a ? ys : xs { g(x) } |
        | a macro's argument        | func f() { #expect(a ? b : c == d) }       | #expect(a ? c == d : b )      |
        | a statement of its own    | func f() { a ? g() : h() }                 | a ? h() : g()                 |

    Scenario: A ternary in a string's interpolation is swapped
      Given the Swift file:
        """swift
        func total() -> String {
            "\(count) item\(count == 1 ? "" : "s")"
        }
        """
      When SwapTernary looks for mutants
      Then the changes are:
        | before                | after                 |
        | count == 1 ? "" : "s" | count == 1 ? "s" : "" |

    Scenario: Each ternary of a statement gets a mutant of its own, with the others unchanged
      Given the Swift file:
        """swift
        func f() {
            g(a ? 1 : 2, h(b ? 3 : 4))
        }
        """
      When SwapTernary looks for mutants
      Then the changes are:
        | before    | after     |
        | a ? 1 : 2 | a ? 2 : 1 |
        | b ? 3 : 4 | b ? 4 : 3 |

    Scenario Outline: A branch moves whole: <code>
      Given the Swift file:
        """swift
        func f() async throws { <code> }
        """
      When SwapTernary looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | code                    | mutated                 |
        | x = a ? n + 1 : n - 1   | x = a ? n - 1 : n + 1   |
        | x = a ? b == c : d && e | x = a ? d && e : b == c |
        | x = a ? 0 : n ?? 1      | x = a ? n ?? 1 : 0      |
        | x = a ? try g() : 0     | x = a ? 0 : try g()     |
        | x = a ? 0 : await g()   | x = a ? await g() : 0   |
        | x = a ? nil : n         | x = a ? n : nil         |

    Scenario Outline: The condition stays as it is: <code>
      Given the Swift file:
        """swift
        func f() async throws { <code> }
        """
      When SwapTernary looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | code                   | mutated                |
        | x = !a ? 1 : 2         | x = !a ? 2 : 1         |
        | x = a && b ? 1 : 2     | x = a && b ? 2 : 1     |
        | x = n ?? 0 > 1 ? 1 : 2 | x = n ?? 0 > 1 ? 2 : 1 |
        | x = try a() ? 1 : 2    | x = try a() ? 2 : 1    |

  Rule: Each link of a chain has a mutant of its own

    The first link's swap moves the rest of the chain whole, so only the link's own swap shows whether the choice it
    makes is tested.

    Scenario: A chain gets as many mutants as it has conditions
      Given the Swift file:
        """swift
        func size(n: Int) -> String {
            return n < 10 ? "small" : n < 100 ? "medium" : "large"
        }
        """
      When SwapTernary looks for mutants
      Then the mutated code is:
        | return n < 10 ? "small" : n < 100 ? "large" : "medium" |
        | return n < 10 ? n < 100 ? "medium" : "large" : "small" |

    Scenario Outline: The ternary inside <code> is swapped by itself too
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When SwapTernary looks for mutants
      Then the mutated code is:
        | <inner> |
        | <outer> |

      Examples:
        | code                    | inner                    | outer                   |
        | x = a ? b ? 1 : 2 : 3   | x = a ? b ? 2 : 1 : 3    | x = a ? 3 : b ? 1 : 2   |
        | x = a ? (b ? 1 : 2) : 3 | x = a ? (b ? 2 : 1 ) : 3 | x = a ? 3 : (b ? 1 : 2) |
        | x = a ? 1 : (b ? 2 : 3) | x = a ? 1 : (b ? 3 : 2 ) | x = a ? (b ? 2 : 3) : 1 |

  Rule: The first branch goes in parentheses where it might not be read as a branch at the end

    # Without them x = 1 would assign to the whole ternary, a guard's else would make the closure the guard's body, and
    # ** might take the whole ternary, as the expression doesn't say how tightly it binds. Any branch that ends in a }
    # gets them, a guard's or not.
    Scenario Outline: <code> becomes <mutated>
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When SwapTernary looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | code                                             | mutated                                            |
        | a ? x = 1 : g()                                  | a ? g() : (x = 1)                                  |
        | guard a ? xs.contains { $0 } : b else { return } | guard a ? b : (xs.contains { $0 }) else { return } |
        | x = a ? { 1 } : { 2 }                            | x = a ? { 2 } : ({ 1 })                            |
        | x = a ? 1 ** 2 : 3                               | x = a ? 3 : (1 ** 2)                               |

  Rule: Where an operator that isn't Swift's own follows the ternary, the condition is negated instead

    How tightly ** binds isn't in the expression: x = a ? 1 : 2 ** 3 may raise only the 2, or the whole ternary, and
    moving the wrong part doesn't always compile. Negating the condition takes the other branch in both.

    Scenario Outline: <code> becomes <mutated>
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When SwapTernary looks for mutants
      Then the changes are:
        | before | after     | description              |
        | <code> | <mutated> | swapped ternary operator |

      Examples:
        | code                     | mutated                     |
        | x = a ? 1 : 2 ** 3       | x = !(a) ? 1 : 2 ** 3       |
        | x = n > 1 ? 1 : 2 ** 3   | x = !(n > 1) ? 1 : 2 ** 3   |
        | x = try a() ? 1 : 2 ** 3 | x = try !(a()) ? 1 : 2 ** 3 |
        | x=a ? 1 : 2 ** 3         | x=(!(a)) ? 1 : 2 ** 3       |

    Scenario: Each link of a chain has its own condition negated
      Given the Swift file:
        """swift
        func f() {
            x = a ? 1 : b ? 2 : 3 ** 4
        }
        """
      When SwapTernary looks for mutants
      Then the mutated code is:
        | x = a ? 1 : !(b) ? 2 : 3 ** 4 |
        | x = !(a) ? 1 : b ? 2 : 3 ** 4 |

    Scenario Outline: Such an operator <place> doesn't matter
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When SwapTernary looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | place               | code                 | mutated               |
        | in the condition    | x = a ** b ? 1 : 2   | x = a ** b ? 2 : 1    |
        | outside parentheses | x = (a ? 1 : 2) ** 3 | x = (a ? 2 : 1 ) ** 3 |
        | in parentheses      | x = a ? 1 : (2 ** 3) | x = a ? (2 ** 3) : 1  |

  Rule: Some ternaries are left alone

    # No test could tell the mutant from the original.
    Scenario Outline: The branches of <code> are the same code, so it is left alone
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When SwapTernary looks for mutants
      Then there are no mutants

      Examples:
        | code                            |
        | x = a ? 1 : 1                   |
        | x = a ? n + 1 : n+1             |
        | x = a ? g(1) /* one */ : g( 1 ) |

    Scenario Outline: The branches of <code> aren't the same code, whatever they give
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When SwapTernary looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | code               | mutated               |
        | x = a ? n : (n)    | x = a ? (n) : n       |
        | x = a ? n : n + 0  | x = a ? n + 0 : n     |
        | x = a ? n : n ** 2 | x = !(a) ? n : n ** 2 |

    Scenario: A link whose branches are the same code leaves the other links their mutants
      Given the Swift file:
        """swift
        func f() {
            x = a ? 1 : b ? 2 : 2
        }
        """
      When SwapTernary looks for mutants
      Then the mutated code is:
        | x = a ? b ? 2 : 2 : 1 |

    # The swap would compile. SwapTernary just doesn't look at an expression with a cast among its terms.
    Scenario Outline: The cast in <code> keeps it from being swapped
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When SwapTernary looks for mutants
      Then there are no mutants

      Examples:
        | code                         |
        | x = a ? 1 : 2 as Int         |
        | x = a ? nil : n as? Int      |
        | x = a as! Bool ? 1 : 2       |
        | x = a ? 1 : b ? 2 : 3 as Int |

    Scenario Outline: <code> is swapped, as its cast is in parentheses or in the first branch
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When SwapTernary looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | code                     | mutated                  |
        | x = a ? 1 : (2 as Int)   | x = a ? (2 as Int) : 1   |
        | x = a ? n as? Int : nil  | x = a ? nil : n as? Int  |
        | x = (a as! Bool) ? 1 : 2 | x = (a as! Bool) ? 2 : 1 |

    Scenario Outline: An is doesn't count as a cast, so <code> is swapped
      Given the Swift file:
        """swift
        func f() { <code> }
        """
      When SwapTernary looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | code                 | mutated              |
        | x = a is Int ? 1 : 2 | x = a is Int ? 2 : 1 |
        | x = a ? b : c is Int | x = a ? c is Int : b |

    # An operator that isn't Swift's own may take the condition's a, or the whole ternary.
    Scenario: A ternary between two operators that aren't Swift's own is left alone
      Given the Swift file:
        """swift
        func f() {
            x = n ** a ? 1 : 2 ** 3
        }
        """
      When SwapTernary looks for mutants
      Then there are no mutants

    # The negated condition's ) can't follow a #endif on its line.
    Scenario: A ternary before such an operator is left alone if its condition ends in a #endif
      Given the Swift file:
        """swift
        func f() {
            x = a
                #if DEBUG
                .b
                #endif
                ? 1 : 2 ** 3
        }
        """
      When SwapTernary looks for mutants
      Then there are no mutants

    # += binds more loosely than ?:, so it adds to whichever of p and q the ternary gives. That compiles only with a +=
    # the project declares that takes its left side by value, as one for a class can. Swift's own changes a variable.
    Scenario: A ternary on the left of an assignment is left alone
      Given the Swift file:
        """swift
        func f() {
            a ? p : q += 1
        }
        """
      When SwapTernary looks for mutants
      Then there are no mutants

  Rule: The swap keeps the layout around it, so the mutant still parses

    # On one line with its comment, the swapped ternary would be part of the comment.
    Scenario: A comment that ends the condition's line keeps its line break, and one between the branches is dropped
      Given the Swift file:
        """swift
        func f() -> Int {
            return a // decides
                ? 1 // one
                : 2 // two
        }
        """
      When SwapTernary looks for mutants
      Then the mutated code is exactly:
        """swift
            return a // decides
                ? 2 : 1 // two
        """

    # Only a comment may follow a #endif on its line.
    Scenario: A branch that ends in a #endif has what follows it on a new line
      Given the Swift file:
        """swift
        func f() -> Int {
            return a ? 1 : b
                #if DEBUG
                .next
                #endif
        }
        """
      When SwapTernary looks for mutants
      Then the mutated code is exactly:
        """swift
            return a ? b
                #if DEBUG
                .next
                #endif
                : 1
        """

  Rule: A report places a mutant where its ternary ends, and a later link's at its ?

    Scenario: A chain with a link on each line
      Given the Swift file:
        """swift
        func f() -> Int {
            return a ? 1
                : b ? 2
                : c ? 3
                : 4
        }
        """
      When SwapTernary looks for mutants
      Then the changes are:
        | line | before                    | after                     |
        | 3    | b ? 2 : c ? 3 : 4         | b ? c ? 3 : 4 : 2         |
        | 4    | c ? 3 : 4                 | c ? 4 : 3                 |
        | 5    | a ? 1 : b ? 2 : c ? 3 : 4 | a ? b ? 2 : c ? 3 : 4 : 1 |

    Scenario: The change's text has what the ternary is assigned to, but not the comments above it
      Given the Swift file:
        """swift
        func f() {
            // why
            x = a /* here */ ? 1 : 2
        }
        """
      When SwapTernary looks for mutants
      Then the changes are:
        | line | before                   | after                    |
        | 3    | x = a /* here */ ? 1 : 2 | x = a /* here */ ? 2 : 1 |
      And the mutated code is:
        | // why x = a /* here */ ? 2 : 1 |

  Rule: It swaps a ternary whatever the other operators do with the code around it

    # false in both, true in both, and the two swapped; and the whole value true, then false.
    Scenario: In a run, a ternary between true and false gets its swap beside a flip of each
      Given the Swift file:
        """swift
        func f() -> Bool {
            return a ? true : false
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | FlipBooleanLiteral  |
        | FlipBooleanLiteral  |
        | ReplaceBooleanValue |
        | ReplaceBooleanValue |
        | SwapTernary         |

    # The comparison's own mutants are a constant true and a constant false, so none is the swap over again.
    Scenario: In a run, a ternary on an == gets its swap beside RelationalOperatorReplacement's two constants
      Given the Swift file:
        """swift
        func f() {
            x = a == b ? 1 : 2
        }
        """
      When every operator looks for mutants
      Then the mutated code is:
        | x = true ? 1 : 2   |
        | x = false ? 1 : 2  |
        | x = a == b ? 2 : 1 |

  Rule: A muter: comment leaves a ternary out, and being in a #if doesn't by itself

    Scenario: muter:disable leaves out what follows it, until a muter:enable
      Given the Swift file:
        """swift
        func f() {
            // muter:disable
            g(a ? 1 : 2)
            // muter:enable
            g(b ? 3 : 4)
        }
        """
      When SwapTernary looks for mutants
      Then the changes are:
        | line | before    |
        | 5    | b ? 3 : 4 |

    Scenario Outline: A muter:disable-next-line above <place> leaves the ternary out
      Given the Swift file:
        """swift
        func f() -> Int {
            // <first>
            return a
                ? 1
                // <second>
                : 2
        }
        """
      When SwapTernary looks for mutants
      Then there are no mutants

      Examples:
        | place                  | first                   | second                  |
        | where it starts        | muter:disable-next-line | why                     |
        | the line where it ends | why                     | muter:disable-next-line |

    Scenario: A muter:disable-next-line above a line between those two leaves nothing out
      Given the Swift file:
        """swift
        func f() -> Int {
            return a
                // muter:disable-next-line
                ? 1
                : 2
        }
        """
      When SwapTernary looks for mutants
      Then the changes are:
        | line |
        | 5    |

    Scenario Outline: A <comment> above <place> of a chain's second link leaves out that link alone
      Given the Swift file:
        """swift
        func f() -> Int {
            return a ? 1
                // <first>
                : b
                // <second>
                ? 2
                : 3
        }
        """
      When SwapTernary looks for mutants
      Then the changes are:
        | line |
        | 7    |

      Examples:
        | comment                 | place         | first         | second                  |
        | muter:disable           | the condition | muter:disable | why                     |
        | muter:disable           | the ?         | why           | muter:disable           |
        | muter:disable-next-line | the ?         | why           | muter:disable-next-line |

    # A later link goes by the line of its ? alone.
    Scenario: A muter:disable-next-line above only the condition of a chain's second link leaves out nothing
      Given the Swift file:
        """swift
        func f() -> Int {
            return a ? 1
                // muter:disable-next-line
                : b
                ? 2
                : 3
        }
        """
      When SwapTernary looks for mutants
      Then the changes are:
        | line |
        | 5    |
        | 6    |

    # A run then drops the mutants in the clauses its build doesn't compile.
    Scenario: The ternaries of each clause's code are swapped
      Given the Swift file:
        """swift
        func f() {
            #if DEBUG
            g(a ? 1 : 2)
            #else
            g(b ? 3 : 4)
            #endif
        }
        """
      When SwapTernary looks for mutants
      Then the changes are:
        | line | before    |
        | 3    | a ? 1 : 2 |
        | 5    | b ? 3 : 4 |
