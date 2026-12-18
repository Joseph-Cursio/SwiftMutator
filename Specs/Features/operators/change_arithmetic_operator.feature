# Living documentation of what SwiftMutator does, run as tests by muterSpecs: see Specs/README.md.
# Every Then below was checked against the code on 2026-12-18 by running it, including the scenarios no XCTest pins.

@operator:ChangeArithmeticOperator
Feature: ChangeArithmeticOperator swaps + and -, and * and /, and turns % into *

  The mutant survives unless some test checks the value the calculation gives, or the changed value stops the tests, as
  an overflow or a division by zero does. Each operator becomes one of the same precedence, so the rest of the
  calculation is grouped as before.

  Rule: Each arithmetic operator becomes another, and so does its assignment form

    Scenario Outline: <before> becomes <after>
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the changes are:
        | line | before   | after   | description                 |
        | 2    | <before> | <after> | changed <before> to <after> |
      And the mutated code is:
        | <mutated> |

      Examples:
        | before | after | code          | mutated       |
        | +      | -     | let x = a + 2 | let x = a - 2 |
        | -      | +     | let x = a - b | let x = a + b |
        | *      | /     | let x = a * b | let x = a / b |
        | /      | *     | let x = a / b | let x = a * b |
        | %      | *     | let x = a % b | let x = a * b |
        | +=     | -=    | total += 2    | total -= 2    |
        | -=     | +=    | total -= b    | total += b    |
        | *=     | /=    | total *= b    | total /= b    |
        | /=     | *=    | total /= b    | total *= b    |
        | %=     | *=    | total %= b    | total *= b    |

    Scenario: Each operator of a chain gets a mutant of its own, with the others unchanged
      Given the Swift file:
        """swift
        func f() {
            let x = a - b * c / d
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | let x = a + b * c / d |
        | let x = a - b / c / d |
        | let x = a - b * c * d |

    Scenario Outline: A calculation in <place> is mutated
      Given the Swift file:
        """swift
        <code>
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | place              | code                              | mutated              |
        | a one-line body    | func f() -> Int { a - b }         | a + b                |
        | a condition        | func f() { if a - b > c { g() } } | if a + b > c { g() } |
        | an argument        | func f() { g(a - b) }             | g(a + b)             |
        | a subscript        | func f() { g(items[a - b]) }      | g(items[a + b])      |
        | a string           | func f() { g("\(a - b) left") }   | g("\(a + b) left")   |
        | a closure          | func f() { items.map { $0 - b } } | $0 + b               |
        | a default argument | func f(size: Int = 60 * 60) { }   | 60 / 60              |
        | a stored property  | struct S { let size = 60 * 60 }   | 60 / 60              |

    Scenario: In a run, no other operator mutates a counter's change
      Given the Swift file:
        """swift
        func f() {
            index += 1
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ChangeArithmeticOperator |

  Rule: Only an arithmetic operator between two operands of an expression is mutated

    # Each has a number beside it, so it isn't left alone for want of a sign of numbers.
    Scenario Outline: <operator> is left alone, and so is <operator>=
      Given the Swift file:
        """swift
        func f() {
            let x = a <operator> 2
            total <operator>= 2
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then there are no mutants

      Examples:
        | operator |
        | &+       |
        | &-       |
        | &*       |
        | <<       |
        | >>       |
        | &<<      |
        | &>>      |

    Scenario Outline: <what> is left alone
      Given the Swift file:
        """swift
        <code>
        """
      When ChangeArithmeticOperator looks for mutants
      Then there are no mutants

      Examples:
        | what                        | code                                        |
        | an operator's declaration   | func - (a: Size, b: Size) -> Size { a }     |
        | + passed as a function      | func f() { let sum = numbers.reduce(0, +) } |
        | a minus sign before a value | func f() { let x = -a }                     |
        | an operator of a file's own | func f() { let x = a ** 2 }                 |

    Scenario: A #if condition is never mutated, and the code inside its clause is
      Given the Swift file:
        """swift
        func f() {
            #if VALUE - 1
            let x = a - b
            #endif
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the changes are:
        | line | before | after |
        | 3    | -      | +     |

  Rule: A + or += is mutated only with a sign that its operands are numbers

    They also join strings and arrays, which a `-` can't take apart, and the code's syntax doesn't say what type a name
    is. A mutant of each would fail to compile too often. The sign has to be in the same run of arithmetic: operands
    with nothing between them but the operators of the first rule, and those only integers take, such as `<<`, `&` and
    `&+`.

    Scenario Outline: <code> shows no sign of numbers, so it is left alone
      Given the Swift file:
        """swift
        func f() async throws {
            <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then there are no mutants

      Examples:
        | code                                    |
        | let total = price + tax                 |
        | let name = first + middle + last        |
        | text += line                            |
        | let x = Int(a) + b                      |
        | let x = a! + b                          |
        | let x = a + (b + c)                     |
        | let x = a + (try b())                   |
        | let x = a + (await b())                 |
        | let x = a + (unsafe b)                  |
        | let x = discount + b                    |
        | let sum = numbers.reduce(0) { $0 + $1 } |
        | let x = items.count(where: isOn) + b    |

    Scenario Outline: <code> needs no sign
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | code                    | mutated                 |
        | let total = price - tax | let total = price + tax |
        | total -= tax            | total += tax            |
        | let area = width * size | let area = width / size |

    Scenario Outline: <sign> is a sign of numbers, as in <code>
      Given the Swift file:
        """swift
        func f() {
            let x = <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | let x = <mutated> |

      Examples:
        | sign                        | code            | mutated         |
        | an integer                  | index + 1       | index - 1       |
        | an integer on the left      | 1 + index       | 1 - index       |
        | a decimal number            | a + 1.5         | a - 1.5         |
        | a negative value            | a + -b          | a - -b          |
        | a member named count        | items.count + a | items.count - a |
        | a variable named count      | a + count       | a - count       |
        | a name that ends in Count   | lineCount + a   | lineCount - a   |
        | a member that ends in Count | a + s.lineCount | a - s.lineCount |

    # With no types, a sign is a guess. Between two strings this mutant doesn't compile, and is left out as a build
    # error.
    Scenario: A name that ends in Count is a sign whatever it holds
      Given the Swift file:
        """swift
        func f() {
            let label = name + displayCount
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | let label = name - displayCount |

    Scenario Outline: A sign counts <where>, as in <code>
      Given the Swift file:
        """swift
        func f() async throws {
            let x = <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | let x = <mutated> |

      Examples:
        | where           | code                 | mutated              |
        | in parentheses  | a + (1)              | a - (1)              |
        | force-unwrapped | lineCount! + a       | lineCount! - a       |
        | after try       | a + (try s.count)    | a - (try s.count)    |
        | after await     | a + (await s.count)  | a - (await s.count)  |
        | after unsafe    | a + (unsafe s.count) | a - (unsafe s.count) |

    # Hardly anything but numbers takes these, so what is beside them is taken to be numbers too. The other operator has
    # a mutant of its own: each table row lists both, in the order of the code.
    Scenario Outline: Another arithmetic operator is a sign, as in <code>
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | <first>  |
        | <second> |

      Examples:
        | code              | first             | second            |
        | let x = a + b - c | let x = a - b - c | let x = a + b + c |
        | let x = a * b + c | let x = a / b + c | let x = a * b - c |
        | let x = a + b / c | let x = a - b / c | let x = a + b * c |
        | let x = a % b + c | let x = a * b + c | let x = a % b - c |
        | total -= a + b    | total += a + b    | total -= a - b    |
        | total *= a + b    | total /= a + b    | total *= a - b    |
        | total /= a + b    | total *= a + b    | total /= a - b    |
        | total %= a + b    | total *= a + b    | total %= a - b    |

    # What they give is an integer too, so it doesn't matter which of the two is worked out first: `a + b << c` is
    # `a + (b << c)`, and `a + b | c` is `(a + b) | c`.
    Scenario Outline: An operator that only integers take is a sign, as in <code>
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | code                   | mutated                |
        | let x = a + b << c     | let x = a - b << c     |
        | let x = a >> b + c     | let x = a >> b - c     |
        | let x = a & mask + b   | let x = a & mask - b   |
        | let x = a + b ^ c      | let x = a - b ^ c      |
        | let x = a &+ b + c     | let x = a &+ b - c     |
        | let x = a + b &- c     | let x = a - b &- c     |
        | let x = a + b &* c     | let x = a - b &* c     |
        | let x = a + (b & mask) | let x = a - (b & mask) |
        | total += a << n        | total -= a << n        |
        | total += bits & mask   | total -= bits & mask   |
        | flags <<= a + b        | flags <<= a - b        |
        | total += ~mask         | total -= ~mask         |

    Scenario: A | is a sign too
      Given the Swift file:
        """swift
        func f() {
            let x = a + b | c
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the changes are:
        | line | before | after |
        | 2    | +      | -     |

    Scenario Outline: One sign counts for every + of its run, as in <code>
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | <first>  |
        | <second> |

      Examples:
        | code              | first             | second            |
        | let x = a + b + 1 | let x = a - b + 1 | let x = a + b - 1 |
        | let x = 1 + a + b | let x = 1 - a + b | let x = 1 + a - b |
        | total += a + 1    | total -= a + 1    | total += a - 1    |
        | count += a + b    | count -= a + b    | count += a - b    |

    Scenario Outline: A calculation in parentheses that shows a sign is one itself, as in <code>
      Given the Swift file:
        """swift
        func f() {
            let x = <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | let x = <outside> |
        | let x = <inside>  |

      Examples:
        | code        | outside     | inside      |
        | a + (b + 1) | a - (b + 1) | a + (b - 1) |
        | a + (b * c) | a - (b * c) | a + (b / c) |

    Scenario Outline: Parentheses that hold more than arithmetic are no sign, as in <code>
      Given the Swift file:
        """swift
        func f() {
            let x = <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then there are no mutants

      Examples:
        | code                        |
        | item + (n == 1 ? one : s)   |
        | (names ?? 1) + more         |
        | names + (count > 1 ? a : b) |

    Scenario Outline: A number past <end> is no sign, as in <code>
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then there are no mutants

      Examples:
        | end           | code                        |
        | a comparison  | let x = a + b == 1          |
        | a comparison  | let x = 1 == a + b          |
        | a connector   | let x = n > 1 && a + b == c |
        | a ??          | let x = a + b ?? 1          |
        | a range       | let x = 1...a + b           |
        | a cast        | let x = 1 as Int + a        |
        | an assignment | count = a + b               |
        | a ternary's ? | let x = n > 1 ? a + b : c   |
        | a ternary's : | let x = n > 1 ? c : a + b   |

    Scenario: Each side of a comparison is a run of its own
      Given the Swift file:
        """swift
        func f() {
            let x = a + 1 == b + c
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | let x = a - 1 == b + c |

    Scenario: A number inside a call is no sign for a + outside it, and is for one inside
      Given the Swift file:
        """swift
        func f() {
            let x = a + g(b + 1)
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | let x = a + g(b - 1) |

    # A += takes all that follows it, and the value of `count == 1 ? "" : "s"` is a string, whatever count is.
    Scenario Outline: A sign after += counts only if all that follows is arithmetic, unlike in <code>
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then there are no mutants

      Examples:
        | code                          |
        | text += count == 1 ? "" : "s" |
        | items += count > 0 ? more : b |
        | numbers += 1...3              |

    Scenario: A sign before += counts, whatever follows it
      Given the Swift file:
        """swift
        func f() {
            count += isLong ? a : b
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | count -= isLong ? a : b |

  Rule: With a string or array literal in its run, no operator is mutated, as those aren't numbers

    Scenario Outline: <code> is left alone
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then there are no mutants

      Examples:
        | code                            |
        | let x = "Total: " + count       |
        | let x = count + " items"        |
        | let x = ("Total: ") + count     |
        | let x = lineCount + [1]         |
        | let x = folder / "name"         |
        | let x = folder / name + ".json" |
        | text += "Total: " + count       |

    # `folder / name + ".json"` is `(folder / name) + ".json"`, so a path is more often written as here.
    Scenario Outline: A literal in a calculation in parentheses counts for the operator outside too, as in <code>
      Given the Swift file:
        """swift
        func f() throws {
            <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then there are no mutants

      Examples:
        | code                                    |
        | let x = folder / (name + ".json")       |
        | let x = folder / (try name() + ".json") |
        | let x = ("Total: " + name) + itemCount  |
        | let x = itemCount + ([1] + more)        |
        | text += ("Total: " + itemCount)         |

    # What these parentheses give isn't the string.
    Scenario: A literal in parentheses that hold more than arithmetic doesn't count
      Given the Swift file:
        """swift
        func f() {
            let x = a - (name == "b" ? c : d)
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | let x = a + (name == "b" ? c : d) |

    Scenario Outline: A literal <where> doesn't count, as in <code>
      Given the Swift file:
        """swift
        func f() {
            let x = <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | let x = <mutated> |

      Examples:
        | where                 | code          | mutated       |
        | inside a call         | g("a") + 1    | g("a") - 1    |
        | whose member is read  | "a".count + b | "a".count - b |
        | whose element is read | [1, 2][i] + 1 | [1, 2][i] - 1 |
        | past the run's end    | a - 1 == "b"  | a + 1 == "b"  |

  Rule: A change that gives the same value isn't made, nor is one that divides by an integer literal zero

    Scenario Outline: <code> is left alone, as <mutated> gives the same
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then there are no mutants

      Examples:
        | code            | mutated         |
        | let x = a + 0   | let x = a - 0   |
        | let x = a - 0   | let x = a + 0   |
        | let x = a - 0.0 | let x = a + 0.0 |
        | let x = a * 1   | let x = a / 1   |
        | let x = a / 1   | let x = a * 1   |
        | let x = a * 1.0 | let x = a / 1.0 |
        | let x = a * -1  | let x = a / -1  |
        | let x = a / -1  | let x = a * -1  |
        | let x = a * (1) | let x = a / (1) |
        | let x = a * 0x1 | let x = a / 0x1 |
        | total += 0      | total -= 0      |
        | total -= 0      | total += 0      |
        | total *= 1      | total /= 1      |
        | total /= 1      | total *= 1      |
        | total *= -1     | total /= -1     |
        | total /= -1     | total *= -1     |

    Scenario Outline: <code> is mutated, as <mutated> gives another value
      Given the Swift file:
        """swift
        func f() {
            let x = <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | let x = <mutated> |

      Examples:
        | code  | mutated |
        | 0 - a | 0 + a   |
        | 0 + a | 0 - a   |
        | 1 * a | 1 / a   |
        | 1 / a | 1 * a   |
        | a % 1 | a * 1   |

    Scenario: Only the operator before the literal is left alone, not the rest of the chain
      Given the Swift file:
        """swift
        func f() {
            let x = a * 1 * b
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | let x = a * 1 / b |

    Scenario: An assignment is mutated when the literal is only part of what it takes
      Given the Swift file:
        """swift
        func f() {
            total *= 1 + b
            total -= 0 - b
            total /= 1 << n
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the changes are:
        | line | before | after |
        | 2    | *=     | /=    |
        | 2    | +      | -     |
        | 3    | -=     | +=    |
        | 3    | -      | +     |
        | 4    | /=     | *=    |

    # `1 << n` shifts the bits of 1 left n places, so it is 2 to the power n. A shift binds tighter than `*`, so
    # `a * 1 << n` is `a * (1 << n)`: with a 5 and n 3 it gives 40, and `a / 1 << n` gives 0.
    Scenario Outline: <code> is mutated, as the shift makes its literal only part of what it takes
      Given the Swift file:
        """swift
        func f() {
            let x = <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | let x = <mutated> |

      Examples:
        | code        | mutated     |
        | a * 1 << n  | a / 1 << n  |
        | a / 1 << n  | a * 1 << n  |
        | a * -1 << n | a / -1 << n |
        | a * 1 >> n  | a / 1 >> n  |

    Scenario Outline: <code> is left alone, as <why>
      Given the Swift file:
        """swift
        func f() {
            let x = <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then there are no mutants

      Examples:
        | code       | why                                                 |
        | a + 0 << n | a zero that is shifted is still zero                |
        | a * 1 & n  | & binds no tighter than *, so the 1 is all it takes |

    # A Double divided by 0 does compile, but the code doesn't show what type a is.
    Scenario Outline: <code> is left alone, as dividing an integer by a literal 0 doesn't compile
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then there are no mutants

      Examples:
        | code            |
        | let x = a * 0   |
        | let x = a * -0  |
        | let x = a * (0) |
        | total *= 0      |

    Scenario Outline: <code> is mutated, as dividing by a literal 0.0 compiles
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | code             | mutated          |
        | let x = a * 0.0  | let x = a / 0.0  |
        | let x = a * -0.0 | let x = a / -0.0 |
        | total *= 0.0     | total /= 0.0     |

  Rule: A * with a comment right after it is left alone, as its / would start a comment to the end of the line

    Scenario: A * with a block comment or a line comment right after it is left alone
      Given the Swift file:
        """swift
        func f() {
            let x = a */* why */ b
            let y = a *// why
                b
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then there are no mutants

    Scenario Outline: <code> is mutated, as its change starts no comment
      Given the Swift file:
        """swift
        func f() {
            <code>
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the mutated code is:
        | <mutated> |

      Examples:
        | code                    | mutated                 |
        | let x = a * /* why */ b | let x = a / /* why */ b |
        | let x = a /* why */ * b | let x = a /* why */ / b |
        | let x = a /* why */* b  | let x = a /* why *// b  |
        | let x = a %/* why */ b  | let x = a */* why */ b  |
        | let x = a -/* why */ b  | let x = a +/* why */ b  |
        | total *=/* why */ b     | total /=/* why */ b     |

  Rule: A report places the mutant at its operator, and leaves out a comment beside it

    # RelationalBoundary, RelationalOperatorReplacement and ChangeLogicalConnector place such a mutant at the end of the
    # line before, and keep the comment in the change: Docs/mutation_operators.md says why.
    Scenario: An operator that starts a line is reported on that line
      Given the Swift file:
        """swift
        func f() {
            let x = a // why
                - /* why not */ b
                * c
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the changes are:
        | line | before | after | description    |
        | 3    | -      | +     | changed - to + |
        | 4    | *      | /     | changed * to / |

  Rule: A muter: comment leaves an operator out

    Scenario: muter:disable leaves out what follows it, until a muter:enable
      Given the Swift file:
        """swift
        func f() {
            // muter:disable
            let x = a - b
            // muter:enable
            let y = a * b
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the changes are:
        | line | before |
        | 5    | *      |

    # Pinned by no XCTest.
    Scenario: muter:disable-next-line inside a calculation leaves out the operators of the next line alone
      Given the Swift file:
        """swift
        func f() {
            let x = a - b
                // muter:disable-next-line
                * c / d
                % e
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the changes are:
        | line | before |
        | 2    | -      |
        | 5    | %      |

    Scenario: A muter:disable inside a calculation leaves out the operators after it
      Given the Swift file:
        """swift
        func f() {
            let x = a - b
                // muter:disable
                * c
                / d
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the changes are:
        | line | before |
        | 2    | -      |
