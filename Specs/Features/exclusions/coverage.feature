# Living documentation of what SwiftMutator does, run as tests by muterSpecs: see Specs/README.md.
# Every Then below was checked against the code on 2026-12-25 by running it, including the scenarios no XCTest pins.
# Those with code no test ran were also compared with Swift's own coverage of the same code, which leaves out the same.

Feature: Code no test ran is left out

  No test can kill a mutant in code the tests never run. So a run with `swift test` or xcodebuild first runs the tests
  with coverage on, and makes no mutant of the code that Swift's coverage shows they didn't reach. With --skip-coverage,
  or another test command, it makes them all. No score counts a mutant left out this way, but a run with --baseline
  still compares it as a survivor, unless the coverage data doesn't name its file.

  Rule: A mutant is left out when coverage shows that the tests never ran the code it changes

    Swift's coverage counts how often each function's body ran, and some pieces of it that can run without the rest,
    such as a ternary's branch or the right side of &&. The count that decides is that of the innermost such piece that
    holds the code the mutant changes. A later condition of an if or guard, or an argument of an optional call, has no
    count of its own, so the count of the code around it decides. The value of a global, a static property or a default
    argument has none at all, so its mutants are made whether or not the tests used it.

    Scenario: A function no test calls has no mutants
      Given the Swift file:
        """swift
        func isNegative(value: Int) -> Bool { value < 0 }
        func isPositive(value: Int) -> Bool { value > 0 }
        """
      And the tests never ran "{ value < 0 }"
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line | before | after |
        | 2    | >      | >=    |

    Scenario: Without coverage, every function has its mutants
      Given the Swift file:
        """swift
        func isNegative(value: Int) -> Bool { value < 0 }
        func isPositive(value: Int) -> Bool { value > 0 }
        """
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line | before | after |
        | 1    | <      | <=    |
        | 2    | >      | >=    |

    # Swift never works out the right side when the left one is false. The && itself ran, and so did the return.
    Scenario: The right side of && can be left out by itself
      Given the Swift file:
        """swift
        func isLarge(isOn: Bool, count: Int) -> Bool {
            return isOn && count > 3
        }
        """
      And the tests never ran "count > 3"
      When every operator looks for mutants
      Then the changes are:
        | before            | after |
        | isOn && count > 3 | true  |
        | &&                | \|\|  |
        | isOn && count > 3 | false |

    Scenario: A ternary's branch can be left out by itself, and the ternary is still swapped
      Given the Swift file:
        """swift
        func step(isUp: Bool, count: Int) -> Int {
            return isUp ? count + 1 : count - 1
        }
        """
      And the tests never ran "count - 1"
      When every operator looks for mutants
      Then the changes are:
        | before                       | after                        |
        | isUp ? count + 1 : count - 1 | 0                            |
        | +                            | -                            |
        | isUp ? count + 1 : count - 1 | isUp ? count - 1 : count + 1 |

    Scenario: A ternary inside a branch that never ran isn't swapped
      Given the Swift file:
        """swift
        func rank(isGold: Bool, isSilver: Bool) -> Int {
            return isGold ? 1 : isSilver ? 2 : 3
        }
        """
      And the tests never ran "isSilver ? 2 : 3"
      When SwapTernary looks for mutants
      Then the changes are:
        | before                        | after                         |
        | isGold ? 1 : isSilver ? 2 : 3 | isGold ? isSilver ? 2 : 3 : 1 |

    # The mutant always uses the fallback, so a test that ran the left side can still notice it.
    Scenario: A ?? is replaced though its fallback never ran
      Given the Swift file:
        """swift
        func next(saved: Int?, count: Int) -> Int {
            return saved ?? count + 1
        }
        """
      And the tests never ran "count + 1"
      When every operator looks for mutants
      Then the changes are:
        | before             | after     |
        | saved ?? count + 1 | count + 1 |
        | saved ?? count + 1 | 0         |

    Scenario: A second ?? in a fallback that never ran isn't replaced
      Given the Swift file:
        """swift
        func pick(first: Int?, second: Int?, count: Int) -> Int {
            return first ?? second ?? count
        }
        """
      And the tests never ran "second ?? count"
      When ReplaceNilCoalescing looks for mutants
      Then the changes are:
        | before                   | after           |
        | first ?? second ?? count | second ?? count |

    Scenario: An if's condition is mutated though its body never ran
      Given the Swift file:
        """swift
        func trim(items: [Int]) {
            if items.count > 9 { drop(items.count - 9) }
        }
        """
      And the tests never ran "{ drop(items.count - 9) }"
      When every operator looks for mutants
      Then the mutants come from these operators, in any order:
        | RelationalBoundary            |
        | RelationalOperatorReplacement |
        | RelationalOperatorReplacement |

    # The tests call it with isOn false, so count > 3 never ran. It has no count of its own, so the function's decides.
    Scenario: A later condition of an if is mutated though the tests never got to it
      Given the Swift file:
        """swift
        func warn(isOn: Bool, count: Int) -> Int {
            if isOn, count > 3 { return 1 }
            return 2
        }
        """
      And the tests never ran "{ return 1 }"
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line | before | after |
        | 2    | >      | >=    |

    Scenario: A statement after a return that every test took isn't removed
      Given the Swift file:
        """swift
        func save(items: [Int]) {
            log("saving")
            if items.isEmpty { return }
            write(items)
        }
        """
      And the tests never ran "write(items)"
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | line | before        |
        | 2    | log("saving") |

    Scenario: A call is removed though the closure it is given never ran
      Given the Swift file:
        """swift
        func saveAll(items: [Int]) {
            items.forEach { item in write(item); count(item) }
        }
        """
      And the tests never ran "{ item in write(item); count(item) }"
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | before                                             |
        | items.forEach { item in write(item); count(item) } |

  Rule: A lock made where it is declared is known by its name only if coverage doesn't show that code never ran

    RemoveSideEffects leaves the calls on a lock alone, wherever the file makes them, and tells a lock by its name. A
    parameter, or a property that an init sets, is known by its type, such as NSLock, whether or not the tests ran it,
    and a global or static lock always is, as coverage has no count for its value.

    Scenario: A lock's name covers calls elsewhere in the file
      Given the Swift file:
        """swift
        func save() { let gate = NSLock(); gate.lock() }
        func open(gate: Door) { gate.lock() }
        """
      When RemoveSideEffects looks for mutants
      Then there are no mutants

    Scenario: A lock the tests never made covers none
      Given the Swift file:
        """swift
        func save() { let gate = NSLock(); gate.lock() }
        func open(gate: Door) { gate.lock() }
        """
      And the tests never ran "{ let gate = NSLock(); gate.lock() }"
      When RemoveSideEffects looks for mutants
      Then the changes are:
        | line | before      |
        | 2    | gate.lock() |

  Rule: In a file the run mutates, code the build leaves out counts as dropped, with coverage or without

    In a file coverage leaves out whole, as below, nothing is counted as dropped.

    Scenario: A mutant in an inactive #if branch is dropped, not left out for coverage
      Given the Swift file:
        """swift
        func limit(count: Int) -> Bool {
            #if os(iOS)
            return count > 1
            #else
            return count < 1
            #endif
        }
        """
      And the build is for macOS
      And the tests never ran "return count > 1"
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line | before |
        | 5    | <      |
      And the dropped mutants are:
        | line | reason                                        |
        | 3    | in an `#if` branch this build doesn't compile |

  Rule: A mutant with no place for a switch isn't counted if coverage shows that the tests never ran its code

    # Issue 390: without coverage this mutant is dropped, and the run counts it. With coverage nothing mentions it, so
    # the same code has two different counts. Should it be dropped in both?
    @undecided
    Scenario: A guard let at the top level that never ran has nothing counted as dropped
      Given the Swift file:
        """swift
        import Foundation
        let count = CommandLine.arguments.count
        if count > 0 { exit(0) }
        guard let name = count > 1 ? "a" : nil else { exit(1) }
        """
      And the tests never ran 'guard let name = count > 1 ? "a" : nil else { exit(1) }'
      When RelationalBoundary looks for mutants
      Then the changes are:
        | line | before | after |
        | 3    | >      | >=    |
      And no mutants are dropped

  Rule: A file is left out whole when the tests ran too few of its lines

    coverageThreshold is the share that is too few, in percent. It is 0 unless the configuration sets it, which leaves
    out only the files the tests ran nothing of. The file shown in each scenario stands for a longer one.

    Scenario Outline: With <covered> of <lines> lines run, the file is <result>
      Given the Swift file:
        """swift
        func isPositive(value: Int) -> Bool { value > 0 }
        """
      And the tests ran <covered> of the file's <lines> lines
      When the run chooses the files to mutate
      Then the file is <result>

      Examples:
        | covered | lines | result   |
        | 0       | 200   | left out |
        | 1       | 200   | mutated  |

    Scenario Outline: With coverageThreshold at 7, a file with <covered> of <lines> lines run is <result>
      Given the Swift file:
        """swift
        func isPositive(value: Int) -> Bool { value > 0 }
        """
      And the tests ran <covered> of the file's <lines> lines
      And coverageThreshold is 7
      When the run chooses the files to mutate
      Then the file is <result>

      Examples:
        | covered | lines | result   |
        | 7       | 100   | left out |
        | 8       | 100   | mutated  |
        | 14      | 200   | left out |
        | 15      | 200   | mutated  |

  Rule: A file the coverage data doesn't name is left out, unless it holds only values and is beside a file it names

    The data names every file with code in what the tests ran. One it doesn't name, such as an example app's, is one no
    test can reach. A run with --baseline doesn't compare its mutants either.

    Scenario: A file with a function is left out
      Given the Swift file:
        """swift
        func isPositive(value: Int) -> Bool { value > 0 }
        """
      And the coverage data doesn't name the file
      When the run chooses the files to mutate
      Then the file is left out

    Scenario: A file with a function beside its global is left out
      Given the Swift file:
        """swift
        let limit = 3 > 2
        func isPositive(value: Int) -> Bool { value > 0 }
        """
      And the coverage data doesn't name the file
      When the run chooses the files to mutate
      Then the file is left out

    # Swift counts nothing for these values, so the data can't name the file, though the tests may read them. The file
    # beside it, which the data does name, says that the tests use this folder.
    Scenario: A file of globals and static properties beside a file it names is mutated
      Given the Swift file:
        """swift
        let limit = 3 > 2
        enum Sizes { static let isBig = 5 > 4 }
        """
      And the coverage data doesn't name the file
      When the run chooses the files to mutate
      Then the file is mutated
