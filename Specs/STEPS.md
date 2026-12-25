# Step vocabulary

The phrases the feature files in `Features/` may use, what each one means to a reader, and what its step definition does. Keep the list small: a new phrase belongs here only when no existing one can say it. Steps describe what a user sees (the code, the mutants, the report's text), never how the tool is built, so no step names `schemataMappings` or a visitor.

The step definitions are in `MutatorSpecs/MutatorSteps.swift` and, for the build and what is dropped for it, `MutatorSteps+Dropped.swift`, for a test run, `MutatorSteps+TestRun.swift`, for the reports, `MutatorSteps+Report.swift`, for a run that tests its mutants, `MutatorSteps+Run.swift`, and for one that an error stops, `MutatorSteps+StoppedRun.swift`, exactly the phrases below. What a scenario says of the build is in `ScenarioBuild.swift`, what it says of a test run in `ScenarioTestRun.swift`, what it says of the mutants' results in `ScenarioResults.swift` and of their reports in `ScenarioReport.swift`, what each report shows of them in `MadeReports.swift`, `MadeReports+Lists.swift` and `MadeReports+DoubtfulKills.swift`, what it says of a run that tests its mutants in `ScenarioRun.swift`, and how that ended in `ScenarioRun+Ended.swift`, whose test command is `ScriptedTestRuns.swift`, why a run ended before it finished in `RunEnding.swift`, and the state a scenario builds up is in `MutatorSpecs/MutatorWorld.swift`. `MutatorSpecs/MutatorStepsTests.swift`, with `ExactCodeStepTests.swift` for the exact layout, runs each Then against a scenario that says something false, so a check that stopped checking would fail there. `ExcludeCallsStepTests.swift` checks that the `excludeCalls` setting reaches the operators, and `BuildStepTests.swift` that the build does, and that each platform and compiler is as described below, and `TestRunStepTests.swift`, `ReportStepTests.swift` and `RunStepTests.swift` run the steps about a test run, the reports and a run as `MutatorStepsTests.swift` does the others. They need `@testable import muterCore`, as the operators and discovery are internal. Each scenario gets a world of its own and uses the real dependencies, never changing `current`, so scenarios run in parallel. A run that tests its mutants needs a few replaced, such as the test command and the printer, so it gets a `World` that only its own tasks read (`World.run(_:)`).

A phrase is literal text with four parameters: `{int}`, `{float}`, `{word}` (anything up to whitespace) and `{string}` (in double or single quotes, which the value leaves out). That is a subset of Cucumber Expressions: `(s)` and `/` are literal, not optional text or alternatives, and `\{` stands for a brace. A phrase matches a step's whole text, whatever its keyword. A step two phrases match fails as ambiguous.

## Steps the features use now

### Given

| Phrase | Means | Step definition |
|---|---|---|
| `Given the Swift file:` and a `"""swift` doc string | The one file mutated, `File.swift`. | The text, which each `When` step writes to a file alone in a new temporary folder, and removes afterwards. |
| `Given excludeCalls lists {string}` | The project's configuration names these calls, separated by commas, under `excludeCalls`. Without it there are none. It fails with an empty name, or after a `When`. | `MuterConfiguration.excludeCallList`, which both `When` steps give the operators. |
| `Given the build is for {word}` | The platform the tests build for, on arm64: `macOS`, `iOS`, which is a device, or `iOS-Simulator`. For `canImport`, macOS has AppKit and SwiftUI, and iOS has UIKit and SwiftUI. Without it, a run couldn't tell the platform. Any other name fails, as does any step about the build after a `When`. | `BuildConditions.Platform`, in the `ProjectBuildConditions` both `When` steps use. |
| `Given the project's targets set these conditions:` and a table with `target` and `conditions` columns | The custom conditions, such as `DEBUG`, each target compiles with, separated by commas, or none. Without it, a run couldn't tell any. It fails if a target is named twice, or a condition isn't a name. | `BuildConditions.customConditions`. |
| `Given the file is only in the target {word}` | The build system says that target alone holds the file. It must be one an earlier step lists. | `ProjectBuildConditions.customConditionsOfFile`. |
| `Given a build file names the condition {word}` | A project file mentions it, so a target the build system doesn't report may set it. | `BuildConditions.undecidedConditions`. |
| `Given the compiler is Swift {word}, in Swift {word} mode` | Its version, a Swift 6 one, and the language mode every target builds in. Without it, a run couldn't tell either. | `BuildConditions.compiler`, and `language` as `LanguageMode` gives it. |
| `Given a mutant's test run logs:` and a doc string | What the test command wrote while the tests ran with the mutant switched on. Nothing is run. | The text, which the `When` step reads as a run does. |
| `Given it exits with status {int}` | The run ends by itself, with this status, unless a line of its log stops it first. | The `terminationStatus`. It fails if the run already ends another way. |
| `Given it reaches the time limit` | SwiftMutator stops the run there, unless a line of its log stops it first. | `TestRunEnding.Reason.timedOut`. |
| `Given the tests run with {word}` | The test command: `SwiftPM`, as without this step, or `xcodebuild`, on a simulator, where a run can stop at a failed test. It fails if the tests already run with another command. | A `MuterConfiguration` with that command. |
| `Given a script runs the tests` | `executable` is a script of the project's own, not `swift` or `xcodebuild`, so no run stops at a failed test, and a status of 0 can come from a build that failed. It fails if the tests already run with another command. | A `MuterConfiguration` with that command. |
| `Given stopAtFirstFailure is off` | The configuration's key is `false`, so no line of the log stops the run. | `MuterConfiguration.withoutStoppingAtFirstFailure()`. |
| `Given the passing baseline logs:` and a doc string | What the tests wrote with no mutant on. It fails if a run with that log wouldn't pass. | `FailureLookalike.first(inPassingLog:)`, which decides `failedTestLinesAreReliable`, and `MuterConfiguration.withoutCounting(signsPrintedIn:)`, which decides what doesn't count at the time limit, and which build error's markers don't count. |
| `Given mutants with these results:` and a table with `outcome` and, if wanted, `file`, `line` and `mutants` columns | What testing the mutants came to. A row is one mutant, or as many as `mutants` says, on line 1 of `Sources/File.swift` unless it says otherwise. The outcomes are those a report's list of mutants names: `mutant survived`, `mutant killed (test failure)`, `mutant killed (runtime error)`, `time out`, `build error` and `not covered`. A second table adds to the first. Three more columns say what a mutant's run recorded: `failed tests`, the names of those that failed for a killed mutant, separated by commas; `code ran`, `yes`, `no` or, as without it, `not known`; and `tested again alone`, `yes` for a kill whose tests all failed again when it was. What no run records, such as a survivor whose code never ran, fails, as does any other column or outcome. | A `MutationTestOutcome.Mutation` for each, with a key. |
| `Given no mutant has a result` | Nothing was tested. A scenario must say so, as making the reports fails without results. | `MutationTestOutcome.mutations` is empty. |
| `Given no test ran the file {word}` | Coverage says so, so no mutant is made in it. It fails if the results have one there. | `Coverage.filesWithoutCoverage`. |
| `Given {int} more mutants were taken out of the build with others` | The compiler's error could be any of theirs, so each may compile. The reports call each a build error. There must be 2 or more, and it adds to a table of results. | `MutationTestOutcome.Mutation.leftOutWithOthers`. |
| `Given --fail-under is {word}` | The run is given this threshold for its score. One it doesn't take fails the `When` step. | `ReportArguments`, which reads the command line, then `MuterConfiguration.overriding`. |
| `Given failUnder in muter.conf.yml is {word}` | The configuration's own threshold, which `--fail-under` replaces. | `MuterConfiguration.failUnder`, read from the file's text. |
| `Given the run was given {word}` | The run tested only some of the mutants, with `--mutant`, `--shard`, `--sample`, `--since` or `--files-to-mutate`. The results are those of the mutants it tested, which with `--mutant` is one. | `mutant`, `shards`, `sample`, `since` or `filesToMutate` of the `MutationTestOutcome`. |
| `Given no other shard holds a mutant` | The shard an earlier step gave the run holds every mutant. Without this step, the other shard, of two, holds 2. | `ShardSelection.scopeAlone`, which is then nil, as for a whole run. |
| `Given the sample holds every mutant` | The sample an earlier step gave the run left none out. Without this step, it left 2 out. | `SampleSelection.isPartial`, which is then false. |
| `Given the baseline file records {int} of {int} mutants killed` | The run is given `--baseline`, with a file whose score is this. The file lists no survivors, and any number of the run's may be new, so that only the score decides. More killed than scored, or fewer than none, fails, as a run refuses such a file. | `MutationTestOutcome.baseline`, a `BaselineFile` with that `score`. |
| `Given the baseline file is {string}` | Where the file is, from the project's folder. Without it, `muter.baseline.yml`. | `BaselineFile.path`, in the project's folder. |
| `Given --max-score-drop is {word}` | How many points the score may fall below the file's. One the flag doesn't take fails the `When` step, as does a scenario that never says what the file records. | `ReportArguments`, then `RunGates.overridden(by:in:)`. |
| `Given {int} files each have a mutant that only {word} failed for` | One killed mutant in each of that many files, from `Sources/File1.swift`, on line 1. It adds to a table of results. | As the table. |
| `Given {word} failed in a control run` | A run with no mutant on, among the mutants', failed by this test, so it is suspect. | A `MutationTestOutcome.ControlRun` for each step. |
| `Given --max-doubtful-kills is {word}` | How many kills may be doubtful. One the flag doesn't take fails the `When` step. | `ReportArguments`, then `RunGates.overridden(by:in:)`. |
| `Given maxDoubtfulKills in muter.conf.yml is {word}` | The configuration's own limit, which `--max-doubtful-kills` replaces. | `MuterConfiguration.gates`, read from the file's text. |
| `Given maxScoreDrop in muter.conf.yml is {word}` | The configuration's own limit, which `--max-score-drop` replaces. | `MuterConfiguration.gates`, read from the file's text. |
| `Given mutationTestWorkers is {int}` | How many mutants the run tests at once, if it has as many. Without it, 1. | `MuterConfiguration.mutationTestWorkers`. |
| `Given mutationTestTimeout is {int}` | The time limit of each mutant's test run, in seconds. Without it, 20. | `MuterConfiguration.testSuiteTimeout`. |
| `Given the tests end like this for the mutant on each line:` and a table with `line` and `first run` columns and, if wanted, `run again`, `third run`, `code ran first`, `code ran again` and `code ran third` | How each mutant's test runs end, in the words `Then the outcome is` takes. A blank `run again` or `third run` says that there is no such run: one there is all the same ends as a build error. A run the table describes that never happens fails the `When` step, unless the run stops itself. The mutant's code ran unless its column says `no`, or `not known`, for a run that couldn't show it. That column must be blank for a run there isn't. The mutants are in `Sources/File.swift`, and each table goes on after the lines before it. | The runs `ScriptedTestRuns` gives. No process starts. |
| `Given {int} mutants loop forever` | That many more mutants, a line each, whose every run times out. | As the table. |
| `Given {int} other mutants survive` | That many more, whose tests pass. | As the table. |
| `Given buildTimeout is {int}` | The time limit of the baseline, in seconds. Without it there is none. | `MuterConfiguration.buildTimeout`. |
| `Given the run measured coverage` | Coverage says that the tests reach every mutant of the run. Without it, the run has no coverage. | `MutationTestState.projectCoverage`. |
| `Given the baseline run comes to {string}` | How the run of the tests with no mutant on ends: `a failed test`, `a crash`, `a build error` or, with a `buildTimeout`, `a time out`. Without it, it passes. | The run `ScriptedTestRuns` gives. |
| `Given the baseline run comes to {string} in the second worker's copy` | The same, for the copy of the project a second worker tests in. The run must have more than one worker, and more than one mutant. | As above. |

Each of these but the first fails after the `When` step.

### When

| Phrase | Means | Step definition |
|---|---|---|
| `When {word} looks for mutants` | One operator, named as reports and `--operators` name it, finds its mutants in the file, with no coverage, the default configuration but for `excludeCalls`, and the build the `Given` steps describe. As in a run, a mutant nested in a `some` body that has another is dropped. A name that isn't an operator fails, listing those that are. | `MutationOperator.Id(rawValue:)`, then `prepareSourceCode` and `discoverNewSchemataMappings(in:inFile:coverage:)`, which discovery runs for each file, with that one operator. So the file has the import and comments discovery adds, and mutants are dropped as in a run. |
| `When every operator looks for mutants` | A run's discovery with every operator, so the rules between operators apply. | `DiscoverMutationPoints` with `state.mutationOperatorList = .allOperators`, as `operators(discoveredIn:by:)` does (Tests/MutationSteps/DiscoverMutationPointsTests+Operators.swift:149-159), on the code written to a file alone in a new temporary folder, which is removed afterwards. Unlike that test it prepares the file as a run does, with the import and comments discovery adds, and it reads "no mutation points" as no mutants. |
| `When the run is classified` | SwiftMutator reads the log for a line that stops the run, then judges how the run ended. The run is taken to go on for long enough to be stopped: a real one that ends within about 0.1 seconds of the line is judged by its end. | `TestLogFollower.firstStop()` on the log in a temporary file, unless the configuration's runs don't stop, then `TestSuiteOutcome.from`, as `runTestProcess` calls it. |
| `When the reports are made` | SwiftMutator writes the plain, HTML, Markdown, Xcode and JSON reports of the results, and summary.json. Nothing is saved. The Stryker and SARIF reports, which give no score, aren't made. It fails with a threshold, a baseline file, a limit on the score drop or on doubtful kills, a control run or a part of a run, which are for a run that ends. | The reporters' `report(from:)`, `RunSummary` and `MuterTestReport.scoreLine(of:)`. |
| `When the run finishes` | Every mutant has its result: the run checks its score against the threshold and the baseline file, and its doubtful kills against their limit, if it has them, and makes its reports, as above, with the verdicts in them. It fails without a mutant, as such a run ends sooner. How a run prints its verdicts, reads the baseline file, saves its reports and exits is left to the unit tests. | `MutationTestObserver.checks(of:)`, then as above. |
| `When the run is stopped before it finishes` | A signal or an error ends it, with only some of the results. | `MutationTestObserver.checks(of:endedEarly:)`, then as above. |
| `When {word} is given as the threshold` | The text a `Then` step tries, for `--fail-under` and for `failUnder`. It is given to no run, so a step about one fails beside it, as does a second value. | The text. |
| `When {word} is given as the limit on the score drop` | The same, for `--max-score-drop` and for `maxScoreDrop`. | The text. |
| `When {word} is given as the limit on doubtful kills` | The same, for `--max-doubtful-kills` and for `maxDoubtfulKills`. | The text. |
| `When the mutants are tested` | A run tests them all and reports what they came to. It fails if a step describes results of its own, or a check of them. | `PerformMutationTesting`, with a `MutationTestObserver` that prints, then the reports of its outcome, as `the reports are made` does. |
| `When the run stops itself` | The same, for a run that an error stops. It fails if the run tests every mutant and finishes; the step above fails if it stops. The reports are of what it tested, if anything. | As above, with the outcome `RunEvents` sends as mutation testing ends early. |
| `When the run ends because {string}` | An error ends it, one of those `RunEnding` lists, and nothing is run. Only its exit status, and why it was stopped, can be asked about. It fails if a step describes the run, results or a check of them. | The error `run` would end with. |

### Then

The tables list every mutant, in the order of the file (by line, then column), unless the phrase says `in any order`. A table with fewer or more rows than there are mutants fails. The two steps about dropped mutants list only those, and the others never do. The tables of what the reports list are in the reports' own order.

| Phrase | Means | Step definition |
|---|---|---|
| `Then the changes are:` and a table with `line`, `before`, `after` and `description` columns, any of which may be left out | Each mutant as a report names it: its line and the change's text. Any other column fails. | `position.line`, `snapshot.before`, `snapshot.after` and `snapshot.description`. |
| `Then the mutated code is:` and a one-column table | Each mutant's code, as the build sees it with its switch on, with runs of whitespace (newlines included) collapsed to one space. It is the statement list that holds the mutant, so a mutant inside a closure shows the closure's statements, not the whole function. | `syntaxMutation.description`, whitespace collapsed (as ROROperatorTests.swift:32-35 does). |
| `Then the mutated code is exactly:` and a `"""swift` doc string | The one mutant's code, line by line, for layout that collapsing whitespace would hide, such as a line break that ends a `//` comment. Spaces at the end of a line and blank lines at either end don't count. More than one mutant, or none, fails. | `syntaxMutation.description`, split into lines. |
| `Then there are no mutants` | The operator finds nothing to mutate. | `mutationSchemata.isEmpty`. |
| `Then the mutants come from these operators, in any order:` and a one-column table | Which operators gave the run's mutants, one row per mutant. | `mutationOperatorId` of each discovered mutant, compared as a multiset. |
| `Then the dropped mutants are:` and a table with `line`, `operator`, `before`, `after`, `description` and `reason` columns, any of which may be left out | The mutants found but left out of the run, as they can't be tested, which the run counts. `reason` is what `--verbose` says. Any other column fails. It fails when every operator looked and no mutant was left, as discovery then stops without giving them. | `droppedMutants` of the visitor, with those nested in a `some` body, or of the run's state; the reason is the end of `DroppedMutant.line`. |
| `Then no mutants are dropped` | None were left out that way. It fails as the step above does. | `droppedMutants` is empty. |
| `Then the outcome is {string}` | What reports call the mutant: `mutant survived`, `mutant killed (test failure)`, `mutant killed (runtime error)`, `build error` or `time out`. Words no outcome has fail as such. | `TestSuiteOutcome.asMutationTestOutcome`. |
| `Then the run stops at {string}` | The line of the log SwiftMutator ends the run at, whole. | The line `TestRunEnding.Reason` holds. |
| `Then the run goes to its end` | No line stops it: it exits by itself, or reaches the time limit. | As above, with no line. |
| `Then the mutation score is {string}` | The score of the run, `66%` or `none`, in every report that gives one: plain, HTML, Markdown, Xcode, JSON and summary.json. The Xcode format gives a bare number, and the JSON files leave the score out for `none`. One report that differs fails the step, by name. | Read from each report's text. |
| `Then the counts by outcome are {string}` | How many mutants came to each outcome, as the plain, HTML and Xcode reports write it. The Markdown report's table and the two JSON files must hold the same counts. | As above, with `OutcomeCounts.tally` for the JSON files. |
| `Then the score line is {string}` | What a run that saves its report with `-o` prints, after 📊, and the line in bold under the Markdown report's heading. | `MuterTestReport.scoreLine(of:)`, and the Markdown report's text. |
| `Then the scores by file are:` and a table with `file`, `mutants` and `score` columns | Each file, how many mutants it has and its score, in order, in the plain, HTML, Markdown and JSON reports. The score is a percent, which the plain and HTML reports give as a bare number, `none`, or `skipped (no coverage)`. One report that differs fails the step, by name, as in the two steps below. | Read from each report's table of files, and from `fileReports` in the JSON report. |
| `Then the surviving mutants are:` and a table with `file`, `line` and `outcome` columns | The mutants listed as surviving in the plain, HTML and Markdown reports, in order. `outcome` is `survived` or `timed out`. | Read from each report's list. The Markdown report says only which timed out. |
| `Then the mutants not covered are:` and a table with `file` and `line` columns | The mutants listed as not covered in the same three reports, in order. | As above. |
| `Then the run exits with status {int}` | The status a shell shows: for a run that finishes, 0, or 2 when a check fails, and for one an error ended, the error's. After `the run is stopped before it finishes`, which doesn't say what stopped it, the step fails. | `RunChecks.exitStatus`, or `Interruptions.Ended.exitStatus`. |
| `Then the verdict is {string}` | What the run says of its score and the threshold: the line it ends with, before those of any other checks, and the paragraph under the Markdown report's "Checks". | `ScoreGate.line`, after the mark `Logger.scoreGateChecked` puts before it, and the Markdown report's text. |
| `Then there is no verdict` | Neither says anything of the threshold. | As above. |
| `Then the verdict on the score drop is {string}` | What the run says of its score and the baseline file's: the line it prints after the one on new survivors, and the paragraph that must follow that one's in the Markdown report's "Checks". A run gives the file's whole path, which the step checks, then shows from the project's folder. | `ScoreDropCheck.consoleLines`, and the Markdown report's text. |
| `Then there is no verdict on the score drop` | Neither says anything of it. | As above. |
| `Then the verdict on doubtful kills is {string}` | What the run says of them: the line it prints after those of the other checks, and the paragraph that must come last in the Markdown report's "Checks", but for its table. | `DoubtfulKillsCheck.consoleLines`, and the Markdown report's text. |
| `Then there is no verdict on doubtful kills` | Neither says anything of them. | As above. |
| `Then the doubtful kills are:` and a table with `file`, `line` and `why` columns | Each doubtful kill, in order: in the lines the run prints under the verdict, in the Markdown report's table, and, but for why, in summary.json. | As above, and `doubtfulKills.mutants` of the JSON text. |
| `Then the run prints only the first {int} doubtful kills, and how many more` | The run prints that many of those summary.json lists, then how many more there are. The Markdown report lists every one, which it does up to 100. | As above. |
| `Then summary.json's {word} is:` and a table with `key` and `value` columns | What summary.json records of a check, `gate` for `--fail-under`, `scoreDrop` for `--max-score-drop` and `doubtfulKills` for `--max-doubtful-kills`: every key it has, in any order, with the value as JSON writes it, but text without its quotes, and the baseline file's path as above. | The object under that key of the JSON text. |
| `Then --fail-under and failUnder both take it` | Each reads the threshold the `When` step gave as that number. | `ReportArguments.parse`, and `MuterConfiguration(from:)` on a file with the key. |
| `Then --fail-under and failUnder both refuse it` | The flag stops with a usage error, exit status 64, and the key with a configuration error that names it. | As above, with `MuterCommand.exitCode(for:)`. |
| `Then --max-score-drop and maxScoreDrop both take it` | As for `--fail-under`, with the limit the `When` step gave. | As above. |
| `Then --max-score-drop and maxScoreDrop both refuse it` | As for `--fail-under`. | As above. |
| `Then --max-doubtful-kills and maxDoubtfulKills both take it` | As for `--fail-under`, with the limit the `When` step gave. | As above. |
| `Then --max-doubtful-kills and maxDoubtfulKills both refuse it` | As for `--fail-under`. | As above. |
| `Then --max-score-drop and maxScoreDrop both need a baseline file` | A run with neither `--baseline` nor `baseline` refuses each with a configuration error. | `RunGates.overridden(by:in:)`. |
| `Then once every mutant is tested, those on these lines are tested again, in order:` and a one-column table | The mutants with a second run, by line, and again for a third, in the order those runs start, which is certain only when one runs at a time. It fails too if one starts before the last first run ends. | What `ScriptedTestRuns` was asked to run. |
| `Then no mutant is tested again` | None has a second run. | As above. |
| `Then only the mutants on these lines are tested:` and a one-column table | The mutants whose tests ran, by line, in any order. The others have no run. | The runs asked of `ScriptedTestRuns`. |
| `Then no mutant is tested` | No mutant's tests ran. | As above. |
| `Then the run was stopped because {string}` | Which error stopped it, in the words `When the run ends because` takes. One that didn't stop mutation testing, such as a refusal, fails. | `MutationTestingAbortReason.kind`. |
| `Then the most mutants tested again at once is {int}` | How many of those runs overlap. Each goes on until as many run as the run said would, for 5 seconds at most, and then a moment more, so that too many overlap as well. | As above. |
| `Then every test run is stopped after {int} seconds` | The time limit of every run with a mutant on, a second one too. | `MuterConfiguration.testSuiteTimeout`, as each run is given it. |
| `Then the run prints {string}` | A whole line it prints, once. | What the `Logger` prints, without colour codes. |
| `Then nothing the run prints contains {string}` | No line it prints has these words. Another scenario should show the run printing them, or a change of wording would pass unnoticed. | As above. |

### Tags

| Tag | Means |
|---|---|
| `@operator:{Name}` | The feature documents that operator. `OperatorCoverageTests` checks that every `MutationOperator.Id` has one, or is in its list of operators with no feature yet, and that the list holds no operator that has one. It also fails on an `@operator:` tag that names no operator, or that isn't on the Feature. |
| `@undecided` | The scenario states what happens today, which may not be what should happen. Its comment says what the question is. It runs like any other scenario, and its test case's name ends in `[@undecided]`. |
| `@wip` | The scenario isn't expected to pass yet. Its failure is recorded as a known issue; once it passes, the test fails at the scenario's line, saying to take the tag off. |

Any other tag is a note for the reader, and changes nothing.

## Steps planned for the next features

From the mapping of every operator, the outcomes and the score. Each is listed with the first feature that needs it.

| Phrase | First needed by |
|---|---|
| `Given the operators {list}` / `Given every operator except {list}`, with `When mutants are discovered` | `shared/operator_interplay.feature` |
| `Then {Operator}'s mutated code is:` (the mutants of one operator, from discovery) | `shared/operator_interplay.feature` |
| `Then the mutants are reported at:` and a `line` / `column` table | `shared/where_mutants_are_reported.feature` |
| `Then the mutants have distinct switch ids` | `shared/operator_interplay.feature` |
| `Given the tests never ran {line}:{column} to {line}:{column}` | `exclusions/coverage.feature` |

## What the vocabulary can't say well

- **`||` in a table.** Gherkin needs `\|\|` in a table cell, so a scenario whose code has `||` uses a doc string, not an Examples table.
- **Multi-line code in Examples.** An Outline's rows are one line each. Code that needs several lines gets a scenario of its own.
- **Exact whitespace.** `the mutated code is:` collapses it. Use `the mutated code is exactly:` where the layout is the point.
