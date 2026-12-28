Feature: What a mutant's test run says of the mutant

  SwiftMutator runs the tests once for each mutant, with that mutant switched on. What it calls the mutant comes from
  the log the test command wrote, and from how the run ended. A run can end by itself, stop at its first failed test
  or crash, where SwiftMutator ends it by default, or reach the time limit.

  The outcomes are named here as reports name them. A failed test and a crash (a runtime error) both kill the mutant.
  The logs hold only the lines that matter. The tests run with SwiftPM, unless a scenario says otherwise.

  Rule: A run that ends by itself is judged by a failure counted, a build error, its status, and tests left undone, in turn

    Scenario Outline: A log that counts <what> is a kill by a failed test
      Given a mutant's test run logs:
        """
        <summary>
        """
      And it exits with status 1
      When the run is classified
      Then the outcome is "mutant killed (test failure)"

      Examples:
        | what                                      | summary                                                                                                |
        | a failure                                 | Executed 3 tests, with 1 failure (0 unexpected) in 0.095 (0.096) seconds                               |
        | failures after skipped tests              | Executed 85 tests, with 3 tests skipped and 32 failures (0 unexpected) in 0.1 (0.1) seconds            |
        | an issue                                  | ✘ Test run with 6 tests in 1 suite failed after 0.001 seconds with 1 issue.                            |
        | an issue beside a known one               | ✘ Test run with 6 tests in 1 suite failed after 0.001 seconds with 2 issues (including 1 known issue). |
        | a failed run, as `xcodebuild test` prints | ** TEST FAILED **                                                                                      |

    Scenario Outline: A log that counts <what> is no kill
      Given a mutant's test run logs:
        """
        <summary>
        """
      And it exits with status 0
      When the run is classified
      Then the outcome is "mutant survived"

      Examples:
        | what                           | summary                                                                                         |
        | no failure                     | Executed 3 tests, with 0 failures (0 unexpected) in 0.001 (0.002) seconds                       |
        | only skipped tests             | Executed 5 tests, with 1 test skipped and 0 failures (0 unexpected) in 0.1 (0.1) seconds        |
        | only a known issue             | ━ Test run with 6 tests in 1 suite passed after 0.001 seconds with 1 known issue.               |
        | only a warning                 | ✔ Test run with 6 tests in 1 suite passed after 0.001 seconds with 1 warning.                   |
        | a warning beside a known issue | ━ Test run with 6 tests in 1 suite passed after 0.001 seconds with 1 warning and 1 known issue. |

    Scenario: A failure that is counted is a kill, even if the test command exits with 0
      Given a mutant's test run logs:
        """
        Executed 3 tests, with 1 failure (0 unexpected) in 0.095 (0.096) seconds
        """
      And it exits with status 0
      When the run is classified
      Then the outcome is "mutant killed (test failure)"

    # SwiftMutator runs mutants with xcodebuild test-without-building, which ends this way for a failed test and for a
    # crash. So the summary has to tell them apart.
    Scenario Outline: With xcodebuild, a run that logs "** TEST EXECUTE FAILED **" after <what> is a kill by <killer>
      Given the tests run with xcodebuild
      And stopAtFirstFailure is off
      And a mutant's test run logs:
        """
        <line>
        ** TEST EXECUTE FAILED **
        """
      And it exits with status 65
      When the run is classified
      Then the outcome is "<outcome>"

      Examples:
        | what                 | killer        | line                                                                     | outcome                       |
        | a failure is counted | a failed test | Executed 3 tests, with 1 failure (0 unexpected) in 0.095 (0.096) seconds | mutant killed (test failure)  |
        | none is              | a crash       | Test Case '-[LibTests.LibTests testSum]' started.                        | mutant killed (runtime error) |

    Scenario: A run that exits with another status than 0, and counts no failure, is a kill by a crash
      Given stopAtFirstFailure is off
      And a mutant's test run logs:
        """
        Test Case '-[LibTests.LibTests testSum]' started.
        Swift/ContiguousArrayBuffer.swift:695: Fatal error: Index out of range
        error: Process '/usr/bin/xctest LibTests.xctest' exited with unexpected signal code 5
        """
      And it exits with status 1
      When the run is classified
      Then the outcome is "mutant killed (runtime error)"

    # A summary that counts it never came: the crash ended the tests first.
    Scenario: A failed test that no summary counts, before a crash, is a kill by the crash
      Given stopAtFirstFailure is off
      And a mutant's test run logs:
        """
        Test Case '-[LibTests.LibTests testAverage]' failed (0.095 seconds).
        Test Case '-[LibTests.LibTests testSum]' started.
        Swift/ContiguousArrayBuffer.swift:695: Fatal error: Index out of range
        """
      And it exits with status 1
      When the run is classified
      Then the outcome is "mutant killed (runtime error)"

    Scenario: A crash beside a failure that is counted is a kill by the failed test
      Given stopAtFirstFailure is off
      And a mutant's test run logs:
        """
        error: Process '/usr/bin/xctest ParserTests.xctest' exited with unexpected signal code 5
        ✘ Test run with 6 tests in 1 suite failed after 0.001 seconds with 1 issue.
        """
      And it exits with status 1
      When the run is classified
      Then the outcome is "mutant killed (test failure)"

    # A test that catches a crash prints the same line, and passes.
    Scenario: A crash's message in a run that exits with 0 is no kill
      Given a mutant's test run logs:
        """
        LibTests/SumTests.swift:12: Fatal error: Index out of range
        Executed 3 tests, with 0 failures (0 unexpected) in 0.001 (0.002) seconds
        """
      And it exits with status 0
      When the run is classified
      Then the outcome is "mutant survived"

    # A test command that fails for a reason of its own, as a script does whose last step fails, kills every mutant that
    # makes it do so. With no mutant on, it would fail the baseline, and end the run. Should this be told apart?
    # https://github.com/Joseph-Cursio/SwiftMutator/issues/568
    @undecided
    Scenario: A run whose tests all pass, but that exits with another status than 0, is a kill by a crash
      Given a mutant's test run logs:
        """
        Executed 3 tests, with 0 failures (0 unexpected) in 0.001 (0.002) seconds
        """
      And it exits with status 1
      When the run is classified
      Then the outcome is "mutant killed (runtime error)"

    # Code that calls exit(0) ends a test process this way, and swift test then goes on to the next, and exits with 0.
    Scenario Outline: A run that exits with 0 before <whose> tests are done is a kill by a crash
      Given a mutant's test run logs:
        """
        <start>
        ◇ Test run started.
        ✔ Test run with 0 tests in 0 suites passed after 0.001 seconds.
        """
      And it exits with status 0
      When the run is classified
      Then the outcome is "mutant killed (runtime error)"

      Examples:
        | whose           | start                                                       |
        | XCTest's        | Test Suite 'All tests' started at 2026-12-25 05:26:31.372.  |
        | Swift Testing's | ◇ Test run started.                                         |

    # A test that prints a test run's log does this, and prints it whatever the mutant.
    Scenario: A test run that the passing baseline left undone too is no kill
      Given the passing baseline logs:
        """
        ◇ Test run started.
        """
      And a mutant's test run logs:
        """
        ◇ Test run started.
        """
      And it exits with status 0
      When the run is classified
      Then the outcome is "mutant survived"

    # It exits with another status when a test process ends early, unless it ran that test again, and it passed.
    Scenario: With xcodebuild, a run that exits with 0 is no kill, whatever tests its log leaves undone
      Given the tests run with xcodebuild
      And a mutant's test run logs:
        """
        Test Suite 'Selected tests' started at 2026-12-25 05:26:31.372.
        """
      And it exits with status 0
      When the run is classified
      Then the outcome is "mutant survived"

    Scenario Outline: A passing test that prints <what> doesn't make the run a kill
      Given a mutant's test run logs:
        """
        <line>
        ✔ Test run with 6 tests in 1 suite passed after 0.001 seconds.
        """
      And it exits with status 0
      When the run is classified
      Then the outcome is "mutant survived"

      Examples:
        | what                         | line                                                       |
        | a failure's words            | done with 1 failure                                        |
        | an issue's words             | closed with 2 issues                                       |
        | xcodebuild's words in a line | log: ** TEST FAILED ** was printed                         |
        | the words in its name        | ✔ Test "ends with 1 failure" passed after 0.001 seconds.   |

    # Swift Testing doesn't start a new line first.
    Scenario: A summary that follows a test's own output on its line still counts
      Given stopAtFirstFailure is off
      And a mutant's test run logs:
        """
        ......✘ Test run with 6 tests in 1 suite failed after 0.001 seconds with 1 issue.
        """
      And it exits with status 1
      When the run is classified
      Then the outcome is "mutant killed (test failure)"

    Scenario Outline: A log with "<marker>" is a build error
      Given a mutant's test run logs:
        """
        <line>
        """
      And it exits with status <status>
      When the run is classified
      Then the outcome is "build error"

      Examples:
        | marker                                     | line                                                 | status |
        | xcodebuild: error:                         | xcodebuild: error: 'App.xcodeproj' does not exist.   | 66     |
        | error: terminated                          | error: terminated(1): /usr/bin/xcrun --sdk macosx    | 1      |
        | failed with a nonzero exit code            | Command CompileSwift failed with a nonzero exit code | 65     |
        | Testing cancelled because the build failed | Testing cancelled because the build failed.          | 65     |
        | Command failed with exit code 1.           | Command failed with exit code 1.                     | 1      |

    Scenario: A build error is one even when the log says that the tests failed
      Given a mutant's test run logs:
        """
        Testing cancelled because the build failed.
        ** TEST FAILED **
        """
      And it exits with status 65
      When the run is classified
      Then the outcome is "build error"

    # No build that failed counts a failed test, and with no mutant on, none fails.
    Scenario Outline: A failed test that is counted makes the run a kill, though <where> holds a build error's marker
      Given stopAtFirstFailure is off
      And a mutant's test run logs:
        """
        <line>
        Command failed with exit code 1.
        Executed 3 tests, with 1 failure (0 unexpected) in 0.095 (0.096) seconds
        """
      And it exits with status 1
      When the run is classified
      Then the outcome is "mutant killed (test failure)"

      Examples:
        | where                    | line                                                                           |
        | its message              | SumTests.swift:5: error: -[LibTests.LibTests testSum] : failed - The output is |
        | what another test prints | Test Case '-[LibTests.LibTests testPrint]' started.                            |

    # Neither ends with 0 after a build that failed, so a test printed it.
    Scenario Outline: A build error's marker decides nothing when <command> itself exits with 0
      Given the tests run with <command>
      And a mutant's test run logs:
        """
        Command failed with exit code 1.
        ✔ Test run with 6 tests in 1 suite passed after 0.001 seconds.
        """
      And it exits with status 0
      When the run is classified
      Then the outcome is "mutant survived"

      Examples:
        | command    |
        | SwiftPM    |
        | xcodebuild |

    # A script can drop its test command's status, as one that pipes the output to another command does.
    Scenario: A script's run with a build error's marker is a build error even when it exits with 0
      Given a script runs the tests
      And a mutant's test run logs:
        """
        Testing cancelled because the build failed.
        """
      And it exits with status 0
      When the run is classified
      Then the outcome is "build error"

    Scenario Outline: A build error's marker inside <what> decides nothing, even in a script's run
      Given a script runs the tests
      And a mutant's test run logs:
        """
        <line>
        ✔ Test run with 6 tests in 1 suite passed after 0.001 seconds.
        """
      And it exits with status 0
      When the run is classified
      Then the outcome is "mutant survived"

      Examples:
        | what                      | line                                  |
        | a line that a test prints | log: Command failed with exit code 1. |
        | a known issue's comment   | ↳ Command failed with exit code 1.    |

    # The rest of the line can differ in each run, as the path of a temporary folder does here.
    Scenario: A build error's marker that the passing baseline printed too doesn't hide a crash
      Given the passing baseline logs:
        """
        error: SwiftCompile /tmp/A1B2/Broken.swift failed with a nonzero exit code
        ✔ Test run with 6 tests in 1 suite passed after 0.001 seconds.
        """
      And stopAtFirstFailure is off
      And a mutant's test run logs:
        """
        error: SwiftCompile /tmp/C3D4/Broken.swift failed with a nonzero exit code
        error: Process 'LibTests.xctest' exited with unexpected signal code 5
        """
      And it exits with status 1
      When the run is classified
      Then the outcome is "mutant killed (runtime error)"

    # The line can't be told from the test command's own, and the script may have dropped a failed build's status.
    # https://github.com/Joseph-Cursio/SwiftMutator/issues/569
    @undecided
    Scenario: A passing test that prints a build error's marker on a line of its own makes a script's run a build error
      Given a script runs the tests
      And a mutant's test run logs:
        """
        Command failed with exit code 1.
        ✔ Test run with 6 tests in 1 suite passed after 0.001 seconds.
        """
      And it exits with status 0
      When the run is classified
      Then the outcome is "build error"

  Rule: By default, a run stops at its first failed test or crash, and that line decides the outcome

    SwiftMutator reads the log every 0.1 seconds. A run that ends by itself before it has read the line is judged by its
    end, so these runs are taken to go on for longer than that.

    Scenario Outline: It stops at <what>
      Given a mutant's test run logs:
        """
        <line>
        Executed 3 tests, with 0 failures (0 unexpected) in 0.001 (0.002) seconds
        """
      And it exits with status 0
      When the run is classified
      Then the run stops at "<line>"
      And the outcome is "<outcome>"

      Examples:
        | what                            | line                                                                                                | outcome                       |
        | XCTest's failed test            | Test Case '-[LibTests.LibTests testSum]' failed (0.095 seconds).                                    | mutant killed (test failure)  |
        | Swift Testing's issue           | ✘ Test sum() recorded an issue at SumTests.swift:12:5: Expectation failed: 1 == 2                   | mutant killed (test failure)  |
        | an issue of one argument's test | ✘ Test sum(of:) recorded an issue with 1 argument of → 5 at SumTests.swift:12:5: Expectation failed | mutant killed (test failure)  |
        | a suite's own issue             | ✘ Suite Sums recorded an issue at SumTests.swift:3:2: Caught error                                  | mutant killed (test failure)  |
        | a test process that crashed     | error: Process '/usr/bin/xctest LibTests.xctest' exited with unexpected signal code 5               | mutant killed (runtime error) |

    Scenario Outline: It doesn't stop at <what>
      Given a mutant's test run logs:
        """
        <line>
        Executed 3 tests, with 0 failures (0 unexpected) in 0.001 (0.002) seconds
        """
      And it exits with status 0
      When the run is classified
      Then the run goes to its end
      And the outcome is "mutant survived"

      Examples:
        | what                                      | line                                                                                   |
        | a test that passed                        | Test Case '-[LibTests.LibTests testSum]' passed (0.001 seconds).                       |
        | a known issue                             | ━ Test sum() recorded a known issue at SumTests.swift:12:5: Expectation failed: 1 == 2 |
        | a warning                                 | ⚠︎ Test sum() recorded a warning at SumTests.swift:12:5: careful                       |
        | a failed test quoted in a line            | log: Test Case '-[LibTests.LibTests testSum]' failed (0.095 seconds).                  |
        | a crash's message, which a test can catch | LibTests/SumTests.swift:12: Fatal error: Index out of range                            |

    Scenario Outline: With xcodebuild, it stops at <what>
      Given the tests run with xcodebuild
      And a mutant's test run logs:
        """
        <line>
        ** TEST EXECUTE FAILED **
        """
      And it exits with status 65
      When the run is classified
      Then the run stops at "<line>"
      And the outcome is "mutant killed (runtime error)"

      Examples:
        | what                         | line                                                                                                          |
        | a fatal error                | Lib/Sum.swift:12: Fatal error: Index out of range                                                             |
        | a failed precondition        | Lib/Sum.swift:7: Precondition failed: negative                                                                |
        | a failed assertion           | Lib/Sum.swift:9: Assertion failed                                                                             |
        | a test runner launched again | Restarting after unexpected exit, crash, or test timeout; summary will include totals from previous launches. |

    # The line reads the same for a test that crashed.
    Scenario: With xcodebuild, it doesn't stop at parallel testing's line for a failed test
      Given the tests run with xcodebuild
      And a mutant's test run logs:
        """
        Test case 'LibTests.testSum()' failed on 'My Mac - xctest (90150)' (4.409 seconds)
        ** TEST EXECUTE FAILED **
        """
      And it exits with status 65
      When the run is classified
      Then the run goes to its end

    # Parallel testing prints no summary, so this is taken for a crash: #356.
    @wip
    Scenario: With xcodebuild's parallel testing, a failed test makes the run a kill by a failed test
      Given the tests run with xcodebuild
      And a mutant's test run logs:
        """
        Test case 'LibTests.testSum()' failed on 'My Mac - xctest (90150)' (4.409 seconds)
        ** TEST EXECUTE FAILED **
        """
      And it exits with status 65
      When the run is classified
      Then the outcome is "mutant killed (test failure)"

    Scenario: Of a crash and a failed test, the first decides
      Given a mutant's test run logs:
        """
        error: Process '/usr/bin/xctest ParserTests.xctest' exited with unexpected signal code 11
        ✘ Test sum() recorded an issue at SumTests.swift:12:5: Expectation failed: 1 == 2
        ✘ Test run with 6 tests in 1 suite failed after 0.001 seconds with 1 issue.
        """
      And it exits with status 1
      When the run is classified
      Then the run stops at "error: Process '/usr/bin/xctest ParserTests.xctest' exited with unexpected signal code 11"
      And the outcome is "mutant killed (runtime error)"

    Scenario Outline: It doesn't stop at a test process ended by signal <signal>, which is no crash's
      Given a mutant's test run logs:
        """
        error: Process '/usr/bin/xctest LibTests.xctest' exited with unexpected signal code <signal>
        """
      And it exits with status 1
      When the run is classified
      Then the run goes to its end
      And the outcome is "mutant killed (runtime error)"

      Examples:
        | signal |
        | 1      |
        | 2      |
        | 9      |
        | 15     |

    Scenario: A run stopped at a failed test is a kill, even if its log holds a build error's marker
      Given a mutant's test run logs:
        """
        Command failed with exit code 1.
        Test Case '-[LibTests.LibTests testSum]' failed (0.095 seconds).
        """
      And it exits with status 1
      When the run is classified
      Then the run stops at "Test Case '-[LibTests.LibTests testSum]' failed (0.095 seconds)."
      And the outcome is "mutant killed (test failure)"

  Rule: A run that reaches the time limit is a timeout, unless its log shows a failed test or a crash

    Scenario: With neither in its log, it is a timeout
      Given a mutant's test run logs:
        """
        Test Case '-[LibTests.LibTests testAverage]' passed (0.001 seconds).
        Test Case '-[LibTests.LibTests testSum]' started.
        """
      And it reaches the time limit
      When the run is classified
      Then the outcome is "time out"

    # Left to go on after them, it reached the limit before a summary.
    Scenario Outline: With <what> in its log, it is a kill
      Given stopAtFirstFailure is off
      And a mutant's test run logs:
        """
        <line>
        Test Case '-[LibTests.LibTests testSum]' started.
        """
      And it reaches the time limit
      When the run is classified
      Then the outcome is "<outcome>"

      Examples:
        | what                         | line                                                                                  | outcome                       |
        | XCTest's failed test         | Test Case '-[LibTests.LibTests testAverage]' failed (0.095 seconds).                  | mutant killed (test failure)  |
        | Swift Testing's issue        | ✘ Test sum() recorded an issue at SumTests.swift:12:5: Expectation failed: 1 == 2     | mutant killed (test failure)  |
        | a summary that counts one    | Executed 3 tests, with 1 failure (0 unexpected) in 0.095 (0.096) seconds              | mutant killed (test failure)  |
        | a test process that crashed  | error: Process '/usr/bin/xctest LibTests.xctest' exited with unexpected signal code 5 | mutant killed (runtime error) |
        | a fatal error                | Lib/Sum.swift:12: Fatal error: Index out of range                                     | mutant killed (runtime error) |
        | a failed precondition        | Lib/Sum.swift:7: Precondition failed: negative                                        | mutant killed (runtime error) |
        | a test runner launched again | Restarting after unexpected exit, crash, or test timeout                              | mutant killed (runtime error) |

    # Neither XCTest nor SwiftPM starts a new line first. Text inside a line doesn't stop a run, though.
    Scenario Outline: With <what> after a test's own output on the same line, it is a kill
      Given a mutant's test run logs:
        """
        <line>
        Test Case '-[LibTests.LibTests testSum]' started.
        """
      And it reaches the time limit
      When the run is classified
      Then the outcome is "<outcome>"

      Examples:
        | what          | line                                                                                            | outcome                       |
        | a failed test | ..........Test Case '-[LibTests.LibTests testAverage]' failed (0.095 seconds).                  | mutant killed (test failure)  |
        | a crash       | ..........error: Process '/usr/bin/xctest LibTests.xctest' exited with unexpected signal code 5 | mutant killed (runtime error) |

    Scenario Outline: With only <what> in its log, it is a timeout
      Given a mutant's test run logs:
        """
        <line>
        Test Case '-[LibTests.LibTests testSum]' started.
        """
      And it reaches the time limit
      When the run is classified
      Then the outcome is "time out"

      Examples:
        | what                               | line                                                                                       |
        | a known issue                      | ━ Test sum() recorded a known issue at SumTests.swift:12:5: Expectation failed: 1 == 2     |
        | words like a crash's message       | checking that a Precondition failed message is shown                                       |
        | the signal SwiftMutator stops with | error: Process '/usr/bin/xctest LibTests.xctest' exited with unexpected signal code 9      |
        | a signal that is no crash's        | error: Process '/usr/bin/xctest LibTests.xctest' exited with unexpected signal code 15     |
        | a build error's marker             | Command failed with exit code 1.                                                           |

    # Unlike in a run that is stopped at the first of them.
    Scenario Outline: With both <what> and a failed test in its log, it is a kill by the failed test
      Given stopAtFirstFailure is off
      And a mutant's test run logs:
        """
        <line>
        Test Case '-[LibTests.LibTests testAverage]' failed (0.095 seconds).
        """
      And it reaches the time limit
      When the run is classified
      Then the outcome is "mutant killed (test failure)"

      Examples:
        | what                        | line                                                                                  |
        | a test process that crashed | error: Process '/usr/bin/xctest LibTests.xctest' exited with unexpected signal code 5 |
        | a fatal error               | Lib/Sum.swift:12: Fatal error: Index out of range                                     |

  Rule: Once a passing baseline prints a line like a failed test's or a crash's, none stops a run, and what it printed doesn't kill

    A test can print such a line itself, as one of a test reporter does, or catch a crash. The passing baseline shows
    that it does, whatever the mutant. At the time limit, a failed test still counts, unless the baseline showed the
    same test failing. A crash names no test, so it counts unless the baseline printed text of its kind. There are two
    kinds: a test process that crashed, and a crash's message or a test runner launched again.

    Scenario Outline: <what> no longer stops a run
      Given the passing baseline logs:
        """
        <printed>
        """
      And a mutant's test run logs:
        """
        Test Case '-[LibTests.LibTests testSum]' failed (0.095 seconds).
        Executed 3 tests, with 1 failure (0 unexpected) in 0.095 (0.096) seconds
        """
      And it exits with status 1
      When the run is classified
      Then the run goes to its end
      And the outcome is "mutant killed (test failure)"

      Examples:
        | what                                 | printed                                                                             |
        | A failed test, after one was printed | Test Case '-[Sample.Reporter testPrinted]' failed (0.001 seconds).                  |
        | A failed test, after an issue was    | ✘ Test printed() recorded an issue at Sample.swift:3:5: Expectation failed          |
        | A failed test, after a crash was     | error: Process '/usr/bin/xctest Sample.xctest' exited with unexpected signal code 5 |
        | A failed test, after a caught crash  | LibTests/SumTests.swift:12: Fatal error: Index out of range                         |

    Scenario Outline: <what> no longer makes a run that reaches the time limit a kill
      Given the passing baseline logs:
        """
        <line>
        """
      And a mutant's test run logs:
        """
        <line>
        Test Case '-[LibTests.LibTests testSum]' started.
        """
      And it reaches the time limit
      When the run is classified
      Then the outcome is "time out"

      Examples:
        | what                         | line                                                                                |
        | XCTest's failed test         | Test Case '-[Sample.Reporter testPrinted]' failed (0.001 seconds).                  |
        | Swift Testing's issue        | ✘ Test printed() recorded an issue at Sample.swift:3:5: Expectation failed          |
        | A test process that crashed  | error: Process '/usr/bin/xctest Sample.xctest' exited with unexpected signal code 5 |
        | A fatal error                | LibTests/SumTests.swift:12: Fatal error: Index out of range                         |
        | A test runner launched again | Restarting after unexpected exit, crash, or test timeout                            |

    Scenario: A failed test that the baseline quotes in a line doesn't make a run that reaches the time limit a kill
      Given the passing baseline logs:
        """
        log: Test Case '-[Sample.Reporter testPrinted]' failed (0.001 seconds).
        """
      And a mutant's test run logs:
        """
        log: Test Case '-[Sample.Reporter testPrinted]' failed (0.001 seconds).
        Test Case '-[LibTests.LibTests testSum]' started.
        """
      And it reaches the time limit
      When the run is classified
      Then the outcome is "time out"

    Scenario Outline: After <printed> in the baseline, <what> still makes a run that reaches the time limit a kill
      Given the passing baseline logs:
        """
        <baseline line>
        """
      And a mutant's test run logs:
        """
        <line>
        Test Case '-[LibTests.LibTests testSum]' started.
        """
      And it reaches the time limit
      When the run is classified
      Then the outcome is "<outcome>"

      Examples:
        | printed               | baseline line                                                      | what          | line                                                                                  | outcome                       |
        | a caught crash        | LibTests/SumTests.swift:12: Fatal error: Index out of range        | a failed test | Test Case '-[LibTests.LibTests testAverage]' failed (0.095 seconds).                  | mutant killed (test failure)  |
        | a caught crash        | LibTests/SumTests.swift:12: Fatal error: Index out of range        | a crash       | error: Process '/usr/bin/xctest LibTests.xctest' exited with unexpected signal code 5 | mutant killed (runtime error) |
        | a printed failed test | Test Case '-[Sample.Reporter testPrinted]' failed (0.001 seconds). | another       | Test Case '-[LibTests.LibTests testAverage]' failed (0.095 seconds).                  | mutant killed (test failure)  |
        | a printed failed test | Test Case '-[Sample.Reporter testPrinted]' failed (0.001 seconds). | a crash       | error: Process '/usr/bin/xctest LibTests.xctest' exited with unexpected signal code 5 | mutant killed (runtime error) |

    Scenario: A summary that counts a failure still makes a run that reaches the time limit a kill
      Given the passing baseline logs:
        """
        LibTests/SumTests.swift:12: Fatal error: Index out of range
        """
      And a mutant's test run logs:
        """
        Executed 3 tests, with 1 failure (0 unexpected) in 0.095 (0.096) seconds
        """
      And it reaches the time limit
      When the run is classified
      Then the outcome is "mutant killed (test failure)"
