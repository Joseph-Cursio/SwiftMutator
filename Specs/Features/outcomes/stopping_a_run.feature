Feature: What stops a run by itself, and the status it exits with

  Some trouble would make every result after it wrong, or worth nothing: tests that fail with no mutant on, a build that
  keeps failing, mutants that are never switched on. A run stops at it rather than report a score that means nothing,
  says why, and exits with a status that a script can tell from a finished run's.

  What was tested before the stop is kept: it is reported as far as it goes, and --resume goes on from there, but tests
  again the build errors, and every mutant of a run that stopped because none was switched on. The outcomes are named
  here as reports name them.

  Rule: A run whose baseline fails tests no mutant, and exits with status 3

    # The baseline is the run of the tests with no mutant on. If it fails, every mutant would seem killed.
    Scenario Outline: The baseline comes to <what>
      Given buildTimeout is 600
      And the baseline run comes to "<what>"
      And the tests end like this for the mutant on each line:
        | line | first run       |
        | 3    | mutant survived |
      When the run stops itself
      Then no mutant is tested
      And the run was stopped because "<why>"
      And the run exits with status 3

      # A mutant that doesn't compile is first taken out of the build, and the baseline run again without it. This one
      # has nothing to take out.
      Examples:
        | what          | why                      |
        | a failed test | the baseline failed      |
        | a crash       | the baseline failed      |
        | a build error | the baseline failed      |
        | a time out    | buildTimeout was reached |

    # Without mutationTestWorkers or --workers, the run would test one mutant at a time instead, and say so.
    Scenario: The baseline passes, but fails in the copy made for a second worker the run was asked to use
      Given mutationTestWorkers is 2
      And the baseline run comes to "a failed test" in the second worker's copy
      And 2 other mutants survive
      When the run stops itself
      Then no mutant is tested
      And the run was stopped because "a worker's baseline failed"
      And the run exits with status 3

  Rule: Five build errors in a row stop the run, with status 4

    # In a row is in the order the runs end.
    Scenario: The fifth in a row is the last mutant tested
      Given the tests end like this for the mutant on each line:
        | line | first run                    |
        | 1    | mutant killed (test failure) |
        | 2    | mutant survived              |
        | 3    | build error                  |
        | 4    | build error                  |
        | 5    | build error                  |
        | 6    | build error                  |
        | 7    | build error                  |
        | 8    | mutant survived              |
        | 9    | mutant survived              |
      When the run stops itself
      Then only the mutants on these lines are tested:
        | 1 |
        | 2 |
        | 3 |
        | 4 |
        | 5 |
        | 6 |
        | 7 |
      And the counts by outcome are "1 killed, 1 survived, 5 build errors"
      And the run was stopped because "5 build errors came in a row"
      And the run prints "⏹ Stopped by the error below after testing 7 of 9 mutants. Mutation score so far: 50%."
      And the run exits with status 4

    Scenario: On several workers, the run under way when the fifth ends is stopped too, and its mutant has no result
      Given mutationTestWorkers is 2
      And the tests end like this for the mutant on each line:
        | line | first run   |
        | 1    | build error |
        | 2    | build error |
        | 3    | build error |
        | 4    | build error |
        | 5    | build error |
        | 6    | build error |
        | 7    | build error |
        | 8    | build error |
      When the run stops itself
      Then the counts by outcome are "5 build errors"
      And the run was stopped because "5 build errors came in a row"
      And the run exits with status 4

    # It exits as one that stopped, though it has every result.
    Scenario: The fifth in a row stops the run even when it is the last mutant
      Given the tests end like this for the mutant on each line:
        | line | first run   |
        | 1    | build error |
        | 2    | build error |
        | 3    | build error |
        | 4    | build error |
        | 5    | build error |
      When the run stops itself
      Then the counts by outcome are "5 build errors"
      And the run prints "⏹ Stopped by the error below after testing 5 of 5 mutants. Mutation score so far: none, as no mutant was scored."
      And the run exits with status 4

    # Nor does one count that --resume tests again because the stopped run had it as a build error, nor a mutant that
    # was taken out of the build before any was tested.
    Scenario Outline: "<between>" between them starts the count again
      Given the tests end like this for the mutant on each line:
        | line | first run   |
        | 1    | build error |
        | 2    | build error |
        | 3    | build error |
        | 4    | build error |
        | 5    | <between>   |
        | 6    | build error |
        | 7    | build error |
        | 8    | build error |
        | 9    | build error |
      When the mutants are tested
      Then the counts by outcome are "<counts>"
      And the run exits with status 0

      Examples:
        | between                       | counts                      |
        | mutant killed (test failure)  | 1 killed, 8 build errors    |
        | mutant killed (runtime error) | 1 killed, 8 build errors    |
        | mutant survived               | 1 survived, 8 build errors  |
        | time out                      | 1 timed out, 8 build errors |

    # A kill whose code never ran is tested again: outcomes/code_that_never_ran.feature.
    Scenario: The build errors of mutants tested again don't count
      Given the tests end like this for the mutant on each line:
        | line | first run                    | code ran first | run again   | code ran again |
        | 1    | mutant survived              | yes            |             |                |
        | 2    | mutant killed (test failure) | no             | build error | no             |
        | 3    | mutant killed (test failure) | no             | build error | no             |
        | 4    | mutant killed (test failure) | no             | build error | no             |
        | 5    | mutant killed (test failure) | no             | build error | no             |
        | 6    | mutant killed (test failure) | no             | build error | no             |
      When the mutants are tested
      Then the counts by outcome are "1 survived, 5 build errors"
      And the run exits with status 0

  Rule: With coverage, the run stops, with status 4, when its first five mutants' runs don't show whether code ran

    # Coverage says that the tests reach these mutants, so a `swift test` run that shows nothing had no mutant switched
    # on, as when a wrapper around it drops the variable that says which one: every mutant would survive. No other run
    # stops for this: with xcodebuild, a test plan or --mutant, there can be another reason.
    Scenario: The fifth such run is the last
      Given the run measured coverage
      And the tests end like this for the mutant on each line:
        | line | first run                    | code ran first |
        | 1    | mutant survived              | not known      |
        | 2    | mutant killed (test failure) | not known      |
        | 3    | build error                  | not known      |
        | 4    | time out                     | not known      |
        | 5    | mutant survived              | not known      |
        | 6    | mutant survived              | not known      |
        | 7    | mutant survived              | not known      |
      When the run stops itself
      Then only the mutants on these lines are tested:
        | 1 |
        | 2 |
        | 3 |
        | 4 |
        | 5 |
        | 6 |
      And the run was stopped because "no run showed whether code ran"
      And the run prints "⏹ Stopped by the error below after testing 6 of 7 mutants. Mutation score so far: 20%."
      And the run exits with status 4

    Scenario: It stops on several workers too
      Given the run measured coverage
      And mutationTestWorkers is 2
      And the tests end like this for the mutant on each line:
        | line | first run       | code ran first |
        | 1    | mutant survived | not known      |
        | 2    | mutant survived | not known      |
        | 3    | mutant survived | not known      |
        | 4    | mutant survived | not known      |
        | 5    | mutant survived | not known      |
        | 6    | mutant survived | not known      |
        | 7    | mutant survived | not known      |
        | 8    | mutant survived | not known      |
      When the run stops itself
      Then the counts by outcome are "5 survived"
      And the run was stopped because "no run showed whether code ran"
      And the run exits with status 4

    # Whether it showed that the code ran, or that it didn't.
    Scenario Outline: One run among them that shows it lets the run go on, its code run: <ran>
      Given the run measured coverage
      And the tests end like this for the mutant on each line:
        | line | first run       | code ran first |
        | 1    | mutant survived | not known      |
        | 2    | mutant survived | not known      |
        | 3    | mutant survived | not known      |
        | 4    | mutant survived | not known      |
        | 5    | mutant survived | <ran>          |
        | 6    | mutant survived | not known      |
        | 7    | mutant survived | not known      |
      When the mutants are tested
      Then the counts by outcome are "<counts>"
      And the run exits with status 0

      Examples:
        | ran | counts                    |
        | yes | 7 survived                |
        | no  | 6 survived, 1 not covered |

    # The tests may reach none of the mutants. The run says at its end that no run showed it.
    Scenario: Without coverage, the run goes on
      Given the tests end like this for the mutant on each line:
        | line | first run       | code ran first |
        | 1    | mutant survived | not known      |
        | 2    | mutant survived | not known      |
        | 3    | mutant survived | not known      |
        | 4    | mutant survived | not known      |
        | 5    | mutant survived | not known      |
        | 6    | mutant survived | not known      |
      When the mutants are tested
      Then the counts by outcome are "6 survived"
      And the run exits with status 0

  Rule: Each kind of trouble has its exit status

    # A finished run exits with 0, or with 2 if a check failed: the features in checks/. A usage error exits with 64. A
    # run stopped by a signal, such as Ctrl-C's, ends by that signal, which a shell shows as 128 plus its number: 130.
    Scenario Outline: <status> when <why>
      When the run ends because "<why>"
      Then the run exits with status <status>

      Examples: Nothing went wrong
        | why                                      | status |
        | the --since change has nothing to mutate | 0      |
        | the --shard holds no mutant              | 0      |

      Examples: No mutant was tested, as the tests or the build failed without one
        | why                                   | status |
        | the baseline failed                   | 3      |
        | a worker's baseline failed            | 3      |
        | xcodebuild's build for testing failed | 3      |
        | buildTimeout was reached              | 3      |

      Examples: Stopped partway, with the results so far kept
        | why                                       | status |
        | 5 build errors came in a row              | 4      |
        | no run showed whether code ran            | 4      |
        | a mutant couldn't be switched on          | 4      |
        | a control run couldn't switch mutants off | 4      |
        | a worker's simulator is gone              | 4      |

      # A plan whose code an older SwiftMutator made is refused with 255: #525.
      Examples: Refused before anything was tested
        | why                                     | status |
        | --resume was refused                    | 5      |
        | --reuse was refused                     | 5      |
        | another run is using the project's copy | 6      |
        | another run is using the results file   | 6      |
        | the test plan was refused               | 7      |
        | the test plan's copy was fixed by hand  | 7      |
        | the baseline file was refused           | 8      |

      Examples: Any other error
        | why                                 | status |
        | the configuration can't be read     | 255    |
        | the project has nothing to mutate   | 255    |
        | --mutant names no mutant            | 255    |
        | git doesn't know the --since commit | 255    |
