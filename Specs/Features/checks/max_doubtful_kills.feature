Feature: Failing a run whose kills are in doubt

  With --max-doubtful-kills, or maxDoubtfulKills in muter.conf.yml, a run fails when more than that many of its kills are
  doubtful: it exits with status 2. A kill is doubtful when the run's own evidence doesn't show that a test caught the
  mutant. It still counts as killed in the score.

  The verdict comes after those of the other checks, with each doubtful kill under it. The Markdown report lists them in a
  table, and summary.json holds them too. It needs no baseline file.

  The results here are a run's own. The report command takes --max-doubtful-kills too, for a results file or several
  shards', as Docs/ci-checks.md says.

  Rule: A kill is doubtful when only suspect tests failed for it

    A suspect test may fail whatever the mutant. One that failed in a control run, which has no mutant on, is suspect.

    Scenario Outline: A mutant that <tests> failed for is <doubt>
      Given mutants with these results:
        | outcome                      | failed tests |
        | mutant killed (test failure) | <tests>      |
      And flaky() failed in a control run
      And slow() failed in a control run
      And --max-doubtful-kills is 0
      When the run finishes
      Then the verdict on doubtful kills is "<verdict>"
      And the run exits with status <status>

      Examples:
        | tests           | doubt        | verdict                                                                                                   | status |
        | flaky()         | doubtful     | ❌ 1 doubtful kill, more than the 0 allowed: 1 kill only suspect tests made, which no rerun alone settled. | 2      |
        | flaky(), slow() | doubtful     | ❌ 1 doubtful kill, more than the 0 allowed: 1 kill only suspect tests made, which no rerun alone settled. | 2      |
        | sum()           | not doubtful | ✅ No doubtful kills.                                                                                      | 0      |
        | flaky(), sum()  | not doubtful | ✅ No doubtful kills.                                                                                      | 0      |

    # As when its log names none: the test may have been any.
    Scenario: A kill that names no failed test isn't doubtful
      Given mutants with these results:
        | outcome                      | failed tests |
        | mutant killed (test failure) |              |
      And flaky() failed in a control run
      And --max-doubtful-kills is 0
      When the run finishes
      Then the verdict on doubtful kills is "✅ No doubtful kills."

    Scenario: A crash kills a mutant whichever tests failed, so it isn't doubtful
      Given mutants with these results:
        | outcome                       | line | failed tests |
        | mutant killed (runtime error) | 1    | flaky()      |
        | mutant killed (test failure)  | 2    | flaky()      |
      And flaky() failed in a control run
      And --max-doubtful-kills is 0
      When the run finishes
      Then the doubtful kills are:
        | file               | line | why                          |
        | Sources/File.swift | 2    | only suspect tests killed it |

    # It must also be 15% of the files with a kill. Both numbers can be changed: Docs/results-and-logs.md says how.
    Scenario Outline: A test that failed for mutants in <files> files is <suspect>
      Given <files> files each have a mutant that only broad() failed for
      And --max-doubtful-kills is 0
      When the run finishes
      Then the verdict on doubtful kills is "<verdict>"

      Examples:
        | files | suspect     | verdict                                                                                                       |
        | 9     | not suspect | ✅ No doubtful kills.                                                                                          |
        | 10    | suspect     | ❌ 10 doubtful kills, more than the 0 allowed: 10 kills only suspect tests made, which no rerun alone settled. |

    # A run tests such kills again once every mutant is tested, if its tests pass alone with no mutant on, and up to 100
    # of them by default. One whose rerun timed out or didn't build stays in doubt.
    Scenario: A kill that failed again when tested alone is settled
      Given mutants with these results:
        | outcome                      | line | failed tests | tested again alone |
        | mutant killed (test failure) | 1    | flaky()      | yes                |
        | mutant killed (test failure) | 2    | flaky()      | no                 |
      And flaky() failed in a control run
      And --max-doubtful-kills is 0
      When the run finishes
      Then the doubtful kills are:
        | file               | line | why                          |
        | Sources/File.swift | 2    | only suspect tests killed it |

    # A test that failed in a control run stays suspect, however often it fails again alone.
    Scenario Outline: A test that failed again alone for <alone> mutants, and always did, is <suspect>
      Given 10 files each have a mutant that only broad() failed for
      And mutants with these results:
        | outcome                      | failed tests | tested again alone | mutants |
        | mutant killed (test failure) | broad()      | yes                | <alone> |
      And --max-doubtful-kills is 0
      When the run finishes
      Then the verdict on doubtful kills is "<verdict>"

      Examples:
        | alone | suspect           | verdict                                                                                                       |
        | 2     | still suspect     | ❌ 10 doubtful kills, more than the 0 allowed: 10 kills only suspect tests made, which no rerun alone settled. |
        | 3     | no longer suspect | ✅ No doubtful kills.                                                                                          |

  Rule: A kill is doubtful when the mutant's code never ran

    # A flaky test or a crash at launch may have failed the run. SwiftMutator has tested such a kill again by itself,
    # except with --mutant, which tests nothing again.
    Scenario Outline: <outcome>, and its code ran: <ran>
      Given mutants with these results:
        | outcome   | code ran |
        | <outcome> | <ran>    |
      And --max-doubtful-kills is 0
      When the run finishes
      Then the verdict on doubtful kills is "<verdict>"

      Examples: Kills
        | outcome                       | ran       | verdict                                                                  |
        | mutant killed (test failure)  | no        | ❌ 1 doubtful kill, more than the 0 allowed: 1 kill whose code never ran. |
        | mutant killed (runtime error) | no        | ❌ 1 doubtful kill, more than the 0 allowed: 1 kill whose code never ran. |
        | mutant killed (test failure)  | yes       | ✅ No doubtful kills.                                                     |
        | mutant killed (test failure)  | not known | ✅ No doubtful kills.                                                     |

      Examples: Mutants that nothing killed
        | outcome     | ran | verdict              |
        | time out    | no  | ✅ No doubtful kills. |
        | not covered | no  | ✅ No doubtful kills. |

  Rule: The limit is on how many kills are doubtful, for either reason

    Scenario Outline: With 2 doubtful kills, --max-doubtful-kills <limit> <result>
      Given mutants with these results:
        | outcome                      | code ran | mutants |
        | mutant killed (test failure) | no       | 2       |
        | mutant killed (test failure) | yes      | 5       |
      And --max-doubtful-kills is <limit>
      When the run finishes
      Then the verdict on doubtful kills is "<verdict>"
      And the run exits with status <status>

      Examples:
        | limit | result | verdict                                                                    | status |
        | 1     | fails  | ❌ 2 doubtful kills, more than the 1 allowed: 2 kills whose code never ran. | 2      |
        | 2     | passes | ✅ 2 doubtful kills, within the 2 allowed: 2 kills whose code never ran.    | 0      |
        | 3     | passes | ✅ 2 doubtful kills, within the 3 allowed: 2 kills whose code never ran.    | 0      |

    Scenario: A kill that is doubtful for both reasons counts once
      Given mutants with these results:
        | outcome                      | line | failed tests | code ran |
        | mutant killed (test failure) | 1    | flaky()      | no       |
        | mutant killed (test failure) | 2    | flaky()      | yes      |
        | mutant killed (test failure) | 3    | sum()        | no       |
      And flaky() failed in a control run
      And --max-doubtful-kills is 3
      When the run finishes
      Then the verdict on doubtful kills is "✅ 3 doubtful kills, within the 3 allowed: 2 kills only suspect tests made, which no rerun alone settled, and 2 kills whose code never ran. 1 of them is both."
      And the doubtful kills are:
        | file               | line | why                                                  |
        | Sources/File.swift | 1    | only suspect tests killed it, and its code never ran |
        | Sources/File.swift | 2    | only suspect tests killed it                         |
        | Sources/File.swift | 3    | its code never ran                                   |

    Scenario: Doubtful kills still count in the score
      Given mutants with these results:
        | outcome                      | code ran |
        | mutant killed (test failure) | no       |
      And --fail-under is 100
      And --max-doubtful-kills is 0
      When the run finishes
      Then the mutation score is "100%"
      And the verdict is "✅ Mutation score 100.0% meets the required 100%."
      And the verdict on doubtful kills is "❌ 1 doubtful kill, more than the 0 allowed: 1 kill whose code never ran."
      And the run exits with status 2

    Scenario: The verdict comes after those against a baseline file
      Given mutants with these results:
        | outcome                      | code ran |
        | mutant killed (test failure) | no       |
      And the baseline file records 1 of 1 mutants killed
      And --max-score-drop is 2
      And --max-doubtful-kills is 0
      When the run finishes
      Then the verdict on the score drop is "✅ Mutation score 100.0% is the same as the baseline file muter.baseline.yml's."
      And the verdict on doubtful kills is "❌ 1 doubtful kill, more than the 0 allowed: 1 kill whose code never ran."

  Rule: The run names the doubtful kills, whether it passes or fails

    Scenario: A run that prints only some names every one in its reports
      Given 21 files each have a mutant that only broad() failed for
      And --max-doubtful-kills is 30
      When the run finishes
      Then the verdict on doubtful kills is "✅ 21 doubtful kills, within the 30 allowed: 21 kills only suspect tests made, which no rerun alone settled."
      And the run prints only the first 20 doubtful kills, and how many more

    Scenario: summary.json holds the limit, the verdict, and each doubtful kill
      Given mutants with these results:
        | outcome                      | line | failed tests | code ran |
        | mutant killed (test failure) | 1    | flaky()      | no       |
        | mutant killed (test failure) | 2    | flaky()      | yes      |
        | mutant killed (test failure) | 3    | sum()        | yes      |
      And flaky() failed in a control run
      And --max-doubtful-kills is 1
      When the run finishes
      Then summary.json's doubtfulKills is:
        | key              | value                                                                                                           |
        | maxDoubtfulKills | 1                                                                                                               |
        | passed           | false                                                                                                           |
        | count            | 2                                                                                                               |
        | suspectOnly      | 2                                                                                                               |
        | codeNeverRan     | 1                                                                                                               |
        | mutants          | ["Sources/File.swift:1:1 RelationalOperatorReplacement","Sources/File.swift:2:2 RelationalOperatorReplacement"] |

  Rule: Whatever a run tested is checked, if it finishes

    Scenario Outline: With <option>, the kills it made are checked
      Given mutants with these results:
        | outcome                      | code ran |
        | mutant killed (test failure) | no       |
      And the run was given <option>
      And --max-doubtful-kills is 0
      When the run finishes
      Then the verdict on doubtful kills is "❌ 1 doubtful kill, more than the 0 allowed: 1 kill whose code never ran."
      And the run exits with status 2

      Examples:
        | option            |
        | --mutant          |
        | --shard           |
        | --sample          |
        | --since           |
        | --files-to-mutate |

    # It exits for what stopped it, whatever its kills.
    Scenario: A run that is stopped before it finishes gives no verdict
      Given mutants with these results:
        | outcome                      | code ran |
        | mutant killed (test failure) | no       |
      And --max-doubtful-kills is 0
      When the run is stopped before it finishes
      Then there is no verdict on doubtful kills
      And summary.json's doubtfulKills is:
        | key              | value      |
        | maxDoubtfulKills | 0          |
        | notChecked       | endedEarly |
        | count            | 0          |
        | suspectOnly      | 0          |
        | codeNeverRan     | 0          |
        | mutants          | []         |

  Rule: The limit is a whole number, 0 or more

    Scenario: --max-doubtful-kills replaces maxDoubtfulKills
      Given mutants with these results:
        | outcome                      | code ran |
        | mutant killed (test failure) | no       |
      And maxDoubtfulKills in muter.conf.yml is 0
      And --max-doubtful-kills is 1
      When the run finishes
      Then the verdict on doubtful kills is "✅ 1 doubtful kill, within the 1 allowed: 1 kill whose code never ran."

    Scenario: maxDoubtfulKills is checked without the flag
      Given mutants with these results:
        | outcome                      | code ran |
        | mutant killed (test failure) | no       |
      And maxDoubtfulKills in muter.conf.yml is 0
      When the run finishes
      Then the verdict on doubtful kills is "❌ 1 doubtful kill, more than the 0 allowed: 1 kill whose code never ran."
      And the run exits with status 2

    # The run still warns of such a kill.
    Scenario: Without a limit, the kills aren't checked
      Given mutants with these results:
        | outcome                      | code ran |
        | mutant killed (test failure) | no       |
      When the run finishes
      Then there is no verdict on doubtful kills
      And the run exits with status 0

    Scenario Outline: <value> is a limit
      When <value> is given as the limit on doubtful kills
      Then --max-doubtful-kills and maxDoubtfulKills both take it

      Examples:
        | value |
        | 0     |
        | 3     |
        | 1000  |

    # The flag's error is a usage error, with exit status 64, and the key's a configuration error.
    Scenario Outline: <value> isn't a limit
      When <value> is given as the limit on doubtful kills
      Then --max-doubtful-kills and maxDoubtfulKills both refuse it

      Examples:
        | value |
        | -1    |
        | 0.5   |
        | 1e3   |
        | 3%    |
        | three |
