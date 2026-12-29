# Desired outcomes

What people should be able to do with SwiftMutator, the features that serve each outcome, and what is missing. **Four of the nine outcomes have features, and five have none.** Outcomes 1 to 4 have them. The recommended pull request job also doesn't meet the fourth outcome: it passes a change that only weakens tests. Outcomes 7 and 9 are known to be met only in part.

Use this page to choose the next feature to write. [What to write next](#what-to-write-next) gives an order.

SwiftMutator is for people who want to know whether their tests would notice a mistake. Each feature is listed once, under the outcome it mainly serves, though several serve more than one. A *gap* is something the docs promise that no scenario shows. Most gaps have unit tests, so they are missing from the living documentation, not untested. [#583](https://github.com/Joseph-Cursio/SwiftMutator/issues/583) tracks them, but for the few marked as planned, which [#376](https://github.com/Joseph-Cursio/SwiftMutator/issues/376) does.

Passing scenarios show that SwiftMutator does what its specs say, not that an outcome is met. So each outcome also has a *met when*, with the evidence so far.

**How far to trust the evidence.** It was all measured on the maintainer's own packages, mostly in October and November 2026, and often in one run. None of it comes from another user. The gaps were found by reading the docs and the features on 28 and 29 December 2026.

## 1. I can see what my tests would let through

- **Features:** the 12 in [operators/](Features/operators).
- **Gaps:**
  - each survivor's source line [before and after the change](../Docs/reports.md);
  - [which files are mutated](../Docs/configuration.md#choosing-the-files) at all, planned.
- **Met when:** most survivors on a real project lead to a useful test. Not measured.

## 2. I spend time only on survivors worth a decision, and decide each once

- **Features:** the 4 in [exclusions/](Features/exclusions).
- **Gaps:**
  - [triage labels](../Docs/reports.md#triaging-survivors), and how a label follows code that moves;
  - [testing one mutant again](../Docs/running.md#testing-one-mutant) after writing a test for it;
  - `exclude`, and [choosing the operators](../Docs/configuration.md#choosing-the-operators), both planned.
- **Met when:** few survivors are mutants no test could kill. Only a small sample is recorded: [2 of `SwapRangeOperator`'s 7 survivors](../Docs/mutation_operators.md) on two projects change nothing.

## 3. I can believe the verdicts and the score

- **Features:** the 5 in [outcomes/](Features/outcomes).
- **Gaps:**
  - [testing a suspect test's kills again alone](../Docs/results-and-logs.md#kills-tested-again-alone), when the tests then pass;
  - [control runs](../Docs/results-and-logs.md#control-runs), and the score without suspect tests, both planned;
  - taking out [mutants that don't compile](../Docs/what-gets-mutated.md#mutants-that-dont-compile), and building again;
  - keeping one worker's tests from [failing another's](../Docs/configuration.md#tests-that-share-state-across-workers).
- **Met when:** verdicts hold on another run, and agree with another tool's. In October 2026, swift-mutation-testing gave [the same verdict for 2,289 of 2,361 shared mutants](../Docs/smt-trial-2026-10.md), 97%. Across repeated runs of one project, [21 of 2,463 mutants](../Docs/release-and-workers-2026-10.md) changed verdict.

## 4. A pull request can't weaken my tests without my knowing

- **Features:** the 3 in [checks/](Features/checks).
- **Gaps:**
  - [failing on new survivors](../Docs/ci-checks.md#failing-on-new-survivors), the main check on a pull request;
  - which survivors count as the same one after an edit.
- **Met when:** a pull request that deletes an assertion some mutant's kill depends on fails.
  - **Not met by [the recommended job](../Docs/running-in-ci.md#what-the-workflow-does).** It uses `--since`, so a pull request that changes only tests mutates nothing and passes. The whole run on `main` can show the survivor, after the merge. [#580](https://github.com/Joseph-Cursio/SwiftMutator/issues/580) is to change that.
  - A whole run on the pull request, with `--baseline`, can catch it first, but takes much longer.

## 5. I get a useful answer in the time I have

- **Features:** none. Some under other outcomes save time, such as [timeouts_run_again.feature](Features/outcomes/timeouts_run_again.feature), but none shows how to ask for less than a whole run.
- **Gaps:**
  - what [`--since` and `--changed-lines`](../Docs/partial-runs.md#mutating-only-what-a-branch-changed) select;
  - keeping the results of [a run stopped by hand](../Docs/running.md#stopping-a-run), and [resuming it](../Docs/partial-runs.md#resuming-a-run);
  - [reusing an earlier run](../Docs/partial-runs.md#reusing-an-earlier-run);
  - [a sample](../Docs/partial-runs.md#testing-a-sample-of-the-mutants), and [a run split across machines](../Docs/partial-runs.md#splitting-a-run-across-machines).
- **Met when:** part of a run is much faster than the whole, with the same verdicts. A four-file pull request took [2.7 minutes against 27.3](../Docs/since-2026-11.md), and all 31 verdicts matched, in one run of each.

## 6. I can get a first report on my own project, or a plain reason why not

- **Features:** none. [stopping_a_run.feature](Features/outcomes/stopping_a_run.feature) shows that a failed baseline stops the run, and its exit status.
- **Gaps:**
  - [what `init` writes](../Docs/getting-started.md#setting-up), and a run with no configuration file;
  - naming [the tests that failed the baseline](../Docs/ci-checks.md#exit-status).
- **Met when:** someone new gets from the README to a first report without help. Not measured.

## 7. A run leaves my project and my Mac as it found them

- **Features:** none. [stopping_a_run.feature](Features/outcomes/stopping_a_run.feature) shows how a stopped run exits, not what it leaves.
- **Gaps:**
  - testing in [a copy beside the project](../Docs/getting-started.md#the-copy-a-run-tests-in), not in the project;
  - [what a stopped run leaves](../Docs/running.md#stopping-a-run): no test process, worker clone or worker simulator after one Ctrl-C;
  - what the next run clears up after one that crashed or was killed;
  - never itself shutting down or deleting [a simulator of yours](../Docs/configuration.md#xcodebuild-workers), though your own `xcodebuild` test command may boot it or shut it down;
  - letting [the Mac sleep again](../Docs/running.md#keeping-the-mac-awake) once the run ends.
- **Met when:** after `run`, finished or stopped with one Ctrl-C, the project's files, and yours elsewhere on the Mac, are as they were, but for those you asked for. All that is new beside it is the copy, its lock file and the log folder, and nothing the run started is still running.
  - **Partly shown.** The [slow acceptance tests](../AcceptanceTests/slow/slow-acceptance.sh) check with `git status`, before each scenario, that a real project is unchanged, once after a stopped run was resumed. That misses files git ignores. Deleting simulators is tested only with a stand-in for `simctl`.
  - **Not met for all that your tests write outside the copy.** A run clears its workers' temporary folders, but not, say, a `UserDefaults` suite a test opens: a run of 12 mutants left [16 preference files](../Docs/configuration.md#tests-that-share-state-across-workers) in `~/Library/Preferences`.
  - **Two smaller exceptions.** A run [converts an old `muter.conf.json`](../Docs/configuration.md) to `muter.conf.yml` and removes it. Tests on your own simulator boot it, and it [can stay booted](../Docs/configuration.md#xcodebuild-workers).

## 8. I can tell whether my tests are getting better over time

- **Features:** none of its own. [max_score_drop.feature](Features/checks/max_score_drop.feature), under outcome 4, compares the score with one earlier run's.
- **Gaps:**
  - how many of a [baseline file's](../Docs/ci-checks.md#failing-on-new-survivors) survivors are now killed;
  - refusing to compare runs of different scope, such as other operators;
  - [a sample's](../Docs/partial-runs.md#testing-a-sample-of-the-mutants) seed, which keeps mostly the same mutants after a small change, and the range it gives for a whole run's score.
- **Met when:** after I add tests for some survivors, the next whole run counts at least that many as fixed, and that is more than two runs of the same code differ by. Not measured.
  - Runs do differ. Adding a test that kills nothing gave [1,879 kills instead of 1,876](../Docs/reuse-2026-10.md), which looks like a small improvement.
  - **Only two runs at a time.** Each comparison is with one baseline file, and nothing lists or charts the scores of several runs ([#581](https://github.com/Joseph-Cursio/SwiftMutator/issues/581)).

## 9. I can see what my property tests add

SwiftMutator tells apart two kinds of test: property tests, which you name with `propertyTests`, and all the others, which it calls examples.

- **Features:** none.
- **Gaps:**
  - the kills [only examples made, only property tests made, and both made](../Docs/results-and-logs.md#example-tests-and-property-tests), and how many of them are still unsettled;
  - testing a kill again with one kind alone, as a run stops at its first failed test and so hides the other kind;
  - [testing survivors again](../Docs/results-and-logs.md#testing-survivors-again-with-the-property-tests) with the property tests, to tell one that rarely tries the right input from one that checks too little.
- **Met when:** on a real project, a whole run without the property tests no longer kills the mutants that only they were said to kill, and still kills the rest. Not measured.
  - On one small sorting package, [3 kills that had stopped at an example](../Docs/results-and-logs.md#example-tests-and-property-tests) each failed a property test too when tested again. That checks the kills only examples were said to make, not those only property tests were.
  - **Not met in full with xcodebuild.** Where a run stops at its first failed test, the count of kills only property tests made can be too high. With SwiftPM, setting `propertyTestFilter` tests those kills again with the examples. With xcodebuild, nothing does ([#582](https://github.com/Joseph-Cursio/SwiftMutator/issues/582)).

## What to write next

[#376](https://github.com/Joseph-Cursio/SwiftMutator/issues/376) tracks the planned features. Its plan follows how the tool works, and has none of these, which are in [#583](https://github.com/Joseph-Cursio/SwiftMutator/issues/583):

1. New survivors against a baseline file, and those now killed (outcomes 4 and 8)
2. What `--since` and `--changed-lines` select (outcomes 4 and 5)
3. Triage labels (outcome 2)
4. Testing one mutant again (outcome 2)
5. A first run (outcome 6)
6. What a run leaves behind, finished or stopped (outcome 7)
7. The kills only property tests made (outcome 9)

The first two are worth writing before the planned `shared/` and `schemata/` features, as they are what a pull request relies on.
