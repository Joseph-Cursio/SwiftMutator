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
    [Failing on a low score](ci-checks.md#failing-on-a-low-score)). A shard's own run doesn't check it.
  - **`--baseline` and `--write-baseline`** compare the merged survivors with a baseline file's, and
    save them as one (see [Failing on new survivors](ci-checks.md#failing-on-new-survivors)). A shard's own run
    compares only its own mutants, and can't write one. A merge that lacks results compares nothing,
    and one of only some shards writes none.
  - **`--max-score-drop`** compares the merged score with the baseline file's, as only every shard,
    merged, has the whole run's (see [Failing on a score drop](ci-checks.md#failing-on-a-score-drop)). A shard's
    own run doesn't compare it, nor does a merge whose shards' runs didn't discover the same
    mutants.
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
    alone is (see [Reusing an earlier run](../README.md#reusing-an-earlier-run)), and the first that can't be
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
    `muter.conf.yml`, on its own part (see [Running in CI](../README.md#running-in-ci)). If none was written,
    as when every shard was empty, skip it: `report` given no file is a usage error, with status 64.
  - A later run can start from every shard's file with `--reuse` given once for each, as above.
  - [Running in CI](../README.md#running-in-ci) has a GitHub Actions workflow, and says how to split it into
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
  than N. With no more than N mutants, it holds them all, and is the whole run.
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
