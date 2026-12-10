# Exit status and CI checks

## Exit status

`run`, `mutate-without-running` and `run-without-mutating` exit with:

- **0** when the run finished, and met `--fail-under` or `failUnder` (see
  [Failing on a low score](../README.md#failing-on-a-low-score)), the baseline file's limit on new survivors
  (see [Failing on new survivors](../README.md#failing-on-new-survivors)), `--max-score-drop` or `maxScoreDrop`
  (see [Failing on a score drop](../README.md#failing-on-a-score-drop)) and `--max-doubtful-kills` or
  `maxDoubtfulKills` (see [Failing on doubtful kills](../README.md#failing-on-doubtful-kills)), and when there
  is nothing to mutate, as for a `--since` change with no Swift file, or a `--shard` that holds no
  mutant.
- **2** when the run finished with its headline score below `--fail-under` or `failUnder`, or with
  every mutant a build error, whatever the threshold, or with more new survivors against the
  baseline file, `--baseline`'s or `baseline`'s, than `--max-new-survivors` or `maxNewSurvivors`
  allows, or with its score more than `--max-score-drop` or `maxScoreDrop` points below that file's,
  or with more doubtful kills than `--max-doubtful-kills` or `maxDoubtfulKills` allows. Every failed
  check exits with 2. Every report, the results file and `summary.json` were written first, but for
  a baseline run whose chosen code holds only mutants of code no test ran, which compares them as
  discovery ends and writes none (see [Failing on new survivors](../README.md#failing-on-new-survivors)).
- **3** when the baseline run, with no mutant on, failed in the project's copy, or in a parallel
  worker's clone of it when `mutationTestWorkers` or `--workers` asked for those workers, for any
  reason but [mutants that don't compile](../README.md#mutants-that-dont-compile) outside a test plan, or an
  xcodebuild project didn't build for testing, or one of these ran past `buildTimeout` (see
  [Time limits before the first mutant](../README.md#time-limits-before-the-first-mutant)). Nothing was
  tested. The message lists the tests the baseline failed, up to 20, before its log. A clone that
  fails, or runs past its limit, with the default count of workers makes the run test one mutant at
  a time instead.
- **4** when an error stopped mutation testing partway, such as 5 build errors in a row, or a
  simulator that went away. The results so far are kept, and the run can be resumed.
- **5** when a `--resume` or `--reuse` is refused, as the results might not hold for this run
  (see [When a resume is refused](../README.md#when-a-resume-is-refused)). Nothing was tested. The message says
  what would let it through, such as a flag; a new run without `--resume` or `--reuse` isn't
  refused for these reasons.
- **6** when another SwiftMutator run holds a lock this one needs: on the project's copy, or on the
  results file that `--resume` names. The same command goes ahead once that run has ended.
- **7** when `run-without-mutating` refuses a test plan that might not describe the project, or
  can't be tested as it is: one in a newer format, run in another folder than its project's that
  has a configuration, one whose mutated files changed in the project since it was made, or whose
  copy of the project isn't there (see [The test plan](test-plan.md#when-a-plan-is-refused)).
  Nothing was tested. `mutate-without-running` exits with 7 too when it won't make the plan again
  over a copy fixed by hand (see [Making the plan again](test-plan.md#making-the-plan-again)). The message says what would let it through, such as `--plan-ignoring`. A
  folder without `muter.conf.yml`, and no `--configuration`, stops on that first, with 255.
- **8** when the baseline file, `--baseline`'s or `baseline`'s, is refused: there is none at the
  path, it can't be read, it holds a key SwiftMutator doesn't know or is of a newer format, or it
  records a run of another scope, such as other operators or another configuration (see
  [Failing on new survivors](../README.md#failing-on-new-survivors)). Nothing was tested. The message lists
  every reason.
- **64** for a usage error, such as `--workers 0`. `run-without-mutating` without a test plan's
  path exits with 1.
- **255** for any other error, such as a missing configuration or one that doesn't parse, a
  `--mutant` that names no mutant, or a `--since` that git can't answer. Earlier SwiftMutators
  exited with 255, not 3, for an xcodebuild project that didn't build for testing.
- **128 plus the signal** when a signal stopped the run: 130 for SIGINT, 143 for SIGTERM and 129 for
  SIGHUP (see [Stopping a run](../README.md#stopping-a-run)).

Earlier SwiftMutators exited with 255 for a refused resume or reuse, for a run refused by
another's lock, for a failed baseline and for an abort, so a script that checked for 255 there
needs to check for 5, 6, 3 and 4 instead
([#96](https://github.com/Joseph-Cursio/SwiftMutator/issues/96)). `report` has statuses of its own
(see [Results file](../README.md#results-file) and [Exit status](results-file.md#exit-status)).
