# Living documentation of what SwiftMutator does, run as tests by muterSpecs: see Specs/README.md.
# Every Then below was checked against the code on 2026-12-23 by running it, including the scenarios no XCTest pins.

Feature: A muter: comment leaves code out of a run

  muter:disable-declaration leaves out one declaration, muter:disable-next-line one line, and muter:disable all that
  follows, until a muter:enable or the end of the file. Code that is left out gets no mutant from any operator, or from
  those the comment names. Most scenarios here look for true and false, which FlipBooleanLiteral changes, as they are
  easy to see.

  Rule: A comment counts when it starts with one of the four words

    # Any kind of comment does, and a reason can follow the word.
    Scenario Outline: <comment> counts
      Given the Swift file:
        """swift
        func f() {
            g(true)
            <comment>
            g(false)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 2    | true   |

      Examples:
        | comment                                 |
        | // muter:disable                        |
        | /// muter:disable                       |
        | /* muter:disable */                     |
        | /** muter:disable */                    |
        | //muter:disable                         |
        | // muter:disable because it's generated |
        | // muter:disable-next-line it is slow   |
        | // muter:disable-declaration            |

    # It only mentions the word, or spells it another way.
    Scenario Outline: <comment> leaves out nothing
      Given the Swift file:
        """swift
        func f() {
            <comment>
            g(true)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 3    | true   |

      Examples:
        | comment                       |
        | // see muter:disable          |
        | // TODO: muter:disable        |
        | // muter:disabled             |
        | // muter:disable-line         |
        | // muter:disable, for now     |
        | // muter: disable             |
        | // Muter:disable              |
        | let text = "// muter:disable" |

    Scenario: A muter:enable with a reason after it counts too
      Given the Swift file:
        """swift
        func f() {
            // muter:disable
            g(true)
            // muter:enable the rest matters
            g(false)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 5    | false  |

  Rule: muter:disable leaves out what follows, until a muter:enable

    Scenario: Code between the two is left out
      Given the Swift file:
        """swift
        func f() {
            g(true)
            // muter:disable
            g(true)
            g(false)
            // muter:enable
            g(false)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 2    | true   |
        | 7    | false  |

    Scenario: With no muter:enable, the rest of the file is left out
      Given the Swift file:
        """swift
        func f() {
            g(true)
            // muter:disable
            g(true)
        }

        func h() {
            g(false)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 2    | true   |

    Scenario: A muter:disable in a block leaves out the code after the block too
      Given the Swift file:
        """swift
        func f() {
            if ready {
                // muter:disable
                g(true)
            }
            g(false)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then there are no mutants

    Scenario: A muter:enable right after a muter:disable wins
      Given the Swift file:
        """swift
        func f() {
            // muter:disable
            // muter:enable
            g(true)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 4    | true   |

    Scenario: A muter:disable right after a muter:enable wins
      Given the Swift file:
        """swift
        func f() {
            // muter:enable
            // muter:disable
            g(true)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then there are no mutants

    Scenario: A muter:enable with nothing left out changes nothing
      Given the Swift file:
        """swift
        func f() {
            // muter:enable
            g(true)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 3    | true   |

    Scenario: A muter:enable beside code, with nothing left out, changes nothing
      Given the Swift file:
        """swift
        func f() {
            g(true) // muter:enable
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 2    | true   |

    Scenario: On a line of its own inside a call, a muter:disable leaves out only the arguments after it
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

  Rule: Beside code, a muter:disable covers the statement it ends too, and a muter:enable starts after that code

    Scenario: A muter:disable at the end of a statement leaves out that statement and what follows
      Given the Swift file:
        """swift
        func f() {
            g(true)
            g(false) // muter:disable
            g(true)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 2    | true   |

    Scenario: A muter:enable beside a line starts after that line
      Given the Swift file:
        """swift
        func f() {
            // muter:disable
            g(true)
            g(true) // muter:enable
            g(false)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 5    | false  |

    # It ends no statement, only the {. A muter:disable-declaration there covers the whole function.
    Scenario: A muter:disable beside a line that opens a block leaves that line in
      Given the Swift file:
        """swift
        func f(a: Bool = false) { // muter:disable
            g(true)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 1    | false  |

    Scenario: A muter:disable at the end of a line of two statements covers the second alone
      Given the Swift file:
        """swift
        func f() {
            g(true); g(false) // muter:disable
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 2    | true   |

    Scenario: A muter:disable inside a line covers the argument it follows
      Given the Swift file:
        """swift
        func f() {
            g(true, false, /* muter:disable */ true)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 2    | true   |

    Scenario Outline: A muter:disable at the end of <code> covers all of it
      Given the Swift file:
        """swift
        func f() {
            g(false)
            <text> // muter:disable
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 2    | false  |

      Examples:
        | code                            | text                              |
        | an if and its else              | if a { g(true) } else { g(true) } |
        | a do and its catch              | do { g(true) } catch { g(true) }  |
        | a call and its closures         | h { g(true) } then: { g(true) }   |
        | a declaration and its attribute | @Flag(true) var x = true          |

    Scenario: A muter:disable at the end of a statement of several lines covers it from its start
      Given the Swift file:
        """swift
        func f() -> Bool {
            return a
                && b // muter:disable
        }
        """
      When ChangeLogicalConnector looks for mutants
      Then there are no mutants

    Scenario: A muter:disable at the end of an if covers all of it, though a muter:enable is inside
      Given the Swift file:
        """swift
        func f() {
            if a {
                // muter:enable
                g(true)
            } // muter:disable
            // muter:enable
            g(false)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 7    | false  |

    # Each is one of a list, and stands on its own.
    Scenario Outline: A muter:disable beside the last <item> does not cover the earlier ones
      Given the Swift file:
        """swift
        <first>
        <second> // muter:disable
        <end>
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line |
        | 1    |

      Examples:
        | item                 | first                            | second            | end |
        | element              | let x = [true,                   | true,             | ]   |
        | argument             | let x = g(true,                  | true              | )   |
        | value of a let       | let x = true,                    | y = true          |     |
        | statement of a case  | switch x { default: g(true)      | g(true)           | }   |
        | case of an enum case | enum E { case a(b: Bool = true), | c(d: Bool = true) | }   |

  Rule: muter:disable-next-line leaves out the line after the comment

    Scenario: Only the line after a muter:disable-next-line is left out
      Given the Swift file:
        """swift
        func f() {
            g(true)
            // muter:disable-next-line
            g(true, false)
            g(false)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 2    | true   |
        | 5    | false  |

    Scenario: A muter:disable-next-line beside code leaves out the line after that code
      Given the Swift file:
        """swift
        func f() {
            g(true) // muter:disable-next-line
            g(true)
            g(false)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 2    | true   |
        | 4    | false  |

    Scenario: muter:disable-next-line on the last line leaves out nothing
      Given the Swift file:
        """swift
        func f() {
            g(true)
        }
        // muter:disable-next-line
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 2    | true   |

    Scenario: muter:disable-next-line above a blank line leaves out nothing
      Given the Swift file:
        """swift
        func f() {
            // muter:disable-next-line

            g(true)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 4    | true   |

    # A report places the mutant there.
    Scenario: A muter:disable-next-line above the last line of a call leaves out its removal
      Given the Swift file:
        """swift
        func f() {
            save(
                first
                // muter:disable-next-line
            )
        }
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

    # The call starts on the line that is left out, and the true is on the one after.
    Scenario: A muter:disable-next-line above a call leaves out its removal, but not a literal on a later line of it
      Given the Swift file:
        """swift
        func f() {
            // muter:disable-next-line
            save(
                true
            )
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | FlipBooleanLiteral |

    # A mutant counts as on the line where a report places it, too.
    Scenario: A muter:disable-next-line above the line a ternary ends on leaves out its swap
      Given the Swift file:
        """swift
        func f() -> Int {
            return ready
                // muter:disable-next-line
                ? 1 : 2
        }
        """
      When SwapTernary looks for mutants
      Then there are no mutants

    # These operators place such a mutant at the end of the line above. See Docs/mutation_operators.md.
    Scenario Outline: A muter:disable-next-line above a line covers the <operator> that starts the line after it
      Given the Swift file:
        """swift
        func f() -> Bool {
            // muter:disable-next-line
            return a
                <operator> b
        }
        """
      When <name> looks for mutants
      Then there are no mutants

      Examples:
        | operator | name                   |
        | &&       | ChangeLogicalConnector |
        | <        | RelationalBoundary     |

    # This operator places its mutant at the -.
    Scenario: A muter:disable-next-line above a line does not cover the - that starts the line after it
      Given the Swift file:
        """swift
        func f() -> Int {
            // muter:disable-next-line
            return a
                - b
        }
        """
      When ChangeArithmeticOperator looks for mutants
      Then the changes are:
        | line |
        | 4    |

  Rule: muter:disable-declaration leaves out the declaration below it, or beside it

    Scenario: A function is left out whole, and the next one is not
      Given the Swift file:
        """swift
        // muter:disable-declaration
        func f() {
            g(true)
        }

        func h() {
            g(false)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 7    | false  |

    Scenario Outline: <declaration> is left out
      Given the Swift file:
        """swift
        struct S {
            var a = false
            // muter:disable-declaration
            <code>
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 2    | false  |

      Examples:
        | declaration         | code                                            |
        | A function          | func f() { g(true) }                            |
        | An initializer      | init() { g(true) }                              |
        | A property          | var b = true                                    |
        | A computed property | var b: Bool { g(true) }                         |
        | A subscript         | subscript(i: Int) -> Bool { g(true) }           |
        | A type              | struct T { var b = true; func f() { g(true) } } |

    Scenario: A type is left out without its extensions
      Given the Swift file:
        """swift
        // muter:disable-declaration
        struct S {
            var a = true
        }

        extension S {
            var b: Bool { g(false) }
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 7    | false  |

    Scenario: One accessor is left out without the other
      Given the Swift file:
        """swift
        struct S {
            var a: Bool {
                // muter:disable-declaration
                get { g(true) }
                set { g(false) }
            }
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 5    | false  |

    Scenario: One enum case is left out without the others
      Given the Swift file:
        """swift
        enum E {
            // muter:disable-declaration
            case a(flag: Bool = true)
            case b(flag: Bool = false)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 4    | false  |

    Scenario: A #if is left out with all its clauses
      Given the Swift file:
        """swift
        // muter:disable-declaration
        #if os(macOS)
        func f() { g(true) }
        #else
        func f() { g(true) }
        #endif
        func h() { g(false) }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 7    | false  |

    Scenario Outline: The comment can be anywhere before the declaration's keyword: <where>
      Given the Swift file:
        """swift
        <one>
        <two>
        func f() { g(true) }
        func h() { g(false) }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 4    | false  |

      Examples:
        | where               | one                          | two                          |
        | above a doc comment | // muter:disable-declaration | /// Does f.                  |
        | below a doc comment | /// Does f.                  | // muter:disable-declaration |
        | above an attribute  | // muter:disable-declaration | @MainActor                   |
        | below an attribute  | @MainActor                   | // muter:disable-declaration |
        | below a modifier    | public                       | // muter:disable-declaration |

    Scenario: Beside code, a muter:disable-declaration leaves out the declaration that starts the line
      Given the Swift file:
        """swift
        func f(flag: Bool = true) { // muter:disable-declaration
            g(true)
        }
        let a = true // muter:disable-declaration
        let b = false
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 5    | false  |

    # No declaration starts on that line. A muter:disable there covers the whole function.
    Scenario: A muter:disable-declaration beside a closing brace leaves out nothing
      Given the Swift file:
        """swift
        func f() {
            g(true)
        } // muter:disable-declaration
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 2    | true   |

    Scenario: A muter:disable-declaration above a blank line leaves out the declaration after it
      Given the Swift file:
        """swift
        // muter:disable-declaration

        func f() { g(true) }
        func h() { g(false) }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 4    | false  |

    Scenario: A muter:disable-declaration above a #if of attributes leaves out the declaration they are on
      Given the Swift file:
        """swift
        // muter:disable-declaration
        #if canImport(UIKit)
        @MainActor
        #endif
        func f() { g(true) }
        func h() { g(false) }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 6    | false  |

    Scenario Outline: A muter:disable-declaration above <code> leaves out that one alone
      Given the Swift file:
        """swift
        func f() {
            <before>
            // muter:disable-declaration
            <text>
            <after>
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 5    | false  |

      Examples:
        | code        | before     | text                | after               |
        | a statement | work()     | if a { g(true) }    | g(false)            |
        | a case      | switch x { | case 1: g(true)     | default: g(false) } |
        | an element  | let x = [  | true,               | false]              |
        | an argument | g(         | true,               | false)              |
        | a catch     | do { }     | catch A { g(true) } | catch { g(false) }  |

    Scenario: A muter:disable inside a declaration that is left out still leaves out what follows it
      Given the Swift file:
        """swift
        // muter:disable-declaration
        func f() {
            // muter:disable
            g(true)
        }
        func h() { g(true) }
        // muter:enable
        func k() { g(false) }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 8    | false  |

  Rule: Code that is left out gets no mutant from any operator

    Scenario Outline: A function below a <directive> gets no mutant from any operator
      Given the Swift file:
        """swift
        <comment>
        func f(a: Int, b: Bool, c: Int?) -> Int {
            if a < 1 && b { save() }
            let ready = true
            let busy: Bool = !b
            for index in 0..<a { show(index) }
            return b ? a + 1 : c ?? 2
        }
        """
      When every operator looks for mutants
      Then there are no mutants

      Examples:
        | directive                 | comment                      |
        | muter:disable-declaration | // muter:disable-declaration |
        | muter:disable             | // muter:disable             |

    Scenario: With no muter: comment, that function gets mutants from every operator
      Given the Swift file:
        """swift
        func f(a: Int, b: Bool, c: Int?) -> Int {
            if a < 1 && b { save() }
            let ready = true
            let busy: Bool = !b
            for index in 0..<a { show(index) }
            return b ? a + 1 : c ?? 2
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ChangeArithmeticOperator      |
        | ChangeLogicalConnector        |
        | FlipBooleanLiteral            |
        | NegateConditional             |
        | RelationalBoundary            |
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |
        | RemoveSideEffects             |
        | RemoveSideEffects             |
        | ReplaceBooleanValue           |
        | ReplaceBooleanValue           |
        | ReplaceNilCoalescing          |
        | ReplaceReturnValue            |
        | SwapRangeOperator             |
        | SwapTernary                   |

  Rule: A comment that names operators leaves out their mutants alone

    # To leave out an operator everywhere, choose the operators of a run: see Docs/configuration.md.
    Scenario Outline: One operator's mutant is left out without another's on the same line by <word>
      Given the Swift file:
        """swift
        func f() -> Int {
            // <word> SwapTernary
            return ready ? a + 1 : 2
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ChangeArithmeticOperator |
        | ReplaceReturnValue       |

      Examples:
        | word                      |
        | muter:disable             |
        | muter:disable-next-line   |
        | muter:disable-declaration |

    Scenario Outline: "<names>" leaves out both operators
      Given the Swift file:
        """swift
        func f() {
            // muter:disable <names>
            g(ready ? true : b)
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | FlipBooleanLiteral |

      Examples:
        | names                                     |
        | SwapTernary, RemoveSideEffects            |
        | SwapTernary RemoveSideEffects             |
        | RemoveSideEffects, SwapTernary: it's slow |

    # The names end there. What follows is a reason, even if it is an operator's name.
    Scenario Outline: "<text>" names SwapTernary alone
      Given the Swift file:
        """swift
        func f() {
            // muter:disable <text>
            g(ready ? true : b)
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | FlipBooleanLiteral |
        | RemoveSideEffects  |

      Examples:
        | text                                |
        | SwapTernary: RemoveSideEffects does |
        | SwapTernary as RemoveSideEffects    |

    # A run warns when the word is close to an operator's name.
    Scenario Outline: "<text>" names no operator, so every one is left out
      Given the Swift file:
        """swift
        func f() {
            // muter:disable <text>
            g(ready ? true : b)
        }
        """
      When every operator looks for mutants
      Then there are no mutants

      Examples:
        | text                         |
        | SwapTernery                  |
        | swapTernary                  |
        | as SwapTernary finds nothing |

    Scenario: A muter:enable that names an operator turns that one alone back on
      Given the Swift file:
        """swift
        func f() {
            // muter:disable
            // muter:enable SwapTernary
            g(ready ? true : b)
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | SwapTernary |

    Scenario: A muter:enable that names none turns every operator back on
      Given the Swift file:
        """swift
        func f() {
            // muter:disable FlipBooleanLiteral
            g(true)
            // muter:enable
            g(false)
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 5    | false  |

    # RelationalOperatorReplacement's constants otherwise stand for the negation. See Docs/mutation_operators.md.
    Scenario: Leaving out RelationalOperatorReplacement brings back the negation of a comparison
      Given the Swift file:
        """swift
        func f() {
            // muter:disable-next-line RelationalOperatorReplacement
            if a == b { save() }
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | NegateConditional |
        | RemoveSideEffects |
