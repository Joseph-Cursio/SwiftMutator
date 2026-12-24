Feature: Failing a run whose score fell too far

  With --baseline and --max-score-drop, or maxScoreDrop in muter.conf.yml, a run fails when its mutation score is more
  than that many points below the score its baseline file records: it exits with status 2. An earlier run, or the
  report command, wrote the file, with --write-baseline.

  The verdict comes after the one on new survivors, which --baseline asks for too, and the Markdown report and
  summary.json hold both. Here any number of survivors may be new, as with a high --max-new-survivors, so only the
  score decides how the run exits.

  A run gives the file's whole path in its verdict. Here it is given from the project's folder, to keep the lines short.

  The results here are a run's own. The report command takes --max-score-drop too, for a results file or several
  shards', as Docs/ci-checks.md says.

  Rule: The exact scores are compared, not the whole percents the reports show

    Scenario Outline: From <before> of <of> killed to <killed> of <scored>, --max-score-drop <limit> <result>
      Given mutants with these results:
        | outcome                      | mutants    |
        | mutant killed (test failure) | <killed>   |
        | mutant survived              | <survived> |
      And the baseline file records <before> of <of> mutants killed
      And --max-score-drop is <limit>
      When the run finishes
      Then the mutation score is "<shown>"
      And the run exits with status <status>

      Examples: A drop equal to the limit passes, and so does any rise
        | before | of   | killed | survived | scored | shown | limit | result | status |
        | 82     | 100  | 80     | 20       | 100    | 80%   | 2     | passes | 0      |
        | 82     | 100  | 80     | 20       | 100    | 80%   | 1.9   | fails  | 2      |
        | 581    | 1000 | 580    | 420      | 1000   | 58%   | 0.1   | passes | 0      |
        | 80     | 100  | 90     | 10       | 100    | 90%   | 0     | passes | 0      |

      Examples: The part of a percent that the reports drop still counts
        | before | of   | killed | survived | scored | shown | limit | result | status |
        | 799    | 1000 | 790    | 210      | 1000   | 79%   | 0.5   | fails  | 2      |
        | 800    | 1000 | 799    | 201      | 1000   | 79%   | 0.5   | passes | 0      |

      Examples: The scores are compared, not how many mutants were killed
        | before | of | killed | survived | scored | shown | limit | result | status |
        | 3      | 4  | 5      | 2        | 7      | 71%   | 3     | fails  | 2      |
        | 3      | 4  | 5      | 2        | 7      | 71%   | 4     | passes | 0      |

  Rule: The verdict says how far the score fell or rose

    Scenario Outline: A score that <change>
      Given mutants with these results:
        | outcome                      | mutants    |
        | mutant killed (test failure) | <killed>   |
        | mutant survived              | <survived> |
      And the baseline file records 826 of 1000 mutants killed
      And --max-score-drop is 2
      When the run finishes
      Then the verdict on the score drop is "<verdict>"

      Examples:
        | change                    | killed | survived | verdict                                                                                                           |
        | fell no more than allowed | 812    | 188      | ✅ Mutation score 81.2% is 1.4 points below the baseline file muter.baseline.yml's 82.6%, within the 2 allowed.    |
        | fell by more than allowed | 799    | 201      | ❌ Mutation score 79.9% is 2.7 points below the baseline file muter.baseline.yml's 82.6%, more than the 2 allowed. |
        | rose                      | 840    | 160      | ✅ Mutation score 84.0% is 1.4 points above the baseline file muter.baseline.yml's 82.6%.                          |
        | stayed the same           | 826    | 174      | ✅ Mutation score 82.6% is the same as the baseline file muter.baseline.yml's.                                     |

    # Each score drops the decimals it doesn't show, and the points are the difference of the two shown, so the line
    # adds up: the exact drop here is 8.33… points. The verdict is still on the exact scores.
    Scenario: The scores and the points have as many decimals as the limit, and at least one
      Given mutants with these results:
        | outcome                      | mutants |
        | mutant killed (test failure) | 2       |
        | mutant survived              | 1       |
      And the baseline file records 3 of 4 mutants killed
      And --max-score-drop is 0.25
      When the run finishes
      Then the verdict on the score drop is "❌ Mutation score 66.66% is 8.34 points below the baseline file muter.baseline.yml's 75.00%, more than the 0.25 allowed."

    # With one decimal, the line would say 2.0 points, which isn't more than the 2 allowed.
    Scenario: A drop past the limit has as many decimals as it takes to show that it is
      Given mutants with these results:
        | outcome                      | mutants |
        | mutant killed (test failure) | 4       |
        | mutant survived              | 1       |
      And the baseline file records 8209 of 10000 mutants killed
      And --max-score-drop is 2
      When the run finishes
      Then the verdict on the score drop is "❌ Mutation score 80.00% is 2.09 points below the baseline file muter.baseline.yml's 82.09%, more than the 2 allowed."

    # The scores are 66.6% and 66.66…%.
    Scenario: Scores that differ, but show the same, are less than the last decimal apart
      Given mutants with these results:
        | outcome                      | mutants |
        | mutant killed (test failure) | 333     |
        | mutant survived              | 167     |
      And the baseline file records 2 of 3 mutants killed
      And --max-score-drop is 2
      When the run finishes
      Then the verdict on the score drop is "✅ Mutation score 66.6% is less than 0.1 points below the baseline file muter.baseline.yml's 66.6%, within the 2 allowed."

    # The drop is worked out from the counts: 90 less 89.9, each as a computer holds it, isn't quite 0.1.
    Scenario: summary.json holds the limit, the verdict, both exact scores and the exact drop
      Given mutants with these results:
        | outcome                      | mutants |
        | mutant killed (test failure) | 899     |
        | mutant survived              | 101     |
      And the baseline file records 9 of 10 mutants killed
      And --max-score-drop is 0.05
      When the run finishes
      Then summary.json's scoreDrop is:
        | key           | value              |
        | baseline      | muter.baseline.yml |
        | maxScoreDrop  | 0.05               |
        | passed        | false              |
        | baselineScore | 90                 |
        | score         | 89.9               |
        | drop          | 0.1                |

  Rule: The score compared is the one --fail-under checks

    Scenario: A mutant that is a build error by itself isn't scored
      Given mutants with these results:
        | outcome                      | mutants |
        | mutant killed (test failure) | 1       |
        | mutant survived              | 1       |
        | build error                  | 3       |
      And the baseline file records 1 of 2 mutants killed
      And --max-score-drop is 0
      When the run finishes
      Then the verdict on the score drop is "✅ Mutation score 50.0% is the same as the baseline file muter.baseline.yml's."

    # When the compiler's error could be any of several mutants', all of them are taken out of the build together.
    Scenario: Mutants taken out of the build with others count as not killed, though the reports don't score them
      Given mutants with these results:
        | outcome                      | mutants |
        | mutant killed (test failure) | 2       |
      And 6 more mutants were taken out of the build with others
      And the baseline file records 4 of 5 mutants killed
      And --max-score-drop is 2
      When the run finishes
      Then the mutation score is "100%"
      And the verdict on the score drop is "❌ Mutation score 25.0% is 55.0 points below the baseline file muter.baseline.yml's 80.0%, more than the 2 allowed."
      And the run exits with status 2

    Scenario: Each is a check of its own, so a score that meets --fail-under can still have fallen too far
      Given mutants with these results:
        | outcome                      | mutants |
        | mutant killed (test failure) | 3       |
        | mutant survived              | 1       |
      And --fail-under is 70
      And the baseline file records 9 of 10 mutants killed
      And --max-score-drop is 2
      When the run finishes
      Then the verdict is "✅ Mutation score 75.0% meets the required 70%."
      And the verdict on the score drop is "❌ Mutation score 75.0% is 15.0 points below the baseline file muter.baseline.yml's 90.0%, more than the 2 allowed."
      And the run exits with status 2

  Rule: Only a whole run's score is compared, as a baseline file holds a whole run's

    # The one mutant survived, so its score is 0%, 80 points below the file's.
    Scenario Outline: With <option>, the score isn't compared, and the run passes
      Given mutants with these results:
        | outcome         |
        | mutant survived |
      And the run was given <option>
      And the baseline file records 4 of 5 mutants killed
      And --max-score-drop is 2
      When the run finishes
      Then the verdict on the score drop is "⚠️ The score isn't compared with the baseline file muter.baseline.yml's: <reason>"
      And the run exits with status 0

      Examples:
        | option            | reason                                                                                                                                                                      |
        | --mutant          | one mutant's score (--mutant) isn't the project's.                                                                                                                          |
        | --shard           | a shard's score isn't the whole run's. Compare the merged report instead: swift-mutator report --baseline muter.baseline.yml --max-score-drop 2 <each shard's results file> |
        | --sample          | a sample's score (--sample) isn't the whole project's.                                                                                                                      |
        | --since           | the score of the code --since chose isn't the whole project's.                                                                                                              |
        | --files-to-mutate | the score of the files --files-to-mutate chose isn't the whole project's.                                                                                                   |

    # As with --shard 1/1.
    Scenario: A shard's score is compared when no other holds a mutant, as it is the whole run's
      Given mutants with these results:
        | outcome         |
        | mutant survived |
      And the run was given --shard
      And no other shard holds a mutant
      And the baseline file records 4 of 5 mutants killed
      And --max-score-drop is 2
      When the run finishes
      Then the verdict on the score drop is "❌ Mutation score 0.0% is 80.0 points below the baseline file muter.baseline.yml's 80.0%, more than the 2 allowed."
      And the run exits with status 2

    # As when --sample is given more mutants than the project has.
    Scenario: A sample's score is compared when it holds every mutant, as it is the whole run's
      Given mutants with these results:
        | outcome         |
        | mutant survived |
      And the run was given --sample
      And the sample holds every mutant
      And the baseline file records 4 of 5 mutants killed
      And --max-score-drop is 2
      When the run finishes
      Then the verdict on the score drop is "❌ Mutation score 0.0% is 80.0 points below the baseline file muter.baseline.yml's 80.0%, more than the 2 allowed."
      And the run exits with status 2

    # A person copies the command, and the shell splits a path with a space in two. #504
    @wip
    Scenario: The command a shard suggests quotes the baseline file's path
      Given mutants with these results:
        | outcome         |
        | mutant survived |
      And the run was given --shard
      And the baseline file is "ci files/muter.baseline.yml"
      And the baseline file records 4 of 5 mutants killed
      And --max-score-drop is 2
      When the run finishes
      Then the verdict on the score drop is "⚠️ The score isn't compared with the baseline file ci files/muter.baseline.yml's: a shard's score isn't the whole run's. Compare the merged report instead: swift-mutator report --baseline 'ci files/muter.baseline.yml' --max-score-drop 2 <each shard's results file>"

    # With --fail-under, such a run fails instead.
    Scenario: A run whose every mutant was a build error has no score to compare, and passes
      Given mutants with these results:
        | outcome     | mutants |
        | build error | 1       |
      And 2 more mutants were taken out of the build with others
      And the baseline file records 4 of 5 mutants killed
      And --max-score-drop is 2
      When the run finishes
      Then the verdict on the score drop is "⚠️ The score isn't compared with the baseline file muter.baseline.yml's: no mutant was scored."
      And the run exits with status 0

    # It exits for what stopped it, whatever its score.
    Scenario: A run that is stopped before it finishes gives no verdict
      Given mutants with these results:
        | outcome         |
        | mutant survived |
      And the baseline file records 4 of 5 mutants killed
      And --max-score-drop is 2
      When the run is stopped before it finishes
      Then there is no verdict on the score drop
      And summary.json's scoreDrop is:
        | key          | value              |
        | baseline     | muter.baseline.yml |
        | maxScoreDrop | 2                  |
        | notChecked   | endedEarly         |

  Rule: The limit is a number of points from 0 to 100, in plain digits with up to 6 decimals

    Scenario: --max-score-drop replaces maxScoreDrop
      Given mutants with these results:
        | outcome                      |
        | mutant killed (test failure) |
        | mutant survived              |
      And the baseline file records 3 of 4 mutants killed
      And maxScoreDrop in muter.conf.yml is 2
      And --max-score-drop is 30
      When the run finishes
      Then the verdict on the score drop is "✅ Mutation score 50.0% is 25.0 points below the baseline file muter.baseline.yml's 75.0%, within the 30 allowed."

    Scenario: maxScoreDrop is checked without the flag
      Given mutants with these results:
        | outcome                      |
        | mutant killed (test failure) |
        | mutant survived              |
      And the baseline file records 3 of 4 mutants killed
      And maxScoreDrop in muter.conf.yml is 2
      When the run finishes
      Then the verdict on the score drop is "❌ Mutation score 50.0% is 25.0 points below the baseline file muter.baseline.yml's 75.0%, more than the 2 allowed."
      And the run exits with status 2

    Scenario: Without a limit, only the survivors are compared with the baseline file
      Given mutants with these results:
        | outcome         |
        | mutant survived |
      And the baseline file records 4 of 5 mutants killed
      When the run finishes
      Then there is no verdict on the score drop
      And the run exits with status 0

    # The run stops before any mutant is tested, with a configuration error, exit status 255.
    Scenario: A limit without a baseline file is refused
      When 2 is given as the limit on the score drop
      Then --max-score-drop and maxScoreDrop both need a baseline file

    Scenario Outline: <value> is a limit
      When <value> is given as the limit on the score drop
      Then --max-score-drop and maxScoreDrop both take it

      Examples:
        | value    |
        | 0        |
        | 100      |
        | 0.5      |
        | 0.000001 |

    # The flag's error is a usage error, with exit status 64, and the key's a configuration error.
    Scenario Outline: <value> isn't a limit
      When <value> is given as the limit on the score drop
      Then --max-score-drop and maxScoreDrop both refuse it

      Examples:
        | value      |
        | -1         |
        | 100.1      |
        | 33.3333333 |
        | 1e1        |
        | 0x2        |
        | 2%         |
        | .5         |
        | 5.         |
