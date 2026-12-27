# Commands and flags

`swift-mutator <command> [flags]`. `run` is the default, so `swift-mutator --workers 4` is
`swift-mutator run --workers 4`. `swift-mutator help <command>`, or `-h` or `--help` after it,
lists a command's flags, and `--version` prints SwiftMutator's version. A flag the command doesn't
take, a value it can't read, or two flags that can't go together is a usage error, which exits with
64 before anything runs; the message names the flag. The rows below say what each flag does in one
line, and link to the section that explains it.

A flag that names a configuration key, such as `--workers` for `mutationTestWorkers`, takes its
place for one run, except `--exclude` and `--exclude-calls`, which add to `exclude` and
`excludeCalls`, and a resume compares it as it does the key (see [Configuration](configuration.md)).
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

## run

Mutates the Swift project in the current folder, or in `--project-folder`'s, and tests each mutant:
in a copy beside it, `<project>_mutated.noindex`, with the configuration in `muter.conf.yml`, which
`init` writes. It prints a report, or saves it with `-o`, and saves every result in a results file
as it goes (see [Results file](results-and-logs.md#results-file)). Its exit status says how it ended (see
[Exit status](ci-checks.md#exit-status)).

| Flag | Meaning | Default |
|---|---|---|
| `--files-to-mutate <path>` | Only mutate these files, folders or globs; comma-separated or repeated ([Choosing the files](configuration.md#choosing-the-files)) | Every file discovery finds |
| `--exclude <pattern>` | Add an `exclude` entry for this run. A leading `!` keeps what the rest of the entry matches. An empty entry or a lone `!` matches no paths. Repeatable ([Choosing the files](configuration.md#choosing-the-files)) | `exclude` alone |
| `--exclude-calls <name>` | Add an `excludeCalls` entry for this run: `RemoveSideEffects` never removes calls of that name. Repeatable ([Configuration](configuration.md)) | `excludeCalls` alone |
| `--coverage-threshold <percent>` | Leave out the files whose share of lines the tests ran is at or below this, from 0 to 100 ([Choosing the files](configuration.md#choosing-the-files)) | `coverageThreshold`, else 0 |
| `--operators <name>…` | Only use these operators, space-separated, over both keys ([Choosing the operators](configuration.md#choosing-the-operators)) | `operators`, else all |
| `--skip-operators <name>…` | Leave these operators out, in place of `skipOperators` ([Choosing the operators](configuration.md#choosing-the-operators)) | `skipOperators` |
| `--since <ref>` | Only mutate the Swift files changed since the merge base of the ref and HEAD ([Mutating only what a branch changed](partial-runs.md#mutating-only-what-a-branch-changed)) | Every file |
| `--changed-lines` | With `--since`, only the lines the change added or changed ([Mutating only what a branch changed](partial-runs.md#mutating-only-what-a-branch-changed)) | Off |
| `--shard <k/n>` | Only test shard k of n, n at most 1000 ([Splitting a run across machines](partial-runs.md#splitting-a-run-across-machines)) | `1/1`, the whole run |
| `--sample <N>` | Only test a sample of about N mutants, 1 or more ([Testing a sample of the mutants](partial-runs.md#testing-a-sample-of-the-mutants)) | Every mutant |
| `--seed <S>` | With `--sample`, the seed that chooses the sample; needed with `--shard` or `--resume` ([Testing a sample of the mutants](partial-runs.md#testing-a-sample-of-the-mutants)) | Chosen and printed |
| `--mutant <mutant>` | Test only this mutant, `path:line[:column] [Operator]`, and print its log and verdict ([Testing one mutant](running.md#testing-one-mutant)) | None |
| `-c`, `--configuration <path>` | A configuration file whose name ends in `.yml`, or a folder that holds `muter.conf.yml`; any other path is read as a folder; the project is still the current folder, or `--project-folder`'s ([Configuration](configuration.md)) | `muter.conf.yml` in the project's folder |
| `--project-folder <path>` | Test the project in this folder; other paths on the command line stay the current folder's; no configuration key ([Commands and flags](commands.md)) | The current folder |
| `--skip-coverage` | Don't gather coverage, so code no test runs is mutated too ([Choosing the files](configuration.md#choosing-the-files)) | Coverage on |
| `--skip-update-check` | Don't ask GitHub for a newer SwiftMutator release before the run ([Install](../README.md#install)) | Check on |
| `--verbose` | List the Swift files found, and how many mutants each file has ([Progress](running.md#progress)) | Off |
| `--quiet` | Print only warnings, errors and the summary, with no banner, progress or notices; no configuration key ([Progress](running.md#progress)) | Off |
| `--build-timeout <seconds>` | Limit each build and baseline before the first mutant, above 0 and at most 86400 ([Time limits before the first mutant](running.md#time-limits-before-the-first-mutant)) | `buildTimeout`, else none |
| `--build-system <swift\|xcodebuild>` | Run the test command as this build system's, for a wrapper script whose file name isn't one ([Configuration](configuration.md)) | `buildSystem`, else from `executable`'s name |
| `--workspace <path>` | Open this Xcode workspace, relative to the project's folder, in place of `workspace`, `project` and any `-workspace` or `-project` in `arguments` ([xcodebuild's arguments](configuration.md#xcodebuilds-arguments)) | `workspace`, else `arguments` |
| `--project <path>` | Open this Xcode project, relative to the project's folder, in place of `workspace`, `project` and any `-workspace` or `-project` in `arguments` ([xcodebuild's arguments](configuration.md#xcodebuilds-arguments)) | `project`, else `arguments` |
| `--scheme <name>` | Build and test this scheme, in place of `scheme` and any `-scheme` in `arguments` ([xcodebuild's arguments](configuration.md#xcodebuilds-arguments)) | `scheme`, else `arguments` |
| `--destination <specifier>` | Test on this destination, in place of `destination` and every `-destination` in `arguments`; mutants are tested on the first. Repeatable ([xcodebuild's arguments](configuration.md#xcodebuilds-arguments)) | `destination`, else `arguments` |
| `--keep-log-folders <count>` | Keep this many runs' log folders, this run's included, at least 2 ([Results file](results-and-logs.md#results-file)) | `keepLogFolders`, else all |
| `--keep-swiftlint-phases`, `--no-keep-swiftlint-phases` | Keep SwiftLint running in the build phases of the copy's Xcode projects, or turn it off there ([Before a long run](getting-started.md#before-a-long-run)) | `keepSwiftLintPhases`, else off in the copy |
| `--workers <count>` | Test this many mutants at once, at least 1 ([Workers and release mode](configuration.md#workers-and-release-mode)) | `mutationTestWorkers`, else up to 4 for SwiftPM and for xcodebuild on a Mac whose tests no app hosts, up to 2 for xcodebuild on a simulator, 1 for others |
| `--timeout <seconds>` | Stop a mutant's test run after this long, above 0 and at most 86400 ([Configuration](configuration.md)) | `mutationTestTimeout`, else timed from your tests |
| `--stop-at-first-failure`, `--no-stop-at-first-failure` | Stop a mutant's test run at its first failed test, or don't; SwiftPM, and xcodebuild on a simulator or on a Mac whose tests no app hosts ([Stopping at the first failed test](configuration.md#stopping-at-the-first-failed-test)) | `stopAtFirstFailure`, else on |
| `--workers-share-build`, `--no-workers-share-build` | Let SwiftPM workers test from one build when they can, or give each a clone ([Workers and release mode](configuration.md#workers-and-release-mode)) | `workersShareBuild`, else share |
| `--one-worker-simulator`, `--no-one-worker-simulator` | Test one xcodebuild worker on a simulator of its own whenever the destination is one, or never ([One worker on a simulator of its own](configuration.md#one-worker-on-a-simulator-of-its-own)) | `oneWorkerSimulator`, else decided from the project |
| `--keep-all-logs`, `--no-keep-all-logs` | Keep every mutant's log, or only those its results line can't stand in for ([Results file](results-and-logs.md#results-file)) | `keepAllLogs`, else off |
| `--suspect-test-file-percent <percent>` | The share of the files with a kill, from 1 to 100, a test must fail in to be suspect ([Killing tests and suspect tests](results-and-logs.md#killing-tests-and-suspect-tests)) | `suspectTestFilePercent`, else 15 |
| `--suspect-test-minimum-files <count>` | How many files with a kill there must be, at least 1, before a test can be suspect ([Killing tests and suspect tests](results-and-logs.md#killing-tests-and-suspect-tests)) | `suspectTestMinimumFiles`, else 10 |
| `--control-run-every <count>` | Test this many mutants for each control run, 0 for none ([Control runs](results-and-logs.md#control-runs)) | `controlRunEvery`, else 100 |
| `--suspect-kill-reruns <count>` | Test this many kills again alone when only suspect tests failed for them, 0 for none ([Kills tested again alone](results-and-logs.md#kills-tested-again-alone)) | `suspectKillReruns`, else 100 |
| `--property-test-filter <filter>` | Test kills again with only the property tests this selects. Repeatable ([Example tests and property tests](results-and-logs.md#example-tests-and-property-tests)) | `propertyTestFilter`, else none |
| `--property-survivor-reruns <count>` | Test each survivor whose code ran again this many times with only the property tests, 0 for none ([Testing survivors again with the property tests](results-and-logs.md#testing-survivors-again-with-the-property-tests)) | `propertySurvivorReruns`, else none |
| `--property-survivor-rerun-limit <count>` | Test at most this many survivors again with the property tests, 0 for none ([Testing survivors again with the property tests](results-and-logs.md#testing-survivors-again-with-the-property-tests)) | `propertySurvivorRerunLimit`, else 100 |
| `-f`, `--format <format>` | The report's format: `plain`, `json`, `html`, `xcode`, `markdown`, `stryker` or `sarif` ([Reports](reports.md)) | `plain` |
| `-o`, `--output <path>` | Save the report to this file instead of printing it ([Reports](reports.md)) | Printed |
| `--report <format:path>` | Also save a report in another format, not `xcode`. Repeatable ([Several reports, and the Markdown report](reports.md#several-reports-and-the-markdown-report)) | `reports` |
| `--fail-under <percent>` | Exit with 2 when the score is below this, from 0 to 100 ([Failing on a low score](ci-checks.md#failing-on-a-low-score)) | `failUnder`, else none |
| `--baseline <path>` | Exit with 2 when more survivors are new against this baseline file than allowed, in place of `baseline` ([Failing on new survivors](ci-checks.md#failing-on-new-survivors)) | `baseline`, else none |
| `--max-new-survivors <count>` | With `--baseline` or `baseline`, how many new survivors pass, in place of `maxNewSurvivors` ([Failing on new survivors](ci-checks.md#failing-on-new-survivors)) | `maxNewSurvivors`, else 0 |
| `--max-score-drop <points>` | With `--baseline` or `baseline`, exit with 2 when the score falls more than this below the file's, in place of `maxScoreDrop` ([Failing on a score drop](ci-checks.md#failing-on-a-score-drop)) | `maxScoreDrop`, else not checked |
| `--max-doubtful-kills <count>` | Exit with 2 when more kills than this are doubtful, in place of `maxDoubtfulKills` ([Failing on doubtful kills](ci-checks.md#failing-on-doubtful-kills)) | `maxDoubtfulKills`, else not checked |
| `--write-baseline <path>` | Save the survivors of a whole run as a baseline file ([Failing on new survivors](ci-checks.md#failing-on-new-survivors)) | None |
| `--property-tests <glob>` | Split the kills between example tests and the property tests this matches. Repeatable ([Example tests and property tests](results-and-logs.md#example-tests-and-property-tests)) | `propertyTests` |
| `--resume <results>` | Continue a stopped run from its results file or log folder ([Resuming a run](partial-runs.md#resuming-a-run)) | None |
| `--resume-ignoring <glob>` | With `--resume`, let changes to the files this matches through. Repeatable ([When a resume is refused](partial-runs.md#when-a-resume-is-refused)) | None |
| `--force-resume` | With `--resume`, let a changed SwiftMutator, toolchain or SDK through ([When a resume is refused](partial-runs.md#when-a-resume-is-refused)) | Off |
| `--reuse <results>` | Start a new run from an earlier run's results, testing only what may have changed ([Reusing an earlier run](partial-runs.md#reusing-an-earlier-run)). Repeatable, for every shard's file of a split run ([Splitting a run across machines](partial-runs.md#splitting-a-run-across-machines)) | None |
| `--reuse-ignoring <glob>` | With `--reuse`, let changes to the files this matches through, never test files. Repeatable ([Reusing an earlier run](partial-runs.md#reusing-an-earlier-run)) | None |
| `--force-reuse` | With `--reuse`, let a changed SwiftMutator, toolchain or SDK through ([Reusing an earlier run](partial-runs.md#reusing-an-earlier-run)) | Off |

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

## mutate-without-running

Makes the copy and writes a test plan, `muter-mappings.json`, without testing anything (see
[Test plans](running.md#test-plans)). It takes `run`'s `--files-to-mutate`, `--exclude`, `--exclude-calls`,
`--coverage-threshold`, `--operators`, `--skip-operators`, `--since`, `--changed-lines`,
`--sample`, `--seed`, `-c`, `--project-folder`, `--skip-coverage`, `--skip-update-check`,
`--verbose`, `--quiet`, `--build-timeout`, `--build-system`, `--workspace`, `--project`, `--scheme`,
`--destination`, `--keep-log-folders`, `--keep-swiftlint-phases` and `--no-keep-swiftlint-phases`,
and no other of `run`'s flags. As on `run`, `--since` can't be given with `--files-to-mutate`,
`--changed-lines` needs `--since`, and `--seed` needs `--sample`.

| Flag | Meaning | Default |
|---|---|---|
| `--discard-fixes` | Make the plan again although the last plan's copy holds a fix by hand, which goes with the copy ([Making the plan again](test-plan.md#making-the-plan-again)) | Refuse, with exit status 7 |

## run-without-mutating

Tests the test plan that `mutate-without-running` wrote, in the copy as it is now (see [Test
plans](running.md#test-plans)). Run it from the project's folder, or name that folder with `--project-folder`.
It takes `run`'s `--shard`, `--mutant`, `-c`, `--project-folder`, `--skip-coverage`, `--skip-update-check`,
`--verbose`, `--quiet`, `--build-timeout`, `--build-system`, `--keep-log-folders`, `--workers`,
`--timeout`, `--stop-at-first-failure`, `--workers-share-build`, `--one-worker-simulator` and
`--keep-all-logs`, each with its `--no-` form, `--suspect-test-file-percent`,
`--suspect-test-minimum-files`, `--control-run-every`, `--suspect-kill-reruns`,
`--property-test-filter`, `--property-survivor-reruns`, `--property-survivor-rerun-limit`, every
report and check flag from `-f` to `--property-tests`, `--resume`, `--resume-ignoring` and
`--force-resume`, and `--reuse`, `--reuse-ignoring` and `--force-reuse`, with the same limits. `--reuse`
starts from an earlier run of a plan, perhaps one made again since
([Reusing a run of the plan](test-plan.md#reusing-a-run-of-the-plan)). `--mutant` can't be given
with `--shard`, `--resume`, `--reuse` or `--write-baseline`, nor `--shard` with `--write-baseline`. It builds the copy, so it also takes `--workspace`, `--project`, `--scheme` and
`--destination`; nothing checks that they match those `mutate-without-running` had.

| Flag | Meaning | Default |
|---|---|---|
| `<plan>` | The test plan, such as `muter-mappings.json`. Without it, the command exits with 1 | Required |
| `--plan-ignoring <glob>` | Test the plan although files it mutates that match this changed since it was made. Repeatable ([Test plans](running.md#test-plans)) | None |

## report

Makes a report of a run from its results file, in any format, without running anything, and
merges the results files of a run's shards into one report (see [Results file](results-and-logs.md#results-file)). It
takes `run`'s report and check flags, from `-f` to `--property-tests`, which mean the same, but
never reads the configuration's `reports`, `failUnder` or gate keys (`baseline`, `maxNewSurvivors`,
`maxScoreDrop` and `maxDoubtfulKills`) the run recorded, nor `muter.conf.yml`: each check needs its
flag, and `--max-new-survivors` and `--max-score-drop` need `--baseline`. It exits with 2 when a
check fails, as a run does, and with the status of a run that stopped on an error.

| Flag | Meaning | Default |
|---|---|---|
| `<results>…` | A results file, or a log folder of the run; one for each shard to merge them ([Results file](results-and-logs.md#results-file)) | Required |
| `--force-merge` | Merge shards although their SwiftMutator build, toolchain or SDK differ ([Splitting a run across machines](partial-runs.md#splitting-a-run-across-machines)) | Off |
| `--merge-ignoring <glob>` | Merge shards although project files this matches differ between them. Repeatable ([Splitting a run across machines](partial-runs.md#splitting-a-run-across-machines)) | None |
| `--summary <path>` | Also save the run's `summary.json` at this path ([summary.json](reports.md#summaryjson)) | None |
| `--triage <path>` | Show the labels in this triage file ([Triaging survivors](reports.md#triaging-survivors)) | `muter.triage.yml` in the run's project, else the current folder |

## triage

Labels a mutant that survived, timed out or no test reached, in `muter.triage.yml`, which the
reports show; it changes no score (see [Triaging survivors](reports.md#triaging-survivors)). Labelling needs
`--label` and `--results`; `--remove` takes only `--results` and `--file`.

| Flag | Meaning | Default |
|---|---|---|
| `<mutant>` | The mutant, `path:line[:column] [Operator]`, as the reports name it ([Triaging survivors](reports.md#triaging-survivors)) | Required |
| `--results <results>` | The results file, or a log folder, of the run the mutant survived in ([Triaging survivors](reports.md#triaging-survivors)) | None |
| `--label <label>` | `missing-test`, `equivalent`, `out-of-scope` or `tool-limitation` ([Triaging survivors](reports.md#triaging-survivors)) | None |
| `--note <text>` | Why, kept with the label ([Triaging survivors](reports.md#triaging-survivors)) | None |
| `--remove` | Remove the mutant's label instead ([Triaging survivors](reports.md#triaging-survivors)) | Off |
| `--file <path>` | The triage file to write ([Triaging survivors](reports.md#triaging-survivors)) | `muter.triage.yml` in the run's project, else the current folder |

## operator

`swift-mutator operator <name>` explains one operator with an example, and
`swift-mutator operator all` every one (see [Choosing the operators](configuration.md#choosing-the-operators) and
[mutation_operators.md](mutation_operators.md)). A name that isn't an operator exits with 1
and lists them.

## init

`swift-mutator init` writes `muter.conf.yml` in the current folder, or in `--project-folder`'s, with
the executable and arguments for the Xcode workspace or project, or the Swift package, at the top
of it, and every other key commented out under a comment that says what it does (see
[Setting up](getting-started.md#setting-up) and [Configuration](configuration.md)). For an Xcode project that seems to
use package plugins or macros, the arguments skip Xcode's check that you trust them (see
[Plugins and macros](getting-started.md#plugins-and-macros)).

| Flag | Meaning | Default |
|---|---|---|
| `--force` | Replace a `muter.conf.yml` that is already there | Off: `init` leaves it as it is, says so, and exits with 1 |
| `--project-folder <path>` | Write it in this folder, for the project there; a path that isn't a folder is a usage error | The current folder |
