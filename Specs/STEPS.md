# Step vocabulary

The phrases the feature files in `Features/` may use, what each one means to a reader, and what its step definition does. Keep the list small: a new phrase belongs here only when no existing one can say it. Steps describe what a user sees (the code, the mutants, the report's text), never how the tool is built, so no step names `schemataMappings` or a visitor.

The step definitions are in `MutatorSpecs/MutatorSteps.swift` and, for the build and what is dropped for it, `MutatorSteps+Dropped.swift`, and for a test run, `MutatorSteps+TestRun.swift`, exactly the phrases below. What a scenario says of the build is in `ScenarioBuild.swift`, what it says of a test run in `ScenarioTestRun.swift`, and the state a scenario builds up is in `MutatorSpecs/MutatorWorld.swift`. `MutatorSpecs/MutatorStepsTests.swift`, with `ExactCodeStepTests.swift` for the exact layout, runs each Then against a scenario that says something false, so a check that stopped checking would fail there. `ExcludeCallsStepTests.swift` checks that the `excludeCalls` setting reaches the operators, and `BuildStepTests.swift` that the build does, and that each platform and compiler is as described below, and `TestRunStepTests.swift` runs the steps about a test run as `MutatorStepsTests.swift` does the others. They need `@testable import muterCore`, as the operators and discovery are internal. Each scenario gets a world of its own and uses the real dependencies, never changing `current`, so scenarios run in parallel.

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
| `Given the tests run with {word}` | The test command: `SwiftPM`, as without this step, or `xcodebuild`, on a simulator, where a run can stop at a failed test. | A `MuterConfiguration` with that command. |
| `Given stopAtFirstFailure is off` | The configuration's key is `false`, so no line of the log stops the run. | `MuterConfiguration.withoutStoppingAtFirstFailure()`. |
| `Given the passing baseline logs:` and a doc string | What the tests wrote with no mutant on. It fails if a run with that log wouldn't pass. | `FailureLookalike.first(inPassingLog:)`, which decides `failedTestLinesAreReliable`. |

Each of these but the first fails after the `When` step.

### When

| Phrase | Means | Step definition |
|---|---|---|
| `When {word} looks for mutants` | One operator, named as reports and `--operators` name it, finds its mutants in the file, with no coverage, the default configuration but for `excludeCalls`, and the build the `Given` steps describe. As in a run, a mutant nested in a `some` body that has another is dropped. A name that isn't an operator fails, listing those that are. | `MutationOperator.Id(rawValue:)`, then `prepareSourceCode` and `discoverNewSchemataMappings(in:inFile:coverage:)`, which discovery runs for each file, with that one operator. So the file has the import and comments discovery adds, and mutants are dropped as in a run. |
| `When every operator looks for mutants` | A run's discovery with every operator, so the rules between operators apply. | `DiscoverMutationPoints` with `state.mutationOperatorList = .allOperators`, as `operators(discoveredIn:by:)` does (Tests/MutationSteps/DiscoverMutationPointsTests+Operators.swift:149-159), on the code written to a file alone in a new temporary folder, which is removed afterwards. Unlike that test it prepares the file as a run does, with the import and comments discovery adds, and it reads "no mutation points" as no mutants. |
| `When the run is classified` | SwiftMutator reads the log for a line that stops the run, then judges how the run ended. The run is taken to go on for long enough to be stopped: a real one that ends within about 0.1 seconds of the line is judged by its end. | `TestLogFollower.firstStop()` on the log in a temporary file, unless the configuration's runs don't stop, then `TestSuiteOutcome.from`, as `runTestProcess` calls it. |

### Then

The tables list every mutant, in the order of the file (by line, then column), unless the phrase says `in any order`. A table with fewer or more rows than there are mutants fails. The two steps about dropped mutants list only those, and the others never do.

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
| `Given mutants with these results:`, `When the report is built`, `Then the mutation score is {n}%` | `outcomes/mutation_score.feature` |

## What the vocabulary can't say well

- **`||` in a table.** Gherkin needs `\|\|` in a table cell, so a scenario whose code has `||` uses a doc string, not an Examples table.
- **Multi-line code in Examples.** An Outline's rows are one line each. Code that needs several lines gets a scenario of its own.
- **Exact whitespace.** `the mutated code is:` collapses it. Use `the mutated code is exactly:` where the layout is the point.
