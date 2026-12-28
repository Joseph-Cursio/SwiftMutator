# SwiftMutator's documentation

The [README](../README.md) says what SwiftMutator is, how to install it and how to start. The rest of
the guide is here, a page for each part:

- [Getting started](getting-started.md): [Setting up](getting-started.md#setting-up),
  [Plugins and macros](getting-started.md#plugins-and-macros),
  [Before a long run](getting-started.md#before-a-long-run),
  [The copy a run tests in](getting-started.md#the-copy-a-run-tests-in)
- [Exit status and CI checks](ci-checks.md): [Exit status](ci-checks.md#exit-status),
  [Failing on a low score](ci-checks.md#failing-on-a-low-score),
  [Failing on new survivors](ci-checks.md#failing-on-new-survivors),
  [Failing on a score drop](ci-checks.md#failing-on-a-score-drop),
  [Failing on doubtful kills](ci-checks.md#failing-on-doubtful-kills)
- [What gets mutated](what-gets-mutated.md):
  [Mutants outside function bodies](what-gets-mutated.md#mutants-outside-function-bodies),
  [Code an `#if` leaves out](what-gets-mutated.md#code-an-if-leaves-out),
  [Mutants that don't compile](what-gets-mutated.md#mutants-that-dont-compile),
  [Leaving code out](what-gets-mutated.md#leaving-code-out), and in Configuration,
  [Choosing the files](configuration.md#choosing-the-files) and
  [Choosing the operators](configuration.md#choosing-the-operators)
- [Running](running.md):
  [Time limits before the first mutant](running.md#time-limits-before-the-first-mutant),
  [When the baseline crashes](running.md#when-the-baseline-crashes),
  [Test plans](running.md#test-plans), [Testing one mutant](running.md#testing-one-mutant),
  [Progress](running.md#progress), [Keeping the Mac awake](running.md#keeping-the-mac-awake),
  [Stopping a run](running.md#stopping-a-run), and in Configuration,
  [Workers and release mode](configuration.md#workers-and-release-mode)
- Results: [Reports](reports.md), [Triaging survivors](reports.md#triaging-survivors),
  [summary.json](reports.md#summaryjson), [Results and logs](results-and-logs.md),
  [the results file's format](results-file.md)
- [Less than a whole run](partial-runs.md):
  [Mutating only what a branch changed](partial-runs.md#mutating-only-what-a-branch-changed),
  [Splitting a run across machines](partial-runs.md#splitting-a-run-across-machines),
  [Testing a sample of the mutants](partial-runs.md#testing-a-sample-of-the-mutants),
  [Resuming a run](partial-runs.md#resuming-a-run),
  [Reusing an earlier run](partial-runs.md#reusing-an-earlier-run)
- Reference: [Configuration](configuration.md), [Running in CI](running-in-ci.md),
  [Commands and flags](commands.md), [Mutation operators](mutation_operators.md),
  [Test plans in full](test-plan.md)
- Behavior: the [specs](../Specs/README.md) show exactly what SwiftMutator does, as examples that run
  as tests, [what each feature covers](../Specs/README.md#what-each-feature-covers), and
  [the outcomes they serve](../Specs/OUTCOMES.md)
- [Mutation score and code coverage](mutation_score_vs_test_code_coverage.md): how the score is
  counted, and how the two differ
- Other tools: [Why a fork of Muter](why-a-fork.md), on what SwiftMutator changed and what Muter has
  that it doesn't, and [swift-mutation-testing](swift-mutation-testing.md)
- Working on SwiftMutator: [CONTRIBUTING](../CONTRIBUTING.md) and [Architecture](Architecture.md)
