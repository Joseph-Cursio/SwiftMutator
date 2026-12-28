# Less than a whole run

## Mutating only what a branch changed

`run --since <ref>` mutates only the Swift files that changed since the merge base of the git ref
and HEAD, as a pull request shows them
([#72](https://github.com/Joseph-Cursio/SwiftMutator/issues/72)). `--changed-lines` narrows that
to the mutants on the lines the change added or changed.

```
swift-mutator run --since origin/main --changed-lines -o report.txt
🌿 5 Swift files changed since the merge base of origin/main and HEAD (3f9c2e1), of which only the changed lines are mutated.
```

- **What counts as changed.** The working tree is compared with the merge base, so commits on the
  branch, uncommitted changes, and new files git doesn't ignore all count. Changes the base branch
  made after the branch left it don't. A removed file has nothing to mutate.
- **The usual filters still apply.** Of the changed files, the excludes, both default and
  configured, leave out tests, manifests and what `exclude` names. Then, as in any run, only what
  the package's targets compile is mutated, and the coverage filter applies.
- **`--changed-lines`** keeps a mutant when its code is on a line the change added or changed, or
  lost lines from its middle. That is the whole statement for a removed statement, the whole
  ternary for a swapped one, and the whole expression for an operator, so an edit to an operand on
  another line counts. Removing lines between two statements selects neither.
- **Nothing to mutate isn't a failure.** When no Swift file changed, or the filters leave none, or
  no mutant is on a changed line, SwiftMutator says which, writes no report or results file, and
  exits with 0, so a CI job on a change to docs or tests passes. A ref git doesn't know, no common
  history, or unresolved merge conflicts fail the run before anything is copied.
- **In CI**, the base branch's history has to be there: a shallow clone has no merge base. With
  `actions/checkout`, set `fetch-depth: 0`, and compare with `origin/<base>`.
- **Resuming.** The results file's header records what `--since` chose. A resume compares its merge
  base and `--changed-lines`, and the Continue line names the merge base, so a ref that moved since,
  as `origin/main` does after a fetch, still resumes. Files changed meanwhile are compared as in any
  resume. `--reuse` keeps an earlier run's results for the mutants this run chose, whatever that
  run chose.
- **The reports say so.** The plain and HTML reports say which ref the mutated code changed since,
  and the JSON report gives it as `since`. Of the files without coverage, they list only the
  changed ones.
- **Limits.** git compares only this repository, so changes inside a submodule or a repository of
  its own in the project, such as a local package with its own `.git`, aren't seen, and
  SwiftMutator names those folders. A symbolic link to a Swift file is never chosen. A file renamed
  only in case, without `git mv`, is followed by its name on disk.
- **New survivors.** `--baseline muter.baseline.yml` fails a pull request's run on the survivors
  its change adds, against a baseline file a whole run on the main branch wrote (see
  [Failing on new survivors](ci-checks.md#failing-on-new-survivors)). A `--since` run compares only the mutants
  it tested: a survivor in a file it didn't choose is not tested, never fixed. `--write-baseline`
  can't be given with `--since`, as a baseline file holds a whole run's survivors.
- **Test plans.** `mutate-without-running --since <ref>` writes a plan of only the mutants
  `--since` and `--changed-lines` choose, and records what they chose, which the run that tests the
  plan records in its results file (see [Test plans](running.md#test-plans)).
- **Measured** on SwiftProjectLint, with 4 workers
  ([Docs/since-2026-11.md](since-2026-11.md)): a four-file pull request took 2.7 min by
  whole files and 50 s by changed lines, against 27.3 min for the whole project, with every verdict
  the full run's. A change to tests alone ended in 1 s, with nothing copied.

## Splitting a run across machines

`run --shard k/n` tests only the kth of n shards of the mutants, so n runs, on as many machines,
test each mutant once between them
([#74](https://github.com/Joseph-Cursio/SwiftMutator/issues/74)). Every run still copies the
project, gathers coverage and runs the baseline, so two machines take a little more than half as
long as one.

```
swift-mutator run --shard 1/2
✅ In total, SwiftMutator discovered 2463 mutants, and shard 1 of 2 holds 1228 of them, in 287 files
```

- **Which mutants a shard holds** follows from where each one is, by a hash of its path, operator,
  line and column. No plan is passed between the machines: each discovers the mutants itself, and
  keeps its own. Every machine needs the same project, configuration, SwiftMutator build and
  toolchain: commit the configuration rather than running `init` on each machine, which writes the
  test command's full path, and build SwiftMutator once and share the binary, as every build has a
  SHA-256 of its own. The destination is part of the configuration, compared through `arguments`:
  give every shard, and the run that writes a committed baseline file, the same one, as one
  `--destination` for all of them, or `report` refuses the merge and `--baseline` the comparison.
- **Shards are about even** in mutants, not in time: survivors take longest, and they fall where
  they fall.
- **A shard with no mutant isn't a failure.** With fewer mutants than shards, as for a small
  `--since` change, a shard can hold none. SwiftMutator then says so, writes no report or results
  file, and exits with 0. In CI, upload its results file with `if-no-files-found: ignore`.
- **`--shard 1/1`** is the whole run, so a matrix of one entry needs no special case.
- **One shard at a time on one machine.** Every shard of a project uses the same mutated copy,
  `<project>_mutated.noindex`, so a second one started while the first runs is refused.
- **It combines** with `--since`, `--changed-lines`, `--files-to-mutate`, `--operators` and
  `--skip-operators`, which
  choose the mutants that are split.
- **Test plans.** `run-without-mutating --shard k/n` splits a test plan's mutants the same way, and
  `report` merges the shards of one plan (see [Test plans](running.md#test-plans)).
- **Resuming.** The results file's header records the shard, and a resume must give the same one;
  the Continue line keeps it. `--reuse` keeps the earlier run's results for this shard's mutants,
  whichever shard, or whole run, that was.
- **The reports say so.** The plain and HTML reports say which shard was tested, of how many
  mutants in all, and the JSON report gives it as `shards`.
- **At most 1000 shards.** Each header counts every shard's mutants, so it stays short.
- **`report` merges the shards.** Give it every shard's results file, or log folder, and it makes
  the whole run's report, in any format:

  ```
  swift-mutator report shard-1/results.jsonl shard-2/results.jsonl -f html -o report.html
  Report of 2463 of 2463 mutants, merged from the results files of 2 of 2 shards.
  Shard 1 of 2, 1228 of its 1228 mutants, from shard-1/results.jsonl: the run finished.
  Shard 2 of 2, 1235 of its 1235 mutants, from shard-2/results.jsonl: the run finished.
  ```

  - **What it refuses.** It checks each shard against shard 1, or the lowest one given, as a
    resume checks a run: the configuration, the operators, `--files-to-mutate`, `--skip-coverage`
    and `--since`, the SwiftMutator build and the toolchain, and the project's files. It refuses
    files that aren't shards, shards of different splits, a shard given twice, a header whose
    counts don't hold together, and a mutant with a result in two files. `--force-merge` lets a
    different build or toolchain through, and `--merge-ignoring <glob>` project files that differ,
    such as a file one machine left in its checkout. Each refusal says which.
  - **What it says.** On standard error, as for one file: how many mutants the report covers, and
    how each shard's run ended and, if it was resumed or reused, which sessions tested its results.
    A shard whose file isn't given is named with the mutants it holds. A shard that holds no mutant
    has no file, and is only said.
  - **When it fails.** Whenever the report is known to lack results: a shard stopped on an error,
    has fewer results than mutants, as when its job was cancelled or killed, or holds mutants but
    its file isn't given, as for a shard whose baseline failed, whose file holds only why. It then exits
    with the status of the first shard, by its index, that stopped on an error, as that shard's run
    did, 4 or 255, and otherwise with 4, and doesn't check `--fail-under`. So a CI job that checks
    the merged report fails as one that checked every shard would. Earlier SwiftMutators exited
    with 255 here.
  - **`--fail-under`** checks the merged score, the whole run's (see
    [Failing on a low score](ci-checks.md#failing-on-a-low-score)). A shard's own run doesn't check it,
    unless no other shard holds a mutant.
  - **`--baseline` and `--write-baseline`** compare the merged survivors with a baseline file's, and
    save them as one (see [Failing on new survivors](ci-checks.md#failing-on-new-survivors)). A shard's own run
    compares only its own mutants, and can't write one. A merge that lacks results compares nothing,
    and one of only some shards writes none.
  - **`--max-score-drop`** compares the merged score with the baseline file's, as only every shard,
    merged, has the whole run's (see [Failing on a score drop](ci-checks.md#failing-on-a-score-drop)). A shard's
    own run doesn't compare it, unless no other shard holds a mutant, nor does a merge whose shards'
    runs didn't discover the same mutants.
  - **`--max-doubtful-kills`** counts the merged kills, each judged by its own shard's suspect tests,
    as that shard's run judged them when it chose which kills to test again alone (see
    [Failing on doubtful kills](ci-checks.md#failing-on-doubtful-kills)). So the merge counts no kill a shard
    couldn't have settled, and a shard's own run checks the same kills.
  - **One shard's file alone** is a merge of one, so a CI glob that finds one file is judged as one
    that finds two: its report says it covers that shard, and `report` fails if the others hold
    mutants. If they hold none, as in a small `--since` change, it is the whole run's report. The
    merge flags are accepted with one file, and do nothing. With no file at all, every shard was
    empty, and there is nothing to report.
  - **The report** is the whole run's: the mutants in the order a whole run tests them, the
    coverage and paths of the lowest shard given, and the longest shard's time, as the shards are
    meant to run at once. If some shards are missing, it says which ones it covers. If the
    machines' coverage differed, so that their discoveries did, `report` says so: a mutant only
    some of them discovered may have no result.
- **`--reuse` takes every shard's file.** Give `--reuse` once for each shard's results file, or log
  folder, and the next run, a whole run or a shard of any split, starts from all of them as from a
  whole run's file ([#287](https://github.com/Joseph-Cursio/SwiftMutator/issues/287)):

  ```
  swift-mutator run --reuse shard-1/results.jsonl --reuse shard-2/results.jsonl
  ♻️ Reusing the results in shard-1/results.jsonl and shard-2/results.jsonl: all 22 results still hold, so nothing is left to test.
  ```

  - **What it refuses.** What `report` refuses of the files themselves: a file that isn't a shard's,
    shards of different splits, a shard given twice, a header whose counts don't hold together, and
    a mutant with a result in two files. Then each file is checked against this run as a reuse of it
    alone is (see [Reusing an earlier run](#reusing-an-earlier-run)), and the first that can't be
    reused is named. `--reuse-ignoring` and `--force-reuse` apply to every file. The files needn't
    match each other's project files: a reuse judges each result by what changed since the session
    that tested it.
  - **Some shards' files** keep those shards' results, and the run says which shards they cover.
    Every shard that holds a mutant counts as the whole run, so a shard with no mutant, which writes
    no file, is never missing.
  - **The new run's results file is the merged file.** It holds every result it kept, each with the
    file and session that tested it (`reusedFrom`), and its header names every file it reused
    (`reusedFrom` for the lowest shard's, `alsoReusedFrom` for the rest). `report` and a later
    `--reuse` or `--resume` read it as any run's. No command merges shards' files without a run.
- **In CI**, run the shards as a matrix, one job per shard, then merge them in a job after it.
  - Every shard needs the same binary: build SwiftMutator once, or install one release.
  - Each shard's results file is in `<project>_muter_logs/<run>/results.jsonl`, beside the
    checkout, and the run prints its path. Upload it, allowing for none, as an empty shard writes
    none.
  - The merging job downloads them, outside any checkout a later run uses, and gives them all to
    `report`, with `--fail-under 80` to fail on a low score, or `--baseline muter.baseline.yml` to
    fail on new survivors: `report` reads no configuration, so it needs each check as a flag, and
    the shard jobs don't check the flags it is given. A shard does check the gate keys in
    `muter.conf.yml`, on its own part (see [Running in CI](running-in-ci.md)). If none was written,
    as when every shard was empty, skip it: `report` given no file is a usage error, with status 64.
  - A later run can start from every shard's file with `--reuse` given once for each, as above.
  - [Running in CI](running-in-ci.md) has a GitHub Actions workflow, and says how to split it into
    shards.

## Testing a sample of the mutants

`run --sample N` tests about N of the mutants discovered, as for a trend check between whole runs,
such as a nightly score ([#75](https://github.com/Joseph-Cursio/SwiftMutator/issues/75)). Every run
still copies the project, gathers coverage and runs the baseline, so a sample saves the time of the
mutants it leaves out.

```
swift-mutator run --sample 200
✅ In total, SwiftMutator discovered 871 mutants, and the sample of 200 holds 200 of them, in 76 files
🎲 SwiftMutator chose the sample's seed, 157871: --seed 157871 takes the same sample again.
```

On SwiftProjectLint, a sample of 200 of its 871 mutants took 16 minutes, stopped and resumed once,
where the whole run takes 46. It scored 78%, and the whole run 77%; the report, which then gave a
symmetric margin, gave 5.0 points. Every one of the 200 verdicts was the whole run's.

- **Which mutants** follows from the seed and where each mutant is, by a hash of the seed and the
  mutant's path, operator, line and column. The same seed takes the same sample on any machine, and
  after a small change mostly the same one, so a trend line moves with the tests rather than with
  the sample. Give `--seed S` to keep it; without one, SwiftMutator chooses one and says which.
- **About N:** a place's repeats are in the sample or out of it together, so it can hold a few more
  than N. With no more than N mutants, it holds them all, and is the whole run: the
  checks against a baseline file judge it as one, and `report --write-baseline` makes a file of it.
- **The reports say how close the score is.** The plain and HTML reports say the score is from a
  sample of N of M mutants, and give the range a whole run's score is in at 95% confidence: "a
  whole run's score is from 72.4% to 79.3%". The JSON report gives them as `sample`, the range as
  `scoreInterval`, `{"low": 72.4, "high": 79.3}`. It is the exact interval for a sample drawn
  without replacement (Clopper–Pearson's, with the hypergeometric distribution), so it holds the
  whole run's score at least 95% of the time, narrows as the sample takes more of the mutants, and
  never runs below 0% or past 100%: near 100% it reaches further down than up. Each end is rounded
  outward to one decimal. Build errors aren't scored, so the whole run's scored mutants are taken to
  be the same share as the sample's. A run that stopped before every mutant had a result gets none:
  its results are the first files', not a random part of the sample. A shard's hash doesn't depend
  on the seed, so a shard's mutants are a random part of the sample: its own report, and a merge of
  some of the shards, give an interval from their results, unless a shard given has some of its
  results but not all.
- **It combines** with `--since`, `--changed-lines`, `--files-to-mutate`, `--operators` and
  `--skip-operators`, which
  choose the mutants it is taken from, and with `--shard`, which splits the sample. A sampled split
  needs `--seed`, so that its shards share one sample, and `report` merges them.
- **Test plans.** `mutate-without-running --sample N` writes a plan of only the sample's mutants,
  so the copy holds fewer switches to fix by hand. The plan records the sample, and the run that
  tests it records it in its results file, so its reports give the margin (see
  [Test plans](running.md#test-plans)).
- **Resuming.** The results file's header records the sample, and a resume must take the same one,
  so it needs `--seed`; the Continue line gives it, chosen or not. `--reuse` keeps the earlier run's results for
  this sample's mutants, whatever sample, or whole run, that was. After a change, new mutants can
  rank before some the sample took, and push them out. Their results no longer count, but they are
  said apart from those of mutants that are gone:
  `ℹ️ 2 earlier results no longer count, as the sample no longer takes their mutants.`

## Resuming a run

`run --resume` continues a stopped run. A stopped run's summary ends with the command, which repeats
the run's own arguments, ready to paste:

```
⏹ Stopped by SIGINT after testing 1103 of 2497 mutants. Mutation score so far: 61%.
📝 Partial report: report.partial.txt
💾 Each tested mutant's result is in /…/SwiftProjectLint_muter_logs/Oct 6, 2026 at 9:12 AM/results.jsonl
📝 Full report: swift-mutator report '/…/results.jsonl'
▶️ Continue: swift-mutator run --skip-coverage -o report.txt --resume '/…/results.jsonl'
```

`--resume` takes the results file, or a log folder of any of the run's sessions. SwiftMutator
copies, discovers and builds the project as any run does, then says which results it keeps:

```
♻️ Resuming the run in /…/results.jsonl: 1098 results still hold, so 1399 mutants are left to test (1394 never tested, 5 build errors).
```

It runs the baseline again and tests only the mutants left, which are what the progress bar, or the
line per mutant, counts. Their results go into the same file, as a new session, so the file stays in
the first session's log folder. The new session's own log folder holds its logs and a note,
`resumed session.txt`, whose first line is the file's path, so `report`, `--resume` and `--reuse`
take that folder too. The report at the end covers every mutant, kept or tested, and so does
`swift-mutator report` of the file.

- **What it saves.** The copy, the build, the baseline and the worker clones are made again. On
  SwiftProjectLint's 2,497 mutants on 6 October, on an 8-core Mac, they took 5–9% of a run, so
  resuming a run stopped halfway should have saved about 33–46 minutes, roughly 46% of a new run.
  On 31 October, on an 18-core Mac, a whole 4-worker run took 27 minutes with 2 of setup, so it
  would save about 12. On a small project they are most of the run:
  for lab runs of 43 and 151 mutants, the estimate is 12–18%.
- **What it keeps.** A result is kept when discovery finds its mutant again in the same file, at the
  same place, with the same operator and the same change (`snapshot`), and the file's SHA-256 hasn't
  changed. Killed mutants, survivors and timeouts are kept: the score counts a timeout as a survivor,
  so a kept one can't raise it. A timeout of a session on several workers is kept only once it was
  [run again](configuration.md#timeouts-are-run-again): one that a stop, or a SwiftMutator from before reruns, left
  unconfirmed is tested again, and retesting can only raise the score. These are tested again:
  - build errors, including test runs that couldn't start, and
    [mutants that don't compile](what-gets-mutated.md#mutants-that-dont-compile);
  - mutants in a file that changed, and mutations that changed;
  - mutants whose place and operator appear more than once in a file, as they share a switch ID;
  - timeouts of a session on several workers that weren't run again, which the summary counts as
    `2 timeouts not run again at lower load`;
  - under a longer `--timeout` than a session's limit, that session's timeouts, which the summary
    counts as `4 timeouts under a shorter limit`;
  - mutants never tested, including any that discovery finds for the first time.
- **Coverage.** Each session gathers coverage again, unless `--skip-coverage` is given, and
  discovers mutants by it. A result whose mutant this session no longer discovers is dropped,
  neither kept nor tested. SwiftMutator warns of that, and of a session that discovers more or fewer
  mutants than the last one, or has coverage the last one didn't, or the reverse. Discovery can also
  change when `swift package describe` works in one session only, or git lists the project in one
  only. SwiftMutator names the coverage change when that can explain the count:
  `⚠️ 412 earlier results no longer count, as this session doesn't discover their mutants: coverage
  couldn't be gathered then, and is now.`
- **Stopping again.** A resumed run stops as any run does. Its summary counts what it tested apart
  from what it kept, `⏹ Stopped by SIGINT after testing 197 of the 1399 mutants left: 1295 of 2497
  have results.`, and ends with the command that continues it, as often as needed.
- **A finished run** can be resumed too. Only its build errors and newly discovered mutants are
  tested, the timeouts of a run on several workers by a SwiftMutator from before reruns, and, under
  a longer `--timeout`, the timeouts under a shorter limit, so this is how to test build errors
  again, or timeouts with more time. With nothing left to test, it says `nothing is
  left to test`, builds nothing, runs no baseline and prints the report.
- **A run of a test plan** is resumed by `run-without-mutating` with the same plan and `--resume`,
  which the command its summary ends with gives. It compares the plan and the plan's copy, not your
  project, but for the files of it that a local package outside builds: see [The test plan](test-plan.md#resuming-a-run-of-the-plan).

### When a resume is refused

A result is reused only if this run would give the same one, so SwiftMutator compares this run with
the file's last session. It checks before it removes or copies anything, and names every reason in
one message:

```
SwiftMutator won't resume the run in '/…/results.jsonl', so that no result is reused that this run might not reproduce:
  - mutationTestTimeout was 120 and is 60 now. A time limit shorter than a session's, or none, needs a new run: one at least as long as every session's only tests timeouts again.
  - The toolchain (toolchain.testCommandVersion) was "Apple Swift version 6.3.3 …" and is "Apple Swift version 6.4 …" now. --force-resume reuses the results anyway.
  - 2 project files changed since the run stopped: README.md (changed), notes.txt (added).
    If they can't change any test's result: --resume-ignoring 'README.md' --resume-ignoring 'notes.txt'
    Mutants in a changed source file are tested again either way.
Nothing was copied or removed.
```

It then exits with status 5, without asking for a bug report, so a script can tell a refusal from
an error: nothing was tested ([Exit status](ci-checks.md#exit-status)). A project file that changes while
SwiftMutator copies the project is refused after the copy, so that message doesn't end with
`Nothing was copied or removed.`

| Since the last session | Resuming |
|---|---|
| A configuration key changed, by its flag too (`exclude` by `--exclude`, compared as a set), other than `mutationTestWorkers`, `workersShareBuild`, `stopAtFirstFailure`, `buildTimeout`, `oneWorkerSimulator`, `suspectTestFilePercent`, `suspectTestMinimumFiles`, `controlRunEvery`, `suspectKillReruns`, `keepAllLogs`, `keepLogFolders`, `keepSwiftLintPhases`, `failUnder`, `baseline`, `maxNewSurvivors`, `maxScoreDrop`, `maxDoubtfulKills`, `propertyTests`, `propertyTestFilter`, `propertySurvivorReruns`, `propertySurvivorRerunLimit` and `reports`; `operators` and `skipOperators` are compared by the operators they choose, in the next rows | Refused: start a new run |
| `mutationTestTimeout` (or `--timeout`) is at least as long as every session's `timeoutSeconds` | Goes ahead, says so, and tests the timeouts under a shorter limit again |
| The project's folder moved, as for a results file from another Mac or a CI runner, and only that changed a key's paths into it, such as an `executable` that is a script in the project | Goes ahead, and says so: `ℹ️ executable names the project's folder, which was /Users/runner/work/App and is /Users/me/App now: it is compared as moved with it.` A path outside the project, such as a toolchain in another user's home, is compared as it is |
| The operators chosen, by `--operators`, `--skip-operators`, `operators` or `skipOperators`, `--files-to-mutate` or `--skip-coverage` changed | Refused: start a new run |
| `--since`'s merge base or `--changed-lines` changed, or `--since` given in one session only | Refused: start a new run. `--reuse` doesn't compare them |
| `--shard` changed, or given in one session only | Refused: start a new run. `--reuse` doesn't compare it |
| `mutationTestWorkers`, `workersShareBuild`, `stopAtFirstFailure`, `buildTimeout`, `oneWorkerSimulator`, `suspectTestFilePercent`, `suspectTestMinimumFiles`, `controlRunEvery`, `suspectKillReruns`, `keepAllLogs`, `keepLogFolders`, `keepSwiftLintPhases`, `failUnder`, `baseline`, `maxNewSurvivors`, `maxScoreDrop`, `maxDoubtfulKills`, `propertyTests`, `propertyTestFilter`, `propertySurvivorReruns`, `propertySurvivorRerunLimit` or `reports` changed | Goes ahead, and says so: `ℹ️ mutationTestWorkers was 4 and is 2 now, which no result depends on.` |
| SwiftMutator, the toolchain or the SDK changed | Refused, unless `--force-resume` is given |
| Project files changed, were added or were removed | Refused, unless a `--resume-ignoring` glob matches each one |
| Another SwiftMutator holds the file, because its run is still going | Refused with status 6, naming the process that holds it, and its host: wait for that run to end. If an older SwiftMutator holds it, which doesn't say, it names the process and host that wrote the file's last session, which may not be the one |
| Coverage was gathered in one session only, or this session discovers other mutants | Goes ahead, and warns: `⚠️ 412 earlier results no longer count, as this session doesn't discover their mutants: coverage couldn't be gathered then, and is now.` |

A results file written before `--resume` existed can't be resumed, as it records no project files.
Nor can a run of a test plan by `run`, or a run without one by `run-without-mutating` (see
[Resuming a run of a test plan](test-plan.md#resuming-a-run-of-the-plan)). `-o`, `--report`
and `--write-baseline` can't name the results file itself, nor, for a resume, the `summary.json`
the run writes beside it. `--force-resume` and `--resume-ignoring` work only with `--resume`; without it
they are a usage error, with status 64.

- **`--force-resume`** reuses the results although the SwiftMutator build (its executable's
  SHA-256), the test command's version (`swift --version` or `xcodebuild -version`) or SHA-256, or
  `SDKROOT`, `DEVELOPER_DIR` or `TOOLCHAINS` changed. A value that couldn't be read counts as changed.
  Rebuilding SwiftMutator from the same code at the same path gives the same SHA-256, so it needs no
  force, but a build at another path gets a different one. The session's header records what it ran
  with, so the command that continues it leaves `--force-resume` out.
- **`--resume-ignoring <glob>`** reuses the results although project files the glob matches changed.
  It can be given more than once. Quote a glob, so that the shell doesn't expand it. `*` also matches
  `/`, so `--resume-ignoring 'Docs/*'` matches every file under `Docs`, and `'*.md'` every Markdown
  file. A leading `./` is ignored. The command that continues the run keeps these flags, as the same
  files may well change again. A run of a test plan compares the plan's copy, not the project, so
  there the glob matches the copy's files, and those built from outside the copy by the paths the
  message gives, such as `../Foo/Sources/Side/Side.swift` (see
  [Resuming a run of the plan](test-plan.md#resuming-a-run-of-the-plan)).
- **Which files count.** The files git lists in your project, tracked ones and untracked ones that
  aren't ignored, plus every Swift file and `.swift-version`, and the root `Package.resolved`, ignored
  or not. Outside a git repository, or in a folder that its repository ignores, every file. Build
  products, such as `.build`, never count, and nor does the configuration file the run loads, such as
  `muter.conf.yml`: its settings are compared one by one, as the table above says.
  [Project](results-file.md#project) has the details.
- **Local packages outside the project count too.** SwiftMutator copies only your project, so a
  package that a `Package.swift` names with `.package(path: "../Core")`, or that an Xcode project has
  as a local package reference, as a folder, or in a folder that Xcode keeps in sync with the disk,
  is built from where it is, as it is then. So is a package that the workspace your tests are built
  with opens. Its files count under their path from the project, such as
  `../Core/Sources/Core/Core.swift`. Only literal paths are followed.
  When `../Core` is a symbolic link, the paths in its own `Package.swift` start from the link, as they
  do for SwiftPM and Xcode, not from the folder it points to. A link inside your project to a package
  outside it counts too, under the path of the folder it points to. When a link outside your project
  leads to a package inside it, the package's files count once, under their paths in the project, so
  a `--resume-ignoring` glob needs only those; in a run of a test plan they count under the link's
  path too, as `../Core/Sources/Core/Core.swift`. The link itself counts under its own path, `../Core`:
  pointing it at another package is a change.
  With `swift test`, a package that a `Package.swift` names counts only if it is in use, as
  `swift package describe` lists it: one named in an `if` that isn't taken, or only in a
  `Package@swift-5.9.swift` that this Swift doesn't read, doesn't. Every package named counts when
  that can't be told: with xcodebuild, a wrapper script or `--toolchain`, when a dependency is in
  edit mode (`swift package edit`), when describe fails, or when the package that names it is
  reached through a symbolic link or has a manifest that looks at files or git. One an Xcode project
  references always counts, though nothing may use it.
  A package a workspace opens counts when xcodebuild opens that workspace: the one `-workspace`
  names, or the one it picks, even if git ignores it. So do the packages of an Xcode project that
  git ignores, as a generated one often is, when xcodebuild opens it: by `-project`, as the one it
  picks, or from the workspace or another project it opens. When a wrapper script runs the tests, it
  can't be told what the script opens, so every workspace and project counts that git doesn't
  ignore, that is at the top of your project's folder, or whose path is one of `arguments`, alone or
  after a `=`, with the projects those open. With `swift test`, or a script with
  `buildSystem: swift`, no workspace counts, and no project that git ignores.
  The ignored project file itself doesn't count, so generating it again with the same packages
  refuses no resume, unless the `Package.resolved` that Xcode keeps in it changes. What it is
  generated from, such as a `project.yml`, counts if git lists it.
  A project that your wrapper script generates while it runs is only in the copy, and isn't seen:
  a change to its packages keeps results that may no longer hold. With a script, even in a run of
  a test plan, an ignored project or workspace is read in your project's folder, so a change by
  hand to the one in the plan's copy isn't seen either. Generate it in your folder before the
  first run, and keep it there: when it is there for one session and not for the next, or with
  other packages, a resume is refused, as its packages read as added or removed.
  Nothing else outside the project counts, such as sources an Xcode project references there, or a
  project that a workspace or another project references there, with the packages only it opens:
  after changing a file like that, which a test can read, start a new run rather than resume.
- **A waiver is your call.** Mutants in a changed Swift file are always tested again, but a change
  can also change the results of mutants elsewhere: a test file, a fixture a test reads, or a source
  file the mutated code calls. Waive only files that no test's result depends on.

## Reusing an earlier run

`run --reuse` starts a new run from an earlier run's results, so a run after a small change tests
only what the change can affect ([#71](https://github.com/Joseph-Cursio/SwiftMutator/issues/71)).
It takes the earlier run's results file, or a log folder of any of its sessions, finished or not,
and writes a results file of its own in its own log folder: the earlier file is only read. Given more
than once, it takes every shard's file of a split run (see
[Splitting a run across machines](partial-runs.md#splitting-a-run-across-machines)).

```
swift-mutator run --skip-coverage -o report.txt --reuse '/…/Oct 31, 2026 at 7:08 PM/results.jsonl'
♻️ Reusing the results in /…/results.jsonl: 1816 results still hold, so 647 mutants are left to test (9 timeouts, 638 as test files changed).
ℹ️ 1 test file changed, so every survivor in a target it can reach is tested again, and every kill there that no unchanged test still holds.
```

It checks the earlier run as a resume does (see [When a resume is refused](partial-runs.md#when-a-resume-is-refused)),
with `--force-reuse` for `--force-resume`, and a refused `--reuse` exits with status 5 as a refused
resume does. Once the run passes, before the project is copied, it says so, as the copy can take a
while: `♻️ The results in /…/results.jsonl can be reused: which still hold is known once the project
is copied.` Changed project files never refuse it. Instead they decide which results it keeps, for
each result by what changed since the session that tested it, and in a SwiftPM package only by the
changes that can reach its mutant's target (see **The package's targets** below):

- **What it keeps.** A result that a resume would keep: same file, place, operator and change, and
  the file's SHA-256 unchanged. Then:
  - **A timeout** is always tested again: it may have been the load the earlier run was under.
  - **A changed file other than a test file**, such as another source file, `Package.resolved` or a
    fixture, can change any mutant's result it reaches, so every such result tested before the
    change is tested again. SwiftMutator names the files, with the `--reuse-ignoring` flags that
    would let them through.
  - **Changed test files** test every survivor they reach again, as a changed test can kill it. A kill is kept
    if one of the tests that killed it still holds: its issue was recorded in a test file that is the
    same, unchanged, in both runs (Swift Testing names it, by its name alone, which must be the only
    file of that name), that file still declares the test, no changed test file names the test, and
    the file doesn't name the type of a changed test file, by its file's name up to any `+`, as
    `ParsingTests+Helpers.swift` extends `ParsingTests`. An XCTest test's line names its class and
    method, not a file, so its file is the only test file that declares both (the class, or an
    extension of it, and the method), and it holds by the same rules, and only if no changed test
    file names its class, which may hold its `setUp`.
  - Anything else is kept.
- **Test files** are the Swift files that import Testing or XCTest, in a folder named `Tests` or
  ending in `Tests`, such as `MyAppTests`, or outside them if their names end in `Tests.swift`. A
  test's fixtures and resources aren't test files, Swift ones included, nor are helpers that import
  neither, as a test file can't name what it reads from them, so their changes count as other files'.
  So does a removed Swift file in a test folder, or named like a test, as nothing shows what it was,
  and no glob lets its removal through. In an Xcode project, adding or removing a test file changes
  `project.pbxproj`, which isn't a test file, so every result is tested again.
- **A local package's own tests,** outside the project, are left out, as `swift test` doesn't run
  them. An Xcode scheme can, and they can test the project's code if their package depends on one in
  the project. So without `swift test`, they count too when the project has a `Package.swift`.
  They are the files in the folders of the test targets that their `Package.swift` declares. Its other
  files are never test files, whatever they import, so a change to one, or its removal, has every
  result tested again, unless `--reuse-ignoring` lets it through. So does a change to a file among
  its tests that the project may build from:
  - the package's `Package.swift`, wherever its test targets are;
  - a file that another target of the package has in its folder too, and doesn't name in a literal
    `exclude:`. One that `Package.swift` may change later doesn't count, nor does one for a path in a
    folder that the target's `.copy` resources take whole;
  - a symbolic link, and what one in the project or its packages leads to, even one that git ignores;
  - a file of a package there, such as a fixture with a `Package.swift`, but for that one's own tests;
  - every file, when `Package.swift` computes its targets' names or paths, uses the `.path` of
    anything, or declares no target by name, so that SwiftMutator can't tell.

  SwiftMutator doesn't see that the project builds from a file there in these cases, so start a new
  run after changing one:
  - only a target's code or settings name it, such as a header that a C target includes from there;
  - an Xcode project's own target compiles it by a file reference;
  - a target of the project, or of another package outside it, has its folder there, by a path
    through a link to the whole package;
  - a link leads to it from a folder that is in neither the project nor one of its packages.
- **The package's targets.** In a SwiftPM package, a change to a Swift file that a library,
  executable or test target compiles reaches a mutant only if one test can run both: the mutant's
  target depends on the changed file's, at any depth, or a test target of the package depends on
  both. So after a change to one target, only the results of the targets tested with it are tested
  again. SwiftMutator asks `swift package describe` for the targets, in the copy, and follows the
  products of local packages in the project. Every result counts as reached by:
  - a change to any other file: `Package.swift`, `Package.resolved`, a resource or fixture, a macro's
    or a plugin's file, a file two targets compile, or a removed file, which no target lists any more;
  - any change, for a mutant in a file no such target compiles alone;
  - any change, in an Xcode project, or when describe fails;
  - any change, when a local package outside the project leads back into it: by a link to a package
    there, by naming one there or one by a path it computes, or when one of its targets, other than
    a test target, compiles files there: its folder is there, or it has a link to a Swift file or a
    folder there. When its `Package.swift` computes its targets, any such link in the package
    counts, and so does a package whose folder holds the project. So does a target whose folder
    holds the project and doesn't exclude it and its copy, whatever its `sources:` say. If a target
    has a link to a folder, the links in that folder aren't followed.

  An executable that no test target depends on is taken to be run by every test, as a process. One
  that a test target depends on is taken to be reached only through that target, so a test in
  another target that runs it as a process isn't seen. The lines say when the targets narrowed what
  was tested again: `ℹ️ 1 project file other than tests changed since that run's results were
  tested, but the package's targets show it can't change any of this run's results: …`.
- **`--reuse-ignoring <glob>`** lets changes to files other than test files through, as
  `--resume-ignoring` does for a resume. It never lets a test file's change through.
- **The baseline** runs whenever anything changed, even when every result is kept, so a changed test
  that now fails stops the run. Only with no change at all, and nothing to test, does it run none.
- **The new file** starts with the results it keeps, each with `reusedFrom`, which says where it was
  tested ([Mutant](results-file.md#mutant)), and their logs are copied into the new log folder.
  Only the logs this run would keep are copied: by default a kill by a test its line names keeps
  none, and its new line has no `log`, even if the earlier run kept one. So the new file stands alone: `swift-mutator report` of it gives the run's own report, and says
  on standard error how many results were kept, and the file each was first tested in. A later
  `--reuse` or `--resume` of it works as of any run's. A stopped reuse continues with
  `--resume` of the new file, which its Continue line names, with each `--reuse-ignoring` as a
  `--resume-ignoring`. Stopped before its baseline passed, it has no file yet: run the same
  `--reuse` command again.
- **The reports mark reused results.** The plain and HTML reports add a Reused column, with "yes",
  or "yes, despite changes" for a result that `--reuse-ignoring`, `--force-reuse` or their resume
  counterparts let a change through for since it was tested; a waiver marks only the results tested
  before the change it let through. The JSON report gives each its
  `reusedFrom`. The Xcode format adds ` (reused)`, or ` (reused, despite changes)`, to a reused
  survivor's warning.
- **Run a full run now and then**, for example weekly. A result can depend on code the rules above
  can't see changed, such as a test helper whose type isn't named after its file, or an executable a
  test runs as a process, and the timeouts' load differs from run to run.
- **What it saved on SwiftProjectLint**, with 4 workers: with nothing changed, 4.2 min against
  27.3 min for a full run; after one test file changed, 19.0 min against 26.6 min, as it tests every
  survivor again. Every result it kept matched a full run's
  ([Docs/reuse-2026-10.md](reuse-2026-10.md)). On the slow tier's 1,128 mutants, the package's
  targets cut a reuse after a test change from 98.2 min to 77.8 min, keeping 891 results instead of
  633, and kept 365 after a change to the CLI's source, where every result was tested again before
  ([Docs/reuse-targets-2026-11.md](reuse-targets-2026-11.md)).
- **Another machine's results.** A results file from another Mac or a CI runner can be reused. Paths
  into the project in the configuration, such as an `executable` that is a script in it, are compared
  as moved with the project, as for a resume (see
  [When a resume is refused](partial-runs.md#when-a-resume-is-refused)); a path outside it, such as a toolchain in
  another user's home, still refuses. A SwiftMutator built at another path has another SHA-256, so it
  needs `--force-reuse`. The logs are copied from the log folders the file's header names, or else
  from folders of the same names beside the results file's own, where a copy of the whole
  `_muter_logs` folder puts them.
- **A run of a test plan** reuses an earlier run of a plan with `run-without-mutating --reuse`, even
  after the plan was made again of changed sources. It compares the plan's copy with the copy that
  run tested, not your project, but for the files of it that a local package outside builds (see
  [Reusing a run of the plan](test-plan.md#reusing-a-run-of-the-plan)). `run --reuse` of a
  plan's run, and `run-without-mutating --reuse` of a run without a plan, are refused with status 5.
