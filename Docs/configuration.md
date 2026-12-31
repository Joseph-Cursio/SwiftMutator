# Configuration

`swift-mutator init` writes `muter.conf.yml` (see [Setting up](getting-started.md#setting-up)), and `run`,
`mutate-without-running` and `run-without-mutating` read it from the project's folder, the one they
run in or the one `--project-folder` names, or from the file `-c` names, if its name ends in `.yml`,
or else `muter.conf.yml` in the folder it names; `-c` doesn't change the project.
`--project-folder` has no key, as the file is found from it.
Keep it at the project's root, and commit it. A key SwiftMutator doesn't know is ignored, with a
warning that names it and the key it is closest to, if any, so a misspelled
`mutationTestTimeOut` says `Did you mean mutationTestTimeout?`
([#122](https://github.com/Joseph-Cursio/SwiftMutator/issues/122)); `writeBaseline` says that
`--write-baseline` is a flag only. A value of the wrong type refuses the run, as
`exclude: Sources/Generated` does, one path rather than a list, and so does a value out of the range
the table gives, or a blank gate key.

SwiftMutator reads Muter's `muter.conf.yml`, so existing Muter configurations work unchanged, except
an xcodebuild project's `coverageThreshold`. Muter read that one as a fraction from 0 to 1, so any
value of 1 or more left out every file. It's a percentage from 0 to 100 now, as it always was for
SwiftPM: `0.5` means 0.5%, so write `50` for half. `excludeCalls` is the other: Muter looked for
each name anywhere in a statement's text, comments included, so `log` also kept `catalog.update()`.
A name now matches the name a call is called by: `log` matches `log(…)`, `self.log(…)`,
`super.log(…)` and `Logger.log(…)`, but not `logger.log(…)`, which takes `logger.log`. A statement
is kept if any call in it matches, one in a closure it passes too, or if it passes a function that
matches, as `events.forEach(log)` does; `--exclude-calls` adds names for one run. An older
`muter.conf.json` beside it is converted to `muter.conf.yml` and removed, unless a `muter.conf.yml`
is there, which wins and leaves the JSON file alone, or it has a key SwiftMutator doesn't know,
which the conversion would drop: it is kept, and warned of, until that key is fixed.

With no configuration file, `run`, `mutate-without-running` and `run-without-mutating` test with
what `init` would write (see [Setting up](getting-started.md#setting-up)), and say so at the start, with the command,
any scheme `init` would have guessed, and any trust check it skips
([#263](https://github.com/Joseph-Cursio/SwiftMutator/issues/263)):

```
⚙️ There is no muter.conf.yml, so this run tests with what `swift-mutator init` would write there: /usr/bin/swift test. `swift-mutator init` writes it to a file you can edit.
```

With `--project-folder`, the line names that folder, and the `init` it suggests takes the same
flag, as a plain `init` would write in the folder the command was given in.

A run is still refused when there is nothing to work a test command out from (no `Package.swift`,
Xcode workspace or Xcode project at the top of the folder, or no `swift` or `xcodebuild` on `PATH`),
when there are two workspaces, or two projects and no workspace, and no `--workspace` or `--project`
names one, and when `-c` names a file, or a folder, that holds no configuration. `--workspace`,
`--project`, `--scheme` and `--destination` take the place of what the run would work out, which it
then doesn't look for: a scheme given isn't a guess, and the line names the command the run tests
with. A `--workspace` or `--project` that names none at the top of the folder is refused. The
results file's header records that the configuration was worked out (`configurationWorkedOut`).
A resume works it out again and compares it key by key, as any configuration, with the run's
options in: one refused for a change says which session worked its configuration out, and one
whose configuration comes from a file now, or from none, with nothing that changes a result, says
so and goes ahead. Projects whose guess can change, as the newest simulator does when another
runtime is installed, are better off with the file `init` writes, committed.

Every key but `executable` and `arguments` can be left out. *Build systems* says which test
commands a key does anything for: SwiftPM is `swift test`, or a wrapper with `buildSystem: swift`;
xcodebuild is `xcodebuild`, or a wrapper with `buildSystem: xcodebuild`; any other command is run
as it is.

| Key | Meaning | Default | Build systems |
|---|---|---|---|
| `executable` | The program that runs your tests, such as `/usr/bin/swift` or `/usr/bin/xcodebuild`, or a script that runs them. A name without a `/`, such as `swift`, is looked up on `PATH` when the run starts | None: it must be set | All |
| `arguments` | What `executable` is given to run the tests, such as `[test]` for `swift`. With xcodebuild they must include `-destination`, unless `destination` or `--destination` gives it, the first `-destination` is the one mutants are tested on, a mutant's run keeps most of the others, and `workspace`, `project`, `scheme` and `destination` are added to them: see [xcodebuild's arguments](#xcodebuilds-arguments) | None: it must be set | All |
| `buildSystem` | `swift` or `xcodebuild`, for an `executable` whose file name isn't, such as a wrapper script; any other value refuses the run | From `executable`'s file name: `swift`, `xcodebuild`, or another command | All |
| `workspace` | The Xcode workspace xcodebuild opens, as `-workspace` takes it, relative to the project's folder; not with `project`. It is added to `arguments`, which may name the same one, but not another, nor a project. See [xcodebuild's arguments](#xcodebuilds-arguments) | What `arguments` give | xcodebuild |
| `project` | The Xcode project xcodebuild opens, as `-project` takes it, relative to the project's folder; not with `workspace`. It is added to `arguments`, which may name the same one, but not another, nor a workspace | What `arguments` give | xcodebuild |
| `scheme` | The scheme xcodebuild builds and tests, as `-scheme` takes it. It is added to `arguments`, which may name the same one, but not another | What `arguments` give | xcodebuild |
| `destination` | Where xcodebuild tests, as `-destination` takes it, or a list of them: mutants are tested on the first. They are added to `arguments`, which may give the same ones, in the same order, but not others | The `-destination`s in `arguments` | xcodebuild |
| `exclude` | Paths, path fragments and globs to leave out of the files mutated, besides the defaults; an entry that starts with `!` keeps what it matches. See [Choosing the files](#choosing-the-files) | None besides the defaults | All |
| `excludeCalls` | Names of functions whose calls `RemoveSideEffects` never removes, such as a logging function. Code inside those functions is still mutated, and every overload of a name is matched | None | All |
| `coverageThreshold` | A percentage from 0 to 100, which a value outside refuses: a file whose share of lines the tests ran is at or below it is left out. `--skip-coverage` turns coverage off | `0`: only the files no test runs are left out | SwiftPM and xcodebuild; other commands gather no coverage |
| `operators` | A list of the operators to use, at least one. See [Choosing the operators](#choosing-the-operators) | All of them | All |
| `skipOperators` | A list of the operators to leave out. See [Choosing the operators](#choosing-the-operators) | None | All |
| `mutationTestTimeout` | Seconds, above 0 and at most a day, before a mutant's test run is stopped. See [Timeouts are run again](#timeouts-are-run-again) | 5× a timed run of the tests with no mutant on, once more for each worker beyond the first, and at least 20 s; for another build system, or when that run fails, 3× the baseline, build included, and at least 10 s (see [Why a fork of Muter](why-a-fork.md)) | All |
| `buildTimeout` | Seconds, above 0 and at most a day, before each step ahead of the first mutant that builds your project and runs its tests is stopped: the coverage run, each xcodebuild build for testing, each baseline run, and a worker clone's. The direct and timed test runs, which follow the baseline and don't build, get a shorter limit. See [Time limits before the first mutant](running.md#time-limits-before-the-first-mutant) | No limit | All |
| `stopAtFirstFailure` | Stop a mutant's test run at its first failed test, or at a test process's crash, either of which already decides that it is killed. Never the baseline. See [Stopping at the first failed test](#stopping-at-the-first-failed-test) | `true` | SwiftPM, and xcodebuild on a simulator or on a Mac whose tests no app hosts |
| `mutationTestWorkers` | How many mutants to test at once, at least 1. See [Workers and release mode](#workers-and-release-mode) and [xcodebuild workers](#xcodebuild-workers) | SwiftPM: half the processors, at most 4, and, when each needs a clone, fewer for fewer than 150 mutants. xcodebuild on a Mac whose tests no app hosts: half the processors, at most 4. xcodebuild on a simulator: half the processors, one for each 16 GB of memory, at most 2, and 1 for fewer than 50 mutants or with `oneWorkerSimulator: false`. Others: 1 | SwiftPM; xcodebuild projects that test on a simulator, which get one simulator per worker, or on a Mac with no app-hosted or UI test target; others test one at a time |
| `workersShareBuild` | Whether workers may test from one build when a direct run of the tests, with no mutant on, wrote nothing in the copy, unless the direct run includes XCTest tests and `propertyTestFilter` is set; `false` gives each worker a clone. See [Workers and release mode](#workers-and-release-mode) | `true` | SwiftPM, when mutants' test bundles run directly |
| `oneWorkerSimulator` | Whether one worker tests on a simulator SwiftMutator makes: `true` whenever the destination is a simulator, `false` never, which also keeps the default count of xcodebuild workers on a simulator at 1. See [One worker on a simulator of its own](#one-worker-on-a-simulator-of-its-own) | Unset: when the project and its baseline show it is faster | xcodebuild, with a simulator as the first `-destination` |
| `keepAllLogs` | Keep the log of every mutant's test run, a kill's too. See [Results file](results-and-logs.md#results-file) | `false`: a mutant killed by a failed test its results line names keeps none | All |
| `keepLogFolders` | How many runs' log folders to keep in `<project>_muter_logs`, this run's included: a whole number, at least 2, so the run before this one is always kept. Earlier runs' folders beyond it are removed once nothing can refuse the run, before its build. See [Results file](results-and-logs.md#results-file) | Unset: none is removed | All |
| `keepSwiftLintPhases` | Keep SwiftLint running in the build phases of the copy's Xcode projects. SwiftMutator otherwise turns off each command in them that runs it, never in your project, as each mutated file turns every rule off anyway. See [Before a long run](getting-started.md#before-a-long-run) | `false`: turned off in the copy | xcodebuild |
| `failUnder` | A percent from 0 to 100, up to 6 decimals: a finished run exits with 2, once its reports are written, when its headline score, with mutants taken out of the build with others counted as not killed, is below it, or when every mutant was a build error. See [Failing on a low score](ci-checks.md#failing-on-a-low-score) | Unset: none is checked | All |
| `baseline` | A baseline file, which `--write-baseline` saves, relative to the project's folder: a finished run with more new survivors than `maxNewSurvivors` allows exits with 2. Every run that tests reads it as it starts, shards and `--mutant` included, and exits with 8 if it can't, so commit the file with the key; a run whose `--write-baseline` names the file without `--baseline` sets the key aside. See [Failing on new survivors](ci-checks.md#failing-on-new-survivors) | Unset: none is compared | All |
| `maxNewSurvivors` | How many new survivors pass against the baseline file: a whole number, 0 or more. Needs `baseline` or `--baseline` | `0` | All |
| `maxScoreDrop` | How many points, from 0 to 100, up to 6 decimals, a finished whole run's score may fall below the baseline file's. Needs `baseline` or `--baseline`. See [Failing on a score drop](ci-checks.md#failing-on-a-score-drop) | Unset: none is checked | All |
| `maxDoubtfulKills` | How many kills may be doubtful, a whole number, 0 or more, before a finished run exits with 2. See [Failing on doubtful kills](ci-checks.md#failing-on-doubtful-kills) | Unset: none is checked | All |
| `suspectTestFilePercent` | The share of the files with a killed mutant naming a test, from 1 to 100, that a test must have failed for mutants in to be suspect. See [Killing tests and suspect tests](results-and-logs.md#killing-tests-and-suspect-tests) | `15` | All |
| `suspectTestMinimumFiles` | How many files with such a kill there must be, at least 1, before a test can be suspect, and how many of them it must have failed for mutants in | `10` | All |
| `controlRunEvery` | How many mutants to test for each control run, a run with no mutant on among theirs, whose failed tests are flaky: a whole number, 0 for none. See [Control runs](results-and-logs.md#control-runs) | `100` | All |
| `suspectKillReruns` | How many kills a run tests again alone because only suspect tests failed for them: a whole number, 0 for none. See [Kills tested again alone](results-and-logs.md#kills-tested-again-alone) | `100` | All |
| `propertyTests` | A list of globs that pick out property tests, by name or by the file their issue was recorded in, so the reports split the kills between example tests and property tests. See [Example tests and property tests](results-and-logs.md#example-tests-and-property-tests) | Unset: none are split | All |
| `propertyTestFilter` | A list of test filters that select the property tests alone, as `swift test --filter` or xcodebuild's `-only-testing:` takes them: once every mutant is tested, each kill whose recorded tests include no property test is tested again with only those tests, and, under SwiftPM, each kill only property tests were recorded making, in a list cut short, is tested again with every test but those. Needs `propertyTests` or `--property-tests` | Unset: none is tested again | SwiftPM and xcodebuild |
| `propertySurvivorReruns` | How many times each survivor whose code ran is tested again with only the tests `propertyTestFilter` selects, stopping at the first run that doesn't pass, as a property test tries a sample of inputs; 0 for none. It changes no result. See [Testing survivors again with the property tests](results-and-logs.md#testing-survivors-again-with-the-property-tests). Needs `propertyTestFilter` or `--property-test-filter` | Unset: none is tested again | SwiftPM and xcodebuild |
| `propertySurvivorRerunLimit` | How many survivors a run tests again with the property tests, however many sessions it takes; 0 for none | 100 | SwiftPM and xcodebuild |
| `reports` | A list of more reports a run saves beside `-f`'s, each `format:path`, as `markdown:summary.md`; a relative path is the project's; never `xcode`. See [Several reports, and the Markdown report](reports.md#several-reports-and-the-markdown-report) | Unset: none | All |

Every key but `executable` and `arguments` has a flag that takes its place for one run, named after
the key: `--workers N` and `--timeout S` set `mutationTestWorkers` and `mutationTestTimeout`
([#73](https://github.com/Joseph-Cursio/SwiftMutator/issues/73)), `--report format:path` sets
`reports`, `--operators` and `--skip-operators` choose the operators (see
[Choosing the operators](#choosing-the-operators)), and every other flag is its key in kebab case
(`--keep-swiftlint-phases` writes SwiftLint as one word), as `--fail-under P` sets `failUnder`,
`--keep-log-folders N` sets `keepLogFolders` and `--build-system swift|xcodebuild` sets
`buildSystem`. `--property-tests G` and `--property-test-filter F` are repeatable, and replace their
key's list. Three kinds differ:

- `--exclude` and `--exclude-calls` add entries to `exclude` and `excludeCalls`, as exclusions
  accumulate.
- A key that is `true` or `false` has a pair of flags: `--keep-all-logs` sets `keepAllLogs` to
  `true` and `--no-keep-all-logs` to `false`, and so do `--[no-]stop-at-first-failure`,
  `--[no-]workers-share-build`, `--[no-]one-worker-simulator` and `--[no-]keep-swiftlint-phases` for
  theirs. With both of a pair, the last one given wins.
- `--workspace`, `--project`, `--scheme` and `--destination` also take the place of the same options
  in `arguments` (see [xcodebuild's arguments](#xcodebuilds-arguments)).

A command takes the flag of each key its run reads (see [Commands and flags](commands.md)):
`run` takes them all. `mutate-without-running` takes those that choose the mutants, `--exclude`,
`--exclude-calls`, `--coverage-threshold`, `--operators` and `--skip-operators`, and
`--keep-swiftlint-phases`, as it makes the copy. `run-without-mutating` takes those that test the
mutants and judge the run, from `--workers` and `--timeout` to `--property-survivor-rerun-limit`,
and the report and check flags. All three take `--build-timeout`, `--build-system`,
`--keep-log-folders` and the xcodebuild flags.

A flag takes what its key takes, in the key's range, and any other value is a usage error:
`--workers` must be at least 1, `--timeout` and `--build-timeout` above 0 and at most a day, 86,400
seconds, `--keep-log-folders` at least 2, and `--coverage-threshold` from 0 to 100, as their keys
must be. A flag's value is used in place of its key's, which is then not checked, and a rule between
keys holds whichever gives each value: `--property-survivor-reruns` needs `propertyTestFilter` or
`--property-test-filter`, as `propertySurvivorReruns` does. The run records and compares them as it
does the keys: a resume with a `--timeout` at least as long as every session's limit tests only the
timeouts again (see [Timeouts are run again](#timeouts-are-run-again)), one that is shorter is
refused, so is one whose flag changes a key a resume compares, such as `--coverage-threshold` or
`--build-system`, and another `--workers`, `--fail-under`, `--baseline`, `--report` or
`--suspect-kill-reruns` is only said. `--write-baseline` has no key: a baseline file is written now
and then, from a whole run.

A run that tests several mutants at once says so, and one that uses fewer workers than asked says
why:

```
👷 Testing 4 mutants at a time, each in a copy of the project of its own, by default: `--workers` or `mutationTestWorkers` sets another count.
👷 Testing 4 mutants at a time, from one build, as your tests wrote nothing in the project.
👷 Testing 3 mutants at a time, though 4 workers were asked for: only 3 are left to test.
👷 Testing 4 mutants at a time on this Mac, by default: `--workers` or `mutationTestWorkers` sets another count.
👷 Testing one mutant at a time, though 4 workers were asked for: a Mac app's test runs share its UserDefaults, saved state and container, so workers would see each other's.
```

## xcodebuild's arguments

For an xcodebuild project, SwiftMutator runs `arguments` as they are for the baseline, adds
`-enableCodeCoverage YES` to them for the coverage run, in place of their own `-enableCodeCoverage`,
and builds once with all of them but the `test` and `build` actions, plus
`-derivedDataPath DerivedData` unless they give one, and `clean build-for-testing`. Each
mutant's run is `test-without-building -destination <first destination> -xctestrun
muter.xctestrun`, or its worker's simulator and `.xctestrun`, with your other arguments after it
([#123](https://github.com/Joseph-Cursio/SwiftMutator/issues/123)). So what says which tests run
and how, such as `-only-testing`, `-skip-testing`, `-only-test-configuration`, `-test-iterations`,
`-retry-tests-on-failure` and `-test-timeouts-enabled`, holds for every mutant as it does for the
baseline. A wrapper script with `buildSystem: xcodebuild` gets them the same way, its own flags
among them. For a scheme with several test plans, mutants run the default plan's tests, as the
baseline does; to test with another, put `-testPlan` and its name in `arguments`. A mutant's run
leaves out, each with its value:

- **What `-xctestrun` replaces:** `-project`, `-workspace` and `-scheme`, which xcodebuild refuses
  with it, and `-testPlan`, as the `.xctestrun` holds the plan the build was given.
- **What SwiftMutator sets:** every action, such as `test` or `clean`, and every `-destination`. With
  a worker, as every mutant's run has, also `-derivedDataPath`, as each worker keeps its own, and
  `-collect-test-diagnostics` when it passes `never`. On a simulator of its own, also the parallel
  testing options: xcodebuild takes `-parallel-testing-enabled` only once, and the worker tests one
  test at a time.
- **What would slow or break each run:** `-quiet`, which hides the lines that tell a failed test from
  a crash, so a kill would count as a runtime error, `-resultStreamPath`, and `-enableCodeCoverage`,
  which the build already had: `-enableCodeCoverage NO` still builds the tests without coverage.
- **`-only-testing`, when `propertyTestFilter` chooses the tests:** xcodebuild runs every test any
  `-only-testing` names, so yours would undo the filter. `-skip-testing` still holds.

Build settings, such as `SWIFT_TREAT_WARNINGS_AS_ERRORS=NO`, and options only a build reads, such
as `-configuration`, are kept: xcodebuild takes them on a run from an `.xctestrun`, and a wrapper
script may read them. Arguments that would break SwiftMutator's own calls are a configuration
error, 255, whose reason names the argument and says what to do instead:

- an action but `test`, `clean` and `build`, such as `archive`, or `build-for-testing` and
  `test-without-building`, which SwiftMutator runs itself;
- `-xctestrun` and `-testProductsPath`, as each mutant's run tests from the `.xctestrun` the build
  writes;
- `-resultBundlePath`, as the coverage run, the build and the baseline would write one bundle, and
  xcodebuild fails a run whose bundle is already there;
- `-enumerate-tests`, which runs no test, so every mutant would survive.

The workspace or project, the scheme and the destinations can also be given apart from
`arguments`: by the `workspace`, `project`, `scheme` and `destination` keys, or for one run by
`--workspace`, `--project`, `--scheme` and `--destination`, which is repeatable
([#262](https://github.com/Joseph-Cursio/SwiftMutator/issues/262)). SwiftMutator writes them into
`arguments` as the run starts, before it checks them, so all of the above holds for them:

- **The flag wins.** A flag replaces its key and every occurrence of its option in `arguments`,
  where the first one was: `--destination` replaces every `-destination`, and `--workspace` or
  `--project` replaces a `-workspace` or a `-project`, as xcodebuild opens only one.
- **A key that disagrees with `arguments` is refused.** A key is added where `arguments` lack its
  option: a workspace or project at the front, a scheme right after the workspace or project (or at
  the front without one), the destinations just before the first action. One that `arguments` give
  with another value is a configuration error, 255, that names both, as the run can't tell which is
  meant; the same value is fine, and `arguments` keep their spelling and place. Destinations
  compare in order, each by its `key=value` pairs; paths compare in the project's folder, so
  `./App.xcworkspace` is `App.xcworkspace`. `workspace` with `project`, or with a `-project` in
  `arguments`, is refused too.
- **For xcodebuild alone.** `swift test` has no scheme, destination, workspace or project, so any of
  them refuses a SwiftPM run, and a wrapper script takes them only with `buildSystem: xcodebuild`.
- **Relative paths.** Name a workspace or project relative to the project's folder, as
  `App.xcworkspace`, so the run opens the one in the copy it mutates. An absolute path, or one that
  leaves the folder, as `../App.xcworkspace`, is refused: it would build your project, not the copy.
- **Recorded in `arguments`.** The results file records the `arguments` they make, not the keys, and
  a resume, a shard merge and a baseline file compare the destination as part of `arguments`, in
  order. So moving an option from `arguments` to its key resumes the run only when `arguments` had
  it where the key is added, as `init` writes them: `scheme: App` resumes a run whose `arguments`
  were `[-project, App.xcodeproj, -scheme, App, -destination, D, test]`, but not one that gave the
  scheme after the destination.

## Choosing the files

Discovery mutates the Swift files the project builds, less those the excludes leave out, and, with
coverage, those the tests never ran.

- **Which files it starts from.** When `executable` is `swift`, the Swift files the tested package
  compiles, as `swift package describe` lists them: the package `--package-path` in `arguments`
  names, or else the one in the project's folder, with those of the local packages in the project
  it depends on, at any depth, through a linked package outside the project too. Only the targets its tests can reach count: those its test targets depend on, and
  its executable targets, which a test can run as a process, with what they depend on in turn, at
  any depth. So an example or an unused target is left out, with or without coverage;
  `--files-to-mutate` with `--skip-coverage` can still name its files. Without a test target,
  every target counts. Test,
  plugin and snippet targets' files aren't included, nor files that a link to a folder leads
  outside the project to. The same goes for a package that xcodebuild opens, with no project or
  workspace beside it, described by that Xcode's `swift`. For an Xcode project or workspace, the
  project's Swift files, less those in hidden folders or hidden themselves and, in a git
  repository, those git ignores, that a target the scheme's test action builds compiles, as its
  project files say: a target's Sources phase, the folders synced with its groups less the files
  their exceptions take out, and a local package's folder whole, its tests included, with what
  the links in its targets' folders lead to, and with the local packages it depends on, which are
  looked for from the path it is reached by, through a link too, as Xcode does. A project opens
  the packages below a folder synced with a group too, at any depth. Not a package a workspace
  entry or a folder reference names by a path that is itself a link, which Xcode opens only at
  times, unless a manifest or a project's package reference names it too. The targets it builds are those the scheme `-scheme` names builds
  for testing, tests, or tests in its test plans, and those they depend on, link, embed or are
  hosted by, at any depth, and the local packages those use; when the scheme can't say, as with
  no shared or user scheme file, or a test plan Xcode makes itself, every target counts, and
  every local package. A package that the workspace or a project only opens doesn't count, unless
  something the scheme builds uses a remote package: that one's manifest, which SwiftMutator
  doesn't read, may name any opened package. Nor does one that only a project's package reference
  names and only the scheme or a test plan tests, as xcodebuild leaves such tests out. Not a
  file only a test target compiles, which is a test file, unless a target under test compiles it
  too, nor one no such target compiles, as an example's, an unused tool's or a script's. That reads the workspace or project
  the test command opens, and the projects it references; when it can't tell, as for a target an
  external tool builds or a project file it can't read, a warning says so and every one of those
  files counts. A run with coverage keeps any file the coverage names too, and with `--since`,
  a change only to a file the targets leave out ends the run before coverage only when coverage
  is skipped. For a wrapper script,
  or when describe can't list the files, as when `--package-path` names a package outside the
  project, they are the project's Swift files, less those in hidden folders or hidden themselves
  and, in a git repository, those git ignores. That leaves out a source a build step generates and git
  ignores, even if a target compiles it, and a notice names those the coverage run built (the
  first five, then how many more); `--files-to-mutate` can still name it.
- **A build step that writes a mutated file.** A Run Script phase that generates code, such as
  SwiftGen's or Sourcery's, or copies a template over a file, can write it again after
  SwiftMutator mutated it, taking its mutants' switches with it: their tests would run the
  original code and survive. After xcodebuild's build for testing, SwiftMutator reads every
  mutated file back, and stops if one lost a switch, naming the file. Leave it out with `exclude`,
  or have the phase skip SwiftMutator's builds: xcodebuild passes a build setting in `arguments`,
  such as `SWIFTMUTATOR=YES`, to Run Script phases as an environment variable. A test plan is
  then made again, as `run-without-mutating` reads no `exclude`.
- **What coverage keeps.** With coverage, only the files its data names are kept: those with code in
  a binary the coverage run built, whether the tests ran that code or not. A file of nothing but
  globals' and static properties' values, which the data can't name, is kept too when it is beside
  one the data names (see [What gets mutated](what-gets-mutated.md#mutants-outside-function-bodies)).
  For `swift test` the binaries
  are the test bundles, and the tested package's executables that the tests ran as processes, as a
  test runs a command-line tool with `Process`: one counts when a file of its own executable target
  ran, and then so do the libraries only it links (unless `--test-product` builds one product
  alone). One a test target imports is in that test bundle anyway. For xcodebuild, every product
  the run built, so an app that UI tests launch counts. That leaves out an example app in no target
  the tests build, and an executable no test runs. A test that runs one with an `environment` of
  its own, kills it, or leaves it running past the tests' end gets no profile from it, so it counts
  as not run too: `--files-to-mutate` with `--skip-coverage` can still name those files.
- **The default excludes.** A path that contains any of these is left out: `/Package.swift`,
  `/Package@swift-`, `/Build/`, `/DerivedData/`, `/Carthage/`, `/Pods/`, `/fastlane/`, `/Spec/`,
  `/Tests/`, `Tests.swift`, `Spec.swift`, `/Mocks/`, `/Stubs/`, `/Fakes/`, `/TestHelpers/`,
  `/TestSupport/`, `Mock.swift` and `/Snippets/`. Nothing can bring back a file in `/.build/`,
  `/.swiftpm/` or `/muter_tmp/`, or the project's own `Package.swift` and `Package@swift-*.swift`.
- **How an entry matches.** Each path is matched as it is in the project, such as
  `./Sources/App/Model.swift`. An entry without `*` matches a path that contains it literally,
  including any `?` or `[…]`. For example, the `?` in `Sources/App/Model?.swift` is part of the
  file name. An entry with `*` is a glob over the path from the project's folder, where a leading
  `/` or `./` makes no difference: `*` and `?` stay within one folder, `**/` stands for any number
  of folders, none included, and `[…]` or `[!…]` matches one of a set of characters. So `Sources/Generated/*.swift`
  leaves out that folder's files but not its subfolders', `Sources/**/*Model.swift` every
  `…Model.swift` in `Sources` and below, and `**/Mocks/*.swift` the files of every `Mocks` folder.
  Braces (`{a,b}`) and regular expressions aren't supported.

An `exclude` entry that starts with `!` keeps what the rest of it matches, including files the
defaults leave out, but not the files nothing can bring back. A lone `!` keeps nothing. In YAML,
an entry that starts with `!` must be quoted. An unquoted `!` starts a tag and leaves an empty
entry, which SwiftMutator refuses in the `exclude` key. So write:

```yaml
exclude:
  - /Generated/          # leave out generated code
  - "!/Stubs/"           # but mutate the Stubs module, which the defaults leave out
```

With coverage, a file in a `Tests` folder or whose name ends in `Tests.swift` is taken for a test
file, whose code the coverage doesn't count, so only `--skip-coverage` mutates it, `!` or not.

For one run:

- `--exclude <pattern>`, repeatable, adds an entry to `exclude`, as `--exclude /Generated/` or
  `--exclude '!/Stubs/'` (quoted, as a shell may read `!`). `--exclude ''` is accepted and
  matches no paths. A resume compares the entries, as it does the key's.
- `--files-to-mutate <path>` mutates only the files it names, by their path in the project, or an
  absolute one in it: a file, a folder, which names every Swift file in it but hidden ones, or a
  glob, as `exclude` takes one, such as `Sources/**/*.swift`, whose matches may be folders too.
  Entries are comma-separated or given again, and a file named twice is mutated once. The excludes
  and the coverage filter still apply, so a file at or below `coverageThreshold`, or
  `--coverage-threshold`, which by default is one whose code no test ran, isn't mutated:
  `--skip-coverage` turns that off. Each entry that leaves no file says why:
```text
⚠️ --files-to-mutate Sources/Missing.swift names no Swift file.
⚠️ --files-to-mutate Tests names only files the excludes leave out; an exclude entry that starts with ! keeps them.
```

## Choosing the operators

Every operator runs by default: `RelationalOperatorReplacement`, `RelationalBoundary`,
`RemoveSideEffects`, `ChangeLogicalConnector`, `SwapTernary`, `NegateConditional`,
`ChangeArithmeticOperator`, `FlipBooleanLiteral`, `ReplaceBooleanValue`, `ReplaceReturnValue`,
`ReplaceNilCoalescing` and `SwapRangeOperator`. `swift-mutator operator all` explains them, as does
[Docs/mutation_operators.md](mutation_operators.md). To use fewer, name them in
`muter.conf.yml`, or on the command line for one run, where `--operators` and `--skip-operators`
take several names separated by spaces:

```yaml
# Only these operators.
operators: [RelationalOperatorReplacement, ChangeLogicalConnector]
# Or every operator but these. With both keys, these are left out of `operators`.
skipOperators: [RemoveSideEffects]
```

- **`--operators`** wins over both keys, so it can use an operator that `skipOperators` leaves out.
- **`--skip-operators`** is taken in place of `skipOperators`, and leaves operators out of
  `--operators`, or else of `operators`, or else of them all.
- **A name that isn't an operator is refused,** in either key or option, before the run starts, as
  is a choice that leaves no operator, and an empty `operators`.
- **Leaving out `RelationalOperatorReplacement` or `ReplaceNilCoalescing` hands their code to
  others.** While each is on, other operators leave it the code its own mutants stand for. Without
  `RelationalOperatorReplacement`, `NegateConditional` negates a condition that is one comparison,
  as in `if a == b`, and `ReplaceBooleanValue` replaces a value that is one, as in `return a < b`.
  Without `ReplaceNilCoalescing`, `ReplaceReturnValue` replaces a `??` whose fallback is already
  its value, as in `return n() ?? 0`, and `ReplaceBooleanValue` the literal one falls back on, as
  `false` in `return b() ?? false`. So other operators' mutants appear in that code, though the
  run seldom gets bigger: `if a == b { work() }` goes from three mutants to two. Each operator's
  section in [Docs/mutation_operators.md](mutation_operators.md) says what it leaves to which.
- **A resume or a reuse compares the operators chosen,** not how they were chosen: a change of these
  keys that chooses the same operators is no difference.
- **A test plan's run and `--mutant`** don't narrow to the keys. A plan holds its own operators, and
  `--mutant` looks for its mutant among them all, even one the keys leave out. If that misses it, it
  tries the keys' operators, as a mutant nested in a `some` body can be kept only with fewer operators.
  A mutant that only a run with `--operators` kept this way can't be named.

## Timeouts are run again

With every worker's tests competing for the same cores, a slow test can pass the time limit that it
keeps to under less load, and its mutant ends as a timeout, which the score counts as a survivor
([#76](https://github.com/Joseph-Cursio/SwiftMutator/issues/76)). So a run on several workers runs
each of its timeouts again once every other mutant is tested: in job order, on a quarter of the
workers, at least one, and under the same limit. A build error then counts as one, but five in a row
don't stop the run, as they do among first runs. A mutant that loops forever times out again, at
the cost of a second limit; one that was only slow is killed or survives. The progress bar and lines
don't count the reruns, which are said apart:

```
🔁 Running 19 timeouts again, one at a time, under the same 24 s limit: at most 8 min.
🔁 1 of 19 survived at ConfigurationPersistenceProtocol.swift:36:56 (removed line), in 13.3 s
…
🔁 6 of 19 timed out again at LargeStackWorkers.swift:103:31 (removed line), in 24 s
…
🔁 Ran 19 timeouts again, and 15 changed: 15 survived, 4 timed out again.
```

That was SwiftProjectLint's `--sample 200 --seed 157871` under `--timeout 24`, on 4 workers, where
one test run alone takes about 14 s. The reruns took 5 of the run's 15 minutes. All 15 that changed
survive in a whole run under the default limit, and of the 4 that timed out again, 3 time out there too;
the fourth is killed there, after more than 24 s.

This is about a run stopped at the time limit. In one that ends by itself, a crash shows in its exit
status, or, with a status of 0, in tests that start and never end, not in these lines: see [How a test
run is classified](results-and-logs.md#how-a-test-run-is-classified).

A timeout that a failed test or a crash in its log doesn't explain still counts as a survivor,
unlike Stryker, which counts it as killed. No test was shown to catch the mutant, and as above, a
timeout is often a mutant that was only slow. One whose log shows a failed test is killed, and one
that shows a crash counts as a crash
([#89](https://github.com/Joseph-Cursio/SwiftMutator/issues/89)). A crash shows as the Swift runtime's
`Fatal error`, `Precondition failed` or `Assertion failed`, SwiftPM's report of a test process ended
by a signal, or xcodebuild's `Restarting after unexpected exit, crash, or test timeout`. After a
crash, xcodebuild runs the tests left in a new runner, and launches another at each further crash, so
a mutant that crashes every test reaches the limit before the summary that would show it failing. A
passing baseline that prints one, as a test that catches a trap or a test of a test reporter does,
keeps its kind from counting: see [Killing tests and suspect
tests](results-and-logs.md#killing-tests-and-suspect-tests).

The rerun's result is the one the report gives, unless it fails and the mutant's code ran neither
time: that kill is tested once more, as [any kill whose code never
ran](running.md#whether-a-mutants-code-ran) is. The results file keeps both: the rerun's line, with
`rerun`, follows the first run's. Each keeps a log of its own by the rule for mutants' logs (see
[Results file](results-and-logs.md#results-file)), the rerun's with ` (rerun)` before `.log`, and its line names it only
then: a rerun killed by a failed test its line names keeps none, unless `keepAllLogs: true` is set
(see [Docs/results-file.md](results-file.md)). A run on one worker, as an xcodebuild
run on a Mac whose tests an app hosts always is, has no lower load to offer. Of its timeouts, it runs
again only [those whose code never ran](running.md#whether-a-mutants-code-ran).

A timeout that holds up at lower load may still be a mutant that only takes longer than the limit,
such as one whose tests fail after a slow retry. To give the timeouts more time without testing
everything again, resume the run with a longer limit: `--resume` with a `--timeout` at least as long
as the limit of every session in the results file, which its header records as `timeoutSeconds`. It
goes ahead, tests every timeout under a shorter limit again, and keeps every other result, as a run
that ended in time ends the same under a longer limit:

```
♻️ Resuming the run in /…/results.jsonl: 196 results still hold, so 4 mutants are left to test (4 timeouts under a shorter limit).
ℹ️ mutationTestTimeout was not set and is 60 now, no shorter than any session's limit: the timeouts under a shorter one are tested again.
```

A shorter limit is refused, as a result that ended in time under the longer one may not under it,
and so is a resume without `--timeout` after one with it, as the default only the baseline sets, and
a new limit for a file that holds results `--reuse` kept, as it doesn't record the limit they were
tested under. A finished run can be resumed this way too. `--reuse` takes a longer limit by the same
rule, and tests every timeout again in any case.

## Stopping at the first failed test

One failed test is enough to kill a mutant, so by default a mutant's test run stops at its first
failed test, or at a crash before any failed test, which counts as a crash (`stopAtFirstFailure`,
or `--[no-]stop-at-first-failure` for one run). Its log ends with a note that names the line that
stopped it. Runs with no mutant on, such as the baseline and control runs, and `--mutant`'s one
mutant always run to their end.

- **SwiftPM.** Every `swift test` run can stop, unless `arguments` retry failing tests with
  `--repeat-until`. A crash is SwiftPM's report of a test process ended by a signal. On
  SwiftProjectLint, 255 mutants on 4 workers took 37% less time, and no verdict changed.
- **xcodebuild.** A run on a simulator can stop: a worker's simulator of its own (see [xcodebuild
  workers](#xcodebuild-workers)), or the first `-destination` when it names a simulator, as
  `platform=iOS Simulator,name=iPhone 17 Pro` does, or an `id=` or `name=` alone that simctl lists
  as a simulator. Killing xcodebuild ends the simulator's test process within 0.2 s
  ([#81](https://github.com/Joseph-Cursio/SwiftMutator/issues/81)). So can a run on this Mac,
  `platform=macOS` with or without an `arch=`, when every test target it tests runs in Xcode's
  `xctest` agent, as a Swift package's do: the agent is xcodebuild's own child, and killing
  xcodebuild's process tree left no test process 0.2 s later (see [On a Mac](#on-a-mac)). Nothing
  has measured it on a device, nor for a Mac app's hosted tests. A crash is the Swift runtime's
  `Fatal error`, `Precondition failed` or `Assertion failed` line, or xcodebuild's `Restarting after
  unexpected exit, crash, or test timeout`, on a simulator and on a Mac alike; a Swift Testing test
  that crashes prints only the runtime's line. Parallel testing's `Test case '…' failed on '…'`
  lines never stop a run, as they read the same for a crash. On BonMot's iOS tests, 104 mutants on 2
  simulator workers spent 38% less time testing mutants (28% less in all), and no verdict changed; a
  crashed mutant's run took about 1.5 s, not up to 17 s. On a Mac it is on by default too, as the
  same kill ends the tests there: on BonMot's macOS tests, the same 104 mutants on 4 workers spent
  38% less time testing mutants (28% less in all) over two runs each way, and no verdict changed; a
  crashed mutant's run took 0.9 s, not up to 16 s.
- **When xcodebuild runs don't stop.** On a Mac when an app hosts a test target the run tests, or
  the `.xctestrun` doesn't say what runs it: the app host isn't a child of xcodebuild, and nothing
  measured that stopping xcodebuild ends it. With Mac Catalyst's `variant=`, on a device, on
  a `generic/` destination, with `-retry-tests-on-failure` in `arguments`, and when the tests
  include a UI test target, whose app can outlive a stopped run: `-skip-testing:<target>` in
  `arguments` leaves one out. Nor when a lone worker tests on the first `-destination` with parallel
  testing on, in the scheme, the test plan or `arguments`: its runs test on clones of the simulator,
  or in several test processes on a Mac, whose failed tests xcodebuild reports only in the `failed
  on` lines, and stopping them wasn't measured. A worker's simulator of its own tests one test at a
  time, as each of several workers on a Mac does, so their runs stop; on the destination,
  `-parallel-testing-enabled NO` in `arguments` does the same. A test plan that retries failing
  tests isn't seen: a flaky test that fails and then passes on its retry would count as a kill, so
  set `stopAtFirstFailure: false` for one.
- **Lines that only look like a failure.** A passing baseline, or an xcodebuild worker's run with
  no mutant on, that prints a line shaped like a failed test or a crash turns stopping off for the
  run, and says so (see [Killing tests and suspect tests](results-and-logs.md#killing-tests-and-suspect-tests)).

`stopAtFirstFailure: true` with a test command that can't stop says why as mutation testing starts,
or, for a lone xcodebuild worker that tests in parallel, once the worker is known, and its runs go
to their end. A mutant that both fails a test and crashes is killed by whichever comes first. The
results file's header records whether the session's runs stopped (`stopsAtFirstFailure`).

## Workers and release mode

Measured on SwiftProjectLint's whole repo, 2,463 mutants, on an 18-core Mac, with
`--skip-coverage` and one run per setting
([Docs/release-and-workers-2026-10.md](release-and-workers-2026-10.md)):

- **`mutationTestWorkers`.** 2 workers took 39 min, 3 took 30, 4 took 27, 6 took 24 and 8 took 24.
  Each worker past the first adds a clone and its build, and every test run slows as the load rises,
  so the gain falls off fast; two runs with 4 workers differed by 13%. On that machine 4 was a safe
  choice, and 6 or 8 helped a little; a machine with fewer cores will do best with fewer. More workers
  also make false kills from tests that share state outside the project more likely (see
  [Tests that share state across workers](#tests-that-share-state-across-workers)): with 8 workers,
  before direct runs kept each worker's `UserDefaults` apart, tests that write them killed 9 mutants
  that most runs didn't.

  **The default.** A SwiftPM project with no `mutationTestWorkers` or `--workers` tests on half the
  machine's processors, at most 4, and, as a clone costs about one build, on one more worker for each
  50 mutants: 1 below 50, 2 from 50, 3 from 100 and 4 from 150. Each clone adds about one build folder
  of disk while the run lasts. Workers that [share one build](#workers-and-release-mode) need no clone,
  so that rule doesn't hold them back: only the machine and the number of mutants do. An xcodebuild
  project that tests on a simulator defaults to at most 2 (see
  [xcodebuild workers](#xcodebuild-workers)), and other build systems to 1. The default was set from
  the one project measured here, on one 18-core machine; `mutationTestWorkers: 1` gives what it was
  before.

  A clone whose baseline fails, or that can't be copied, as with a suite that can't run beside a copy
  of itself or a disk that fills up, makes a default run test one mutant at a time, and say so, rather
  than stop:

  ```
  👷 Testing one mutant at a time instead: worker 1's copy of the project didn't pass the baseline the first one passed (its log is baseline run worker 1.log), so your tests may not run beside a copy of themselves, or the builds ran out of disk space or memory. `mutationTestWorkers: 1` skips trying.
  ```

  With a count you asked for, the same failure stops the run, with status 3.

  **One build.** Clones are for tests that write in the project, so a run whose tests don't needs none.
  The run that checks [direct runs](why-a-fork.md) also compares the copy's files
  before and after it, every file and folder's size and time, `.build` included, so a fixture a test
  writes and removes shows too. If nothing changed, the workers test from the copy's build, with no
  clone made or built. Each keeps its own temporary directory and active-mutant file, and, for Swift
  Testing tests on macOS, its own `UserDefaults`; XCTest tests run by `xctest`, and every test on
  Linux, share `UserDefaults` as under `swift test` (see
  [Tests that share state across workers](#tests-that-share-state-across-workers)). If anything
  changed, each gets a clone, and the run says what changed:

  ```
  ℹ️ Workers can't share one build: a run of your tests, with no mutant on, changed Tests/MyTests in the copy.
  ```

  So does a direct run that includes XCTest tests when `propertyTestFilter` is set, as property and
  example reruns then run `swift test` in each worker's own folder:

  ```
  ℹ️ Workers can't share one build: property and example reruns of XCTest tests run `swift test`, in each worker's own folder.
  ```

  On 150 mutants sampled from SwiftProjectLint, with 4 workers and two runs of each
  ([Docs/release-and-workers-2026-10.md](release-and-workers-2026-10.md#workers-sharing-one-build)):

  | | Whole run | To the first result | CPU time |
  | --- | --- | --- | --- |
  | A clone for each worker | 534 s, 540 s | 203 s, 195 s | 83 min, 89 min |
  | One build | 392 s, 402 s | 75 s, 73 s | 57 min, 59 min |

  That is about 2 min less for the three clones' copies and builds, and about 1.9 GB of disk less for
  each, going by the copy's build folder. Mutants tested no faster, and all four runs gave all 150
  the same verdict. The saving is the same whatever the run's length, so it is 26% of this run, and,
  as a whole run of those 1,771 mutants takes an hour or two, which wasn't timed, about 2–3% of that.
  The check adds about 0.6 s, for those 27,741 files and folders.

  With no clones to pay back, a small run uses every worker. On 40 mutants of the same project, two runs
  of each, all 40 got the same verdict in all six runs:

  | | Whole run | Testing the mutants, after the first result | CPU time |
  | --- | --- | --- | --- |
  | One worker | 214 s, 217 s | 144 s, 146 s | 15 min, 15 min |
  | 4 workers, a clone for each | 275 s, 266 s | 80 s, 72 s | 42 min, 42 min |
  | 4 workers, one build | 150 s, 144 s | 77 s, 72 s | 16 min, 16 min |

  A small run whose tests do write in the copy stays on one worker, as a clone wouldn't pay back there,
  and prints the line above.

  The check runs with no mutant on, so it can't see a test that writes in the project only when a
  mutant sends it there. Another worker can then read what it wrote. `workersShareBuild: false`, or
  `--no-workers-share-build` for one run, gives each worker a clone whatever the check finds.
- **Release-mode tests.** With `arguments: [test, -c, release, -Xswiftc, -enable-testing]` the same
  run took 19 min instead of 27, with about the same verdicts. `-enable-testing` keeps
  `@testable import` working. The tests ran 2.8 times as fast, but the builds took longer and setup
  went from 2 min to 10, so with 4 workers it pays off only above about 1,250 mutants, and above
  more with more workers. With coverage on, the coverage run is also built in release, which
  wasn't measured.
  - Tests that look for a product in `.build/debug` fail the baseline in release mode, which stops
    the run. Link `.build/debug` to the release products, or find the product another way.
  - Release mode can also lose kills without any warning: an `assert` or `assertionFailure` isn't
    evaluated, and code and tests under `#if DEBUG` drop out. `precondition` is still checked. If
    your code relies on them, compare a release run's survivors with a debug run's.

### Tests that share state across workers

Workers test at the same time, as the same user. Each has its own copy of the project, or shares
one that [its tests didn't write in](#workers-and-release-mode), and its own temporary directory, but
nothing else outside the project. So a test that writes a fixed key, file or
port can fail another worker's test, which kills a mutant that test doesn't check. That's a false
kill, and it raises the score.

Each SwiftPM worker's temporary directory is `sm-<hash>` in the usual one, named the same for each of
its runs, as SwiftPM's manifest cache needs. `TMPDIR` names it for every run. On macOS Foundation's
`NSTemporaryDirectory()` and `FileManager.temporaryDirectory` don't follow `TMPDIR`, so each worker's
runs also set `DIRHELPER_USER_DIR_SUFFIX`, which moves them there, and moves the system's cache
directory the same way. macOS doesn't document that variable, so a later macOS could drop it, and
Foundation's temporary directory would then be shared again; a test here checks it. What the runs
leave there goes at the end of the run. macOS keeps an empty `sm-<hash>` folder, one for each worker's
folder, which the next run of that project uses again.

What workers share:

- A suite you open with a fixed `UserDefaults(suiteName:)`, the keychain, fixed temporary paths and
  ports.
- `UserDefaults.standard`, and `@AppStorage` without a `store:`, when mutants' tests run through
  `swift test`, by `xctest` or on Linux. On macOS, [direct runs](why-a-fork.md) keep these
  apart for Swift Testing tests. A run with more than one worker prints a line when this applies,
  whether or not your tests use `UserDefaults`.
- The same, and your home folder, for [xcodebuild workers on a Mac](#xcodebuild-workers), whose
  tests all run in Xcode's `xctest` agent. A run with more than one prints:

  ```
  ℹ️ Workers on this Mac share `UserDefaults.standard` and your home folder, as Xcode's `xctest` runs every worker's tests: tests that write to them can fail each other and kill mutants they don't check. See "Tests that share state across workers" in SwiftMutator's Docs/configuration.md.
  ```

This is about SwiftPM workers, and xcodebuild workers on a Mac, each of which has a temporary
directory of its own too (see [On a Mac](#on-a-mac)). On a simulator, each [xcodebuild
worker](#xcodebuild-workers) tests on one of its own, with its own `UserDefaults` and keychain.

Here is what that does, on a small package with 12 mutants, whose tests check none of its code, so
every kill is false. Each test writes a value of its own to a fixed key, and checks it's still there:

| The test's store | Workers | False kills |
| --- | --- | --- |
| `UserDefaults.standard`, in direct runs of Swift Testing tests on macOS | 2 | 0 |
| `UserDefaults.standard`, in `swift test` runs | 2 | 12 |
| `UserDefaults(suiteName:)`, a fixed name | 2 | 12 |
| `UserDefaults(suiteName:)`, a fixed name | 1 | 0 |
| `UserDefaults(suiteName:)`, a new UUID in each test | 2 | 0 |

**The fix belongs in your tests.** Inject the store, so a test can pass one of its own, and give
`@AppStorage` a `store:`. A stand-in that keeps its values in memory leaves nothing behind. A test
that needs a real `UserDefaults` can open a suite named with a UUID:

```swift
let name = "MyTests.\(UUID().uuidString)"
let store = try #require(UserDefaults(suiteName: name))
defer { store.removePersistentDomain(forName: name) }
```

A fixed suite name won't do, as every worker opens the same suite. `removePersistentDomain` empties
the suite, but leaves an empty file in `~/Library/Preferences` for each run of the test: 16 from
that run of 12 mutants. Removing the file in the test doesn't always work, as 5 of about 16 came
back, so remove them once the run is over:

```bash
rm ~/Library/Preferences/MyTests.*.plist
```

Until the tests are fixed, `mutationTestWorkers: 1` avoids false kills like these, at the cost of
speed.

**Control runs can find these tests.** A control run runs beside the other workers, with no mutant
on, so a test that fails in one is marked flaky, and the reports count a kill only such tests were
recorded failing for as one without them. There's one for each 100 mutants by default, so none in
a run below 100 (see [Control runs](results-and-logs.md#control-runs)). With `controlRunEvery: 4` on the fixed suite's
run above, all 3 control runs failed and named the test, and each kill read `(suspect only)`.

### xcodebuild workers

An xcodebuild project whose first `-destination` is a simulator, such as
`platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5`, or one named by its `id=` alone, tests N
mutants at once with `mutationTestWorkers: N` or `--workers N`
([#103](https://github.com/Joseph-Cursio/SwiftMutator/issues/103)). With neither, it tests on 2
workers on a Mac with enough processors and memory, once there are enough mutants to pay for the
second simulator, and otherwise on one (see the default count, below). With one worker,
SwiftMutator also tests on a simulator of its own when that should be faster: on
MacCloud_client_iOS, a mutant's run took 7 s on one, against 22 s on the destination (see [One
worker on a simulator of its own](#one-worker-on-a-simulator-of-its-own), below). A Mac whose tests
no app hosts tests several mutants at once too, every worker on the Mac (see [On a
Mac](#on-a-mac), below).

- **The default count.** With no `mutationTestWorkers` or `--workers`, a run tests on half the
  machine's processors, one worker for each 16 GB of its memory, and at most 2: a Mac with 4 or
  more processors and 32 GB or more tests on 2, and one with less on 1. Each simulator past the
  first costs 15 to 30 s to make, boot and check, so the second is made only for 50 mutants or
  more; with fewer, the run has one worker, which may still get a simulator of its own (below).
  The count of mutants includes those that won't compile, which only the baseline finds.
  `oneWorkerSimulator: false` keeps the count at 1. A default count says so:

  ```
  👷 Testing 2 mutants at a time, each on a simulator of its own, by default: `--workers` or `mutationTestWorkers` sets another count.
  ```

  Measured on a copy of BonMot's iOS tests, 363 mutants with parallel testing off, on an 18-core
  64 GB Mac, with two runs of each, every run giving every mutant the same outcome:

  | Workers | Whole run | Before the first mutant | Mutants | Memory at its peak, above idle |
  | --- | --- | --- | --- | --- |
  | 1, on the destination | 541 s, 525 s | 7 s, 7 s | 512 s, 497 s | 3.1 GB, 3.7 GB |
  | 2 | 345 s, 340 s | 36 s, 35 s | 285 s, 282 s | 12.6 GB, 18.1 GB |
  | 3 | 309 s, 297 s | 56 s, 49 s | 227 s, 223 s | 22.5 GB, 24.1 GB |
  | 4 | 317 s, 312 s | 69 s, 65 s | 222 s, 220 s | 27.4 GB, 28.4 GB |

  The mutants stopped gaining at 3 workers, while the setup grew with each simulator, and a
  simulator took far more memory than the 3 GB SwiftMutator once assumed. On MacCloud_client_iOS,
  2 workers took 175 to 186 s and 4 took 167 to 169 s, at a peak of 9.9 to 10.8 GB and 14.9 to
  17.1 GB. `--workers` can still ask for more on a large Mac.
- **A default count checks the baseline first** when a mutant's run on your destination would
  test in parallel, as for one worker (see [One worker on a simulator of its
  own](#one-worker-on-a-simulator-of-its-own)), unless `oneWorkerSimulator: true`. N workers, each
  testing one test at a time on its simulator, test N mutants at once, so a mutant takes about
  S / N of the run's time, where S is what the baseline's tests add up to; a run on your
  destination pays a clone and a boot, more than 10 s, on top of S / K over the baseline's K
  clones. The workers are kept when S / N is no more than 10 s plus S / K: always when K is no
  more than N, or S no more than 10 s for each worker, and for 2 workers with S up to 60 s on 3
  clones, or 40 s on 4. A baseline that printed no line for a test on a clone tested one test at
  a time, so the workers are kept then too. Otherwise their simulators are deleted before their
  runs with no mutant on, and the run tests one mutant at a time on your destination, saying why:

  ```
  👷 Testing one mutant at a time on the test command's destination instead: the baseline's parallel testing spread 42.5 s of tests over 4 clones, which 2 workers testing one at a time, each on a simulator of its own, could make slower; `--workers 2` tests on 2 simulators anyway.
  ```

  With parallel testing off, a run on your destination tests one test at a time too, so the
  workers are kept without a check.

- **One simulator per worker, worker 0 included,** like the one the destination names, which no
  mutant runs on. Before the baseline, SwiftMutator makes them, named
  `swiftmutator-<project hash>-<pid>-<start>-w<n>`, and boots them while the baseline builds and
  runs. SwiftMutator never shuts your own simulator down: if it is shut down, each is a clone of
  it, with its settings and data; if it is booted, a booted simulator can't be cloned, so each is
  a new one of its kind and runtime, without your simulator's data, such as its locale, keychain,
  permissions and installed apps; if a run with no mutant on then fails, the run says how to let
  the next one clone it (see the fallback below). The baseline is your own test command, though,
  so with parallel testing on, xcodebuild shuts your simulator down to clone it, as it does
  without SwiftMutator. Every one is deleted when the run ends (see [Stopping a
  run](running.md#stopping-a-run)).
- **One build.** Every worker tests in the mutated project, from the build the baseline made, so
  no copy is made or built. Each has its own `.xctestrun`, `muter.xctestrun` for worker 0 and
  `muter-worker<n>.xctestrun` for the others, which its mutant is switched on in, and its own
  derived data. Paths compiled into the tests, such as `#filePath`, point into the mutated project,
  so tests that write next to their sources share those files across workers; on iOS, a test's
  writes to its app's container are its simulator's own.
- **Tests run one at a time within a worker**, with `-parallel-testing-enabled NO`, as they do on
  a lone worker's simulator. Otherwise xcodebuild shuts each worker's simulator down and clones it
  again on every run. That can make a
  large suite slower per run, and tests that depend on their order can give other verdicts than
  on one worker.
- **A run with no mutant on, on each simulator,** follows the baseline, all at once and with no
  mutant's time limit, only `buildTimeout`'s if it is set, so no mutant's limit pays for a
  simulator's first install and launch, which took 30 to 93 s. Its log is kept as `no-mutant run worker <n>.log`. It shows that the tests pass one at a
  time on a simulator SwiftMutator made. A run of these that the simulator failed to launch runs
  again, once, as a mutant's does (below), and its log is kept with ` (launch failed)` before
  `.log`.
- **A fallback to one worker.** If the destination names no one simulator, or a simulator can't be
  made or booted, or a run with no mutant on fails, the simulators are deleted and the run tests
  one mutant at a time on your destination, as without workers, and says why. A default count
  says it tests on the test command's destination instead, and, as a lone worker, says nothing
  for a destination that names no one simulator unless `oneWorkerSimulator: true` asked for
  simulators. A run of too few mutants for a second simulator is a lone worker's, and says what
  one says:

  ```
  👷 Testing one mutant at a time, though 4 workers were asked for: worker 2's run with no mutant on, on its simulator, didn't pass (its log is no-mutant run worker 2.log).
  ```

  A lone worker falls back the same way, and says so:

  ```
  👷 Testing one mutant at a time on the test command's destination: worker 0's run with no mutant on, on its simulator, didn't pass (its log is no-mutant run worker 0.log).
  ```

  If the simulators were new ones because your simulator wasn't shut down, and a run with no
  mutant on failed on its tests or ran past `buildTimeout`, rather than on a simulator that was
  gone or failed twice to launch it, the reason goes on to name your simulator, the state it was
  in when they were made, and its UDID, as the tests may need its settings and data:

  ```
  👷 Testing one mutant at a time, though 4 workers were asked for: worker 2's run with no mutant on, on its simulator, didn't pass (its log is no-mutant run worker 2.log). Your iPhone 17 Pro was booted when the workers' simulators were made, so they were new ones, without its settings and data: if it is booted once this run has ended, shut it down (`xcrun simctl shutdown 693E96A4-A11F-4223-B131-CFC50C9A17B8`), and the next run clones it.
  ```

  A lone worker's says "the worker's simulator was made, so that was a new one". Whether your
  simulator is booted once the run has ended depends on the run: tests on your destination boot
  it, but under parallel testing xcodebuild shuts it down to clone it, so the next run may clone
  it with nothing for you to do. Only this line says why a run fell back: the results file
  records how many workers it used, not why.

  A Mac app's hosted tests, UI tests on a Mac, and a Mac Catalyst, physical-device or `generic/…`
  destination always test one at a time: a Mac app's test runs share its `UserDefaults`, saved
  state and container, and SwiftMutator makes only simulators. A Mac whose tests no app hosts
  tests on several workers of its own (see [On a Mac](#on-a-mac), below).
- **A run the simulator failed to launch runs again**, once, on the same worker, as on one worker:
  its log shows no failed test, only such a line as `Application failed preflight checks`. The
  second run is the one recorded, and the first run's log is kept with ` (launch failed)` before
  `.log`. A run whose simulator is gone stops mutation testing, keeping the results so far, and
  keeps its log with ` (simulator gone)` before `.log`: resume it, and new simulators are made. If
  the simulator your `-destination` names was the one deleted, make it again first. A baseline the
  simulator failed to launch runs again too, once, on any number of workers, and its first log is
  kept as `baseline run (launch failed).log`.
- **Memory.** Each booted simulator holds memory: on BonMot, the run's peak rose by 9 to 14 GB
  with the second worker, and by 4 to 10 GB with each one more (see the default count, above). 2
  workers suit a Mac with 32 GB; more need more.

#### On a Mac

`platform=macOS`, with or without an `arch=`, tests several mutants at once when every test target
the run tests runs in Xcode's `xctest` agent, as a Swift package's do: no app hosts it, and it isn't
a UI test target ([#282](https://github.com/Joseph-Cursio/SwiftMutator/issues/282)). The
`.xctestrun` the build for testing writes shows it: the target's `TestHostPath` is the agent, and
it isn't `IsAppHostedTestBundle` or `IsUITestBundle`. A target that a `-skip-testing:<target>` in
`arguments` leaves out, or that their `-only-testing` doesn't name, doesn't count. There's no key
for it. With an app-hosted or UI test target, or Mac Catalyst's `variant=`, which nothing measured,
the run tests one mutant at a time, and says why, as before, and its runs go to their end.

- **The count.** As SwiftPM's: half the processors, at most 4, unless `mutationTestWorkers` or
  `--workers` says. No simulator or clone is made, so there is nothing for the mutants to pay back,
  and a run of few mutants has as many workers as mutants, up to that count:

  ```
  👷 Testing 4 mutants at a time on this Mac, by default: `--workers` or `mutationTestWorkers` sets another count.
  ```
- **One build.** As on simulators, every worker tests in the mutated project, from the build the
  baseline made, with its own `.xctestrun`, `muter.xctestrun` for worker 0 and
  `muter-worker<n>.xctestrun` for the others, and its own derived data, on your `-destination`.
  Tests run one at a time within a worker, with `-parallel-testing-enabled NO`, so that N workers
  don't each start test processes of their own on the same processors.
- **What they share.** Every worker's tests run in the `xctest` agent, so they share its
  `UserDefaults` domain and your home folder, with the keychain and ports, as SwiftPM workers' tests
  do, and the run prints a line saying so (see [Tests that share state across
  workers](#tests-that-share-state-across-workers)). A Mac app's tests share its saved state and
  container too, which is why those stay on one worker.
- **A temporary directory of its own.** Each worker's `.xctestrun` sets `DIRHELPER_USER_DIR_SUFFIX`
  and `TMPDIR` in its tests' environment, as a SwiftPM worker's runs have them, so a test that
  writes a fixed name in the temporary directory doesn't fail another worker's. The agent honours
  the first: run from such an `.xctestrun` with `xcodebuild test-without-building` (Xcode 27.2), a
  test's `NSTemporaryDirectory()`, `FileManager`'s `temporaryDirectory` and `TMPDIR` were all the
  folder it names. The folders go at the end of the run.
- **A run with no mutant on, on each worker,** follows the baseline, all at once, with
  `buildTimeout`'s limit if it is set, as on simulators. It shows that the tests pass one at a time
  with every worker testing. If one fails, the run tests one mutant at a time on your destination,
  and says why:

  ```
  👷 Testing one mutant at a time instead: worker 1's run with no mutant on, on this Mac, didn't pass (its log is no-mutant run worker 1.log); the workers' runs share this Mac's `UserDefaults` and your home folder, where tests can fail each other's.
  ```
- **A stopped run ends its tests.** The agent is xcodebuild's own child, Xcode's `xctest` in
  `MacOSX.platform`'s `Developer/Library/Xcode/Agents`. With a test that spins forever, stopping
  and killing xcodebuild's process tree, as a time limit or a stop does, left no test process 0.2 s
  later in 3 runs of `xcodebuild test` and 2 of `test-without-building` from an `.xctestrun` (Xcode
  27.2), as [#81](https://github.com/Joseph-Cursio/SwiftMutator/issues/81) measured for simulators.
  Nothing measured a Mac app's tests, UI tests or Mac Catalyst, whose runs go to their end.
- **Runs stop at their first failed test**, or at a crash, by default, as on a simulator, on any
  number of workers (see [Stopping at the first failed test](#stopping-at-the-first-failed-test)):
  the measurement above is what lets them. A lone worker on your destination that tests in parallel
  doesn't stop, as on a simulator. The results file's header records whether they stopped
  (`stopsAtFirstFailure`), and `workersOnOwnSimulators: false`, with the count in `workers`.

#### One worker on a simulator of its own

`oneWorkerSimulator`, automatic by default. With parallel testing on in the scheme or test plan,
xcodebuild shuts your simulator down, clones it and boots the clone for every mutant's run, about
15 s each time. One worker skips that on a simulator SwiftMutator makes, as a worker's, which tests
one test at a time and stays booted. It does when the first `-destination` is a simulator, 6 or
more mutants are to test, and the scheme or test plan has parallel testing on for a test target, as
the `.xctestrun` the baseline builds shows, or `-parallel-testing-enabled YES` in `arguments` turns
it on, and says so:

```
👷 Testing one mutant at a time, on a simulator of its own.
```

- **It checks the baseline first.** The baseline's lines such as `Test case 'SumTests.sum()' passed
  on 'Clone 1 of iPhone 17 Pro - App (123)' (0.010 seconds)` show how many clones its tests ran on
  and how long they took, on the first `-destination`'s device, the only one a mutant's run tests
  on. If they spread more than 10 s of tests over several clones, which one at a time on one
  simulator could make slower, or the baseline printed no such line, the simulator is deleted
  before its run with no mutant on, and the run tests on your destination, saying why:

  ```
  👷 Testing one mutant at a time on the test command's destination: the baseline's parallel testing spread 42.5 s of tests over 4 clones, which one at a time on one simulator could make slower; `oneWorkerSimulator: true` tests on one anyway.
  ```
- **Arguments that set parallel testing reach a mutant's run too.** `-parallel-testing-enabled`,
  `-parallel-testing-worker-count`, `-maximum-parallel-testing-workers` and
  `-parallelize-tests-among-destinations` in `arguments` reach a mutant's run on your destination as
  they reach the baseline (see [xcodebuild's arguments](#xcodebuilds-arguments)), so the baseline is
  checked whatever they tune. `-parallel-testing-enabled NO` keeps your destination, without a word:
  a mutant's run there then clones nothing. A simulator of its own tests one test at a time, so its
  runs leave them out.
- **The key.** `oneWorkerSimulator: true` uses a simulator whenever the destination is one and there
  are 2 or more mutants to test, without these checks, and keeps a default count's simulators
  without checking the baseline; `false` never uses one, and keeps the default count at 1, so no
  simulator is made unless `--workers` or `mutationTestWorkers` asks for more than one worker.
  `--one-worker-simulator` and `--no-one-worker-simulator` do the same for one run. More than one
  worker that was asked for uses simulators whatever it says.
- **What it leaves alone.** `--mutant` and a lone mutant to test run on your destination, as do Mac,
  Mac Catalyst, physical-device and `generic/…` destinations, and destinations that name no one
  simulator, such as a device's bare `id=`. None of them prints anything about it, but a destination
  that isn't one simulator, when `oneWorkerSimulator: true` asked for one, says why. A Mac, Mac
  Catalyst, physical-device or `generic/…` destination says:

  ```
  👷 Testing one mutant at a time on the test command's destination: a simulator of its own needs a first `-destination` that is a simulator.
  ```

  and one that names no available simulator, or more than one, such as a device's bare `id=`, says
  that:

  ```
  👷 Testing one mutant at a time on the test command's destination: no available simulator matches `-destination id=00008140-001A2B3C4D5E6F70`, or more than one does.
  ```
- **As with workers**, a booted destination gives a new simulator of its kind, without your
  simulator's data, and the simulator is deleted when the run ends.
- **Kills read differently.** A mutant that parallel testing reports as a crash of its test
  process, a `runtimeError` with no tests named, reads as `failed` on a simulator of its own, with
  the tests that killed it in `killedBy`. Which mutants are killed doesn't change. The results
  file's header records which way each session tested, in
  [`workersOnOwnSimulators`](results-file.md#header).
