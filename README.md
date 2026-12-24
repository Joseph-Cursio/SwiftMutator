# SwiftMutator

[![CI](https://github.com/Joseph-Cursio/SwiftMutator/actions/workflows/ci.yml/badge.svg?event=pull_request)](https://github.com/Joseph-Cursio/SwiftMutator/actions/workflows/ci.yml)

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

This page covers what SwiftMutator is, how to install it and start, and the checks a CI job can
use. The rest of the guide is in [Docs](Docs), a page for each part:

- Getting started, on this page: [Install](#install), [Build and run](#build-and-run),
  [Setting up](#setting-up), [Before a long run](#before-a-long-run),
  [Checks for CI](#checks-for-ci)
- [Exit status and CI checks](Docs/ci-checks.md): [Exit status](Docs/ci-checks.md#exit-status),
  [Failing on a low score](Docs/ci-checks.md#failing-on-a-low-score),
  [Failing on new survivors](Docs/ci-checks.md#failing-on-new-survivors),
  [Failing on a score drop](Docs/ci-checks.md#failing-on-a-score-drop),
  [Failing on doubtful kills](Docs/ci-checks.md#failing-on-doubtful-kills)
- [What gets mutated](Docs/what-gets-mutated.md):
  [Mutants outside function bodies](Docs/what-gets-mutated.md#mutants-outside-function-bodies),
  [Code an `#if` leaves out](Docs/what-gets-mutated.md#code-an-if-leaves-out),
  [Mutants that don't compile](Docs/what-gets-mutated.md#mutants-that-dont-compile),
  [Leaving code out](Docs/what-gets-mutated.md#leaving-code-out), and in Configuration,
  [Choosing the files](Docs/configuration.md#choosing-the-files) and
  [Choosing the operators](Docs/configuration.md#choosing-the-operators)
- [Running](Docs/running.md):
  [Time limits before the first mutant](Docs/running.md#time-limits-before-the-first-mutant),
  [When the baseline crashes](Docs/running.md#when-the-baseline-crashes),
  [Test plans](Docs/running.md#test-plans), [Testing one mutant](Docs/running.md#testing-one-mutant),
  [Progress](Docs/running.md#progress), [Keeping the Mac awake](Docs/running.md#keeping-the-mac-awake),
  [Stopping a run](Docs/running.md#stopping-a-run), and in Configuration,
  [Workers and release mode](Docs/configuration.md#workers-and-release-mode)
- Results: [Reports](Docs/reports.md), [Triaging survivors](Docs/reports.md#triaging-survivors),
  [summary.json](Docs/reports.md#summaryjson), [Results and logs](Docs/results-and-logs.md),
  [the results file's format](Docs/results-file.md)
- [Less than a whole run](Docs/partial-runs.md):
  [Mutating only what a branch changed](Docs/partial-runs.md#mutating-only-what-a-branch-changed),
  [Splitting a run across machines](Docs/partial-runs.md#splitting-a-run-across-machines),
  [Testing a sample of the mutants](Docs/partial-runs.md#testing-a-sample-of-the-mutants),
  [Resuming a run](Docs/partial-runs.md#resuming-a-run),
  [Reusing an earlier run](Docs/partial-runs.md#reusing-an-earlier-run)
- Reference: [Configuration](Docs/configuration.md), [Running in CI](Docs/running-in-ci.md),
  [Commands and flags](Docs/commands.md), [Mutation operators](Docs/mutation_operators.md),
  [Test plans in full](Docs/test-plan.md), [Behavior](#behavior), [Development](#development)
- [Why a fork of Muter](Docs/why-a-fork.md): what SwiftMutator changed, and what Muter has that it
  doesn't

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
worker's directly run Swift Testing tests their own `UserDefaults` (see Test bundles run directly,
in [Why a fork of Muter](Docs/why-a-fork.md));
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

`swift-mutator` with no command is `swift-mutator run`. [Commands and flags](Docs/commands.md)
lists every command and flag, and `swift-mutator help <command>` prints a command's. From another
folder, name the project's with `--project-folder`, as `swift-mutator run --project-folder MyProject`
([#262](https://github.com/Joseph-Cursio/SwiftMutator/issues/262)); see
[Commands and flags](Docs/commands.md) for which paths are then whose.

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

  With `swift test`, a local package that a `Package.swift` names but doesn't use, as in an `if` that
  isn't taken, is left out, unless SwiftMutator [can't tell](Docs/partial-runs.md).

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

## Checks for CI

A CI job can fail on mutation testing without parsing a report: `run`, `run-without-mutating` and
`report` exit with status 2 when a check fails. There are four, and a run can use any of them:

- **A low score.** `--fail-under 80`, or `failUnder` in `muter.conf.yml`, fails a run whose
  headline score is below 80%, with mutants taken out of the build with others counted as not
  killed, so the score it checks can be lower than the report's. See
  [Failing on a low score](Docs/ci-checks.md#failing-on-a-low-score).
- **New survivors.** `--write-baseline muter.baseline.yml`, on the main branch, saves a whole run's
  survivors, and `--baseline muter.baseline.yml`, on a pull request, fails the run when more of its
  survivors are new than `--max-new-survivors` allows, 0 by default. See
  [Failing on new survivors](Docs/ci-checks.md#failing-on-new-survivors).
- **A score drop.** `--max-score-drop <points>`, with `--baseline`, fails a run whose score fell
  more than that many points below the baseline file's. See
  [Failing on a score drop](Docs/ci-checks.md#failing-on-a-score-drop).
- **Doubtful kills.** `--max-doubtful-kills <count>` fails a run that counts more kills than that
  which its own evidence doesn't back: kills only suspect tests made, which no rerun alone settled,
  or whose code never ran. See [Failing on doubtful kills](Docs/ci-checks.md#failing-on-doubtful-kills).

The other statuses say what stopped a run, such as 3 when the tests fail with no mutant on:
[Exit status](Docs/ci-checks.md#exit-status) lists them all. [Running in CI](Docs/running-in-ci.md)
has a GitHub Actions workflow that mutates only what a pull request changed and fails on survivors
it adds, and on the main branch checks the score and writes the baseline file that pull requests
compare with.

## Behavior

[Specs/Features](Specs/Features) says exactly what SwiftMutator does, as Gherkin scenarios: each
gives some Swift code and the mutants SwiftMutator makes of it, or a test run's log and what it says of
the mutant. They run as tests, locally and in CI, so they can't drift from the code the way prose can. Where
[Docs/mutation_operators.md](Docs/mutation_operators.md) says why an operator exists, a feature
shows what it does, edge cases included.

So far:

- [RelationalBoundary](Specs/Features/operators/relational_boundary.feature): which comparisons it
  moves and which it leaves alone, how it sits beside RelationalOperatorReplacement, what a report
  shows, and how `muter:` comments leave a comparison out.
- [RelationalOperatorReplacement](Specs/Features/operators/relational_operator_replacement.feature):
  which swap and constants each comparison gets, how much a constant replaces, and where a constant
  can't stand, a loop's condition included.
- [NegateConditional](Specs/Features/operators/negate_conditional.feature): which conditions it
  negates and which it leaves alone, how the negation is written, and which comparisons it
  leaves to RelationalOperatorReplacement.
- [ReplaceBooleanValue](Specs/Features/operators/replace_boolean_value.feature): which values it
  replaces with `true` and `false`, how it tells a Bool without types, and which mutants it leaves
  to RelationalOperatorReplacement and ReplaceNilCoalescing.
- [ChangeArithmeticOperator](Specs/Features/operators/change_arithmetic_operator.feature): what each
  operator becomes, how it tells without types that a `+` adds numbers, and which changes it doesn't
  make because they would give the same value or not compile.
- [ChangeLogicalConnector](Specs/Features/operators/change_logical_connector.feature): where it swaps
  `&&` and `||`, how a swap can change which operands go together, and where a report places it.
- [FlipBooleanLiteral](Specs/Features/operators/flip_boolean_literal.feature): where it turns `true`
  into `false` and back, and why it leaves a whole condition and a pattern alone.
- [ReplaceNilCoalescing](Specs/Features/operators/replace_nil_coalescing.feature): what a `??` and
  each link of a chain become, which it leaves alone, mostly because the fallback alone would change
  a type or not compile there, and where a `try` or `await` stays.
- [SwapTernary](Specs/Features/operators/swap_ternary.feature): how the two branches change places,
  what each link of a chain becomes, when a branch gets parentheses or the condition is negated
  instead, and which ternaries it leaves alone.
- [ReplaceReturnValue](Specs/Features/operators/replace_return_value.feature): which empty value each
  written return type gets, what counts as a returned value, and which it leaves alone, as one that
  is empty already or that a result builder may take.
- [RemoveSideEffects](Specs/Features/operators/remove_side_effects.feature): which lines it removes, in
  which bodies, the calls it never removes, and the lines it keeps because the code needs them.

That is every operator. Of the ways code is left out:

- [`muter:` comments](Specs/Features/exclusions/muter_directives.feature): which comments count, and
  the code each leaves out or brings back.
- [`#if`](Specs/Features/exclusions/compiler_directives.feature): which branches a build leaves out,
  whose mutants are dropped, and which it can't tell about, whose mutants stay.
- [No place for a switch](Specs/Features/exclusions/no_place_for_a_switch.feature): where a mutant goes
  outside a function's body, and the code that can't hold one, whose mutants are dropped too.

Of what a run makes of its results:

- [A mutant's test run](Specs/Features/outcomes/classifying_a_test_run.feature): when it is a kill, a
  survivor, a build error or a timeout, and which lines of its log stop it early.
- [The mutation score](Specs/Features/outcomes/mutation_score.feature): what counts for and against it,
  when there is none, each file's score, and which mutants a report lists to act on.
- [Timeouts run again](Specs/Features/outcomes/timeouts_run_again.feature): when a run tests its timeouts
  a second time, how many at once, and which of the two results stands.
- [Mutants whose code never ran](Specs/Features/outcomes/code_that_never_ran.feature): which survivors are
  "not covered", which kills are tested again, and what happens when no run can show whether code ran.
- [What stops a run](Specs/Features/outcomes/stopping_a_run.feature): a baseline that fails, five build
  errors in a row, mutants that are never switched on, and the status each ending exits with.

Of the checks that can fail a run:

- [A low score](Specs/Features/checks/fail_under.feature): which score `--fail-under` compares, the runs
  it doesn't check, and the percents it takes.
- [A score that fell](Specs/Features/checks/max_score_drop.feature): how `--max-score-drop` compares it
  with a baseline file's, how the drop is shown, and the runs it doesn't compare.
- [Kills in doubt](Specs/Features/checks/max_doubtful_kills.feature): which kills `--max-doubtful-kills`
  counts, what it says of them, and the limits it takes.

The other ways, the rules between operators and flaky tests are to come.
[Specs/README.md](Specs/README.md) says how to read a feature and run the specs, and
[Specs/STEPS.md](Specs/STEPS.md) what each step means.

## Development

`make test` runs the unit tests (the `muterTests` target), and
`swift test --filter '^muterSpecs\.'` runs the [specs](#behavior), with the runner from
[SwiftGherkin](https://github.com/Joseph-Cursio/SwiftGherkin). CI runs both on Linux for every pull
request ([ci.yml](.github/workflows/ci.yml)). `make check` runs them on a Mac with SwiftLint and its
analyzer rules, as nothing on macOS runs by itself.
[CONTRIBUTING.md](CONTRIBUTING.md) covers the toolchain you need, the acceptance and regression
tests, which CI runs only by hand, and pull requests. [Docs/Architecture.md](Docs/Architecture.md) says
how the code is laid out: the steps of a run, how a mutant is switched on, and the results file.

To run SwiftMutator from Xcode, open `Package.swift` (`make project`), edit the `swift-mutator`
scheme, and under Run set a custom working directory, the project to test, in Options, and the
command and its flags in Arguments Passed on Launch. SwiftMutator tests itself: `make
mutation-test` runs the installed `swift-mutator` on this repository, with the `muter.conf.yml` at
its root.

## License

MIT, as Muter is. See [LICENSE](LICENSE).
