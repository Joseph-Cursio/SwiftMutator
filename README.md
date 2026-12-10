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
  [Keeping the Mac awake](Docs/running.md#keeping-the-mac-awake), [Stopping a run](Docs/running.md#stopping-a-run)
- Results: [Reports](Docs/reports.md), [Triaging survivors](Docs/reports.md#triaging-survivors),
  [summary.json](Docs/reports.md#summaryjson), [Results file](Docs/results-and-logs.md#results-file)
- Less than a whole run: [Mutating only what a branch changed](Docs/partial-runs.md#mutating-only-what-a-branch-changed),
  [Splitting a run across machines](Docs/partial-runs.md#splitting-a-run-across-machines),
  [Testing a sample of the mutants](Docs/partial-runs.md#testing-a-sample-of-the-mutants),
  [Resuming a run](Docs/partial-runs.md#resuming-a-run), [Reusing an earlier run](Docs/partial-runs.md#reusing-an-earlier-run)
- Reference: [Configuration](Docs/configuration.md), [Running in CI](Docs/running-in-ci.md),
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
| `--resume <results>` | Continue a stopped run from its results file or log folder ([Resuming a run](Docs/partial-runs.md#resuming-a-run)) | None |
| `--resume-ignoring <glob>` | With `--resume`, let changes to the files this matches through. Repeatable ([When a resume is refused](Docs/partial-runs.md#when-a-resume-is-refused)) | None |
| `--force-resume` | With `--resume`, let a changed SwiftMutator, toolchain or SDK through ([When a resume is refused](Docs/partial-runs.md#when-a-resume-is-refused)) | Off |
| `--reuse <results>` | Start a new run from an earlier run's results, testing only what may have changed ([Reusing an earlier run](Docs/partial-runs.md#reusing-an-earlier-run)). Repeatable, for every shard's file of a split run ([Splitting a run across machines](Docs/partial-runs.md#splitting-a-run-across-machines)) | None |
| `--reuse-ignoring <glob>` | With `--reuse`, let changes to the files this matches through, never test files. Repeatable ([Reusing an earlier run](Docs/partial-runs.md#reusing-an-earlier-run)) | None |
| `--force-reuse` | With `--reuse`, let a changed SwiftMutator, toolchain or SDK through ([Reusing an earlier run](Docs/partial-runs.md#reusing-an-earlier-run)) | Off |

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
