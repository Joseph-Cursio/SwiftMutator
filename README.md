# SwiftMutator

[![CI](https://github.com/Joseph-Cursio/SwiftMutator/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Joseph-Cursio/SwiftMutator/actions/workflows/ci.yml)

Automated [mutation testing](https://en.wikipedia.org/wiki/Mutation_testing) for Swift.

SwiftMutator is based on [Muter](https://github.com/muter-mutation-testing/muter) by the Muter
contributors, and keeps its history; Muter's README there describes Muter, and this one describes
SwiftMutator. Muter is active again, with release 17 in November 2026: [Why a fork of
Muter](Docs/why-a-fork.md) compares the two as of 27 November 2026. SwiftMutator introduces small
changes (*mutants*) into your code, such as `==` becoming `!=` or a call being removed, and runs
your tests against each one. A mutant your tests don't catch shows a behavior your tests don't
check. The mutation score is the share of mutants caught: those a failed test or a crash killed, as
a percent of every mutant that built, truncated to a whole percent, so 50 of 75 is 66%. A mutant
that times out with no failure or crash in its log isn't caught, as
[timeouts](Docs/configuration.md#timeouts-are-run-again) explains.

[Docs/mutation_operators.md](Docs/mutation_operators.md) describes each operator, and
[Docs/mutation_score_vs_test_code_coverage.md](Docs/mutation_score_vs_test_code_coverage.md) how
the score differs from code coverage. [Behavior](#behavior) points to the specs that show exactly
what SwiftMutator does, as examples that run as tests.

## Contents

- Getting started: [Install](#install), [Build and run](#build-and-run),
  [Setting up](#setting-up), [Before a long run](#before-a-long-run),
  [Exit status](Docs/ci-checks.md#exit-status)
- Checks for CI: [Failing on a low score](Docs/ci-checks.md#failing-on-a-low-score),
  [Failing on new survivors](Docs/ci-checks.md#failing-on-new-survivors),
  [Failing on a score drop](Docs/ci-checks.md#failing-on-a-score-drop),
  [Failing on doubtful kills](Docs/ci-checks.md#failing-on-doubtful-kills)
- What gets mutated: [Mutants outside function bodies](Docs/what-gets-mutated.md#mutants-outside-function-bodies),
  [Code an `#if` leaves out](Docs/what-gets-mutated.md#code-an-if-leaves-out),
  [Mutants that don't compile](Docs/what-gets-mutated.md#mutants-that-dont-compile),
  [Leaving code out](Docs/what-gets-mutated.md#leaving-code-out), [Choosing the files](Docs/configuration.md#choosing-the-files),
  [Choosing the operators](Docs/configuration.md#choosing-the-operators)
- Running: [Time limits before the first mutant](Docs/running.md#time-limits-before-the-first-mutant),
  [When the baseline crashes](Docs/running.md#when-the-baseline-crashes), [Test plans](Docs/running.md#test-plans),
  [Testing one mutant](Docs/running.md#testing-one-mutant), [Progress](Docs/running.md#progress),
  [Workers and release mode](Docs/configuration.md#workers-and-release-mode),
  [Keeping the Mac awake](#keeping-the-mac-awake), [Stopping a run](#stopping-a-run)
- Results: [Reports](Docs/reports.md), [Triaging survivors](Docs/reports.md#triaging-survivors),
  [summary.json](Docs/reports.md#summaryjson), [Results file](Docs/results-and-logs.md#results-file)
- Less than a whole run: [Mutating only what a branch changed](Docs/partial-runs.md#mutating-only-what-a-branch-changed),
  [Splitting a run across machines](Docs/partial-runs.md#splitting-a-run-across-machines),
  [Testing a sample of the mutants](Docs/partial-runs.md#testing-a-sample-of-the-mutants),
  [Resuming a run](#resuming-a-run), [Reusing an earlier run](#reusing-an-earlier-run)
- Reference: [Configuration](Docs/configuration.md), [Running in CI](#running-in-ci),
  [Commands and flags](#commands-and-flags), [Behavior](#behavior), [Development](#development)

## Also look at swift-mutation-testing

If you're choosing a mutation tester for Swift, take a good look at
[swift-mutation-testing](https://github.com/ericodx/swift-mutation-testing) too. It isn't a fork
of Muter, and it's actively maintained: in October 2026 it had a new release most weeks, and each
of the four issues this project's maintainer reported to it
([#125](https://github.com/ericodx/swift-mutation-testing/issues/125),
[#135](https://github.com/ericodx/swift-mutation-testing/issues/135),
[#187](https://github.com/ericodx/swift-mutation-testing/issues/187),
[#188](https://github.com/ericodx/swift-mutation-testing/issues/188)) was closed within about a
day, three of them with a fix. It has things SwiftMutator doesn't, among them:

- on SwiftPM packages, recovery from mutants that don't compile, without giving up its shared
  build;
- a quality gate for CI: a minimum score, and no new survivors against a committed baseline;
- a SonarQube report.

Its default run uses three of its seven operators: logical operators, negated conditions and
swapped ternaries. So by default it doesn't replace relational operators, as in `==` becoming `!=`,
or remove calls, arithmetic or boolean literals. `--operator-tier experimental` runs all seven.
SwiftMutator runs its eleven by default.

SwiftMutator differs in how it keeps tests apart. Each of its workers tests in its own full
copy of the project, `.git` included, unless a run of the tests with no mutant on writes nothing
in the copy, when they usually share one (see [Workers and release mode](Docs/configuration.md#workers-and-release-mode)).
swift-mutation-testing tests in a sandbox whose unchanged
files are links to your project's files, so a test that rewrites one in place, such as a fixture,
changes your project, and a test that runs `git` can fail. On a package, its workers share that
sandbox, so tests that write files there at fixed paths can give false kills, and its workers share
the temporary directory, where each of SwiftMutator's has its own. On macOS, SwiftMutator gives each
worker's directly run Swift Testing tests their own `UserDefaults` (see Test bundles run directly);
swift-mutation-testing's workers share them ([#92](https://github.com/Joseph-Cursio/SwiftMutator/issues/92)).

swift-mutation-testing needs macOS 15 or later, and installs with Homebrew.
[Docs/smt-trial-2026-10.md](Docs/smt-trial-2026-10.md) compares the two tools as they were on
21 October 2026, on two packages. On the mutants both made, they gave the same verdict 97% of the
time. On the larger package, SwiftMutator was 6.6 times as fast, mostly because
swift-mutation-testing built 918 of its mutants one at a time; its v1.6.4, of 27 October, builds
fewer that way. On the small package, swift-mutation-testing was faster.

## Install

SwiftMutator has no release or Homebrew formula yet
([#121](https://github.com/Joseph-Cursio/SwiftMutator/issues/121)), so build it from source. That
needs Xcode 26.6 or later, the oldest CI tests, which runs on macOS 15.6 or later (see
[CONTRIBUTING.md](CONTRIBUTING.md#toolchain)); the binary it builds runs on macOS 13 or later:

```bash
git clone https://github.com/Joseph-Cursio/SwiftMutator.git
cd SwiftMutator
make install                          # builds in release and installs /usr/local/bin/swift-mutator
make install prefix=$(brew --prefix)  # or into Homebrew's bin
```

`make install` doesn't use `sudo`, so give a `prefix` you can write to if `/usr/local` isn't one.
`make uninstall`, with the same `prefix`, removes it. To run it without installing it:

```bash
swift build -c release --product swift-mutator
.build/release/swift-mutator --version
```

It tests SwiftPM packages and xcodebuild projects, for any platform xcodebuild tests on. Another
test command, such as `make` or `fastlane`, runs as it is, without coverage, workers or
`stopAtFirstFailure`. Only Swift files are mutated: Objective-C code is tested, never mutated.

`run`, `run-without-mutating` and `mutate-without-running` ask GitHub's API for SwiftMutator's
latest release as they start, and say whether there is a newer one. That is the only request
SwiftMutator makes itself, and it sends nothing about your code; your test command, such as
`swift test` resolving packages, may make its own. `--skip-update-check` skips it, as a CI job
should. SwiftMutator collects no analytics.

## Build and run

```bash
cd MyProject
swift-mutator init      # writes muter.conf.yml in the current project
swift-mutator run       # runs mutation testing
```

`swift-mutator` with no command is `swift-mutator run`. [Commands and flags](#commands-and-flags)
lists every command and flag, and `swift-mutator help <command>` prints a command's. From another
folder, name the project's with `--project-folder`, as `swift-mutator run --project-folder MyProject`
([#262](https://github.com/Joseph-Cursio/SwiftMutator/issues/262)); see
[Commands and flags](#commands-and-flags) for which paths are then whose.

A run tests in a copy of the project beside it, `<project>_mutated.noindex`, so a project has one
run at a time. `run` locks `<project>_mutated.lock`, and `mutate-without-running` and
`run-without-mutating` their plan's copy's lock (below), before they read, remove, copy or test
anything there. One started while
another holds the lock is refused, naming the process that holds it and the folder it runs in
when the lock file shows them, and leaves everything as it was. The lock has the name it had
before the copy's name ended in `.noindex`, so an older SwiftMutator, running in
`<project>_mutated`, and this one exclude each other too. This one names the older run's folder,
`<project>_mutated`, but an older one it refuses names its own, not `<project>_mutated.noindex`.
It exits with status 6: run the same command again once that run has ended. A test plan has a copy
of its own, `<project>_plan.noindex`, locked by `<project>_plan.lock`, as `run --mutant` has
`<project>_mutant.noindex`, so a run of the project and a run of its plan don't exclude each other,
and neither removes the other's copy. The lock goes when SwiftMutator exits, however it exits, so it never needs clearing; the
file stays, made with the permissions your umask gives new files, so anyone who can remove the copy
can lock it.

`swift-mutator mutate-without-running` writes a test plan without testing anything, and
`swift-mutator run-without-mutating` tests it (see [Test plans](Docs/running.md#test-plans)). `--mutant` tests one
mutant on its own (see [Testing one mutant](Docs/running.md#testing-one-mutant)).

### Setting up

`swift-mutator init`, in the project's folder, writes `muter.conf.yml` there with the test command
it guesses; `--project-folder <path>` writes it in another folder, for the project there. It leaves
a `muter.conf.yml` that is already there as it is, and says so, unless you add `--force`. It looks
only at the top of the folder, and takes the first of:

- an Xcode workspace, or else an Xcode project: `xcodebuild` with `-workspace` or `-project` and its
  file name, `-scheme`, and `-destination`. The scheme is the one `xcodebuild -list` names after the
  workspace or project, else the only one it lists, else the first, and `init` says when it
  guessed. The destination is an iPhone simulator of the newest iOS runtime, by version, for an iOS
  project, or else the first destination `xcodebuild -showdestinations` lists for that scheme. With
  two workspaces, or no workspace and two projects, it can't tell which one runs your tests, so it
  writes nothing, and says so;
- a `Package.swift`: `swift test`;
- otherwise, an empty `executable` and `arguments` to fill in.

A workspace or project in a folder below, such as an example app's, or a dependency's in
`.build/checkouts`, isn't looked at, so a package with one gets `swift test`. A package with an
Xcode project beside `Package.swift` gets an `xcodebuild` configuration: change it to `swift`, as
below ([#261](https://github.com/Joseph-Cursio/SwiftMutator/issues/261)). Run the command it wrote
yourself, from the project's folder, and check that it runs your tests and they pass.

The file holds every key, each under a comment that says what it does and its default.
`executable` and `arguments` are set, and every other key is commented out, with its default or an
example, so that removing its `# ` sets it. For a package, it starts:

```yaml
# SwiftMutator's configuration, written by `swift-mutator init`. Keep it at the project's root, and
# commit it. A key commented out is at its default: remove its `# ` to set it. SwiftMutator's
# Docs/configuration.md says more of each key.

# The program that runs your tests, such as /usr/bin/swift or /usr/bin/xcodebuild, or a script that
# runs them. It must be set.
executable: /usr/bin/swift

# What executable is given to run the tests. With xcodebuild they must include -destination, unless
# the destination key gives it, and mutants are tested on the first one; the workspace, project,
# scheme and destination keys are added to them. They must be set.
arguments:
- test

# swift or xcodebuild, for an executable whose file name is neither, such as a wrapper script.
# Default: from executable's file name.
# buildSystem: xcodebuild
```

For an iOS app, the arguments are:

```yaml
arguments:
- -project
- MyApp.xcodeproj
- -scheme
- MyApp
- -destination
- platform=iOS Simulator,name=iPhone 17 Pro
- test
```

[Configuration](Docs/configuration.md) says more of each key. `executable` is the full path on the Mac
that ran `init`. Commit the file rather than running `init` on each machine. A run in a project
with no `muter.conf.yml` tests with what `init` would write, and says so (see
[Configuration](Docs/configuration.md)), so you can try SwiftMutator before writing one.

#### Plugins and macros

Xcode asks you to trust each package plugin and macro before a build runs it, and until someone
has, xcodebuild fails the build. A run with no one at the Mac, as on CI, has no one to trust them.
`-skipPackagePluginValidation` skips that check for plugins, and `-skipMacroValidation` for macros:
the build then runs the plugins or macros without asking, so add these arguments only for packages
you trust. For an Xcode project, `init` adds each, after the scheme, when the project seems to use
what it is for, and says so:

- the plugin argument when a `project.pbxproj` names a plugin a target uses (a package product
  `plugin:<name>`), or a manifest has `.plugin(`;
- the macro argument when a `Package.resolved` names swift-syntax, which macro packages depend on,
  or a manifest has `.macro(`.

A manifest is a `Package.swift` or a version's own, such as `Package@swift-6.0.swift`. Files in
`.build` and `SourcePackages` are left out, as they are the dependencies' own. The guess can be
wrong either way: an argument for a check the build doesn't make changes nothing, and a
`Package.resolved` exists only once the packages have been resolved. For a project it missed, or a
`muter.conf.yml` written before `init` added them, add the arguments to `arguments` by hand.
`swift test` makes neither check, so a package's configuration doesn't get them.

### Before a long run

- **Warnings as errors.** A mutant can make code the compiler warns about, and with warnings as
  errors that is a build error: the mutants it is blamed on are taken out of the build, each such
  error costs a build, and one no mutant can be blamed for stops the run (see
  [Mutants that don't compile](Docs/what-gets-mutated.md#mutants-that-dont-compile)). For xcodebuild, add
  `SWIFT_TREAT_WARNINGS_AS_ERRORS=NO` to `arguments`; for `swift test`, leave `-warnings-as-errors`
  out of them.
- **Linters in the build.** Each mutated file starts with `// swiftlint:disable all`, yet a SwiftLint
  build phase still runs on every build of the copy, which costs time and can fail the build, as
  `--strict` does with a rule against blanket disables. So for xcodebuild SwiftMutator turns SwiftLint
  off in the copy's build phases, never in your project, and says which: only the command that runs
  it, `swiftlint` by name or path, or through `xcrun`, `mint run`, `swift run`, `mise exec`, `env` and
  the like, gets `: ` before it, the shell's command that does nothing and succeeds, so the rest of
  the script, such as an `if which swiftlint` guard, still runs. `:` still opens the command's
  redirections, and a `tee` after it still runs, so a report SwiftLint wrote, as with `> lint.json`,
  is left empty: a later command that reads it can fail. A phase that names SwiftLint in no command
  SwiftMutator could turn off, as one that runs it from a script of its own or a variable, is named
  as one it may still run in.
  `keepSwiftLintPhases: true`, or `--keep-swiftlint-phases` for one run, keeps them all;
  `run-without-mutating` tests a plan's copy as `mutate-without-running` left it. SwiftLint's build
  tool plugins aren't turned off, nor is any other linter: one that fails the build on style can
  fail it on a mutant's code. Turn it off for the test command, such as with a scheme of its own.
- **Code outside the project.** SwiftMutator copies only the project's folder and makes mutants
  only there. A local package that a `Package.swift` names with `.package(path: "../Shared")` or
  that an Xcode project references as a local package, and an Xcode project or package that a
  workspace of yours references outside the folder, such as `../Other/Other.xcodeproj`, are built
  from where they are, unmutated. `run`, `mutate-without-running` and `run-without-mutating` each
  say so once, before anything is built:

  ```text
  ℹ️ Your project's build uses code outside its folder, which SwiftMutator doesn't copy, so it is built from where it is and gets no mutants:
    ../Other/Other.xcodeproj
    ../Shared
  Mutants are made only in the folder SwiftMutator runs in. To mutate that code too, run SwiftMutator from a folder that holds both, such as your repository's root, with arguments naming the project there, or move the code into the project.
  ```

  To mutate that code too, run SwiftMutator from a folder that holds both, with `muter.conf.yml`
  there and `arguments` naming the project in it, such as `--package-path App` for `swift test` or
  `-workspace App/App.xcworkspace` for xcodebuild. The copy is then of that whole folder. Only
  literal paths are followed, a workspace git ignores isn't read, and the projects a workspace
  references aren't read in turn.

  An absolute path names the same folder from the copy, so code in the project that a workspace or
  manifest names by one, such as a workspace reference to your own `.xcodeproj` with the location
  "Absolute Path", is built from your project too, and every mutant in it survives. The run warns of
  it once, with `⚠️ Your project names code in its own folder by an absolute path`. Name it by a
  relative path instead.
- **UI tests.** Every mutant runs the whole test command, so slow tests make a slow run. Start with
  the unit tests: a scheme or test plan without UI tests, `-skip-testing:` in xcodebuild's
  `arguments`, or `--skip` in `swift test`'s.
- **The score.** 100% is rarely reachable: some survivors no test can kill. Label them rather than
  chase them (see [Triaging survivors](Docs/reports.md#triaging-survivors)).

## Keeping the Mac awake

A whole-project run can take hours. On macOS, `run`, `run-without-mutating` and
`mutate-without-running`, resumed runs included, keep the Mac from going to sleep while it is idle,
on battery too, so `caffeinate` isn't needed. `pmset -g assertions` lists this as a
`PreventUserIdleSystemSleep` assertion named "SwiftMutator is running mutation tests". It ends with
the run, however the run ends, and for as long as Ctrl-Z has
[suspended](#stopping-a-run) the run, as nothing is running then.

The display can still sleep. Closing the lid still sleeps the Mac, and the run then makes no
progress until the Mac wakes. Linux is left as it is.

## Stopping a run

Press Ctrl-C once to stop a run and keep what it tested. SIGTERM, which `kill` sends, and SIGHUP,
which a closed terminal sends, stop it the same way. SwiftMutator then:

1. Stops the test runs under way and kills every process it started, so no test runner is left
   running. A test run that the stop ended is never recorded, so it can't count as a killed mutant.
   What it had written stays in `running/` in the log folder, as does the output of a run that had
   finished but wasn't recorded yet.
2. Says on standard error that it is stopping. Standard error reaches the terminal even when the
   same Ctrl-C has ended a `| tee`.
3. Ends `results.jsonl` with an `end` line whose `detail` names the signal, such as `"SIGINT"`, and
   writes the partial report described below.
4. Says on standard error how many mutants it tested, the mutation score so far, where the results
   file is, the `swift-mutator report` command that makes a report of them all from it, in any
   format, and the command that continues the run (see [Resuming a run](#resuming-a-run)). The
   commands are left out when no mutant has a result, or when the results file couldn't be written
   in full. A run of a test plan's command is `run-without-mutating` again, with the plan and
   `--resume`.
5. Removes its worker clones, `<project>_mutated_worker<n>.noindex`, the active-mutant files and
   activation markers beside the mutated project and the clones, what SwiftPM workers' runs left in
   their temporary directories, and an xcodebuild run's derived data,
   `<project>_mutated.DerivedData.noindex` and `<project>_mutated_worker<n>.DerivedData.noindex`,
   with its workers' `muter-worker<n>.xctestrun` files. The mutated project,
   `<project>_mutated.noindex`, is kept, as after a finished run. Last, it deletes the simulators an xcodebuild run made for its workers, named
   `swiftmutator-<project hash>-<pid>-<start>-w<n>`, which takes a few seconds when they are
   booted. A finished run deletes them the same way.
6. Exits by the same signal, so the shell sees status 130 for SIGINT, 143 for SIGTERM or 129 for
   SIGHUP, and a script or loop that runs SwiftMutator stops too.

A stop before the baseline has passed, or while the worker clones build or the timed test run runs
after it, has nothing to keep: the results file starts only after them all.

- **The partial report.** With `-o report.txt`, the mutants tested so far are reported in
  `report.partial.txt` beside it, in the format `-f` chose, and `-o report` gives `report.partial`.
  The stop never writes or removes `report.txt`, so a complete report from an earlier run is kept.
  A later run that finishes leaves an old partial report alone. Each report `--report` or
  `reports:` asks for gets its own beside it, in its own format, with `-o` or without:
  `markdown:summary.md` gives `summary.partial.md`. Without any of them there is no partial report:
  the summary and `results.jsonl` say what was tested, and `swift-mutator report` makes a report
  from `results.jsonl` in any format. If no mutant had finished, there is no partial report either.
- **Stopping at once.** Press Ctrl-C again, or send any second SIGINT, SIGTERM or SIGHUP, to stop at
  once. Ctrl-\\ (SIGQUIT) stops at once even as the first signal. SwiftMutator does the same by
  itself if stopping takes more than 30 seconds. It still kills every process it started, ends
  `results.jsonl` with an `end` line whose `detail` names the first signal, unless it had already
  written one, and exits by the first signal. But the partial report is there only if it had
  already written it, and worker clones, their active-mutant files, derived data and worker
  simulators can be left behind, as can a test process whose parent had already ended, which runs
  until its tests end. A SIGHUP after a first SIGHUP is ignored, because zsh sends two
  when its terminal closes: closing a terminal stops a run the same way as one Ctrl-C.
- **Suspending.** Ctrl-Z suspends SwiftMutator with every process it started, which the terminal's
  Ctrl-Z doesn't reach: each leads a process group of its own. `fg` or `bg` continues them all. No
  time limit counts the time suspended, and no test run's duration includes it, though a test that
  measures time itself can still see it pass. Under xcodebuild, a simulator runs the tests in a
  process of its own, which SwiftMutator didn't start, and doesn't suspend. A run that is
  stopping isn't suspended: it is about to end.
- **Leftovers.** The next `run` removes `<project>_mutated.noindex` and any worker clones,
  active-mutant files and `.DerivedData.noindex` and `.Activation.noindex` folders an earlier run left behind, such as one
  stopped at once, killed with SIGKILL, or crashed. It also removes what a SwiftMutator from before
  the `.noindex` names left under the names it gave them, `<project>_mutated` with any fix in it,
  `<project>_mutated_worker<n>`, the `.DerivedData` folders and the files beside them, so the first
  run after an upgrade leaves none of them. It holds the lock that SwiftMutator took, so it never
  touches a run of it still under way, and `run --mutant` removes only what runs of one mutant left.
  An older SwiftMutator doesn't know the `.noindex` names, so going back to one leaves them to
  remove by hand. The next xcodebuild run, before its baseline, deletes the worker
  simulators an earlier run of the project left, and those of any run, of any project, whose
  process has ended; a run of another project that is still under way keeps its own. Until then, a
  booted one holds memory. No other simulator is touched: only SwiftMutator's own are named
  `swiftmutator-<project hash>-…`.
  SwiftMutator can't handle SIGKILL or a crash itself, so once its tests start, it starts a watcher,
  `swift-mutator watch-test-processes`, which kills the test processes of a run that dies, as soon as
  it dies, and ends with SwiftMutator. If the watcher is killed too, as by `killall -9 swift-mutator`,
  the lock file lists them, and the next command to take the lock kills them before it removes or
  uses anything they run in, and names them in a warning. Either kill also takes what is left of
  each test process's process group, so a process whose parent had already ended goes too when it
  is in that group, as under a shell or a direct run; `swift test` starts its helpers in groups of
  their own, so there it takes only what `swift test` itself left. So does the kill at a time limit
  of the coverage run, the build for testing, or any other command SwiftMutator times.
- **`nohup` and scripts.** A signal that was ignored when SwiftMutator started stays ignored. So a
  run started with `nohup` outlives its terminal, and SIGINT and SIGTERM still stop it. In a script,
  a run started in the background with `&` ignores SIGINT: stop it with SIGTERM.
- **Errors.** When an error stops mutation testing, such as 5 build errors in a row, SwiftMutator
  writes the same summary and partial report, then shows the error and exits with status 4. A
  signal that comes after the error, such as a Ctrl-C while the worker clones are removed, doesn't
  hide it: SwiftMutator still shows the error, then exits by the signal.
- **Pipes.** SwiftMutator ignores SIGPIPE, so piping its output into `head`, or quitting a `less` it
  writes to, doesn't stop a run: it runs to the end and still writes its results file and report.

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
  [run again](Docs/configuration.md#timeouts-are-run-again): one that a stop, or a SwiftMutator from before reruns, left
  unconfirmed is tested again, and retesting can only raise the score. These are tested again:
  - build errors, including test runs that couldn't start, and
    [mutants that don't compile](Docs/what-gets-mutated.md#mutants-that-dont-compile);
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
  project: see [The test plan](Docs/test-plan.md#resuming-a-run-of-the-plan).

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
an error: nothing was tested ([Exit status](Docs/ci-checks.md#exit-status)). A project file that changes while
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
[Resuming a run of a test plan](Docs/test-plan.md#resuming-a-run-of-the-plan)). `-o`, `--report`
and `--write-baseline` can't name the results file itself. `--force-resume` and `--resume-ignoring` work only with `--resume`; without it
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
  there the glob matches the copy's files (see
  [Resuming a run of the plan](Docs/test-plan.md#resuming-a-run-of-the-plan)).
- **Which files count.** The files git lists in your project, tracked ones and untracked ones that
  aren't ignored, plus every Swift file and `.swift-version`, and the root `Package.resolved`, ignored
  or not. Outside a git repository, or in a folder that its repository ignores, every file. Build
  products, such as `.build`, never count, and nor does the configuration file the run loads, such as
  `muter.conf.yml`: its settings are compared one by one, as the table above says.
  [Project](Docs/results-file.md#project) has the details.
- **Local packages outside the project count too.** SwiftMutator copies only your project, so a
  package that a `Package.swift` names with `.package(path: "../Core")`, or an Xcode project with a
  local package reference, is built from where it is, as it is then. Its files count under their
  path from the project, such as `../Core/Sources/Core/Core.swift`. Only literal paths are followed.
  Nothing else outside the project counts, such as sources an Xcode project references there, or a
  project a workspace references there: after changing a file like that, which a test can read,
  start a new run rather than resume.
- **A waiver is your call.** Mutants in a changed Swift file are always tested again, but a change
  can also change the results of mutants elsewhere: a test file, a fixture a test reads, or a source
  file the mutated code calls. Waive only files that no test's result depends on.

## Reusing an earlier run

`run --reuse` starts a new run from an earlier run's results, so a run after a small change tests
only what the change can affect ([#71](https://github.com/Joseph-Cursio/SwiftMutator/issues/71)).
It takes the earlier run's results file, or a log folder of any of its sessions, finished or not,
and writes a results file of its own in its own log folder: the earlier file is only read. Given more
than once, it takes every shard's file of a split run (see
[Splitting a run across machines](Docs/partial-runs.md#splitting-a-run-across-machines)).

```
swift-mutator run --skip-coverage -o report.txt --reuse '/…/Oct 31, 2026 at 7:08 PM/results.jsonl'
♻️ Reusing the results in /…/results.jsonl: 1816 results still hold, so 647 mutants are left to test (9 timeouts, 638 as test files changed).
ℹ️ 1 test file changed, so every survivor in a target it can reach is tested again, and every kill there that no unchanged test still holds.
```

It checks the earlier run as a resume does (see [When a resume is refused](#when-a-resume-is-refused)),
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
  and no glob lets its removal through. A local package's own tests, outside the project, are left
  out: the project never builds them. In an Xcode project, adding or removing a test file changes
  `project.pbxproj`, which isn't a test file, so every result is tested again.
- **The package's targets.** In a SwiftPM package, a change to a Swift file that a library,
  executable or test target compiles reaches a mutant only if one test can run both: the mutant's
  target depends on the changed file's, at any depth, or a test target of the package depends on
  both. So after a change to one target, only the results of the targets tested with it are tested
  again. SwiftMutator asks `swift package describe` for the targets, in the copy, and follows the
  products of local packages in the project. Every result counts as reached by:
  - a change to any other file: `Package.swift`, `Package.resolved`, a resource or fixture, a macro's
    or a plugin's file, a file two targets compile, or a removed file, which no target lists any more;
  - any change, for a mutant in a file no such target compiles alone;
  - any change, in an Xcode project, or when describe fails.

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
  tested ([Mutant](Docs/results-file.md#mutant)), and their logs are copied into the new log folder.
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
  ([Docs/reuse-2026-10.md](Docs/reuse-2026-10.md)). On the slow tier's 1,128 mutants, the package's
  targets cut a reuse after a test change from 98.2 min to 77.8 min, keeping 891 results instead of
  633, and kept 365 after a change to the CLI's source, where every result was tested again before
  ([Docs/reuse-targets-2026-11.md](Docs/reuse-targets-2026-11.md)).
- **Another machine's results.** A results file from another Mac or a CI runner can be reused. Paths
  into the project in the configuration, such as an `executable` that is a script in it, are compared
  as moved with the project, as for a resume (see
  [When a resume is refused](#when-a-resume-is-refused)); a path outside it, such as a toolchain in
  another user's home, still refuses. A SwiftMutator built at another path has another SHA-256, so it
  needs `--force-reuse`. The logs are copied from the log folders the file's header names, or else
  from folders of the same names beside the results file's own, where a copy of the whole
  `_muter_logs` folder puts them.
- **A run of a test plan** reuses an earlier run of a plan with `run-without-mutating --reuse`, even
  after the plan was made again of changed sources. It compares the plan's copy with the copy that
  run tested, not your project (see
  [Reusing a run of the plan](Docs/test-plan.md#reusing-a-run-of-the-plan)). `run --reuse` of a
  plan's run, and `run-without-mutating --reuse` of a run without a plan, are refused with status 5.

## Running in CI

SwiftMutator has no release yet ([#121](https://github.com/Joseph-Cursio/SwiftMutator/issues/121)),
so a CI job builds it from source, at a commit it pins. The workflow below does that once and keeps
the binary in the cache. On a pull request it mutates only the Swift files the pull request
changed, and fails on survivors it adds. On the main branch it mutates the whole project, checks
the score, and writes a new baseline file for pull requests to compare with. Either way it saves
its reports and results before it fails the job.

### The workflow

Save it as `.github/workflows/mutation-testing.yml`, with your project's `muter.conf.yml`
committed. It assumes the package is at the repository's root.

```yaml
name: Mutation testing

on:
  pull_request:
    branches: [main]
  push:
    branches: [main]
    paths-ignore: [muter.baseline.yml]
  workflow_dispatch:

permissions:
  contents: read

concurrency:
  # A newer push to a pull request cancels its older run. Runs on main each get a group of their own.
  group: ${{ github.workflow }}-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
  cancel-in-progress: true

defaults:
  run:
    shell: bash # bash --noprofile --norc -eo pipefail

env:
  # A commit of SwiftMutator's main branch. Change it to upgrade.
  SWIFTMUTATOR_REF: ce724fe448987f076918fa1ba70182b22c61a99d

jobs:
  mutation-testing:
    runs-on: macos-26
    timeout-minutes: 120
    permissions:
      contents: read
      security-events: write # for upload-sarif
      actions: read # for upload-sarif, in a private repository with Code Security
    steps:
      - name: Check out
        uses: actions/checkout@v7
        with:
          persist-credentials: false
          fetch-depth: 0 # --since needs the base branch's history

      - name: Set up
        run: |
          echo "$RUNNER_TEMP/swiftmutator-bin" >> "$GITHUB_PATH"
          # SwiftMutator keeps its logs beside the project: here, beside the checkout.
          echo "MUTER_LOGS=$(dirname "$PWD")/$(basename "$PWD")_muter_logs" >> "$GITHUB_ENV"
          echo "OUT=$RUNNER_TEMP/mutation" >> "$GITHUB_ENV"

      - name: Restore SwiftMutator
        id: swiftmutator
        uses: actions/cache/restore@v6
        with:
          path: ${{ runner.temp }}/swiftmutator-bin
          key: swiftmutator-${{ runner.os }}-${{ runner.arch }}-${{ env.SWIFTMUTATOR_REF }}

      - name: Build SwiftMutator
        if: steps.swiftmutator.outputs.cache-hit != 'true'
        timeout-minutes: 20
        run: |
          src="$RUNNER_TEMP/swiftmutator-src"
          git init -q "$src"
          git -C "$src" fetch -q --depth 1 https://github.com/Joseph-Cursio/SwiftMutator.git "$SWIFTMUTATOR_REF"
          git -C "$src" checkout -q FETCH_HEAD
          swift build --package-path "$src" -c release --product swift-mutator
          mkdir -p "$RUNNER_TEMP/swiftmutator-bin"
          cp "$src/.build/release/swift-mutator" "$RUNNER_TEMP/swiftmutator-bin/"

      - name: Save SwiftMutator
        if: github.event_name != 'pull_request' && steps.swiftmutator.outputs.cache-hit != 'true'
        uses: actions/cache/save@v6
        with:
          path: ${{ runner.temp }}/swiftmutator-bin
          key: ${{ steps.swiftmutator.outputs.cache-primary-key }}

      - name: Run mutation testing
        id: mutate
        timeout-minutes: 90
        run: |
          args=(--skip-update-check
            -f html -o "$OUT/report.html"
            --report "markdown:$OUT/summary.md"
            --report "sarif:$OUT/mutants.sarif"
            --max-doubtful-kills 0)
          # A missing baseline file is refused, so the first runs go without one,
          # and a run started by hand only writes a new one.
          compare=false
          if [ -f muter.baseline.yml ] && [ "$GITHUB_EVENT_NAME" != workflow_dispatch ]; then
            compare=true
          fi
          if $compare; then
            args+=(--baseline muter.baseline.yml)
          fi
          if [ "$GITHUB_EVENT_NAME" = pull_request ]; then
            args+=(--since "origin/$GITHUB_BASE_REF")
          else
            args+=(--fail-under 80 --write-baseline muter.baseline.yml)
            if $compare; then
              args+=(--max-score-drop 2)
            fi
          fi
          swift-mutator run "${args[@]}" && status=0 || status=$?
          echo "status=$status" >> "$GITHUB_OUTPUT"

      - name: Collect results
        id: collect
        if: always()
        run: |
          mkdir -p "$OUT/logs"
          # A log folder is named for when its run started, as "Nov 8, 2026 at 1:43 PM", and
          # upload-artifact refuses a path with a colon, so each is copied under a name without one.
          shopt -s nullglob
          for dir in "$MUTER_LOGS"/*/; do
            name=$(basename "$dir")
            cp -R "$dir" "$OUT/logs/${name//[^A-Za-z0-9._-]/_}"
          done
          if [ -f "$OUT/mutants.sarif" ]; then
            echo "sarif=true" >> "$GITHUB_OUTPUT"
          fi
          if [ -f "$OUT/summary.md" ]; then
            cat "$OUT/summary.md" >> "$GITHUB_STEP_SUMMARY"
          elif [ -f "$OUT/summary.partial.md" ]; then
            echo "The run stopped before it finished. What it tested:" >> "$GITHUB_STEP_SUMMARY"
            cat "$OUT/summary.partial.md" >> "$GITHUB_STEP_SUMMARY"
          else
            echo "SwiftMutator wrote no report. Its step's log says why." >> "$GITHUB_STEP_SUMMARY"
          fi
          if [ -n "$(git status --porcelain -- muter.baseline.yml)" ]; then
            cp muter.baseline.yml "$OUT/"
            echo "muter.baseline.yml changed. The artifact holds the new one, to commit." >> "$GITHUB_STEP_SUMMARY"
          fi

      - name: Upload alerts to code scanning
        if: always() && steps.collect.outputs.sarif == 'true' && github.ref == 'refs/heads/main'
        uses: github/codeql-action/upload-sarif@v4
        with:
          sarif_file: ${{ runner.temp }}/mutation/mutants.sarif
          category: mutation-testing

      - name: Upload reports and results
        if: always()
        uses: actions/upload-artifact@v7
        with:
          name: mutation-testing-attempt-${{ github.run_attempt }}
          path: ${{ runner.temp }}/mutation/
          if-no-files-found: ignore
          retention-days: 14

      - name: Fail on SwiftMutator's exit status
        if: always()
        env:
          STATUS: ${{ steps.mutate.outputs.status }}
        run: |
          case "$STATUS" in
            0) exit 0 ;;
            "") echo "::error::SwiftMutator didn't run to the end: an earlier step failed, or its step timed out or was cancelled."
                exit 1 ;;
            2) echo "::error::A check failed: the score, new survivors, the score drop or doubtful kills. The job summary says which." ;;
            3) echo "::error::The tests failed with no mutant on, or ran past buildTimeout. Nothing was tested." ;;
            4) echo "::error::An error stopped mutation testing partway. The results so far are in the artifact." ;;
            8) echo "::error::SwiftMutator refused muter.baseline.yml. Its step's log lists why." ;;
            *) echo "::error::SwiftMutator exited with $STATUS. See Exit status in its README." ;;
          esac
          exit "$STATUS"
```

### What the workflow does

- **Building SwiftMutator.** It fetches the one commit `SWIFTMUTATOR_REF` names and builds the
  release product, as [Install](#install) does. On `main` and on a run started by hand it saves the
  binary in the cache right after the build, under a key holding that commit, whatever the run's
  result, so that pull requests and later runs restore it and skip the build. A pull request doesn't
  save it, as its cache would be visible to that pull request alone. The source and the binary are
  in the runner's temporary folder, never in the checkout: a whole run copies the project, and
  `--since` counts new files git doesn't ignore as changed. Pin a full commit SHA; this repository
  has no tags of its own yet.
- **`--skip-update-check`.** Each run's first step asks GitHub's API for SwiftMutator's latest
  release, and says whether there is a newer one. A CI job has nothing to do with the answer, so the
  flag skips the request. When the request fails, the run goes on anyway.
- **Where SwiftMutator writes.** The copy it tests in, `<project>_mutated.noindex`, and its log
  folder, `<project>_muter_logs`, are beside the folder the command runs in, so on GitHub's runners
  they are beside the checkout, in the folder above `$GITHUB_WORKSPACE`, and nothing is written in
  the checkout but what you ask for, such as the baseline file. The run's results file and
  `summary.json` are in a folder of the log folder named for when the run started, such as
  `Nov 8, 2026 at 1:43 PM/results.jsonl`, and the run prints the path. No flag names that folder,
  but a GitHub-hosted job starts on a fresh machine, so the log folder holds only this run's.
  upload-artifact refuses a path with a colon, so the workflow copies each folder under a name
  without one, such as `Nov_8__2026_at_1_43_PM`. On a self-hosted runner the folders pile up across
  jobs: set `keepLogFolders` (see [Results file](Docs/results-and-logs.md#results-file)). A run in the runner's checkout
  started by other means, such as by hand on its machine, while a job is testing exits with 6.
- **The reports** go to `$RUNNER_TEMP/mutation`, out of the project: the HTML report with `-o`, and
  the Markdown and SARIF reports with `--report`. A folder on a report's path is made, and a
  relative path would be the project's (see
  [Several reports, and the Markdown report](Docs/reports.md#several-reports-and-the-markdown-report)). A run
  stopped partway writes `report.partial.html`, `summary.partial.md` and `mutants.partial.sarif`
  instead (see [Stopping a run](#stopping-a-run)). A pull request that changed no Swift file to
  mutate writes no report or results file, and passes.
- **The job summary** gets the Markdown report, or the partial one with a line that says so. Its
  Checks section gives the verdicts of `--fail-under`, `--baseline`, `--max-score-drop` and
  `--max-doubtful-kills`.
- **Code scanning** gets the SARIF report of the whole run on `main` alone. GitHub closes, as
  fixed, each alert that the latest upload to a branch leaves out, so a pull request's report, of
  only the files it changed, would close every other survivor's alert (see
  [The Stryker and SARIF reports](Docs/reports.md#the-stryker-and-sarif-reports)). Its paths are relative to the
  root of the git work tree, as code scanning reads them, so a package in a folder of its
  repository has that folder in its paths. A pull request from a fork has no
  `security-events: write`, which is one more reason to upload on `main` only. In a private
  repository code scanning needs GitHub Code Security; without it upload-sarif fails the job, so
  remove the step and the two permissions it needs (`security-events: write`, `actions: read`).
- **The artifact** holds the reports, the copied log folders with `results.jsonl`, `summary.json`
  and the logs the run kept, and the new baseline file when it changed. `swift-mutator report`
  makes any report from that `results.jsonl` (see [Results file](Docs/results-and-logs.md#results-file)).
- **The exit status.** The run's step records SwiftMutator's status and passes, so that every
  step after it runs with the run's results, and the last step fails the job with that status
  (see [Exit status](Docs/ci-checks.md#exit-status)):

  | Status | The job | What to do |
  |---|---|---|
  | 0 | passes | Nothing: the checks passed, or there was nothing to mutate |
  | 2 | fails | A check failed: the summary's Checks section says which |
  | 3 | fails | The tests failed with no mutant on, or ran past `buildTimeout`: nothing was tested |
  | 4 | fails | An error stopped the run partway, such as 5 build errors in a row: see its log |
  | 8 | fails | `muter.baseline.yml` was refused: its log lists why |
  | 130, 143 | fails | The run was stopped, as by a cancelled job |
  | 64, 255 | fails | A usage error, or another error, such as a configuration that doesn't parse |

  The workflow doesn't use `--resume`, `--reuse` or a test plan, so it never sees 5 or 7, and a
  fresh runner has no other run to hold the lock, which gives 6.
- **The checks on a pull request.** `--since origin/<base>` mutates the Swift files that changed
  since the merge base, after the excludes and the coverage filter (see
  [Mutating only what a branch changed](Docs/partial-runs.md#mutating-only-what-a-branch-changed)). `--baseline` fails
  it on a survivor it adds, and `--max-doubtful-kills 0` on a kill that only a suspect test made or
  whose code never ran, which points to a flaky test (see
  [Failing on doubtful kills](Docs/ci-checks.md#failing-on-doubtful-kills)). It leaves out `--max-score-drop`, which
  a `--since` run doesn't compare, and `--fail-under`, which would check the score of the changed
  files alone: a pull request that touches one file with weak tests would fail. A `failUnder` in
  `muter.conf.yml` still applies there.
- **The checks on `main`.** The whole run checks `--fail-under 80`, and, once there is a baseline
  file, the same `--baseline` and `--max-doubtful-kills 0` a pull request does over the whole
  project, and `--max-score-drop 2`, as a pull request can lower the score without adding a
  survivor (see [Failing on a score drop](Docs/ci-checks.md#failing-on-a-score-drop)). A pull request that changes
  only tests mutates nothing and passes, so a survivor its change makes shows up here. Choose the
  numbers for your project: flaky tests move a score a point or two between runs and turn a kill
  into a survivor now and then; add `--max-new-survivors <n>` here to allow for that. These fail
  after the merge, so they say when to look, not what to block.
- **The baseline file.** `--write-baseline muter.baseline.yml` replaces the file at the end of each
  whole run, checks or no checks, and the job summary says when it changed. The job doesn't push:
  commit the artifact's file, by hand or with a step of your own. Until the first one is committed,
  pull requests run without `--baseline`, as a missing file would be refused with 8. That is why
  the workflow gives the checks as flags: a `baseline` key in `muter.conf.yml` would apply to every
  run, the first ones and the one started by hand included, and no flag turns it off. A pull request
  that changes what the file's scope records, such as `exclude`, `operators` or `arguments` in
  `muter.conf.yml`, is refused with 8 too, until a whole run with the new configuration writes a
  new file: run the workflow on its branch by hand (`workflow_dispatch`), and commit the file from
  its artifact. A run started by hand compares with no baseline file and only writes a new one, so
  the old file doesn't refuse it; the same run on `main` replaces the file after an upgrade of
  `SWIFTMUTATOR_REF` that changes what the scope records, as one that adds an operator does. A
  push that changes only the baseline file doesn't start a run. Give pull requests and `main` the
  same flags that change the scope, such as `--skip-coverage`, `--operators` and `--exclude` (see
  [Failing on new survivors](Docs/ci-checks.md#failing-on-new-survivors)).
- **The configuration** is the committed `muter.conf.yml`. `init` writes the test command's full
  path in `executable`, such as `/usr/bin/swift`, which has to exist on the runner too; the
  baseline file doesn't compare it. To test with another Xcode than the runner's default, set
  `DEVELOPER_DIR`, as this repository's [ci.yml](.github/workflows/ci.yml) does. An Xcode project
  that uses package plugins or macros needs `-skipPackagePluginValidation`, `-skipMacroValidation`
  or both in `arguments`, as no one on the runner can trust them (see
  [Plugins and macros](#plugins-and-macros)).
- **The log.** Standard output isn't a terminal, so the run prints a line as each mutant finishes,
  with the counts so far and the time left, in place of the progress bar (see
  [Progress](Docs/running.md#progress)). By default a SwiftPM project tests as many mutants at once as half the
  runner's processors, at most 4, and a run that tests several at once says how many.
  `--workers` sets another count (see [Workers and release mode](Docs/configuration.md#workers-and-release-mode)).
- **Sleep.** The run keeps a Mac from sleeping by itself (see
  [Keeping the Mac awake](#keeping-the-mac-awake)), which a self-hosted Mac may need.

### Long runs in CI

The job allows 120 minutes and the run's step 90 of them, so the steps after it have time to
save what it tested. A GitHub-hosted job can run for at most 6 hours. A whole run takes as long as
its mutants do: measure it once with `workflow_dispatch` on `main`, and set the limits from that.
A pull request's `--since` run is much shorter; `--changed-lines` shortens it again (see
[Mutating only what a branch changed](Docs/partial-runs.md#mutating-only-what-a-branch-changed)). Every result is in
`results.jsonl` as soon as its mutant is tested, so a run stopped by the step's limit keeps what it
tested, and the artifact has it.

When a whole run is too long for one job:

- **Run it less often**, on a `schedule` instead of on every push to `main`. The baseline file is
  then as old as the last scheduled run.
- **Split it** with `--shard k/n`, one job per shard in a matrix, and merge the shards in a job
  after them (see [Splitting a run across machines](Docs/partial-runs.md#splitting-a-run-across-machines)). Each
  shard job runs `swift-mutator run --skip-update-check --shard ${{ matrix.shard }}/4` and uploads
  its `results.jsonl`, allowing for none, as a shard with no mutant writes none. The merging job
  checks out the project, downloads them all, and gives them to `swift-mutator report`, with the
  checks and reports the whole run had: `--fail-under`, `--baseline`, `--max-score-drop`,
  `--max-doubtful-kills`, `--write-baseline` and `--report`, each as a flag: `report` reads no
  configuration, and never the gate keys a results file recorded. The shard jobs check none of
  those flags. With `baseline` and its keys in `muter.conf.yml`, though, each shard gates its own
  part, as a `--baseline` run of one shard does: it exits with 8 as it starts if the file is
  missing or of another scope, and with 2 at its end on a new survivor among the mutants it tested
  or more doubtful kills than `maxDoubtfulKills` allows, and says its score isn't compared, which
  only a whole run's is. A refusal, 8, stops every shard alike before it tests anything, so there is
  nothing to merge. A shard that exits with 2 has its results, but by GitHub's defaults its failed
  job cancels the other shards still running, and the merging job, which `needs` them, is skipped.
  For the merging job to check the whole run, give the matrix `strategy: fail-fast: false`, have
  each shard record its status and upload its `results.jsonl` before failing, as the workflow above
  does with `if: always()`, and give the merging job `if: ${{ !cancelled() }}`. To keep the shards
  ungated, keep the gates out of `muter.conf.yml`, and give them to `report` alone as flags, as
  here.
  Every shard needs the same SwiftMutator build, which the cache gives them; build it in a job of
  its own before the matrix, so the shards don't each build it on a cache miss. An xcodebuild
  project's shards also need one destination, the one the baseline file was written with: pin it
  with the same `--destination` in every job.

### Muter's CI one-liner

Muter's README suggested passing the files the last commit changed to `--files-to-mutate`:

```sh
swift-mutator --files-to-mutate "$(git diff --name-only HEAD~1 HEAD -- '*.swift' | paste -sd, -)"
```

Use `--since origin/<base>` instead. The one-liner has these problems in CI:

- **It can mutate the whole project.** `actions/checkout` fetches one commit by default, so
  `HEAD~1` doesn't exist: git fails, the list is empty, and an empty `--files-to-mutate` is no
  list, so the run mutates every file. So does a commit that changed no Swift file. `--since`
  needs `fetch-depth: 0`, fails with 255 on a ref git doesn't know or a history with no merge
  base, and exits with 0 at once when no Swift file changed.
- **It sees only the last commit.** On a push of several commits it misses all but the last. A
  pull request's checkout is a merge commit whose parent is the base branch, so there it sees
  the whole change, but only with a deeper fetch. `--since` compares the working tree with the
  merge base, so every commit on the branch counts, and so do uncommitted and new files.
- **A change to tests alone fails.** When every file in the list is a test file, a manifest or
  excluded, `--files-to-mutate` stops with an error, 255, as it found no file to mutate. Its
  removed files are said to name no Swift file. `--since` leaves out removed files, says that the
  excludes left nothing, and exits with 0.
- **`--since` does more.** `--changed-lines` narrows it to the changed lines, its results file
  records the merge base, so a resume checks it, and the reports say which ref the code changed
  since.

## Commands and flags

`swift-mutator <command> [flags]`. `run` is the default, so `swift-mutator --workers 4` is
`swift-mutator run --workers 4`. `swift-mutator help <command>`, or `-h` or `--help` after it,
lists a command's flags, and `--version` prints SwiftMutator's version. A flag the command doesn't
take, a value it can't read, or two flags that can't go together is a usage error, which exits with
64 before anything runs; the message names the flag. The rows below say what each flag does in one
line, and link to the section that explains it.

A flag that names a configuration key, such as `--workers` for `mutationTestWorkers`, takes its
place for one run, except `--exclude` and `--exclude-calls`, which add to `exclude` and
`excludeCalls`, and a resume compares it as it does the key (see [Configuration](Docs/configuration.md)).
Every key but `executable` and `arguments` has one. A relative path is the current folder's, except,
with `--project-folder`, those that pick files in the project, as the next paragraph says. In the
paths of reports and baseline files, a leading `~` is your home folder even after `=` or in quotes,
where a shell doesn't expand it.

`--project-folder <path>` runs a command as if it were given in that folder, except for the paths
on the command line: `--project-folder`'s own, `-c`, `-o`, `--report`, `--baseline`,
`--write-baseline`, `--resume`, `--reuse` and `run-without-mutating`'s plan stay the current
folder's. The paths that pick files in the project stay the project's: `--files-to-mutate`,
`--exclude`, the `--resume-ignoring`, `--reuse-ignoring` and `--plan-ignoring` globs, `--mutant`'s
path, and the `exclude` and `reports` keys. So do `muter.conf.yml` and `muter.triage.yml` when no
flag names them, and the copy and the log folder go beside the project. A path that isn't a folder
is a usage error. A Continue line repeats the command as given, so run it from the same folder.

### run

Mutates the Swift project in the current folder, or in `--project-folder`'s, and tests each mutant:
in a copy beside it, `<project>_mutated.noindex`, with the configuration in `muter.conf.yml`, which
`init` writes. It prints a report, or saves it with `-o`, and saves every result in a results file
as it goes (see [Results file](Docs/results-and-logs.md#results-file)). Its exit status says how it ended (see
[Exit status](Docs/ci-checks.md#exit-status)).

| Flag | Meaning | Default |
|---|---|---|
| `--files-to-mutate <path>` | Only mutate these files, folders or globs; comma-separated or repeated ([Choosing the files](Docs/configuration.md#choosing-the-files)) | Every file discovery finds |
| `--exclude <pattern>` | Add an `exclude` entry for this run; `!` in front keeps what it matches. Repeatable ([Choosing the files](Docs/configuration.md#choosing-the-files)) | `exclude` alone |
| `--exclude-calls <name>` | Add an `excludeCalls` entry for this run: `RemoveSideEffects` never removes calls of that name. Repeatable ([Configuration](Docs/configuration.md)) | `excludeCalls` alone |
| `--coverage-threshold <percent>` | Leave out the files whose share of lines the tests ran is at or below this, from 0 to 100 ([Choosing the files](Docs/configuration.md#choosing-the-files)) | `coverageThreshold`, else 0 |
| `--operators <name>…` | Only use these operators, space-separated, over both keys ([Choosing the operators](Docs/configuration.md#choosing-the-operators)) | `operators`, else all |
| `--skip-operators <name>…` | Leave these operators out, in place of `skipOperators` ([Choosing the operators](Docs/configuration.md#choosing-the-operators)) | `skipOperators` |
| `--since <ref>` | Only mutate the Swift files changed since the merge base of the ref and HEAD ([Mutating only what a branch changed](Docs/partial-runs.md#mutating-only-what-a-branch-changed)) | Every file |
| `--changed-lines` | With `--since`, only the lines the change added or changed ([Mutating only what a branch changed](Docs/partial-runs.md#mutating-only-what-a-branch-changed)) | Off |
| `--shard <k/n>` | Only test shard k of n, n at most 1000 ([Splitting a run across machines](Docs/partial-runs.md#splitting-a-run-across-machines)) | `1/1`, the whole run |
| `--sample <N>` | Only test a sample of about N mutants, 1 or more ([Testing a sample of the mutants](Docs/partial-runs.md#testing-a-sample-of-the-mutants)) | Every mutant |
| `--seed <S>` | With `--sample`, the seed that chooses the sample; needed with `--shard` or `--resume` ([Testing a sample of the mutants](Docs/partial-runs.md#testing-a-sample-of-the-mutants)) | Chosen and printed |
| `--mutant <mutant>` | Test only this mutant, `path:line[:column] [Operator]`, and print its log and verdict ([Testing one mutant](Docs/running.md#testing-one-mutant)) | None |
| `-c`, `--configuration <path>` | A configuration file whose name ends in `.yml`, or a folder that holds `muter.conf.yml`; any other path is read as a folder; the project is still the current folder, or `--project-folder`'s ([Configuration](Docs/configuration.md)) | `muter.conf.yml` in the project's folder |
| `--project-folder <path>` | Test the project in this folder; other paths on the command line stay the current folder's; no configuration key ([Commands and flags](#commands-and-flags)) | The current folder |
| `--skip-coverage` | Don't gather coverage, so code no test runs is mutated too ([Choosing the files](Docs/configuration.md#choosing-the-files)) | Coverage on |
| `--skip-update-check` | Don't ask GitHub for a newer SwiftMutator release before the run ([Install](#install)) | Check on |
| `--verbose` | List the Swift files found, and how many mutants each file has ([Progress](Docs/running.md#progress)) | Off |
| `--quiet` | Print only warnings, errors and the summary, with no banner, progress or notices; no configuration key ([Progress](Docs/running.md#progress)) | Off |
| `--build-timeout <seconds>` | Limit each build and baseline before the first mutant, above 0 and at most 86400 ([Time limits before the first mutant](Docs/running.md#time-limits-before-the-first-mutant)) | `buildTimeout`, else none |
| `--build-system <swift\|xcodebuild>` | Run the test command as this build system's, for a wrapper script whose file name isn't one ([Configuration](Docs/configuration.md)) | `buildSystem`, else from `executable`'s name |
| `--workspace <path>` | Open this Xcode workspace, relative to the project's folder, in place of `workspace`, `project` and any `-workspace` or `-project` in `arguments` ([xcodebuild's arguments](Docs/configuration.md#xcodebuilds-arguments)) | `workspace`, else `arguments` |
| `--project <path>` | Open this Xcode project, relative to the project's folder, in place of `workspace`, `project` and any `-workspace` or `-project` in `arguments` ([xcodebuild's arguments](Docs/configuration.md#xcodebuilds-arguments)) | `project`, else `arguments` |
| `--scheme <name>` | Build and test this scheme, in place of `scheme` and any `-scheme` in `arguments` ([xcodebuild's arguments](Docs/configuration.md#xcodebuilds-arguments)) | `scheme`, else `arguments` |
| `--destination <specifier>` | Test on this destination, in place of `destination` and every `-destination` in `arguments`; mutants are tested on the first. Repeatable ([xcodebuild's arguments](Docs/configuration.md#xcodebuilds-arguments)) | `destination`, else `arguments` |
| `--keep-log-folders <count>` | Keep this many runs' log folders, this run's included, at least 2 ([Results file](Docs/results-and-logs.md#results-file)) | `keepLogFolders`, else all |
| `--keep-swiftlint-phases`, `--no-keep-swiftlint-phases` | Keep SwiftLint running in the build phases of the copy's Xcode projects, or turn it off there ([Before a long run](#before-a-long-run)) | `keepSwiftLintPhases`, else off in the copy |
| `--workers <count>` | Test this many mutants at once, at least 1 ([Workers and release mode](Docs/configuration.md#workers-and-release-mode)) | `mutationTestWorkers`, else up to 4 for SwiftPM and for xcodebuild on a Mac whose tests no app hosts, up to 2 for xcodebuild on a simulator, 1 for others |
| `--timeout <seconds>` | Stop a mutant's test run after this long, above 0 and at most 86400 ([Configuration](Docs/configuration.md)) | `mutationTestTimeout`, else timed from your tests |
| `--stop-at-first-failure`, `--no-stop-at-first-failure` | Stop a mutant's test run at its first failed test, or don't; SwiftPM, and xcodebuild on a simulator or on a Mac whose tests no app hosts ([Stopping at the first failed test](Docs/configuration.md#stopping-at-the-first-failed-test)) | `stopAtFirstFailure`, else on |
| `--workers-share-build`, `--no-workers-share-build` | Let SwiftPM workers test from one build when they can, or give each a clone ([Workers and release mode](Docs/configuration.md#workers-and-release-mode)) | `workersShareBuild`, else share |
| `--one-worker-simulator`, `--no-one-worker-simulator` | Test one xcodebuild worker on a simulator of its own whenever the destination is one, or never ([One worker on a simulator of its own](Docs/configuration.md#one-worker-on-a-simulator-of-its-own)) | `oneWorkerSimulator`, else decided from the project |
| `--keep-all-logs`, `--no-keep-all-logs` | Keep every mutant's log, or only those its results line can't stand in for ([Results file](Docs/results-and-logs.md#results-file)) | `keepAllLogs`, else off |
| `--suspect-test-file-percent <percent>` | The share of the files with a kill, from 1 to 100, a test must fail in to be suspect ([Killing tests and suspect tests](Docs/results-and-logs.md#killing-tests-and-suspect-tests)) | `suspectTestFilePercent`, else 15 |
| `--suspect-test-minimum-files <count>` | How many files with a kill there must be, at least 1, before a test can be suspect ([Killing tests and suspect tests](Docs/results-and-logs.md#killing-tests-and-suspect-tests)) | `suspectTestMinimumFiles`, else 10 |
| `--control-run-every <count>` | Test this many mutants for each control run, 0 for none ([Control runs](Docs/results-and-logs.md#control-runs)) | `controlRunEvery`, else 100 |
| `--suspect-kill-reruns <count>` | Test this many kills again alone when only suspect tests failed for them, 0 for none ([Kills tested again alone](Docs/results-and-logs.md#kills-tested-again-alone)) | `suspectKillReruns`, else 100 |
| `--property-test-filter <filter>` | Test kills again with only the property tests this selects. Repeatable ([Example tests and property tests](Docs/results-and-logs.md#example-tests-and-property-tests)) | `propertyTestFilter`, else none |
| `--property-survivor-reruns <count>` | Test each survivor whose code ran again this many times with only the property tests, 0 for none ([Testing survivors again with the property tests](Docs/results-and-logs.md#testing-survivors-again-with-the-property-tests)) | `propertySurvivorReruns`, else none |
| `--property-survivor-rerun-limit <count>` | Test at most this many survivors again with the property tests, 0 for none ([Testing survivors again with the property tests](Docs/results-and-logs.md#testing-survivors-again-with-the-property-tests)) | `propertySurvivorRerunLimit`, else 100 |
| `-f`, `--format <format>` | The report's format: `plain`, `json`, `html`, `xcode`, `markdown`, `stryker` or `sarif` ([Reports](Docs/reports.md)) | `plain` |
| `-o`, `--output <path>` | Save the report to this file instead of printing it ([Reports](Docs/reports.md)) | Printed |
| `--report <format:path>` | Also save a report in another format, not `xcode`. Repeatable ([Several reports, and the Markdown report](Docs/reports.md#several-reports-and-the-markdown-report)) | `reports` |
| `--fail-under <percent>` | Exit with 2 when the score is below this, from 0 to 100 ([Failing on a low score](Docs/ci-checks.md#failing-on-a-low-score)) | `failUnder`, else none |
| `--baseline <path>` | Exit with 2 when more survivors are new against this baseline file than allowed, in place of `baseline` ([Failing on new survivors](Docs/ci-checks.md#failing-on-new-survivors)) | `baseline`, else none |
| `--max-new-survivors <count>` | With `--baseline` or `baseline`, how many new survivors pass, in place of `maxNewSurvivors` ([Failing on new survivors](Docs/ci-checks.md#failing-on-new-survivors)) | `maxNewSurvivors`, else 0 |
| `--max-score-drop <points>` | With `--baseline` or `baseline`, exit with 2 when the score falls more than this below the file's, in place of `maxScoreDrop` ([Failing on a score drop](Docs/ci-checks.md#failing-on-a-score-drop)) | `maxScoreDrop`, else not checked |
| `--max-doubtful-kills <count>` | Exit with 2 when more kills than this are doubtful, in place of `maxDoubtfulKills` ([Failing on doubtful kills](Docs/ci-checks.md#failing-on-doubtful-kills)) | `maxDoubtfulKills`, else not checked |
| `--write-baseline <path>` | Save the survivors of a whole run as a baseline file ([Failing on new survivors](Docs/ci-checks.md#failing-on-new-survivors)) | None |
| `--property-tests <glob>` | Split the kills between example tests and the property tests this matches. Repeatable ([Example tests and property tests](Docs/results-and-logs.md#example-tests-and-property-tests)) | `propertyTests` |
| `--resume <results>` | Continue a stopped run from its results file or log folder ([Resuming a run](#resuming-a-run)) | None |
| `--resume-ignoring <glob>` | With `--resume`, let changes to the files this matches through. Repeatable ([When a resume is refused](#when-a-resume-is-refused)) | None |
| `--force-resume` | With `--resume`, let a changed SwiftMutator, toolchain or SDK through ([When a resume is refused](#when-a-resume-is-refused)) | Off |
| `--reuse <results>` | Start a new run from an earlier run's results, testing only what may have changed ([Reusing an earlier run](#reusing-an-earlier-run)). Repeatable, for every shard's file of a split run ([Splitting a run across machines](Docs/partial-runs.md#splitting-a-run-across-machines)) | None |
| `--reuse-ignoring <glob>` | With `--reuse`, let changes to the files this matches through, never test files. Repeatable ([Reusing an earlier run](#reusing-an-earlier-run)) | None |
| `--force-reuse` | With `--reuse`, let a changed SwiftMutator, toolchain or SDK through ([Reusing an earlier run](#reusing-an-earlier-run)) | Off |

Some flags can't go together, and each refusal is a usage error:

- `--since` with `--files-to-mutate`, `--resume` with `--reuse`, `--quiet` with `--verbose`,
  `--workspace` with `--project`.
- `--mutant` with any other flag that chooses mutants or continues a run: `--operators`,
  `--skip-operators`, `--files-to-mutate`, `--exclude`, `--since`, `--shard`, `--sample`, `--resume`
  or `--reuse`.
- `--write-baseline` with a flag that tests only part of the project: `--mutant`, `--shard`,
  `--sample`, `--since` or `--files-to-mutate`.
- `--changed-lines` without `--since`, `--seed` without `--sample`, and `--resume-ignoring`,
  `--force-resume`, `--reuse-ignoring` and `--force-reuse` without their `--resume` or `--reuse`.
- Two reports at one path, among `-o`, `--report` and `--write-baseline`, or a report where
  another's partial report goes when a run stops.

`--max-new-survivors` and `--max-score-drop` without `--baseline` aren't a usage error for a run,
as `baseline` may give the file: with neither, the run refuses them as a configuration error, 255,
as it does `maxNewSurvivors` and `maxScoreDrop`. For `report` they are a usage error.

### mutate-without-running

Makes the copy and writes a test plan, `muter-mappings.json`, without testing anything (see
[Test plans](Docs/running.md#test-plans)). It takes `run`'s `--files-to-mutate`, `--exclude`, `--exclude-calls`,
`--coverage-threshold`, `--operators`, `--skip-operators`, `--since`, `--changed-lines`,
`--sample`, `--seed`, `-c`, `--project-folder`, `--skip-coverage`, `--skip-update-check`,
`--verbose`, `--quiet`, `--build-timeout`, `--build-system`, `--workspace`, `--project`, `--scheme`,
`--destination`, `--keep-log-folders`, `--keep-swiftlint-phases` and `--no-keep-swiftlint-phases`,
and no other of `run`'s flags. As on `run`, `--since` can't be given with `--files-to-mutate`,
`--changed-lines` needs `--since`, and `--seed` needs `--sample`.

| Flag | Meaning | Default |
|---|---|---|
| `--discard-fixes` | Make the plan again although the last plan's copy holds a fix by hand, which goes with the copy ([Making the plan again](Docs/test-plan.md#making-the-plan-again)) | Refuse, with exit status 7 |

### run-without-mutating

Tests the test plan that `mutate-without-running` wrote, in the copy as it is now (see [Test
plans](Docs/running.md#test-plans)). Run it from the project's folder, or name that folder with `--project-folder`.
It takes `run`'s `--shard`, `--mutant`, `-c`, `--project-folder`, `--skip-coverage`, `--skip-update-check`,
`--verbose`, `--quiet`, `--build-timeout`, `--build-system`, `--keep-log-folders`, `--workers`,
`--timeout`, `--stop-at-first-failure`, `--workers-share-build`, `--one-worker-simulator` and
`--keep-all-logs`, each with its `--no-` form, `--suspect-test-file-percent`,
`--suspect-test-minimum-files`, `--control-run-every`, `--suspect-kill-reruns`,
`--property-test-filter`, `--property-survivor-reruns`, `--property-survivor-rerun-limit`, every
report and check flag from `-f` to `--property-tests`, `--resume`, `--resume-ignoring` and
`--force-resume`, and `--reuse`, `--reuse-ignoring` and `--force-reuse`, with the same limits. `--reuse`
starts from an earlier run of a plan, perhaps one made again since
([Reusing a run of the plan](Docs/test-plan.md#reusing-a-run-of-the-plan)). `--mutant` can't be given
with `--shard`, `--resume`, `--reuse` or `--write-baseline`, nor `--shard` with `--write-baseline`. It builds the copy, so it also takes `--workspace`, `--project`, `--scheme` and
`--destination`; nothing checks that they match those `mutate-without-running` had.

| Flag | Meaning | Default |
|---|---|---|
| `<plan>` | The test plan, such as `muter-mappings.json`. Without it, the command exits with 1 | Required |
| `--plan-ignoring <glob>` | Test the plan although files it mutates that match this changed since it was made. Repeatable ([Test plans](Docs/running.md#test-plans)) | None |

### report

Makes a report of a run from its results file, in any format, without running anything, and
merges the results files of a run's shards into one report (see [Results file](Docs/results-and-logs.md#results-file)). It
takes `run`'s report and check flags, from `-f` to `--property-tests`, which mean the same, but
never reads the configuration's `reports`, `failUnder` or gate keys (`baseline`, `maxNewSurvivors`,
`maxScoreDrop` and `maxDoubtfulKills`) the run recorded, nor `muter.conf.yml`: each check needs its
flag, and `--max-new-survivors` and `--max-score-drop` need `--baseline`. It exits with 2 when a
check fails, as a run does, and with the status of a run that stopped on an error.

| Flag | Meaning | Default |
|---|---|---|
| `<results>…` | A results file, or a log folder of the run; one for each shard to merge them ([Results file](Docs/results-and-logs.md#results-file)) | Required |
| `--force-merge` | Merge shards although their SwiftMutator build, toolchain or SDK differ ([Splitting a run across machines](Docs/partial-runs.md#splitting-a-run-across-machines)) | Off |
| `--merge-ignoring <glob>` | Merge shards although project files this matches differ between them. Repeatable ([Splitting a run across machines](Docs/partial-runs.md#splitting-a-run-across-machines)) | None |
| `--summary <path>` | Also save the run's `summary.json` at this path ([summary.json](Docs/reports.md#summaryjson)) | None |
| `--triage <path>` | Show the labels in this triage file ([Triaging survivors](Docs/reports.md#triaging-survivors)) | `muter.triage.yml` in the run's project, else the current folder |

### triage

Labels a mutant that survived, timed out or no test reached, in `muter.triage.yml`, which the
reports show; it changes no score (see [Triaging survivors](Docs/reports.md#triaging-survivors)). Labelling needs
`--label` and `--results`; `--remove` takes only `--results` and `--file`.

| Flag | Meaning | Default |
|---|---|---|
| `<mutant>` | The mutant, `path:line[:column] [Operator]`, as the reports name it ([Triaging survivors](Docs/reports.md#triaging-survivors)) | Required |
| `--results <results>` | The results file, or a log folder, of the run the mutant survived in ([Triaging survivors](Docs/reports.md#triaging-survivors)) | None |
| `--label <label>` | `missing-test`, `equivalent`, `out-of-scope` or `tool-limitation` ([Triaging survivors](Docs/reports.md#triaging-survivors)) | None |
| `--note <text>` | Why, kept with the label ([Triaging survivors](Docs/reports.md#triaging-survivors)) | None |
| `--remove` | Remove the mutant's label instead ([Triaging survivors](Docs/reports.md#triaging-survivors)) | Off |
| `--file <path>` | The triage file to write ([Triaging survivors](Docs/reports.md#triaging-survivors)) | `muter.triage.yml` in the run's project, else the current folder |

### operator

`swift-mutator operator <name>` explains one operator with an example, and
`swift-mutator operator all` every one (see [Choosing the operators](Docs/configuration.md#choosing-the-operators) and
[mutation_operators.md](Docs/mutation_operators.md)). A name that isn't an operator exits with 1
and lists them.

### init

`swift-mutator init` writes `muter.conf.yml` in the current folder, or in `--project-folder`'s, with
the executable and arguments for the Xcode workspace or project, or the Swift package, at the top
of it, and every other key commented out under a comment that says what it does (see
[Setting up](#setting-up) and [Configuration](Docs/configuration.md)). For an Xcode project that seems to
use package plugins or macros, the arguments skip Xcode's check that you trust them (see
[Plugins and macros](#plugins-and-macros)).

| Flag | Meaning | Default |
|---|---|---|
| `--force` | Replace a `muter.conf.yml` that is already there | Off: `init` leaves it as it is, says so, and exits with 1 |
| `--project-folder <path>` | Write it in this folder, for the project there; a path that isn't a folder is a usage error | The current folder |

## Behavior

[Specs/Features](Specs/Features) says exactly what SwiftMutator does, as Gherkin scenarios: each
gives some Swift code and the mutants SwiftMutator makes of it. They run as tests, locally and in
CI, so they can't drift from the code the way prose can. Where
[Docs/mutation_operators.md](Docs/mutation_operators.md) says why an operator exists, a feature
shows what it does, edge cases included.

So far:

- [RelationalBoundary](Specs/Features/operators/relational_boundary.feature): which comparisons it
  moves and which it leaves alone, how it sits beside RelationalOperatorReplacement, what a report
  shows, and how `muter:` comments leave a comparison out.

The other operators, the ways code is left out, and how a run counts its results are to come.
[Specs/README.md](Specs/README.md) says how to read a feature and run the specs, and
[Specs/STEPS.md](Specs/STEPS.md) what each step means.

## Development

`make test` runs the unit tests (the `muterTests` target), and
`swift test --filter '^(GherkinTests|muterSpecs)\.'` runs the [specs](#behavior) and their
runner's own tests. CI runs both on every pull request and every push to `main`, on two Xcode
versions and on Linux (see [ci.yml](.github/workflows/ci.yml)).
[CONTRIBUTING.md](CONTRIBUTING.md) covers the toolchain you need, the acceptance and regression
tests, which CI doesn't run, and pull requests. [Docs/Architecture.md](Docs/Architecture.md) says
how the code is laid out: the steps of a run, how a mutant is switched on, and the results file.

To run SwiftMutator from Xcode, open `Package.swift` (`make project`), edit the `swift-mutator`
scheme, and under Run set a custom working directory, the project to test, in Options, and the
command and its flags in Arguments Passed on Launch. SwiftMutator tests itself: `make
mutation-test` runs the installed `swift-mutator` on this repository, with the `muter.conf.yml` at
its root.

## License

MIT, as Muter is. See [LICENSE](LICENSE).
