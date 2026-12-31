# Specs: living documentation

What SwiftMutator does, written as Gherkin scenarios that run as tests, so the documentation can't quietly become wrong. Each scenario gives some Swift code and says exactly which mutants SwiftMutator makes of it, or gives a test run's log and says what it makes of that, or says how each mutant's tests end and what the run then does.

**Status: executed by `swift test`.** Every scenario is a test case of the `muterSpecs` target, run against muterCore, and CI runs them on Linux after the unit suite, as `make check` does on a Mac. A file that doesn't parse fails the run, naming its file and line, rather than being left out.

## Running them

```
swift test --filter '^muterSpecs\.'      # the scenarios, and the tests of their steps, as CI runs them
```

Each scenario's test case is named by its file, line and name, such as `relational_boundary.feature:30 < becomes <=`; an outline's line is its example row's. A failure says which step failed and why, with the feature's rows beside the actual ones, and points at the step's line in the `.feature` file, so Xcode opens the feature there. A step no definition matches fails too, with the definition to write, and so does a scenario with no steps.

## Layout

```
Specs/
  README.md          this file
  OUTCOMES.md        what users should be able to do, the features behind each outcome, and the gaps
  STEPS.md           the step vocabulary: every phrase a feature may use, and what it does
  Features/
    operators/       one feature per mutation operator:
      change_arithmetic_operator.feature       swaps + and -, and * and /, and turns % into *
      change_logical_connector.feature         swaps && and ||
      flip_boolean_literal.feature             turns true into false, and false into true
      negate_conditional.feature               sends the code down the other branch
      relational_boundary.feature              moves an ordering comparison's boundary by one value
      relational_operator_replacement.feature  asks for a test on each side of a comparison
      remove_side_effects.feature              removes a line that is there only for its effect
      replace_boolean_value.feature            replaces a Bool value with true, then with false
      replace_nil_coalescing.feature           replaces a ?? b with its fallback, b
      replace_return_value.feature             replaces what a body returns with nil, [], [:], "" or 0
      swap_range_operator.feature              moves the end of a range by one value
      swap_ternary.feature                     swaps the two branches of a ternary
    exclusions/      the ways code is left out of a run, so far:
      compiler_directives.feature              drops the mutants in a #if branch the build doesn't compile
      coverage.feature                         leaves out the code, and the files, no test ran
      muter_directives.feature                 leaves out what a muter: comment covers
      no_place_for_a_switch.feature            drops the mutants in code that can't hold a switch and compile
    outcomes/        what a run makes of its results, so far:
      classifying_a_test_run.feature           what a mutant's test run says of the mutant
      code_that_never_ran.feature              what a result is worth when the tests never reached the mutant
      mutation_score.feature                   how the score is counted, for the run and for each file
      stopping_a_run.feature                   what stops a run by itself, and the status it exits with
      timeouts_run_again.feature               when a timeout is tested a second time, and which result stands
    checks/          what fails a run that finished, so far:
      fail_under.feature                       which score --fail-under compares, and when it fails a run
      max_score_drop.feature                   how far a score may fall below the baseline file's
      max_doubtful_kills.feature               which kills are in doubt, and how many --max-doubtful-kills allows
  MutatorSpecs/      the muterSpecs target: the step definitions, their own tests, and the tests that run every feature
```

Planned, from a mapping of the whole tool: `shared/` (how operators split the work, and where a report places each mutant), the rest of `exclusions/` (file excludes, choosing operators), `schemata/`, and the rest of `outcomes/` (flaky tests).

The parser and runner are [SwiftGherkin](https://github.com/Joseph-Cursio/SwiftGherkin)'s, not Cucumber's: a package with no dependencies of its own, which only the muterSpecs target uses, so the specs run in Swift Testing wherever the unit tests do. The features need little of Gherkin, so it reads English keywords only, and its step phrases are a subset of Cucumber Expressions (STEPS.md says which). It is stricter than Cucumber wherever a slip would let a scenario pass having checked nothing: a scenario with no steps fails, an outline needs at least one example row, and a line under a Scenario, Background or Examples that looks like a step or keyword written wrongly (`then` in lower case, `Scenario` without its colon) is a parse error, not description.

## What each feature covers

[OUTCOMES.md](OUTCOMES.md) groups the features by what they let a user do, and says what is missing.
`OutcomesPageTests` fails when the page leaves out a feature and its folder, or links to one that isn't there.

So far:

- [RelationalBoundary](Features/operators/relational_boundary.feature): which comparisons it
  moves and which it leaves alone, how it sits beside RelationalOperatorReplacement, what a report
  shows, and how `muter:` comments leave a comparison out.
- [RelationalOperatorReplacement](Features/operators/relational_operator_replacement.feature):
  which swap and constants each comparison gets, how much a constant replaces, and where a constant
  can't stand, a loop's condition included.
- [NegateConditional](Features/operators/negate_conditional.feature): which conditions it
  negates and which it leaves alone, how the negation is written, and which comparisons it
  leaves to RelationalOperatorReplacement.
- [ReplaceBooleanValue](Features/operators/replace_boolean_value.feature): which values it
  replaces with `true` and `false`, how it tells a Bool without types, and which mutants it leaves
  to RelationalOperatorReplacement and ReplaceNilCoalescing.
- [ChangeArithmeticOperator](Features/operators/change_arithmetic_operator.feature): what each
  operator becomes, how it tells without types that a `+` adds numbers, and which changes it doesn't
  make because they would give the same value or not compile.
- [ChangeLogicalConnector](Features/operators/change_logical_connector.feature): where it swaps
  `&&` and `||`, how a swap can change which operands go together, and where a report places it.
- [FlipBooleanLiteral](Features/operators/flip_boolean_literal.feature): where it turns `true`
  into `false` and back, and why it leaves a whole condition and a pattern alone.
- [ReplaceNilCoalescing](Features/operators/replace_nil_coalescing.feature): what a `??` and
  each link of a chain become, which it leaves alone, mostly because the fallback alone would change
  a type or not compile there, and where a `try` or `await` stays.
- [SwapTernary](Features/operators/swap_ternary.feature): how the two branches change places,
  what each link of a chain becomes, when a branch gets parentheses or the condition is negated
  instead, and which ternaries it leaves alone.
- [ReplaceReturnValue](Features/operators/replace_return_value.feature): which empty value each
  written return type gets, what counts as a returned value, and which it leaves alone, as one that
  is empty already or that a result builder may take.
- [RemoveSideEffects](Features/operators/remove_side_effects.feature): which lines it removes, in
  which bodies, the calls it never removes, and the lines it keeps because the code needs them.
- [SwapRangeOperator](Features/operators/swap_range_operator.feature): where it turns `...` into
  `..<` and back, and the ranges it leaves alone, mostly because the code there takes only one kind.

That is every operator. Of the ways code is left out:

- [`muter:` comments](Features/exclusions/muter_directives.feature): which comments count, the
  code each leaves out or brings back, and the operators it can name.
- [`#if`](Features/exclusions/compiler_directives.feature): which branches a build leaves out,
  whose mutants are dropped, and which it can't tell about, whose mutants stay.
- [No place for a switch](Features/exclusions/no_place_for_a_switch.feature): where a mutant goes
  outside a function's body, and the code that can't hold one, whose mutants are dropped too.
- [Coverage](Features/exclusions/coverage.feature): which mutants are left out because the tests
  never ran the code they change, down to one branch of a ternary, and which files are left out
  whole, by `coverageThreshold` or because the coverage data doesn't name them.

Of what a run makes of its results:

- [A mutant's test run](Features/outcomes/classifying_a_test_run.feature): when it is a kill, a
  survivor, a build error or a timeout, and which lines of its log stop it early.
- [The mutation score](Features/outcomes/mutation_score.feature): what counts for and against it,
  when there is none, each file's score, and which mutants a report lists to act on.
- [Timeouts run again](Features/outcomes/timeouts_run_again.feature): when a run tests its timeouts
  a second time, how many at once, and which of the two results stands.
- [Mutants whose code never ran](Features/outcomes/code_that_never_ran.feature): which survivors are
  "not covered", which kills are tested again, and what happens when no run can show whether code ran.
- [What stops a run](Features/outcomes/stopping_a_run.feature): a baseline that fails, five build
  errors in a row, mutants that are never switched on, and the status each ending exits with.

Of the checks that can fail a run:

- [A low score](Features/checks/fail_under.feature): which score `--fail-under` compares, the runs
  it doesn't check, and the percents it takes.
- [A score that fell](Features/checks/max_score_drop.feature): how `--max-score-drop` compares it
  with a baseline file's, how the drop is shown, and the runs it doesn't compare.
- [Kills in doubt](Features/checks/max_doubtful_kills.feature): which kills `--max-doubtful-kills`
  counts, what it says of them, and the limits it takes.

## Reading a feature

- A `Rule:` groups the scenarios that show one rule of an operator.
- Tables of mutants are in the order of the file unless a step says `in any order`.
- A comment above a scenario says when no XCTest pins it, or where the docs say otherwise.
- `@undecided` marks a scenario that states what happens today, which may not be what should happen. It runs like any other.
- `@wip` marks a scenario that isn't expected to pass yet. Its failure is recorded as a known issue, and once it passes the test fails at the scenario's line, saying to take the tag off.
- Every operator needs a feature tagged `@operator:` and its name. `OperatorCoverageTests` lists those that have none yet, and fails if one is missing from the list or has a feature and is still on it. It also fails on an `@operator:` tag that names no operator, or that is on a rule, scenario or examples rather than the feature, where it would count for nothing.

Docs/mutation_operators.md explains why each operator exists. These features say exactly what it does.
