# SwiftMutator

[![CI](https://github.com/Joseph-Cursio/SwiftMutator/actions/workflows/ci.yml/badge.svg?event=pull_request)](https://github.com/Joseph-Cursio/SwiftMutator/actions/workflows/ci.yml)

Automated [mutation testing](https://en.wikipedia.org/wiki/Mutation_testing) for Swift.

SwiftMutator makes small changes (*mutants*) to your code, such as `==` becoming `!=` or a call
being removed, and runs your tests against each one. A mutant your tests don't catch shows a behavior
your tests don't check. Say shipping is free from 50:

```swift
if isMember || total >= 50 {
    return 0
}
```

Tests with totals of 10 and 80 can run every line of this and still miss what happens at exactly 50.
SwiftMutator finds that. From a run's report, shortened:

```
Sources/Pricing/Shipping.swift:2:26 survived: RelationalBoundary (changed >= to >)
    -2:     if isMember || total >= 50 {
    +2:     if isMember || total > 50 {

By outcome: 5 killed, 1 survived
Mutation Score of Test Suite: 83%
Code Coverage of your project: 100%
```

The mutation score is the share of mutants caught, which
[isn't code coverage](Docs/mutation_score_vs_test_code_coverage.md).

SwiftMutator tests SwiftPM packages and xcodebuild projects, for any platform xcodebuild tests on.
Another test command, such as `make` or `fastlane`, runs as it is, without coverage, parallel workers
or stopping at the first failed test. Only Swift files are mutated: Objective-C code is tested, never
mutated.

## Install

SwiftMutator has no release or Homebrew formula yet
([#121](https://github.com/Joseph-Cursio/SwiftMutator/issues/121)), so build it from source. That
needs Xcode 26.6 or later, which runs on macOS 26.2 or later. The binary it builds runs on macOS 13
or later.

```bash
git clone https://github.com/Joseph-Cursio/SwiftMutator.git
cd SwiftMutator
make install                          # builds in release and installs /usr/local/bin/swift-mutator
make install prefix=$(brew --prefix)  # or into Homebrew's bin
```

`make install` doesn't use `sudo`, so give a `prefix` you can write to if `/usr/local` isn't one.
`make uninstall`, with the same `prefix`, removes it.

As a run starts, it asks GitHub's API whether there is a newer release, which `--skip-update-check`
skips. That is the only request SwiftMutator makes itself, and it sends nothing about your code,
though your test command may make its own. SwiftMutator collects no analytics.

## Quick start

```bash
cd MyProject
swift-mutator init      # writes muter.conf.yml, with the test command it guesses
swift-mutator run       # tests a copy of the project, and prints a report
```

Check that the command `init` wrote runs your tests, and that they pass. For a package, it is usually
this, with the path of your own `swift`:

```yaml
executable: /usr/bin/swift
arguments:
- test
```

The file lists every other key too, commented out, with what it does.
[Setting up](Docs/getting-started.md#setting-up) says how `init` chooses the command, and what an
Xcode project that uses package plugins or macros needs.

A run leaves two folders beside the project: [the copy it tested
in](Docs/getting-started.md#the-copy-a-run-tests-in), `MyProject_mutated.noindex`, and its logs,
`MyProject_muter_logs`. To read a report, start with
[Triaging survivors](Docs/reports.md#triaging-survivors).

## Before a long run

- **Start with the unit tests.** Each mutant runs your test command, so leave slow UI tests out.
- **Don't treat warnings as errors.** A mutant can make code the compiler warns about.
- **Check the linters in your build.** SwiftMutator turns SwiftLint off in the copy's Xcode build
  phases, but no other linter.
- **Run from a folder that holds all the code to mutate.** Local packages outside it are built, but
  not mutated.
- **Don't aim for 100%.** Some survivors no test can kill.

[Getting started](Docs/getting-started.md#before-a-long-run) says how to do each. To test less than
everything, [mutate only what a branch changed](Docs/partial-runs.md#mutating-only-what-a-branch-changed)
or [a sample of the mutants](Docs/partial-runs.md#testing-a-sample-of-the-mutants). A run that was
stopped can be [resumed](Docs/partial-runs.md#resuming-a-run).

## Checks for CI

A run can exit with status 2, and so fail a CI job, on:

- [a low score](Docs/ci-checks.md#failing-on-a-low-score), with `--fail-under 80`;
- [new survivors](Docs/ci-checks.md#failing-on-new-survivors) since a baseline file that
  `--write-baseline` saved, with `--baseline muter.baseline.yml`;
- [a score drop](Docs/ci-checks.md#failing-on-a-score-drop) since that file, with `--max-score-drop 2`
  as well;
- [doubtful kills](Docs/ci-checks.md#failing-on-doubtful-kills), with `--max-doubtful-kills 0`.

[Running in CI](Docs/running-in-ci.md) has a GitHub Actions workflow that mutates only what a pull
request changed.

## Documentation

- [All of it, by what you want to do](Docs/README.md)
- [Getting started](Docs/getting-started.md), then [Running](Docs/running.md) and
  [Less than a whole run](Docs/partial-runs.md)
- [Configuration](Docs/configuration.md), and [Commands and flags](Docs/commands.md)
- [What gets mutated](Docs/what-gets-mutated.md), and the [operators](Docs/mutation_operators.md)
- [Reports](Docs/reports.md), and [Results and logs](Docs/results-and-logs.md)
- [Specs](Specs/README.md): what SwiftMutator does, as examples that run as tests

## Other tools

SwiftMutator is a fork of [Muter](https://github.com/muter-mutation-testing/muter), by the Muter
contributors, and keeps its history. Muter is active again: [Why a fork of
Muter](Docs/why-a-fork.md) compares the two. Look at
[swift-mutation-testing](https://github.com/ericodx/swift-mutation-testing) too, which isn't a fork
of Muter and has things SwiftMutator doesn't.
[This comparison](Docs/swift-mutation-testing.md) says how they differ.

## Development

`make test` runs the unit tests, and `make check` runs those, the specs and SwiftLint, on a Mac.
[CONTRIBUTING.md](CONTRIBUTING.md) covers the toolchain, the other tests and pull requests, and
[Docs/Architecture.md](Docs/Architecture.md) how the code is laid out.

## License

MIT, as Muter is. See [LICENSE](LICENSE).
