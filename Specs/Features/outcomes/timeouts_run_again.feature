Feature: Timeouts are run again

  A mutant that times out isn't always one that loops forever. When several workers test mutants at once, their tests
  compete for the same cores, and a slow test can pass a time limit it would keep to on a quieter machine. So once every
  mutant is tested, a run on several workers tests its timeouts again, on fewer workers and under the same limit.

  The outcomes are named here as reports name them. Only a "time out" is tested again this way. A run stopped at the
  time limit whose log shows a failed test or a crash is a kill, as outcomes/classifying_a_test_run.feature says.

  A run continued with --resume and a longer --timeout tests its timeouts again too, under the new limit, as
  Docs/configuration.md says. That isn't shown here.

  Rule: On several workers, each timeout is tested once more, after every other mutant

    Scenario: Only the timeouts are tested again, in the order of the mutants
      Given mutationTestWorkers is 4
      And the tests end like this for the mutant on each line:
        | line | first run                     | run again                    |
        | 3    | time out                      | mutant survived              |
        | 5    | mutant survived               |                              |
        | 8    | time out                      | mutant killed (test failure) |
        | 13   | mutant killed (test failure)  |                              |
        | 21   | build error                   |                              |
        | 34   | mutant killed (runtime error) |                              |
        | 55   | time out                      | time out                     |
      When the mutants are tested
      Then once every mutant is tested, those on these lines are tested again, in order:
        | 3  |
        | 8  |
        | 55 |

    # One worker is as low a load as there is, so another run would come to the same.
    Scenario: On one worker, no timeout is tested again
      Given mutationTestWorkers is 1
      And 3 mutants loop forever
      When the mutants are tested
      Then no mutant is tested again
      And the counts by outcome are "3 timed out"

    # Such a run says nothing of the mutant: its tests may have hung before they got that far. A failed run whose code
    # never ran is tested again for the same reason.
    Scenario: On one worker, a timeout whose code never ran is tested again all the same
      Given mutationTestWorkers is 1
      And the tests end like this for the mutant on each line:
        | line | first run | code ran first | run again                    |
        | 4    | time out  | yes            |                              |
        | 9    | time out  | no             | mutant killed (test failure) |
      When the mutants are tested
      Then once every mutant is tested, those on these lines are tested again, in order:
        | 9 |
      And the counts by outcome are "1 killed, 1 timed out"

    # A mutant that loops forever costs the run a second limit, and no more than that.
    Scenario: A timeout that times out again isn't tested a third time
      Given mutationTestWorkers is 2
      And 2 mutants loop forever
      When the mutants are tested
      Then once every mutant is tested, those on these lines are tested again, in order:
        | 1 |
        | 2 |
      And the counts by outcome are "2 timed out"

  Rule: They are tested again under the same time limit, on a quarter of the workers

    Scenario: The time limit is the one the first runs had
      Given mutationTestWorkers is 4
      And mutationTestTimeout is 24
      And 2 mutants loop forever
      When the mutants are tested
      Then every test run is stopped after 24 seconds

    # A run never has more workers than mutants to test, which is why 8 workers for 5 mutants are 5.
    Scenario Outline: With <workers> workers for <mutants> mutants that time out, <at once> are tested again at once
      Given mutationTestWorkers is <workers>
      And <mutants> mutants loop forever
      When the mutants are tested
      Then the most mutants tested again at once is <at once>

      Examples:
        | workers | mutants | at once |
        | 2       | 12      | 1       |
        | 4       | 12      | 1       |
        | 7       | 12      | 1       |
        | 8       | 12      | 2       |
        | 12      | 12      | 3       |
        | 8       | 5       | 1       |

    Scenario: With fewer timeouts than that, all of them are tested again at once
      Given mutationTestWorkers is 12
      And mutationTestTimeout is 24
      And 2 mutants loop forever
      And 10 other mutants survive
      When the mutants are tested
      Then the most mutants tested again at once is 2
      And the run prints "🔁 Running 2 timeouts again, 2 at a time, under the same 24 s limit: at most 1 min."

  Rule: What a timeout comes to when it is tested again is its result

    There is one exception, on several workers, which outcomes/code_that_never_ran.feature shows: a timeout that then
    fails, with its code run neither time, is tested once more by itself, as any kill whose code never ran is, and that
    verdict stands.

    # Beside one kill and one survivor, which alone score 50%.
    Scenario Outline: A timeout that comes to "<again>" when tested again counts as that
      Given mutationTestWorkers is 3
      And the tests end like this for the mutant on each line:
        | line | first run                    | run again |
        | 1    | mutant killed (test failure) |           |
        | 2    | mutant survived              |           |
        | 3    | time out                     | <again>   |
      When the mutants are tested
      Then the counts by outcome are "<counts>"
      And the mutation score is "<score>"

      Examples:
        | again                         | counts                              | score |
        | mutant killed (test failure)  | 2 killed, 1 survived                | 66%   |
        | mutant killed (runtime error) | 2 killed, 1 survived                | 66%   |
        | mutant survived               | 1 killed, 2 survived                | 33%   |
        | time out                      | 1 killed, 1 survived, 1 timed out   | 33%   |

      # The mutant built the first time, or its tests couldn't have timed out, and it leaves the score all the same.
      # Whether it should is open question 5 in Docs/living-docs-review-2026-12.md.
      # https://github.com/Joseph-Cursio/SwiftMutator/issues/570
      @undecided
      Examples:
        | again       | counts                              | score |
        | build error | 1 killed, 1 survived, 1 build error | 50%   |

    Scenario: The reports list a timeout that survives when tested again as a survivor
      Given mutationTestWorkers is 2
      And the tests end like this for the mutant on each line:
        | line | first run | run again       |
        | 4    | time out  | mutant survived |
        | 9    | time out  | time out        |
      When the mutants are tested
      Then the surviving mutants are:
        | file               | line | outcome   |
        | Sources/File.swift | 4    | survived  |
        | Sources/File.swift | 9    | timed out |

    # So a second run that never gets as far as the mutant's code doesn't undo what the first showed.
    Scenario: A timeout that survives when tested again is "not covered" only if its code ran neither time
      Given mutationTestWorkers is 3
      And the tests end like this for the mutant on each line:
        | line | first run | code ran first | run again       | code ran again |
        | 4    | time out  | yes            | mutant survived | no             |
        | 9    | time out  | no             | mutant survived | yes            |
        | 14   | time out  | no             | mutant survived | no             |
      When the mutants are tested
      Then once every mutant is tested, those on these lines are tested again, in order:
        | 4  |
        | 9  |
        | 14 |
      And the counts by outcome are "2 survived, 1 not covered"
      And the mutants not covered are:
        | file               | line |
        | Sources/File.swift | 14   |

    # Five in a row stop a run while it tests its mutants for the first time.
    Scenario: Build errors don't stop a run while it tests its timeouts again
      Given mutationTestWorkers is 2
      And the tests end like this for the mutant on each line:
        | line | first run | run again       |
        | 1    | time out  | build error     |
        | 2    | time out  | build error     |
        | 3    | time out  | build error     |
        | 4    | time out  | build error     |
        | 5    | time out  | build error     |
        | 6    | time out  | mutant survived |
      When the mutants are tested
      Then the counts by outcome are "1 survived, 5 build errors"

  Rule: The run says what it tests again, for how long at most, and what came of it

    # The longest it can take is when every one of them times out again: 6 limits of 24 s for 11 mutants, 2 at a time.
    Scenario Outline: On <workers> workers, <mutants> mutants that loop forever take at most <time> more
      Given mutationTestWorkers is <workers>
      And mutationTestTimeout is 24
      And <mutants> mutants loop forever
      When the mutants are tested
      Then the run prints "🔁 Running <mutants> timeouts again, <at once> at a time, under the same 24 s limit: at most <time>."
      And the run prints "🔁 Ran <mutants> timeouts again, and none changed: <mutants> timed out again."

      Examples:
        | workers | mutants | at once | time  |
        | 4       | 19      | one     | 8 min |
        | 8       | 11      | 2       | 3 min |

    Scenario: One timeout is tested again
      Given mutationTestWorkers is 2
      And mutationTestTimeout is 24
      And the tests end like this for the mutant on each line:
        | line | first run       | run again                    |
        | 1    | mutant survived |                              |
        | 5    | time out        | mutant killed (test failure) |
      When the mutants are tested
      Then the run prints "🔁 Running 1 timeout again, under the same 24 s limit: at most 1 min."
      And the run prints "🔁 Ran 1 timeout again, and 1 changed: 1 killed."

    # Both ways to kill a mutant are one count, as in the reports.
    Scenario: The last line counts what the timeouts came to, those that timed out again last
      Given mutationTestWorkers is 7
      And the tests end like this for the mutant on each line:
        | line | first run | code ran first | run again                     | code ran again |
        | 1    | time out  | yes            | time out                      | yes            |
        | 2    | time out  | yes            | build error                   | yes            |
        | 3    | time out  | no             | mutant survived               | no             |
        | 4    | time out  | yes            | mutant survived               | yes            |
        | 5    | time out  | yes            | mutant survived               | yes            |
        | 6    | time out  | yes            | mutant killed (test failure)  | yes            |
        | 7    | time out  | yes            | mutant killed (runtime error) | yes            |
      When the mutants are tested
      Then the run prints "🔁 Ran 7 timeouts again, and 6 changed: 2 killed, 2 survived, 1 not covered, 1 build error, 1 timed out again."
