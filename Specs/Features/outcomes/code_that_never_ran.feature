Feature: Mutants whose code never ran

  A test run says little about a mutant whose code it never reached: tests that pass didn't check it, and tests that
  fail did so for another reason. So each run records whether the mutant's code ran, and one that didn't reach it counts
  for less.

  It is the block of code around the mutant that is watched. A mutant after an early return in that block can go unrun
  while its block ran, and then reads as one that ran.

  The coverage run leaves out most code that no test reaches before any mutant is made of it, so with coverage on these
  mutants are few. A run of one mutant, with --mutant, reports what its one run showed and tests nothing again.

  Rule: A survivor whose code never ran is "not covered"

    Scenario: The reports list it apart from the survivors, and the score counts it as one
      Given the tests end like this for the mutant on each line:
        | line | first run                    | code ran first |
        | 3    | mutant killed (test failure) | yes            |
        | 8    | mutant survived              | yes            |
        | 13   | mutant survived              | no             |
      When the mutants are tested
      Then the counts by outcome are "1 killed, 1 survived, 1 not covered"
      And the surviving mutants are:
        | file               | line | outcome  |
        | Sources/File.swift | 8    | survived |
      And the mutants not covered are:
        | file               | line |
        | Sources/File.swift | 13   |
      And the mutation score is "33%"
      And no mutant is tested again

  Rule: A kill whose code never ran is tested again, by itself

    # A flaky test may have failed it, or a crash as the tests started.
    Scenario: Only such kills are tested again, after every other mutant and in the order of the mutants
      Given mutationTestWorkers is 4
      And the tests end like this for the mutant on each line:
        | line | first run                     | code ran first | run again                     |
        | 2    | mutant killed (test failure)  | yes            |                               |
        | 3    | mutant killed (test failure)  | no             | mutant killed (test failure)  |
        | 5    | mutant killed (runtime error) | yes            |                               |
        | 8    | mutant killed (runtime error) | no             | mutant killed (runtime error) |
        | 13   | mutant survived               | no             |                               |
        | 21   | build error                   | no             |                               |
        | 34   | mutant killed (test failure)  | no             | mutant survived               |
      When the mutants are tested
      Then once every mutant is tested, those on these lines are tested again, in order:
        | 3  |
        | 8  |
        | 34 |
      And the most mutants tested again at once is 1

    # Several workers have tested every timeout again before this: outcomes/timeouts_run_again.feature.
    Scenario: On one worker, the timeouts whose code never ran are tested again with them
      Given mutationTestWorkers is 1
      And the tests end like this for the mutant on each line:
        | line | first run                    | code ran first | run again       | code ran again |
        | 2    | time out                     | no             | mutant survived | no             |
        | 3    | mutant killed (test failure) | no             | mutant survived | no             |
        | 5    | time out                     | yes            |                 |                |
        | 8    | time out                     | no             | time out        | yes            |
      When the mutants are tested
      Then once every mutant is tested, those on these lines are tested again, in order:
        | 2 |
        | 3 |
        | 8 |
      And the counts by outcome are "2 timed out, 2 not covered"

    # Beside one kill and one survivor, which alone score 50%.
    Scenario Outline: One that comes to "<again>" when tested again, its code run: <ran>, counts as <counted>
      Given the tests end like this for the mutant on each line:
        | line | first run                    | code ran first | run again | code ran again |
        | 1    | mutant killed (test failure) | yes            |           |                |
        | 2    | mutant survived              | yes            |           |                |
        | 3    | mutant killed (test failure) | no             | <again>   | <ran>          |
      When the mutants are tested
      Then the counts by outcome are "<counts>"
      And the mutation score is "<score>"

      Examples:
        | again                         | ran | counted     | counts                              | score |
        | mutant killed (test failure)  | yes | a kill      | 2 killed, 1 survived                | 66%   |
        | mutant killed (runtime error) | yes | a kill      | 2 killed, 1 survived                | 66%   |
        | mutant survived               | yes | a survivor  | 1 killed, 2 survived                | 33%   |
        | mutant survived               | no  | not covered | 1 killed, 1 survived, 1 not covered | 33%   |
        | time out                      | yes | a timeout   | 1 killed, 1 survived, 1 timed out   | 33%   |

      # As for a timeout tested again, whether it should leave the score is open question 5 in
      # Docs/living-docs-review-2026-12.md.
      # https://github.com/Joseph-Cursio/SwiftMutator/issues/570
      @undecided
      Examples:
        | again       | ran | counted       | counts                              | score |
        | build error | no  | a build error | 1 killed, 1 survived, 1 build error | 50%   |

  Rule: A kill whose code runs neither time still counts as one, and the run ends with a warning

    # Its tests fail whatever the mutant, so there is no other verdict to give it.
    Scenario Outline: One that fails again as a "<again>"
      Given the tests end like this for the mutant on each line:
        | line | first run                    | code ran first | run again | code ran again |
        | 4    | mutant killed (test failure) | no             | <again>   | no             |
        | 9    | mutant survived              | yes            |           |                |
      When the mutants are tested
      Then the counts by outcome are "1 killed, 1 survived"
      And the mutation score is "50%"
      And the run prints "⚠️ 1 kill's code never ran, though its tests failed: a flaky test or a crash at launch may be to blame, and the score counts it as killed. Its log is kept."

      Examples:
        | again                         |
        | mutant killed (test failure)  |
        | mutant killed (runtime error) |

    Scenario: The run says what it tests again, and what came of it
      Given the tests end like this for the mutant on each line:
        | line | first run                     | code ran first | run again                     | code ran again |
        | 1    | mutant killed (test failure)  | no             | time out                      | yes            |
        | 2    | mutant killed (test failure)  | no             | mutant survived               | no             |
        | 3    | mutant killed (test failure)  | no             | mutant survived               | yes            |
        | 4    | mutant killed (test failure)  | no             | mutant killed (test failure)  | no             |
        | 5    | mutant killed (runtime error) | no             | mutant killed (runtime error) | no             |
        | 6    | mutant killed (runtime error) | no             | mutant killed (test failure)  | yes            |
        | 7    | mutant killed (test failure)  | no             | build error                   | no             |
      When the mutants are tested
      Then the run prints "🔁 Running 7 failed test runs again, one at a time: their mutants' code didn't run in them."
      And the run prints "🔁 Tested them again: 1 killed, 2 failed again without their code running, 1 survived, 1 not covered, 1 timed out, 1 build error."
      And the run prints "⚠️ 2 kills' code never ran, though their tests failed: a flaky test or a crash at launch may be to blame, and the score counts them as killed. Their logs are kept."

  Rule: On several workers, a timeout can come to such a kill, and is then tested a third time

    # Such a run tests every timeout again first, as outcomes/timeouts_run_again.feature says, and then these kills.
    Scenario: A timeout that fails when tested again, its code run neither time
      Given mutationTestWorkers is 2
      And the tests end like this for the mutant on each line:
        | line | first run | code ran first | run again                     | code ran again | third run       | code ran third |
        | 4    | time out  | yes            | mutant killed (test failure)  | no             |                 |                |
        | 6    | time out  | no             | mutant killed (test failure)  | yes            |                 |                |
        | 8    | time out  | no             | mutant killed (test failure)  | no             | mutant survived | yes            |
        | 9    | time out  | no             | mutant survived               | no             |                 |                |
        | 12   | time out  | no             | mutant killed (runtime error) | no             | mutant survived | no             |
      When the mutants are tested
      Then once every mutant is tested, those on these lines are tested again, in order:
        | 4  |
        | 6  |
        | 8  |
        | 9  |
        | 12 |
        | 8  |
        | 12 |
      And the counts by outcome are "2 killed, 1 survived, 2 not covered"

  Rule: Where no run can show whether code ran, no mutant is tested again for it

    # The build error isn't one of the 4, as no test ran. A test host in a sandbox can't leave the marks that show it.
    # Nor can a test command that drops the variable they depend on: with coverage, a run of `swift test` then stops once
    # its first five mutants show nothing: outcomes/stopping_a_run.feature.
    # Several workers still test every timeout again: outcomes/timeouts_run_again.feature.
    Scenario: On one worker, the run tests nothing again, calls no survivor not covered, and says so
      Given mutationTestWorkers is 1
      And the tests end like this for the mutant on each line:
        | line | first run                     | code ran first |
        | 1    | mutant killed (test failure)  | not known      |
        | 2    | mutant killed (runtime error) | not known      |
        | 3    | mutant survived               | not known      |
        | 4    | time out                      | not known      |
        | 5    | build error                   | not known      |
      When the mutants are tested
      Then no mutant is tested again
      And the counts by outcome are "2 killed, 1 survived, 1 timed out, 1 build error"
      And the run prints "⚠️ None of 4 mutants' test runs showed whether their code ran, so verdicts stand as the runs had them, and no survivor reads as not covered. Their test host may be unable to write beside the mutated project, their test command may not pass the marker on, or a test plan's code may come from an older SwiftMutator."
      And nothing the run prints contains "code never ran"

    # A run that can show it, and shows nothing, reached no mutant's code.
    Scenario: Once any run shows it, a kill or a timeout whose run showed nothing is tested again
      Given mutationTestWorkers is 1
      And the tests end like this for the mutant on each line:
        | line | first run                    | code ran first | run again       | code ran again |
        | 1    | mutant killed (test failure) | not known      | mutant survived | not known      |
        | 2    | mutant killed (test failure) | yes            |                 |                |
        | 3    | time out                     | not known      | mutant survived | not known      |
      When the mutants are tested
      Then once every mutant is tested, those on these lines are tested again, in order:
        | 1 |
        | 3 |
      And the counts by outcome are "1 killed, 2 not covered"
      And nothing the run prints contains "test runs showed whether their code ran"

    # Several workers test the timeouts again first, and any of those runs can be the one that shows it.
    Scenario: On several workers, the run that shows it can be a timeout's second
      Given mutationTestWorkers is 2
      And the tests end like this for the mutant on each line:
        | line | first run                    | code ran first | run again       | code ran again |
        | 1    | time out                     | not known      | mutant survived | yes            |
        | 2    | mutant killed (test failure) | not known      | mutant survived | not known      |
        | 3    | time out                     | not known      | mutant survived | not known      |
      When the mutants are tested
      Then once every mutant is tested, those on these lines are tested again, in order:
        | 1 |
        | 3 |
        | 2 |
      And the counts by outcome are "1 survived, 2 not covered"

    # By the same reasoning it would be "not covered". Whether it should is open question 5 in
    # Docs/living-docs-review-2026-12.md.
    # https://github.com/Joseph-Cursio/SwiftMutator/issues/571
    @undecided
    Scenario: A survivor whose run showed nothing stays a survivor, though another run shows it
      Given the tests end like this for the mutant on each line:
        | line | first run       | code ran first |
        | 1    | mutant survived | not known      |
        | 2    | mutant survived | no             |
      When the mutants are tested
      Then the counts by outcome are "1 survived, 1 not covered"
