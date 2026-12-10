# Running

## Time limits before the first mutant

Every mutant's run has a time limit, and with `buildTimeout` or `--build-timeout` set, so does each
step before the first mutant, so that a hung build or test in an unattended CI job ends the run
rather than holding the job until the CI system's own limit
([#117](https://github.com/Joseph-Cursio/SwiftMutator/issues/117)). Each of these steps builds the
project, runs its tests, or both, and may take `buildTimeout` seconds:

- the coverage run. Stopped there, mutation testing goes on without coverage, as after any coverage
  failure.
- each xcodebuild build for testing, the first and any build again without
  [mutants that don't compile](what-gets-mutated.md#mutants-that-dont-compile).
- each baseline run, the first and any run again without mutants that don't compile.
- a worker clone's baseline, and an xcodebuild worker's run with no mutant on, on its simulator or
  on a Mac, which doesn't build but runs the tests one at a time. They run at once, so each may take
  the whole limit.

A build or a baseline stopped there stops the run with exit status 3, as a failed one does, and
nothing is tested. Either way, the run's log folder keeps a results file that says why, the step,
the limit and the failed tests, so a CI job can read it, as it can of a run a signal stops before its
first mutant (see [`stopped`](results-file.md#stopped)); `report` says it, and exits as the run
did. Its message names the step, the limit and its log, then the tests that failed so
far and the last lines it printed, which show where it hung. A clone or an xcodebuild worker stopped
there makes the run test one mutant at a time instead, as one that fails does: a clone only with
the default count of workers, and an xcodebuild worker, on a simulator or a Mac, with any count.

The runs after the baseline that skip the build, the direct and the timed test run, should take less
than the baseline, so each may take 5 times as long as the baseline did, or as the slowest xcodebuild
worker's run with no mutant on did if that took longer, but at least a minute, and never more than
`buildTimeout`. A timed run
stopped there times nothing: each mutant's limit comes from the baseline instead, and the run goes on
and says so. Without `buildTimeout`, none of these steps has a limit, as before.

## When the baseline crashes

Every mutant is compiled into one build, so a function's code is there once for each mutant in it. A
debug build gives each copy's local variables their own stack space. On SwiftProjectLint, one file's 44
mutants took a function's frame from 3,408 to 12,928 bytes, and another's from 4,064 to 46,112, so a
recursion that fit its thread's stack no longer did. The test process then crashes in the baseline, with
no mutant on, and the run stops with exit status 3.

SwiftMutator says when a baseline's log shows a crash that could be this: a test process ended by SIGBUS
or SIGSEGV under `swift test`, and more doubtfully, xcodebuild's `Restarting after unexpected exit,
crash, or test timeout`. A log can't show that it was: on a Mac, the crash report in
`~/Library/Logs/DiagnosticReports` says `Thread stack size exceeded`, under the function that repeats at
the top of the crashed thread. Swift Testing's tests under xcodebuild leave no such line, only the test's
name under `Failing tests:`.

To go on, leave that function out: its file with `exclude`, or the function alone with
`// muter:disable-declaration` above it (see [Leaving code out](../README.md#leaving-code-out)).

## Test plans

`swift-mutator mutate-without-running` makes the copy, puts every mutant's switch into it, and
writes a test plan, `muter-mappings.json`, without testing anything, so you can fix the copy by hand
first, such as code the rewriting left unable to compile. `swift-mutator run-without-mutating
muter-mappings.json` then tests it. See [The test plan](test-plan.md).

- **Choosing the mutants.** Like `run`, `mutate-without-running` takes `--files-to-mutate`,
  `--exclude`, `--operators`, `--skip-operators`, `--since`, `--changed-lines`, `--sample` and
  `--seed`, and follows the `operators` and `skipOperators` keys. The plan records the result, and
  so does the results file of a run that tests it, which then looks at neither key, so its reports
  say what changed, or give a sample's margin, as a run's do. `--exclude` is the exception: the
  plan's mutants leave its files out, but neither the plan nor the run that tests it records its
  entries. A plan chosen by `--since` or `--sample` is in format 3, which an older SwiftMutator
  refuses rather than test as a whole run's mutants.
- **Fixing the copy by hand.** The run tests the copy as it is, and says which files with mutants
  differ from what `mutate-without-running` wrote. Its results file records each file's SHA-256 as
  tested.
- **Run it from the project folder,** as `mutate-without-running` was, or name that folder with
  `--project-folder`: the plan's paths are relative, and it finds its copy and loads
  `muter.conf.yml` from there. A plan made with `--project-folder` says to test it with the same
  flag, and names its copy in full. The configuration comes
  first: a folder without one, and with nothing to work one out from, as the project's `Sources`,
  stops on the missing file, with exit status 255, before the plan is read. A folder with a
  configuration, or one worked out, that holds none of the files the plan mutates is refused, with
  exit status 7.
- **A changed project.** A file the plan mutates that changed in the project since the plan was made
  refuses the plan, with exit status 7. Make the plan again, or give `--plan-ignoring <glob>` to test
  the copy as it is. A change to any other file, such as a test, is only said.
- **Resuming.** A stopped run of a plan is continued by `run-without-mutating` with the same plan and
  `--resume`, as its summary's Continue line gives it (see
  [Resuming a run of the plan](test-plan.md#resuming-a-run-of-the-plan)).
- **Shards.** `run-without-mutating muter-mappings.json --shard k/n` tests only the plan's mutants
  in shard k of n, by the rule `run --shard` splits a discovery's, so every shard tests the same plan
  and its copy, fixed by hand once. `report` merges their results files as a run's shards' (see
  [Splitting a run across machines](../README.md#splitting-a-run-across-machines)), and refuses shards of
  different plans: on several machines, copy the plan and its copy, or make the plan on each of
  the same sources, which gives the same bytes, and make the same fixes.
- **One mutant.** `run-without-mutating muter-mappings.json --mutant <mutant>` tests only that
  mutant of the plan, in the plan's copy as it is, and leaves the copy unchanged (see
  [Testing one mutant](#testing-one-mutant)).
- **A run leaves the copy alone.** The plan's copy is `<project>_plan.noindex`, and `swift-mutator
  run` tests in a copy of its own, so it never removes a fix in the plan's. Making the plan again
  replaces the copy, but refuses, with exit status 7, when a file with mutants in it differs from
  what the plan recorded, as after a fix by hand; `--discard-fixes` lets it remove the fix (see
  [Making the plan again](test-plan.md#making-the-plan-again)). A plan made by an earlier
  SwiftMutator keeps its `<project>_mutated.noindex` copy, which a later `run` still removes.

## Testing one mutant

`--mutant` on `run` or `run-without-mutating` tests one mutant on its own: to check a verdict, a new
test meant to kill it, or a fix made by hand in a test plan's copy. Name it as the progress lines
and reports name it, `path:line[:column] [Operator]`, with as much of its path as tells its file
apart:

```
swift-mutator run --mutant 'Rules.swift:42:17 RelationalOperatorReplacement'
swift-mutator run-without-mutating muter-mappings.json --mutant 'Sources/Foo/Rules.swift:42:17 RelationalOperatorReplacement'
```

At a place where only one mutant is, `path:line` or `path:line:column` alone is enough; where two
operators mutate the same place, as `RelationalBoundary` and `RelationalOperatorReplacement` do at
`<`, the operator is needed.

It runs the baseline, then the mutant's tests with `stopAtFirstFailure` off, so the log names every
test that fails, and prints, in place of the report:

```
🔬 Sources/Foo/Rules.swift:42:17 RelationalOperatorReplacement (changed < to !=)
Switch: Rules_9c41…_RelationalOperatorReplacement_42_17_1388
Change:
  -42:         while i < rules.count {
  +42:         while i != rules.count {
Tests (log: /…/Foo_muter_logs/…/RelationalOperatorReplacement @ Rules.swift-42-17 9c41….log):
  ✘ Test errorsAreReported() recorded an issue at RulesTests.swift:12:9: Expectation failed
  …
Verdict: killed by errorsAreReported() (1 failed test), in 3.8 s
Mutated project kept, with the mutant switched off: /Users/me/Foo_mutant.noindex
To run its tests with it on:
  printf '%s\n' 'Rules_9c41…' > '/Users/me/Foo_mutant.active-mutant' && cd '/Users/me/Foo_mutant.noindex' && IS_MUTER_RUNNING=YES SWIFTMUTATOR_ACTIVE_MUTANT_FILE='/Users/me/Foo_mutant.active-mutant' /usr/bin/swift test
```

- **The change** is the mutant's line in your project's file, before and after. When that line
  can't be found, as for code that spans lines, or a plan's file that changed since the plan was
  made or that the plan doesn't record, as a plan in format 0 doesn't, it is the code the mutant
  changes, as the mutant records it.
- **The log** is printed whole up to 400 lines, and otherwise from its last 200; the log folder
  keeps it whole.
- **Exit status** is 0 whatever the verdict, which the results file records too, and
  `--fail-under` isn't checked: one mutant's score isn't the project's. A reference that
  doesn't read as a mutant is a usage error, 64. One that names no mutant exits with 255 and lists
  the mutants near it, ready to paste, whatever operator it names, and one that names several lists
  them. One of several mutants an operator makes at the same place is refused too: they share one
  switch, so none can be tested on its own, and the lists name such a place without a `--mutant`
  to paste. An absolute path may be spelled through a link, as `/tmp` is `/private/tmp`.
- **`run --mutant`** skips coverage, finds every mutant, and puts only that mutant's switch into a
  copy of its own, `<project>_mutant.noindex`, which it keeps for a look afterwards. A test plan's
  copy, and any fix in it, is left alone. `<project>_mutant.noindex` stays
  until the next `run --mutant`.
- **`run-without-mutating --mutant`** tests the plan's copy as it is, without rewriting it. The
  project is checked against the plan as for a whole run, but only a change to that mutant's file
  refuses it: one to a file with the plan's other mutants is only said.
- For an xcodebuild project, only the switch's environment variable is named, not a command.
- `--mutant` can't be given with `--operators`, `--skip-operators`, `--files-to-mutate`, `--exclude`, `--since`, `--shard`,
  `--sample`, `--resume` or `--reuse`. A run of one mutant prints no Continue line: the same command
  tests it again. Its reports, the one `-o` saves and those `report` makes of its results file,
  say its score isn't the project's, and the JSON report gives the mutant as `mutant`.
