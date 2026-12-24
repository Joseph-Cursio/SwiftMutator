Feature: Failing a run whose score is too low

  With --fail-under, or failUnder in muter.conf.yml, a run whose mutation score is below a percent fails: it exits with
  status 2, which fails a CI job. It still writes every report first. Its verdict comes last, followed only by those of
  any other checks, and the Markdown report and summary.json hold it too.

  The score checked can differ from the one the reports show, which Features/outcomes/mutation_score.feature describes.

  The results here are a run's own. The report command takes --fail-under too, for a results file or several shards',
  as Docs/ci-checks.md says.

  Rule: The exact score is compared, not the whole percent the reports show

    Scenario Outline: With <killed> of <scored> mutants killed, --fail-under <percent> <result>
      Given mutants with these results:
        | outcome                      | mutants    |
        | mutant killed (test failure) | <killed>   |
        | mutant survived              | <survived> |
      And --fail-under is <percent>
      When the run finishes
      Then the mutation score is "<shown>"
      And the run exits with status <status>

      Examples: A score equal to the threshold meets it, and one below it doesn't
        | killed | survived | scored | shown | percent | result | status |
        | 4      | 1        | 5      | 80%   | 80      | passes | 0      |
        | 4      | 1        | 5      | 80%   | 80.5    | fails  | 2      |
        | 29     | 21       | 50     | 58%   | 58      | passes | 0      |
        | 0      | 3        | 3      | 0%    | 0       | passes | 0      |

      Examples: The part of a percent that the reports drop still counts
        | killed | survived | scored | shown | percent | result | status |
        | 398    | 102      | 500    | 79%   | 79.5    | passes | 0      |
        | 398    | 102      | 500    | 79%   | 79.7    | fails  | 2      |
        | 799    | 201      | 1000   | 79%   | 80      | fails  | 2      |

    # At least one, and cut rather than rounded, so the score never shows on the other side of the threshold.
    Scenario Outline: With <killed> of <scored> killed, a threshold of <percent> gets a verdict with as many decimals
      Given mutants with these results:
        | outcome                      | mutants    |
        | mutant killed (test failure) | <killed>   |
        | mutant survived              | <survived> |
      And --fail-under is <percent>
      When the run finishes
      Then the verdict is "<verdict>"

      Examples:
        | killed | survived | scored | percent   | verdict                                                       |
        | 5      | 2        | 7      | 80        | ❌ Mutation score 71.4% is below the required 80%.             |
        | 5      | 1        | 6      | 80        | ✅ Mutation score 83.3% meets the required 80%.                |
        | 1999   | 501      | 2500   | 80        | ❌ Mutation score 79.9% is below the required 80%.             |
        | 1999   | 501      | 2500   | 79.95     | ✅ Mutation score 79.96% meets the required 79.95%.            |
        | 1      | 2        | 3      | 33.333334 | ❌ Mutation score 33.333333% is below the required 33.333334%. |

    Scenario: summary.json holds the threshold, the verdict and the exact score
      Given mutants with these results:
        | outcome                      | mutants |
        | mutant killed (test failure) | 5       |
        | mutant survived              | 3       |
      And --fail-under is 80
      When the run finishes
      Then summary.json's gate is:
        | key       | value |
        | failUnder | 80    |
        | passed    | false |
        | score     | 62.5  |

  Rule: A build error isn't scored, unless the mutant may compile

    Scenario: A mutant that is a build error by itself changes no verdict, but is counted in it
      Given mutants with these results:
        | outcome                      | mutants |
        | mutant killed (test failure) | 1       |
        | mutant survived              | 1       |
        | build error                  | 3       |
      And --fail-under is 50
      When the run finishes
      Then the verdict is "✅ Mutation score 50.0% meets the required 50%. 3 mutants were build errors, and aren't scored."
      And the run exits with status 0

    # When the compiler's error could be any of several mutants', all of them are taken out of the build together.
    # The reports call each a build error, and leave it out of the score they show.
    Scenario: Mutants taken out of the build with others count as not killed, though the reports don't score them
      Given mutants with these results:
        | outcome                      | mutants |
        | mutant killed (test failure) | 2       |
      And 6 more mutants were taken out of the build with others
      And --fail-under is 80
      When the run finishes
      Then the mutation score is "100%"
      And the counts by outcome are "2 killed, 6 build errors"
      And the verdict is "❌ Mutation score 25.0% is below the required 80%. 6 mutants went out of the build with others, and count here as not killed."
      And the run exits with status 2

  # A --since change or a --shard with nothing to mutate ends sooner: it says nothing of the threshold, and exits with
  # status 0. Any other run that finds nothing to mutate stops with an error, 255.
  Rule: With a threshold, a run whose every mutant was a build error fails

    Scenario: It fails even a threshold of 0, as nothing was measured
      Given mutants with these results:
        | outcome     | mutants |
        | build error | 2       |
      And --fail-under is 0
      When the run finishes
      Then the verdict is "❌ Every mutant was a build error, so nothing shows the required 0% is met."
      And the run exits with status 2

    Scenario: So does one whose every mutant was taken out of the build with others
      Given 2 more mutants were taken out of the build with others
      And --fail-under is 0
      When the run finishes
      Then the verdict is "❌ Every mutant was a build error, so nothing shows the required 0% is met."
      And the run exits with status 2

    Scenario: Without a threshold it passes, and gives no verdict
      Given mutants with these results:
        | outcome     | mutants |
        | build error | 2       |
      When the run finishes
      Then there is no verdict
      And the run exits with status 0

  Rule: Only a run whose score is its own to judge is checked

    # The one mutant survived, so its score is 0%. The first two aren't checked even if every mutant was a build error.
    Scenario Outline: With <option>, a score below the threshold <result>
      Given mutants with these results:
        | outcome         |
        | mutant survived |
      And the run was given <option>
      And --fail-under is 80
      When the run finishes
      Then the verdict is "<verdict>"
      And the run exits with status <status>

      Examples: One mutant's score isn't the project's, nor is one shard's the whole run's
        | option   | result        | status | verdict                                                                                                                                                                     |
        | --mutant | isn't checked | 0      | ⚠️ The required 80% isn't checked: one mutant's score (--mutant) isn't the project's.                                                                                       |
        | --shard  | isn't checked | 0      | ⚠️ The required 80% isn't checked: a shard's score isn't the whole run's. Check the merged report instead: swift-mutator report --fail-under 80 <each shard's results file> |

      Examples: A sample and a change are checked on the score they report
        | option   | result | status | verdict                                          |
        | --sample | fails  | 2      | ❌ Mutation score 0.0% is below the required 80%. |
        | --since  | fails  | 2      | ❌ Mutation score 0.0% is below the required 80%. |

    # As when a small change is split over shards, or with --shard 1/1.
    Scenario: A shard is checked when no other holds a mutant, as its score is the whole run's
      Given mutants with these results:
        | outcome         |
        | mutant survived |
      And the run was given --shard
      And no other shard holds a mutant
      And --fail-under is 80
      When the run finishes
      Then the verdict is "❌ Mutation score 0.0% is below the required 80%."
      And the run exits with status 2

    # It exits for what stopped it, whatever its score.
    Scenario: A run that is stopped before it finishes gives no verdict
      Given mutants with these results:
        | outcome         |
        | mutant survived |
      And --fail-under is 80
      When the run is stopped before it finishes
      Then there is no verdict
      And summary.json's gate is:
        | key        | value      |
        | failUnder  | 80         |
        | notChecked | endedEarly |

  Rule: The threshold is a percent from 0 to 100, in plain digits with up to 6 decimals

    Scenario: --fail-under replaces failUnder
      Given mutants with these results:
        | outcome                      |
        | mutant killed (test failure) |
        | mutant survived              |
      And failUnder in muter.conf.yml is 80
      And --fail-under is 50
      When the run finishes
      Then the verdict is "✅ Mutation score 50.0% meets the required 50%."

    Scenario: failUnder is checked without the flag
      Given mutants with these results:
        | outcome                      |
        | mutant killed (test failure) |
        | mutant survived              |
      And failUnder in muter.conf.yml is 80
      When the run finishes
      Then the verdict is "❌ Mutation score 50.0% is below the required 80%."
      And the run exits with status 2

    Scenario Outline: <value> is a threshold
      When <value> is given as the threshold
      Then --fail-under and failUnder both take it

      Examples:
        | value     |
        | 0         |
        | 100       |
        | 72.5      |
        | 33.333333 |

    # The flag's error is a usage error, with exit status 64, and the key's a configuration error.
    Scenario Outline: <value> isn't a threshold
      When <value> is given as the threshold
      Then --fail-under and failUnder both refuse it

      Examples:
        | value      |
        | -1         |
        | 100.1      |
        | 33.3333333 |
        | 1e2        |
        | 0x50       |
        | 80%        |
        | .5         |
        | 5.         |
