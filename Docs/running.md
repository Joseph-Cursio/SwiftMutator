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
