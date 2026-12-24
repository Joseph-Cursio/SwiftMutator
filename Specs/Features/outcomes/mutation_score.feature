Feature: How the mutation score is counted

  The mutation score is the share of the mutants that built which the tests killed. The plain, HTML, Markdown, Xcode and
  JSON reports and summary.json all give the same score for a run, and how many mutants came to each outcome. All but
  the Xcode report and summary.json also give each file's.

  The outcomes are named here as a report's list of mutants names them. A mutant is "not covered" if the tests passed
  without running its code.

  Other scores can differ from this one:
  - With suspect tests, the reports also give the score without them, as Docs/results-and-logs.md says.
  - The Stryker report gives none, and Stryker's viewer works out its own, which counts a timeout as a kill.
  - --fail-under compares the exact score, not the percent shown here, and counts some build errors against it, as
    Docs/ci-checks.md says.

  Rule: The score is the mutants killed, as a percent of every mutant but the build errors

    # Beside one kill and one survivor, which alone score 50%.
    Scenario Outline: In the score, "<outcome>" counts as <counted>
      Given mutants with these results:
        | outcome                      |
        | mutant killed (test failure) |
        | mutant survived              |
        | <outcome>                    |
      When the reports are made
      Then the mutation score is "<score>"

      Examples:
        | outcome                       | counted    | score |
        | mutant killed (test failure)  | a kill     | 66%   |
        | mutant killed (runtime error) | a kill     | 66%   |
        | mutant survived               | a survivor | 33%   |
        | time out                      | a survivor | 33%   |
        | not covered                   | a survivor | 33%   |
        | build error                   | nothing    | 50%   |

    # So a score reads 100% only when every mutant that built was killed, and can read 0% when a few were.
    Scenario Outline: <killed> killed and <survived> that survived score <score>, as a part of a percent is dropped
      Given mutants with these results:
        | outcome                      | mutants    |
        | mutant killed (test failure) | <killed>   |
        | mutant survived              | <survived> |
      When the reports are made
      Then the mutation score is "<score>"

      Examples:
        | killed | survived | score |
        | 50     | 25       | 66%   |
        | 199    | 1        | 99%   |
        | 1      | 199      | 0%    |

    # Dividing first would lose a point to rounding: 29 / 50 * 100 comes to 57.99999999999999 on a computer.
    Scenario Outline: <killed> killed and <survived> that survived score exactly <score>
      Given mutants with these results:
        | outcome                      | mutants    |
        | mutant killed (test failure) | <killed>   |
        | mutant survived              | <survived> |
      When the reports are made
      Then the mutation score is "<score>"

      Examples:
        | killed | survived | score |
        | 29     | 21       | 58%   |
        | 29     | 71       | 29%   |
        | 200    | 0        | 100%  |

  Rule: Without a mutant to score, there is no score, which isn't a score of 0%

    Scenario: When every mutant is a build error, the score is "none"
      Given mutants with these results:
        | outcome     | mutants |
        | build error | 3       |
      When the reports are made
      Then the mutation score is "none"
      And the score line is "Mutation score: none, as no mutant was scored (3 build errors)"

    # As when a run is stopped after its baseline passed, but before any mutant finished, and `swift-mutator report`
    # reads its results. Of a run stopped any earlier, it makes no report.
    Scenario: When no mutant has a result, the score is "none"
      Given no mutant has a result
      When the reports are made
      Then the mutation score is "none"
      And the score line is "Mutation score: none, as no mutant was tested"
      And the counts by outcome are "no mutants"

    Scenario: When the tests kill nothing, the score is 0%
      Given mutants with these results:
        | outcome         |
        | mutant survived |
        | build error     |
      When the reports are made
      Then the mutation score is "0%"
      And the score line is "Mutation score: 0% (1 survived, 1 build error)"

  Rule: The counts say how many mutants came to each outcome, in the same order every time

    # A run that saves its report with -o prints the score line, and the Markdown report has it under its heading.
    Scenario: Kills come first, and both ways to kill a mutant are one count
      Given mutants with these results:
        | outcome                       | mutants |
        | not covered                   | 2       |
        | build error                   | 3       |
        | time out                      | 4       |
        | mutant survived               | 15      |
        | mutant killed (runtime error) | 8       |
        | mutant killed (test failure)  | 90      |
      When the reports are made
      Then the counts by outcome are "98 killed, 15 survived, 4 timed out, 3 build errors, 2 not covered"
      And the score line is "Mutation score: 82% (98 killed, 15 survived, 4 timed out, 3 build errors, 2 not covered)"

    Scenario: An outcome no mutant came to isn't named
      Given mutants with these results:
        | outcome                      |
        | mutant killed (test failure) |
        | time out                     |
      When the reports are made
      Then the counts by outcome are "1 killed, 1 timed out"

  Rule: Each file has a score of its own

    # The mean of the two files' scores would be 50%.
    Scenario: The run's score is of all its mutants, not the mean of its files' scores
      Given mutants with these results:
        | file                | outcome                      | mutants |
        | Sources/Price.swift | mutant survived              | 3       |
        | Sources/Cart.swift  | mutant killed (test failure) | 1       |
      When the reports are made
      Then the mutation score is "25%"
      And the scores by file are:
        | file                | mutants | score |
        | Sources/Cart.swift  | 1       | 100%  |
        | Sources/Price.swift | 3       | 0%    |

    Scenario: A file's mutants count its build errors, and a file of nothing else has no score
      Given mutants with these results:
        | file                | outcome                      | mutants |
        | Sources/Cart.swift  | mutant killed (test failure) | 1       |
        | Sources/Cart.swift  | build error                  | 1       |
        | Sources/Price.swift | build error                  | 2       |
      When the reports are made
      Then the scores by file are:
        | file                | mutants | score |
        | Sources/Cart.swift  | 2       | 100%  |
        | Sources/Price.swift | 2       | none  |

    # No mutant is made in such a file, unlike one whose mutants are "not covered".
    Scenario: A file that coverage says no test ran is listed, but counts for nothing
      Given mutants with these results:
        | file                | outcome                      |
        | Sources/Price.swift | mutant killed (test failure) |
        | Sources/Stock.swift | not covered                  |
      And no test ran the file Sources/Unused.swift
      When the reports are made
      Then the mutation score is "50%"
      And the counts by outcome are "1 killed, 1 not covered"
      And the scores by file are:
        | file                 | mutants | score                 |
        | Sources/Price.swift  | 1       | 100%                  |
        | Sources/Stock.swift  | 1       | 0%                    |
        | Sources/Unused.swift | 0       | skipped (no coverage) |
      And the mutants not covered are:
        | file                | line |
        | Sources/Stock.swift | 1    |

    # The HTML report lists it by its path, among the others (#498).
    @wip
    Scenario: Every report lists a file no test ran after the files with mutants
      Given mutants with these results:
        | file                | outcome                      |
        | Sources/Price.swift | mutant killed (test failure) |
      And no test ran the file Sources/Cart.swift
      When the reports are made
      Then the scores by file are:
        | file                | mutants | score                 |
        | Sources/Price.swift | 1       | 100%                  |
        | Sources/Cart.swift  | 0       | skipped (no coverage) |

  Rule: The plain, HTML and Markdown reports list the mutants to act on, by file and line

    # The Xcode format warns of each mutant as it is tested instead: of one not covered too, but never of a timeout.
    Scenario: A mutant that timed out is listed with the survivors, and one not covered apart from them
      Given mutants with these results:
        | file                | line | outcome                       |
        | Sources/Price.swift | 4    | mutant survived               |
        | Sources/Cart.swift  | 31   | mutant survived               |
        | Sources/Cart.swift  | 12   | not covered                   |
        | Sources/Cart.swift  | 9    | time out                      |
        | Sources/Cart.swift  | 8    | not covered                   |
        | Sources/Cart.swift  | 7    | build error                   |
        | Sources/Cart.swift  | 5    | mutant killed (test failure)  |
        | Sources/Cart.swift  | 3    | mutant killed (runtime error) |
      When the reports are made
      Then the surviving mutants are:
        | file                | line | outcome   |
        | Sources/Cart.swift  | 9    | timed out |
        | Sources/Cart.swift  | 31   | survived  |
        | Sources/Price.swift | 4    | survived  |
      And the mutants not covered are:
        | file               | line |
        | Sources/Cart.swift | 8    |
        | Sources/Cart.swift | 12   |
