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
  [Testing one mutant](../README.md#testing-one-mutant)).
- **A run leaves the copy alone.** The plan's copy is `<project>_plan.noindex`, and `swift-mutator
  run` tests in a copy of its own, so it never removes a fix in the plan's. Making the plan again
  replaces the copy, but refuses, with exit status 7, when a file with mutants in it differs from
  what the plan recorded, as after a fix by hand; `--discard-fixes` lets it remove the fix (see
  [Making the plan again](test-plan.md#making-the-plan-again)). A plan made by an earlier
  SwiftMutator keeps its `<project>_mutated.noindex` copy, which a later `run` still removes.
