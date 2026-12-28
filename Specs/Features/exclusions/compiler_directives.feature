# Living documentation of what SwiftMutator does, run as tests by muterSpecs: see Specs/README.md.
# Every Then below was checked against the code on 2026-12-23 by running it, including the scenarios no XCTest pins.

Feature: A #if leaves out the code this build doesn't compile

  No test can reach code the build leaves out, so a mutant there could only survive. A run works out what each #if
  compiles, drops the mutants in the other branches, and says how many it dropped. Where it can't tell, it keeps them.
  Most scenarios here look for true and false, which FlipBooleanLiteral changes, as they are easy to see.

  Rule: The condition of a #if or #elseif is never mutated

    # The mutant would change which branch compiles, and one written for another platform may not build.
    Scenario: No operator changes a condition
      Given the Swift file:
        """swift
        func f() {
            #if !(DEBUG && VERSION < 2 - 1) || true
            #elseif !(DEBUG && VERSION < 2 - 1) || true
            #endif
        }
        """
      When every operator looks for mutants
      Then there are no mutants

    # So the scenario above has something to leave out.
    Scenario: In an if, that condition gets mutants
      Given the Swift file:
        """swift
        func f() {
            if !(DEBUG && VERSION < 2 - 1) || true {}
        }
        """
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ChangeArithmeticOperator      |
        | ChangeLogicalConnector        |
        | ChangeLogicalConnector        |
        | FlipBooleanLiteral            |
        | NegateConditional             |
        | RelationalBoundary            |
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |

  Rule: A branch the build leaves out has its mutants dropped

    # The reason is what --verbose prints.
    Scenario: The other branch keeps its mutants
      Given the Swift file:
        """swift
        func f() {
            #if os(iOS)
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the build is for macOS
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 5    | false  |
      And the dropped mutants are:
        | line | before | reason                                        |
        | 3    | true   | in an `#if` branch this build doesn't compile |

    Scenario Outline: Of several branches, a build for <platform> compiles line <compiled>
      Given the Swift file:
        """swift
        func f() {
            #if os(iOS)
            g(1 > 2)
            #elseif os(macOS)
            g(1 > 2)
            #else
            g(1 > 2)
            #endif
        }
        """
      And the build is for <platform>
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line       |
        | <compiled> |
      And the dropped mutants are:
        | line     |
        | <first>  |
        | <second> |

      Examples:
        | platform | compiled | first | second |
        | iOS      | 3        | 5     | 7      |
        | macOS    | 5        | 3     | 7      |

    Scenario: When no condition holds, the #else is compiled
      Given the Swift file:
        """swift
        func f() {
            #if os(Linux)
            g(true)
            #elseif os(Windows)
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the build is for macOS
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 7    | false  |
      And the dropped mutants are:
        | line |
        | 3    |
        | 5    |

    Scenario: Without an #else, only the code around the #if is left
      Given the Swift file:
        """swift
        func f() {
            g(true)
            #if os(iOS)
            g(true)
            #endif
            g(false)
        }
        """
      And the build is for macOS
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 2    | true   |
        | 6    | false  |
      And the dropped mutants are:
        | line |
        | 4    |

    Scenario Outline: <code> can be left out too
      Given the Swift file:
        """swift
        <before>
        #if os(iOS)
        <left out>
        #endif
        <after>
        let kept = false
        """
      And the build is for macOS
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line |
        | 6    |
      And the dropped mutants are:
        | line |
        | 3    |

      Examples:
        | code               | before          | left out             | after     |
        | A whole function   |                 | func f() { g(true) } |           |
        | A member of a type | struct S {      | var isOn = true      | }         |
        | A call in a chain  | let view = base | .disabled(true)      |           |
        | An attribute       |                 | @Flag(true)          | var x = 1 |

    Scenario: A #if inside a branch that is left out is left out with it
      Given the Swift file:
        """swift
        func f() {
            #if os(iOS)
            #if os(macOS)
            g(true)
            #endif
            #else
            g(false)
            #endif
        }
        """
      And the build is for macOS
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 7    | false  |
      And the dropped mutants are:
        | line |
        | 4    |

    Scenario: A #if inside a branch that is compiled is read as any other
      Given the Swift file:
        """swift
        func f() {
            #if os(macOS)
            #if os(iOS)
            g(true)
            #else
            g(false)
            #endif
            #endif
        }
        """
      And the build is for macOS
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 6    | false  |
      And the dropped mutants are:
        | line |
        | 4    |

    Scenario: Every operator's mutants are dropped
      Given the Swift file:
        """swift
        func f(count: Int, ready: Bool) -> Int {
            #if os(iOS)
            if !ready { save(true) }
            let isBig = ready && count > 1
            return isBig ? count + 1 : limit ?? 0
            #else
            return count
            #endif
        }
        """
      And the build is for macOS
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | ReplaceReturnValue |
      And the dropped mutants are:
        | line | operator                      |
        | 3    | NegateConditional             |
        | 3    | FlipBooleanLiteral            |
        | 3    | RemoveSideEffects             |
        | 4    | ReplaceBooleanValue           |
        | 4    | ChangeLogicalConnector        |
        | 4    | RelationalOperatorReplacement |
        | 4    | RelationalBoundary            |
        | 4    | RelationalOperatorReplacement |
        | 4    | ReplaceBooleanValue           |
        | 5    | ReplaceReturnValue            |
        | 5    | ChangeArithmeticOperator      |
        | 5    | ReplaceNilCoalescing          |
        | 5    | SwapTernary                   |

    Scenario: Code a muter: comment leaves out is not counted as dropped
      Given the Swift file:
        """swift
        func f() {
            #if os(iOS)
            g(true) // muter:disable
            // muter:enable
            g(true)
            #endif
            g(false)
        }
        """
      And the build is for macOS
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 7    | false  |
      And the dropped mutants are:
        | line |
        | 5    |

    Scenario: Outside a #if, code a muter: comment leaves out is not counted either
      Given the Swift file:
        """swift
        func f() {
            g(true) // muter:disable
        }
        """
      And the build is for macOS
      When FlipBooleanLiteral looks for mutants
      Then there are no mutants
      And no mutants are dropped

  Rule: What the build is for decides what a #if asks about the platform

    Scenario Outline: In a build for macOS on arm64, <condition> holds
      Given the Swift file:
        """swift
        func f() {
            #if <condition>
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the build is for macOS
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 3    | true   |
      And the dropped mutants are:
        | line |
        | 5    |

      Examples:
        | condition                  |
        | os(macOS)                  |
        | os(OSX)                    |
        | arch(arm64)                |
        | canImport(AppKit)          |
        | _endian(little)            |
        | _pointerBitWidth(_64)      |
        | _runtime(_ObjC)            |
        | !os(iOS)                   |
        | os(iOS) \|\| os(macOS)     |
        | os(macOS) && !arch(x86_64) |
        | true                       |

    # canImport(UIKit) doesn't, as UIKit is a module only another platform's SDK has.
    Scenario Outline: In a build for macOS on arm64, <condition> doesn't hold
      Given the Swift file:
        """swift
        func f() {
            #if <condition>
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the build is for macOS
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 5    | false  |
      And the dropped mutants are:
        | line |
        | 3    |

      Examples:
        | condition                    |
        | os(iOS)                      |
        | arch(x86_64)                 |
        | canImport(UIKit)             |
        | targetEnvironment(simulator) |
        | _endian(big)                 |
        | _pointerBitWidth(_32)        |
        | !canImport(AppKit)           |
        | os(macOS) && arch(x86_64)    |
        | false                        |

    Scenario Outline: In a build for <platform>, targetEnvironment(simulator) is <answer>
      Given the Swift file:
        """swift
        func f() {
            #if targetEnvironment(simulator)
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the build is for <platform>
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line   |
        | <kept> |
      And the dropped mutants are:
        | line      |
        | <dropped> |

      Examples:
        | platform      | answer | kept | dropped |
        | iOS-Simulator | true   | 3    | 5       |
        | iOS           | false  | 5    | 3       |

  Rule: The compiler decides compiler(…), and the language mode swift(…)

    Scenario Outline: With Swift 6.2 in Swift <mode> mode, <condition> is <answer>
      Given the Swift file:
        """swift
        func f() {
            #if <condition>
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the compiler is Swift 6.2, in Swift <mode> mode
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line   |
        | <kept> |
      And the dropped mutants are:
        | line      |
        | <dropped> |

      Examples:
        | mode | condition       | answer | kept | dropped |
        | 5    | compiler(>=6.0) | true   | 3    | 5       |
        | 5    | compiler(>=6.3) | false  | 5    | 3       |
        | 5    | swift(>=5.9)    | true   | 3    | 5       |
        | 5    | swift(>=6.0)    | false  | 5    | 3       |
        | 6    | swift(>=6.0)    | true   | 3    | 5       |

  Rule: A branch keeps its mutants when a run can't tell whether it is compiled

    A mutant wrongly kept can only survive, or be left out by coverage. One wrongly dropped would be lost unseen.

    # As for a test command SwiftMutator can't read, which the run says.
    Scenario: Knowing nothing about the build, a run keeps the mutants of every branch
      Given the Swift file:
        """swift
        func f() {
            #if os(iOS)
            g(true)
            #elseif DEBUG
            g(true)
            #else
            g(false)
            #endif
        }
        """
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 3    | true   |
        | 5    | true   |
        | 7    | false  |
      And no mutants are dropped

    # A module in no SDK may be a package's.
    Scenario Outline: A run can't tell whether <condition> holds
      Given the Swift file:
        """swift
        func f() {
            #if <condition>
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the build is for macOS
      And the project's targets set these conditions:
        | target | conditions |
        | App    | DEBUG      |
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 3    | true   |
        | 5    | false  |
      And no mutants are dropped

      Examples:
        | condition                      |
        | canImport(SomePackage)         |
        | !canImport(SomePackage)        |
        | canImport(AppKit.NSView)       |
        | canImport(AppKit, _version: 1) |
        | hasFeature(StrictConcurrency)  |
        | $AsyncAwait                    |
        | hasAttribute(retroactive)      |
        | _hasAtomicBitWidth(_64)        |
        | _compiler_version("5.9.0")     |

    Scenario Outline: Knowing only <known>, a run can't tell whether <condition> holds
      Given the Swift file:
        """swift
        func f() {
            #if <condition>
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And <given>
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 3    | true   |
        | 5    | false  |
      And no mutants are dropped

      Examples:
        | known        | condition         | given                                      |
        | the platform | DEBUG             | the build is for macOS                     |
        | the platform | swift(>=6.0)      | the build is for macOS                     |
        | the platform | compiler(>=6.0)   | the build is for macOS                     |
        | the compiler | os(macOS)         | the compiler is Swift 6.2, in Swift 6 mode |
        | the compiler | canImport(AppKit) | the compiler is Swift 6.2, in Swift 6 mode |

    Scenario: After a condition a run can't tell, one that holds still leaves out the #else
      Given the Swift file:
        """swift
        func f() {
            #if canImport(SomePackage)
            g(true)
            #elseif os(macOS)
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the build is for macOS
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 3    | true   |
        | 5    | true   |
      And the dropped mutants are:
        | line |
        | 7    |

    Scenario: After a condition a run can't tell, one that doesn't hold leaves out its own branch
      Given the Swift file:
        """swift
        func f() {
            #if canImport(SomePackage)
            g(true)
            #elseif os(iOS)
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the build is for macOS
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 3    | true   |
        | 7    | false  |
      And the dropped mutants are:
        | line |
        | 5    |

    Scenario: After a condition that holds, one a run can't tell is left out
      Given the Swift file:
        """swift
        func f() {
            #if os(macOS)
            g(true)
            #elseif canImport(SomePackage)
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the build is for macOS
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 3    | true   |
      And the dropped mutants are:
        | line |
        | 5    |
        | 7    |

    Scenario: A #if inside a branch a run can't tell about is still decided
      Given the Swift file:
        """swift
        func f() {
            #if canImport(SomePackage)
            #if os(iOS)
            g(true)
            #endif
            g(false)
            #endif
        }
        """
      And the build is for macOS
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 6    | false  |
      And the dropped mutants are:
        | line |
        | 4    |

    Scenario Outline: <condition> is <answer>, whatever the canImport after it would say
      Given the Swift file:
        """swift
        func f() {
            #if <condition>
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the build is for macOS
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line   | before   |
        | <line> | <before> |
      And the dropped mutants are:
        | line      |
        | <dropped> |

      Examples:
        | condition                             | answer | line | before | dropped |
        | os(iOS) && canImport(SomePackage)     | false  | 5    | false  | 3       |
        | os(macOS) \|\| canImport(SomePackage) | true   | 3    | true   | 5       |

    # The compiler leaves one branch out. When the left side settles it, only a canImport on the right is passed over, or
    # anything if the left side is a compiler(…) or swift(…). So here the other branch keeps mutants that can only
    # survive, unless coverage leaves them out. Should a run decide these?
    # https://github.com/Joseph-Cursio/SwiftMutator/issues/565
    @undecided
    Scenario Outline: <condition> keeps both branches, though one side settles it
      Given the Swift file:
        """swift
        func f() {
            #if <condition>
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the build is for macOS
      And the project's targets set these conditions:
        | target | conditions    |
        | App    | DEBUG         |
        | Widget | DEBUG, WIDGET |
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 3    | true   |
        | 5    | false  |
      And no mutants are dropped

      Examples:
        | condition                                |
        | canImport(SomePackage) && os(iOS)        |
        | canImport(SomePackage) \|\| os(macOS)    |
        | os(iOS) && WIDGET                        |
        | os(macOS) \|\| WIDGET                    |
        | os(iOS) && hasFeature(StrictConcurrency) |

  Rule: A condition the project sets itself, such as DEBUG, is decided by its targets

    Scenario: A condition every target sets holds
      Given the Swift file:
        """swift
        func f() {
            #if DEBUG
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the project's targets set these conditions:
        | target | conditions    |
        | App    | DEBUG         |
        | Widget | DEBUG, WIDGET |
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 3    | true   |
      And the dropped mutants are:
        | line |
        | 5    |

    Scenario: A condition nothing sets doesn't hold
      Given the Swift file:
        """swift
        func f() {
            #if BETA
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the project's targets set these conditions:
        | target | conditions    |
        | App    | DEBUG         |
        | Widget | DEBUG, WIDGET |
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 5    | false  |
      And the dropped mutants are:
        | line |
        | 3    |

    # A target xcodebuild doesn't report may set it. With swift test, a trait's condition keeps both branches too.
    Scenario: A condition no target sets, but a build file names, keeps both branches
      Given the Swift file:
        """swift
        func f() {
            #if BETA
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the project's targets set these conditions:
        | target | conditions |
        | App    | DEBUG      |
      And a build file names the condition BETA
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 3    | true   |
        | 5    | false  |
      And no mutants are dropped

    Scenario: A condition only some targets set keeps both branches
      Given the Swift file:
        """swift
        func f() {
            #if WIDGET
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the project's targets set these conditions:
        | target | conditions    |
        | App    | DEBUG         |
        | Widget | DEBUG, WIDGET |
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 3    | true   |
        | 5    | false  |
      And no mutants are dropped

    # SwiftPM always says which targets a file is in, and xcodebuild only once it has built them for coverage. A file it
    # doesn't say for, as with --skip-coverage, may be in any, so there WIDGET would keep both branches.
    Scenario Outline: For a file in one target only, that target's conditions decide
      Given the Swift file:
        """swift
        func f() {
            #if WIDGET
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the project's targets set these conditions:
        | target | conditions |
        | App    |            |
        | Widget | WIDGET     |
      And the file is only in the target <target>
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line   |
        | <kept> |
      And the dropped mutants are:
        | line      |
        | <dropped> |

      Examples:
        | target | kept | dropped |
        | App    | 5    | 3       |
        | Widget | 3    | 5       |

    # Xcode sets it for a package's code and doesn't say so, as it may any name that starts with SWIFT_.
    Scenario: A run can't tell whether SWIFT_PACKAGE holds when no target sets it
      Given the Swift file:
        """swift
        func f() {
            #if SWIFT_PACKAGE
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the project's targets set these conditions:
        | target | conditions |
        | App    | DEBUG      |
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 3    | true   |
        | 5    | false  |
      And no mutants are dropped

    Scenario: SWIFT_PACKAGE holds when every target sets it
      Given the Swift file:
        """swift
        func f() {
            #if SWIFT_PACKAGE
            g(true)
            #else
            g(false)
            #endif
        }
        """
      And the project's targets set these conditions:
        | target | conditions           |
        | App    | DEBUG, SWIFT_PACKAGE |
      When FlipBooleanLiteral looks for mutants
      Then the changes are:
        | line | before |
        | 3    | true   |
      And the dropped mutants are:
        | line |
        | 5    |
