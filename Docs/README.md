# SwiftMutator's documentation

The [README](../README.md) says what SwiftMutator is, how to install it and how to start. The rest of
the guide is here, by what you want to do:

- [Get a first report on your project](#get-a-first-report-on-your-project)
- [See what your tests would let through](#see-what-your-tests-would-let-through)
- [Decide what to do about each survivor](#decide-what-to-do-about-each-survivor)
- [Know how far to believe a result](#know-how-far-to-believe-a-result)
- [Keep a pull request from weakening your tests](#keep-a-pull-request-from-weakening-your-tests)
- [Get an answer in the time you have](#get-an-answer-in-the-time-you-have)

To look up a flag, a key or a file format, go to [Reference](#reference).

## Get a first report on your project

- [Install](../README.md#install) SwiftMutator, and follow the [quick start](../README.md#quick-start)
- Write a configuration, in [Getting started](getting-started.md):
  [Setting up](getting-started.md#setting-up), and
  [Plugins and macros](getting-started.md#plugins-and-macros) for an Xcode project that uses them
- Check a few things first: [Before a long run](getting-started.md#before-a-long-run)
- Know where it runs: [The copy a run tests in](getting-started.md#the-copy-a-run-tests-in)
- If it stops before the first mutant: [Exit status](ci-checks.md#exit-status),
  [When the baseline crashes](running.md#when-the-baseline-crashes) and
  [Time limits before the first mutant](running.md#time-limits-before-the-first-mutant)
- While it runs, in [Running](running.md): [Progress](running.md#progress) and
  [Keeping the Mac awake](running.md#keeping-the-mac-awake)

## See what your tests would let through

- Read the result: [Reports](reports.md)
- Learn what each kind of change asks of your tests: [Mutation operators](mutation_operators.md)
- Find out why some code has no mutants: [What gets mutated](what-gets-mutated.md), with
  [Mutants outside function bodies](what-gets-mutated.md#mutants-outside-function-bodies) and
  [Code an `#if` leaves out](what-gets-mutated.md#code-an-if-leaves-out)

## Decide what to do about each survivor

A survivor is a missing test, a mutant no test could kill, or code you don't mean to test.

- Record what you decided, so you decide once: [Triaging survivors](reports.md#triaging-survivors)
- Check that a new test kills it: [Testing one mutant](running.md#testing-one-mutant)
- Stop asking about some code: [Leaving code out](what-gets-mutated.md#leaving-code-out),
  [Choosing the files](configuration.md#choosing-the-files) and
  [Choosing the operators](configuration.md#choosing-the-operators)

## Know how far to believe a result

- What the score counts:
  [Mutation score and code coverage](mutation_score_vs_test_code_coverage.md)
- What makes a mutant killed, survived or timed out:
  [How a test run is classified](results-and-logs.md#how-a-test-run-is-classified)
- Whether the tests reached a mutant:
  [Whether a mutant's code ran](running.md#whether-a-mutants-code-ran)
- Which tests killed it, and which of those may be flaky:
  [Killing tests and suspect tests](results-and-logs.md#killing-tests-and-suspect-tests)
- What happens to the others in the build when one breaks it:
  [Mutants that don't compile](what-gets-mutated.md#mutants-that-dont-compile)

## Keep a pull request from weakening your tests

- Set up the jobs: [Running in CI](running-in-ci.md)
- Choose what fails them, in [Exit status and CI checks](ci-checks.md):
  [new survivors](ci-checks.md#failing-on-new-survivors), [a low score](ci-checks.md#failing-on-a-low-score),
  [a score drop](ci-checks.md#failing-on-a-score-drop) or
  [doubtful kills](ci-checks.md#failing-on-doubtful-kills)

A job that mutates only what a pull request changed, with `--since`, passes one that changes only
tests. [What the workflow does](running-in-ci.md#what-the-workflow-does) says where such a change
shows up.

## Get an answer in the time you have

- Test [less than a whole run](partial-runs.md):
  [only what a branch changed](partial-runs.md#mutating-only-what-a-branch-changed) or
  [a sample of the mutants](partial-runs.md#testing-a-sample-of-the-mutants)
- Use more of the machine, or more machines:
  [Workers and release mode](configuration.md#workers-and-release-mode) and
  [Splitting a run across machines](partial-runs.md#splitting-a-run-across-machines)
- Stop now and go on later: [Stopping a run](running.md#stopping-a-run) and
  [Resuming a run](partial-runs.md#resuming-a-run)
- Test again only what a change can affect:
  [Reusing an earlier run](partial-runs.md#reusing-an-earlier-run)

## Reference

- [Commands and flags](commands.md), and [Configuration](configuration.md), every key of
  `muter.conf.yml`
- [Results and logs](results-and-logs.md), [the results file's format](results-file.md) and
  [summary.json](reports.md#summaryjson)
- [Test plans](running.md#test-plans), and [Test plans in full](test-plan.md)
- [Specs](../Specs/README.md): exactly what SwiftMutator does, as examples that run as tests, and
  [what each feature covers](../Specs/README.md#what-each-feature-covers)

## Other tools, and working on SwiftMutator

- [Why a fork of Muter](why-a-fork.md), on what SwiftMutator changed and what Muter has that it
  doesn't, and [swift-mutation-testing](swift-mutation-testing.md)
- [CONTRIBUTING](../CONTRIBUTING.md) and [Architecture](Architecture.md)
- [Desired outcomes](../Specs/OUTCOMES.md): how well SwiftMutator does each thing above, and three
  more, and what is missing
