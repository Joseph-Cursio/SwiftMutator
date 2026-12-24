# Exit status and CI checks

## Exit status

`run`, `mutate-without-running` and `run-without-mutating` exit with:

- **0** when the run finished, and met `--fail-under` or `failUnder` (see
  [Failing on a low score](#failing-on-a-low-score)), the baseline file's limit on new survivors
  (see [Failing on new survivors](#failing-on-new-survivors)), `--max-score-drop` or `maxScoreDrop`
  (see [Failing on a score drop](#failing-on-a-score-drop)) and `--max-doubtful-kills` or
  `maxDoubtfulKills` (see [Failing on doubtful kills](#failing-on-doubtful-kills)), and when a
  `--since` change or a `--shard` holds nothing to mutate. Any other run that finds nothing to mutate
  exits with 255.
- **2** when the run finished with its score below `--fail-under` or `failUnder` (see
  [Failing on a low score](#failing-on-a-low-score) for which score), or, with a threshold, with
  every mutant a build error, or with more new survivors against the baseline file, `--baseline`'s or
  `baseline`'s, than `--max-new-survivors` or `maxNewSurvivors`
  allows, or with its score more than `--max-score-drop` or `maxScoreDrop` points below that file's,
  or with more doubtful kills than `--max-doubtful-kills` or `maxDoubtfulKills` allows. Every failed
  check exits with 2. Every report, the results file and `summary.json` were written first, but for
  a baseline run whose chosen code holds only mutants of code no test ran, which compares them as
  discovery ends and writes none (see [Failing on new survivors](#failing-on-new-survivors)).
- **3** when the baseline run, with no mutant on, failed in the project's copy, or in a parallel
  worker's clone of it when `mutationTestWorkers` or `--workers` asked for those workers, for any
  reason but [mutants that don't compile](what-gets-mutated.md#mutants-that-dont-compile) outside a test plan, or an
  xcodebuild project didn't build for testing, or one of these ran past `buildTimeout` (see
  [Time limits before the first mutant](running.md#time-limits-before-the-first-mutant)). Nothing was
  tested. The message lists the tests the baseline failed, up to 20, before its log. A clone that
  fails, or runs past its limit, with the default count of workers makes the run test one mutant at
  a time instead.
- **4** when an error stopped mutation testing partway, such as 5 build errors in a row, 5
  `swift test` runs that [switched on no mutant](running.md#whether-a-mutants-code-ran), or a
  simulator that went away. The results so far are kept, and the run can be resumed,
  which tests again the mutants of a run that switched on none.
- **5** when a `--resume` or `--reuse` is refused, as the results might not hold for this run
  (see [When a resume is refused](partial-runs.md#when-a-resume-is-refused)). Nothing was tested. The message says
  what would let it through, such as a flag; a new run without `--resume` or `--reuse` isn't
  refused for these reasons.
- **6** when another SwiftMutator run holds a lock this one needs: on the project's copy, or on the
  results file that `--resume` names. The same command goes ahead once that run has ended.
- **7** when `run-without-mutating` refuses a test plan that might not describe the project, or
  can't be tested as it is: one in a newer format, run in another folder than its project's that
  has a configuration, one whose mutated files changed in the project since it was made, or whose
  copy of the project isn't there, is an older SwiftMutator's or has lost a mutant's switch
  (see [The test plan](test-plan.md#when-a-plan-is-refused)).
  Nothing was tested. `mutate-without-running` exits with 7 too when it won't make the plan again
  over a copy fixed by hand (see [Making the plan again](test-plan.md#making-the-plan-again)). The message says what would let it through, such as `--plan-ignoring`. A
  folder without `muter.conf.yml`, and no `--configuration`, stops on that first, with 255.
- **8** when the baseline file, `--baseline`'s or `baseline`'s, is refused: there is none at the
  path, it can't be read, it holds a key SwiftMutator doesn't know or is of a newer format, or it
  records a run of another scope, such as other operators or another configuration (see
  [Failing on new survivors](#failing-on-new-survivors)). Nothing was tested. The message lists
  every reason.
- **64** for a usage error, such as `--workers 0`. `run-without-mutating` without a test plan's
  path exits with 1.
- **255** for any other error, such as a missing configuration or one that doesn't parse, a
  `--mutant` that names no mutant, a project or a `--files-to-mutate` list with nothing to mutate, or
  a `--since` that git can't answer. Earlier SwiftMutators
  exited with 255, not 3, for an xcodebuild project that didn't build for testing.
- **128 plus the signal** when a signal stopped the run: 130 for SIGINT, 143 for SIGTERM and 129 for
  SIGHUP (see [Stopping a run](running.md#stopping-a-run)).

Earlier SwiftMutators exited with 255 for a refused resume or reuse, for a run refused by
another's lock, for a failed baseline and for an abort, so a script that checked for 255 there
needs to check for 5, 6, 3 and 4 instead
([#96](https://github.com/Joseph-Cursio/SwiftMutator/issues/96)). `report` has statuses of its own
(see [Results file](results-and-logs.md#results-file) and [Exit status](results-file.md#exit-status)).

## Failing on a low score

`--fail-under <percent>`, on `run`, `run-without-mutating` and `report`, or `failUnder` in
`muter.conf.yml`, which `--fail-under` replaces for one run, fails a CI job whose score is too low
without parsing a report. It is a percent from 0 to 100, written in plain digits with up to 6
decimals, such as `80` or `72.5`; anything else, such as `1e2` or `0x50`, is a usage error, 64, or
for the key a configuration error, 255.

- **Which score.** The check starts with the headline score's counts, including kills by suspect
  tests but not one that [no longer failed when tested again alone](results-and-logs.md#kills-tested-again-alone).
  It adds mutants taken out of the build with others to the scored count, but not to the killed
  count. The exact score is compared, killed over scored, never the whole percent the reports
  show, so a change in how the score is shown can't change the verdict, and a score equal to the
  threshold passes: 29 killed of 50 scored is 58%, and passes `--fail-under 58`.
- **When it is checked.** Once the run finishes, after every report, the results file and
  `summary.json` are written. Below the threshold, the run exits with 2. Its verdict comes
  after where each result is, and is its last line but for the verdicts of any other checks:

  ```
  ❌ Mutation score 71.4% is below the required 80%.
  ✅ Mutation score 83.0% meets the required 80%.
  ```

  The score shows as many decimals as the threshold has, at least one, truncated, so it never
  shows on the other side of the threshold.
- **When nothing was scored.** A run whose every mutant was a build error fails the check with
  status 2 if a threshold was set, even if it was 0%. Without a threshold, these build errors
  alone do not make a finished run exit nonzero. A `--since` run whose change has
  nothing to mutate, and a `--shard` that holds no mutant, exit with 0, threshold or not, and say
  nothing of it.
- **Mutants left out of the score.** The score leaves out build errors, so taking mutants that don't
  compile out of a run can raise it, and the verdict's line says how many there were. A mutant taken out
  with others may compile, so taking it out can't help a run pass: the threshold is checked against
  the headline score with such mutants counted as not killed, and the line gives that score.
- **What isn't checked.** A run of one mutant (`--mutant`), whose score isn't the project's, and a
  shard of a `--shard` split, whose score isn't the whole run's, say so in place of the verdict and exit
  with 0, even when every mutant was a build error. A shard is checked if no other holds a mutant, as
  its score is then the whole run's. Otherwise, check the merged report with `report --fail-under` instead (see
  [Splitting a run across machines](partial-runs.md#splitting-a-run-across-machines)). A run that a signal or an
  error stopped exits for that, and says nothing of the threshold. A `--sample` and a `--since`
  run are checked, on the score they report.
- **`report --fail-under`** checks the results file's score, or the merged score of shards' files,
  and says its verdict last, on standard error. It reads no configuration, so the run's own
  `failUnder` isn't checked again. A run that stopped on an error exits as it did, and shards whose
  merged report lacks results exit with 4, without checking. A run that was interrupted, or has no
  end line, is checked on what it tested, and the verdict says how many of its mutants have
  results. With none yet for the mutants it discovered, as when it was stopped just after its
  baseline, it exits with 2: nothing shows the threshold is met.
- **summary.json** records the verdict in `gate` (see [summary.json](reports.md#summaryjson)).

A resume lets the threshold change, as no result depends on it: the change is only said.

## Failing on new survivors

A project with survivors it hasn't killed yet can't fail a pull request on any survivor at all, and
`--fail-under` lets a change add survivors as long as the score stays above the threshold.
`--baseline <file>` fails a run that adds survivors instead
([#120](https://github.com/Joseph-Cursio/SwiftMutator/issues/120)): it compares the run's survivors
with those of a *baseline file*, which `--write-baseline <file>` saves from a whole run, and the
run fails when more of them are new than `--max-new-survivors` allows, 0 unless it says otherwise.
The three flags are on `run`, `run-without-mutating` and `report`. A run also takes the first two
as keys in `muter.conf.yml`, `baseline` and `maxNewSurvivors` (see [Configuration](configuration.md)),
and each flag takes the place of its own key alone: `--max-new-survivors` with a `baseline` key
counts against the key's file. A key's path is relative to the project's folder. `report` reads no
configuration, so it takes the flags alone. `--write-baseline` has no key. A baseline file isn't
the baseline run, the run with no mutant on that exits with 3 when it fails.

**A `baseline` key applies to every run that tests.** `run` and `run-without-mutating` read its file
as they start, as `--baseline` would, a shard, a `--since`, `--sample` or `--files-to-mutate` run
and a `--mutant` run included, and each exits with 8 if the file is missing or can't be read, or,
but for `--mutant`, records another scope. So commit the baseline file in the same change as the
key, or every run exits with 8; the refusal says that the key named the file. The one exception is
the run that writes the key's file: with `--write-baseline` naming that file and no `--baseline`,
a run sets `baseline` and its counts, `maxNewSurvivors` and `maxScoreDrop`, aside, so it can write
the first file, or one of a new scope. Add `--baseline` with the same file for a run that compares
with the file before it replaces it. No other flag turns the key off: a run that shouldn't compare
needs a configuration without it, as one `-c` names. Where only some runs should compare, leave the
keys out and give those runs the flags. `mutate-without-running` tests nothing, and ignores the
keys.

The workflow: a job on the main branch runs with `--write-baseline muter.baseline.yml` and commits
the file, and each pull request's job runs with `--baseline muter.baseline.yml`. The same path can
be given to both flags, as a main-branch job that checks itself and updates the file does: the file
is read as the run starts, and replaced at the end.

```yaml
# On a pull request.
- run: swift-mutator --baseline muter.baseline.yml --report markdown:"$GITHUB_STEP_SUMMARY"

# On the main branch, then commit muter.baseline.yml.
- run: swift-mutator --write-baseline muter.baseline.yml
```

- **What a survivor is.** A mutant the tests didn't kill: one that survived, timed out, or whose
  code no test ran. A timeout and a survivor flip between runs (see
  [Timeouts are run again](configuration.md#timeouts-are-run-again)), and both count against the score, so the file
  counts them as one: a survivor that times out now is still the same survivor. The file records
  how each survived, for reading only.
- **Code no test ran counts.** With coverage on, as by default, a run makes no mutant in code no test
  ran, so a pull request that adds a function no test calls, or a file no test reaches, would add no
  survivor. Here such mutants count as survivors not covered, though no score counts them: those of
  a region no test ran, and those of a file the coverage data names at or below
  `coverageThreshold`, a file of a target the tests build that no test reaches included. Discovery
  keys them as a run with `--skip-coverage` would, so the file records them (`outcome: notCovered`),
  a new one fails the check, and one a test comes to run is fixed if the test kills it, and still
  survives if not. A file of a target no test builds, as an example app's or an unused target's, is
  in no coverage data, so it is left out, as it is from every run with coverage: a pull request that
  adds such a target adds no survivor. The verdict marks them `(coverage left it out)`: with a
  `coverageThreshold` above 0, a file below it is left out whole, lines a test ran included. With
  `--skip-coverage` they are made and tested instead; the file records which (`scope.skipCoverage`),
  and refuses a run that differs.
- **When only such code changed.** A `--since` run whose chosen code holds no mutant to test, but
  mutants of code no test ran, as for a change that adds only a function no test calls, or only a
  file no test reaches, would have nothing to mutate, and pass. With `--baseline` it compares those
  mutants as discovery ends instead, says so, and exits with the check's status, 2 when too many are
  new; so does a whole run, or one of `--files-to-mutate`, with no file to mutate but such files.
  Nothing is tested, so no report, results file, `summary.json` or baseline file is written, and no
  other check can fail: `--max-score-drop` says the score isn't compared, and `--max-doubtful-kills`
  finds none, each in its line after the survivors'. Of a split, the first shard compares them.
- **Test plans.** `mutate-without-running` records the mutants of code no test ran in the plan, and
  `run-without-mutating` compares them, and records them, as a run does. A plan an older
  SwiftMutator made doesn't record them: its run writes no baseline file, and says so, and its
  verdict says new code no test ran isn't seen.
- **How a survivor is matched.** A mutant's key holds its line and column, which any edit above it
  changes, so a survivor is matched by what it changes, as a triage label is (see
  [Triaging survivors](reports.md#triaging-survivors)): its file, operator, the code it replaces and with what,
  and the line it's on, without its indent. One recorded at its own key matches there; otherwise it
  follows its code to a survivor anywhere in its file that changes the same thing on the same line.
  Survivors are counted, not named, so two identical survivors on two identical lines match two
  entries, and a third is new. The file's entries are matched with the run's survivors first, then
  with its kills, which are *fixed*; an entry that matches neither is *not tested*.
- **Its limits.** An edit to a mutant's own line, such as a renamed variable or a reformat, makes it
  a new survivor, and its entry not tested. So does a file that was renamed or moved: nothing maps
  its old path to its new one. When a file changed since the run tested it, or can't be read, as for
  `report` on another machine than the run's, its line isn't known, and a survivor is matched by its
  change alone; the verdict says how many were. A logical or comparison operator that starts a line
  is matched by [the line a label holds for it](reports.md#triaging-survivors). A change that spans
  lines, or that its line holds more than once, has no line either, in any run, so it is always
  matched by its change alone, and isn't counted.
- **When it is checked.** Once the run finishes, after every report and the baseline file
  `--write-baseline` asks for are saved, and `summary.json` is written. Its verdict comes
  after the score's, with each new survivor, up to 20, and before those of any other checks:

  ```
  ✅ No new survivors against the baseline file muter.baseline.yml: 41 still survive, 3 fixed.
  ❌ 2 new survivors against the baseline file muter.baseline.yml, more than the 0 allowed: 41 still survive, 3 fixed.
    Sources/Lint/Rules.swift:42:17 RelationalBoundary: < → <=
    Sources/Lint/Report.swift:88:9 RemoveSideEffects: print(line) → removed line (coverage left it out)
  ```

  A file written by another SwiftMutator version is noted in a line before it: a new or changed
  operator's mutants may show as new survivors.
- **Runs that test only some mutants** are compared on the mutants they tested: a shard, `--since`,
  `--sample` and `--files-to-mutate`. An entry for code the run didn't test is not tested, never
  fixed, and never matches an identical survivor the run did test, which would hide it: the run
  knows the mutants it left out, and matches their entries with them. `report` of the
  results of a sample that left mutants out, a `--changed-lines` run or an unfinished run doesn't
  know them, so it matches an entry only at its own key, and a survivor that moved is new there. A run of one mutant (`--mutant`) says the survivors aren't compared, and a run that a
  signal or an error stopped exits for that, and says nothing of them.
- **The scope must be the same.** A run of other operators, or with or without `--skip-coverage`
  where the file's run differed (its `scope.skipCoverage`), or with another `arguments`, `buildSystem`,
  `coverageThreshold`, `exclude`, `excludeCalls` or `mutationTestTimeout`, after the flags that
  override them, discovers or judges other mutants, so the file is refused as the run starts, with
  status 8, and every difference listed. An `--exclude` adds to `exclude`, so a run with one needs a
  baseline file written with it. An upgrade that adds an operator that runs by default, as
  `ReplaceBooleanValue`, `ReplaceReturnValue` and `ReplaceNilCoalescing` did, changes the operators
  of a run that names none, so a file written before it is refused until a whole run writes a new
  one; to keep the old file meanwhile, leave the new operator out, as with
  `skipOperators: [ReplaceNilCoalescing]` in `muter.conf.yml`. An upgrade
  that changes what an operator's mutants are, as `RelationalOperatorReplacement`'s Kaminski set
  did, isn't refused, as the operators are the same: the file's survivors of the old mutants are
  not tested, and the new mutants' survivors are new, so the check fails. Its mutants are harder
  to kill than the old ones, so the score falls too, and `--max-score-drop`, which compares with
  the file's `score`, can fail as well. The survivors of `NegateConditional` on a condition that is
  one comparison, and of `ReplaceBooleanValue` on a comparison value, under a `!` or not, are not tested either, as
  those operators now leave such code to it. Write a new file with a whole run after such an
  upgrade, or, for the first run only, let it through with `--max-new-survivors` set to its count
  of new survivors and without `--max-score-drop` (and with any `--fail-under` loosened). The note of a file written by another version comes only when the
  version number differs, which a build of `main` may not change.
  `executable` isn't compared: it is an absolute path, which differs between machines. A missing
  file, one that can't be read, an unknown key, a newer format and a `score` no run gives, as more
  killed than scored, are refused the same way.
- **Which results write one.** Only a whole run's: `--write-baseline` with `--mutant`, `--shard`,
  `--sample`, `--since` or `--files-to-mutate` is a usage error, 64. `--max-new-survivors` and
  `--max-score-drop` without `--baseline` are one for `report`; a run with neither `--baseline` nor
  `baseline` refuses them, and `maxNewSurvivors` and `maxScoreDrop`, as a configuration error, 255.
  A run that stops writes none, and says so in a warning, as for a report that
  couldn't be saved; that changes no exit status. So does a run whose every mutant was a build error,
  or one with `--baseline` that found only mutants of code no test ran, as neither tested any; without
  a file to compare with, such a run finds nothing to mutate, and exits with 255. `report --write-baseline` writes one from a results file of a run that
  finished, or from every shard of a split, merged, when the shards discovered the same mutants;
  not from results that don't record the mutants of code no test ran, as an older SwiftMutator's,
  with coverage on, don't, and `report --baseline` of those says new code no test ran isn't seen.
  `--write-baseline`'s path is made absolute against the folder the command was given in, as `-o`'s is.
- **`report --baseline`** compares a results file's survivors, or the merged shards', and says its
  verdict on standard error, after the score's. The scope is the results header's. A run that stopped on an
  error exits as it did, and shards whose merged report lacks results exit with 4, without
  comparing, and without checking the scope; a run of one mutant (`--mutant`) is said not to be
  compared, as a run says it. A run that didn't finish is compared on the results it has, and the
  verdict says how many those are.
- **The file.** YAML, sorted by path, line, column and operator, so its diff in a pull request
  shows only the survivors that came and went. It records the score's counts too, which
  `--max-score-drop` compares (see [Failing on a score drop](#failing-on-a-score-drop)). Name it `muter.baseline.yml` at the project's root: the project's files leave it out,
  as they do `muter.triage.yml`, so committing a new one refuses no `--resume` and tests nothing
  again in a `--reuse`. A baseline file elsewhere in the project is a project file.

  ```yaml
  # Written by swift-mutator --write-baseline. Commit it, and compare runs with it with --baseline.
  formatVersion: 1
  swiftMutator: 0.1.0
  score:
    killed: 812
    scored: 1003
  scope:
    operators:
    - RelationalBoundary
    - …
    skipCoverage: false
    configuration:
      arguments:
      - test
      coverageThreshold: 0
      exclude: []
      excludeCalls: []
  survivors:
  - mutant: Sources/Lint/Rules.swift:42:17 RelationalBoundary
    outcome: survived
    before: <
    after: <=
    line: if count < limit {
  ```
- **summary.json** records the verdict in `newSurvivors`, and the Markdown report shows it, with the
  score's, in a Checks section near its top, with a table of the new survivors.

## Failing on a score drop

`--max-score-drop <points>`, with `--baseline`, fails a run whose score fell more than that many
points below the score the baseline file records, so a pull request can't lower it by killing
fewer of its own mutants while it adds no survivor
([#120](https://github.com/Joseph-Cursio/SwiftMutator/issues/120)). It is a number of points from 0
to 100, written as `--fail-under`'s percent is, with up to 6 decimals; anything else is a usage
error, 64. A run also takes it as the `maxScoreDrop` key, which the flag takes the place of, and
either needs a baseline file, from `--baseline` or the `baseline` key: without one, a run refuses
it as a configuration error, 255, and `report`, which reads no configuration, refuses the flag as a
usage error.

```yaml
# On a pull request.
- run: swift-mutator --baseline muter.baseline.yml --max-score-drop 2 --max-doubtful-kills 0 --report markdown:"$GITHUB_STEP_SUMMARY"
```

- **How much to allow.** Flaky tests alone move a project's score a point or two between runs
  ([#82](https://github.com/Joseph-Cursio/SwiftMutator/issues/82)), so `--max-score-drop 0` fails at
  random. Allow what your project's runs move by.
- **Which scores.** The run's is the one `--fail-under` checks: killed of scored, with any mutant
  taken out of the build with others counted as not killed. The file's is its `score`, the same
  counts of the run that wrote it. Both are compared exactly, from the counts, never as the reports
  show them, so a drop equal to the limit passes, and a rise always passes.
- **When it is checked.** Once the run finishes, with the other checks. Its verdict comes after the
  survivors':

  ```
  ✅ Mutation score 81.2% is 1.4 points below the baseline file muter.baseline.yml's 82.6%, within the 2 allowed.
  ❌ Mutation score 79.9% is 2.7 points below the baseline file muter.baseline.yml's 82.6%, more than the 2 allowed.
  ✅ Mutation score 84.0% is 1.4 points above the baseline file muter.baseline.yml's 82.6%.
  ```

  The line gives the file's whole path, which is left out here.

  Both scores show as many decimals as the limit has, at least one, truncated as `--fail-under`'s
  are, and the drop, or the rise, as the difference of the two shown, so the line adds up; a drop
  within the limit never shows past it. A drop past it that would show within it shows with more
  decimals, until it shows past it: a file at 82.09% and a run at 80% with 2 allowed show
  `80.00% is 2.09 points below … 82.09%`. `summary.json`'s `drop` is exact, so it is above
  `maxScoreDrop` just when the check failed.
- **What isn't checked.** The file holds a whole run's score, so only a whole run's compares with it:
  a run of one mutant (`--mutant`), a shard, a `--sample` that left mutants out, a `--since` run,
  with or without `--changed-lines`, and a `--files-to-mutate` run say in their line that the score
  isn't compared, and pass; so does a run, or a file, that scored no mutant, and a run that ends in discovery with
  only mutants of code no test ran (see
  [When only such code changed](#failing-on-new-survivors)), which tested none. A shard is compared
  if no other holds a mutant, as its score is then the whole run's. Otherwise, check the
  split's merged report with `report --baseline … --max-score-drop` instead. A run that a signal or an
  error stopped exits for that, and says nothing of it. Nor does the check know that an upgrade changed
  what an operator's mutants are, as `RelationalOperatorReplacement`'s Kaminski set did, which can
  lower the score with no change to the tests (see [Failing on new survivors](#failing-on-new-survivors)).
- **`report --max-score-drop`** compares a results file's score, or every shard's merged, and says its
  verdict on standard error. It doesn't compare a run that didn't finish, one that stopped on an
  error, merged shards that lack results or miss a shard, nor shards whose runs didn't discover the
  same mutants, as some may then have no result, and says why; `--write-baseline` writes none of
  those either.
- **summary.json** records the verdict in `scoreDrop` (see [summary.json](reports.md#summaryjson)), and the
  Markdown report's Checks section shows it.

## Failing on doubtful kills

`--max-doubtful-kills <count>` fails a run whose score counts more kills than that whole number that
the run's own evidence doesn't back
([#120](https://github.com/Joseph-Cursio/SwiftMutator/issues/120)). It needs no baseline file, and is
on `run`, `run-without-mutating` and `report`. A run also takes it as the `maxDoubtfulKills` key,
which the flag takes the place of; `report` takes the flag alone. A kill is doubtful when:

- **only suspect tests made it**, and no rerun alone settled it, such as a kill past `suspectKillReruns`, a
  reused one, one whose rerun timed out or failed to build, or any such kill when the tests didn't pass
  alone with no mutant on, or with `--mutant`, as then none is tested again (see
  [Kills tested again alone](results-and-logs.md#kills-tested-again-alone)); or
- **its code never ran**, though its tests failed or it crashed: a flaky test or a crash at launch
  may be to blame (see [Whether a mutant's code ran](running.md#whether-a-mutants-code-ran)).

A kill that is both counts once. The verdict comes last, with each doubtful kill, up to 20:

```
❌ 3 doubtful kills, more than the 0 allowed: 2 kills only suspect tests made, which no rerun alone settled, and 1 kill whose code never ran.
  Sources/Lint/Rules.swift:42:17 RelationalBoundary: < → <= (only suspect tests killed it)
```

- **Small runs rarely find one.** A test is suspect by its reach only once there are at least 10
  files with a kill (`suspectTestMinimumFiles`), and a control run comes every 100 mutants
  (`controlRunEvery`), so a `--since` run, a small project or a sample seldom has a suspect-only
  kill; a kill whose code never ran is found in any run.
- **Which runs are checked.** Every run that tested mutants, those that tested only some included,
  as it counts what was tested: a shard, `--since`, `--sample`, `--files-to-mutate` and `--mutant`. A
  run that a signal or an error stopped exits for that, and says nothing of it. `report` of a run
  that stopped on an error, or of merged shards that lack results, says they aren't counted; so does
  `report` of a run that didn't finish with mutants left to test, as a resume tests those, then the
  suspect kills again alone. A run stopped during those reruns, with no mutant left, is counted as it
  stands: a resume with nothing to test reruns nothing (see
  [Kills tested again alone](results-and-logs.md#kills-tested-again-alone)).
- **Merged shards.** Each shard judges its own suspect tests, by the files with kills it reached, and
  tests their kills again alone. `report` of every shard, merged, judges each kill by its own
  shard's suspects, not by the merge's: a test that reaches enough files only across the shards is
  suspect in none, so no shard, and no resume of one, could have tested its kills again alone, and
  they aren't counted. The merged report's Killing Tests section still judges the merge's.
- **summary.json** records the verdict in `doubtfulKills`, and the Markdown report's Checks section
  shows it, with a table of them.
