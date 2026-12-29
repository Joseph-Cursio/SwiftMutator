# Desired outcomes

What people should be able to do with SwiftMutator, the features that serve each outcome, and what is missing. **Four of the nine outcomes have features, and five have none.** Outcomes 1 to 4 have them. The recommended pull request job also doesn't meet the fourth outcome: it passes a change that only weakens tests. Outcomes 6, 7 and 9 are known to be met only in part.

Use this page to choose what to do next. Start with [what to work on next](#what-to-work-on-next), a short list of work of any kind. [What to write next](#what-to-write-next), at the end, orders the features to write.

SwiftMutator is for people who want to know whether their tests would notice a mistake. Each feature is listed once, under the outcome it mainly serves, though several serve more than one. A *gap* is something the docs promise that no scenario shows. Most gaps have unit tests, so they are missing from the living documentation, not untested. [#583](https://github.com/Joseph-Cursio/SwiftMutator/issues/583) tracks them, but for the few marked as planned, which [#376](https://github.com/Joseph-Cursio/SwiftMutator/issues/376) does.

Passing scenarios show that SwiftMutator does what its specs say, not that an outcome is met. So each outcome also has a *met when*, with the evidence so far.

**How far to trust the evidence.** It was all measured on the maintainer's own packages, mostly in October and November 2026, and often in one run. The few things said to be tried on made-up packages were tried once or twice each, on 29 December 2026, with SwiftPM on a Mac. None of it comes from another user. The gaps were found by reading the docs and the features on 28 and 29 December 2026.

## What to work on next

The most serious first, as judged from this page on 29 December 2026. The order is a suggestion.

1. **A run can delete or change your own files.** SwiftMutator changes your code and then runs it, as you, on your Mac. If a change makes the code use its real folder in place of the test's, the tests work on your real files. Neither the docs nor the run warns of it. It is probably rare, as it needs code that can choose between the two folders, but it comes first because the files can't be got back. *Decision first:* is a warning enough, or should the tests also run where they can't reach your files? *Docs, small, for the warning: a line in each of the two lists of what to check before a long run.* The rest is large, as it changes how every test run is started. No issue yet, [outcome 7](#7-a-run-leaves-my-project-and-my-mac-as-it-found-them).
2. **The recommended pull request job passes a change that only weakens tests.** The job is green, so a reviewer trusts tests that now check less. *Decision first:* when a pull request changes tests, should the job only say that it didn't check them, or test more and take longer? *Fix, medium if it only says so: the command's messages, the reports and the workflow would each change.* [Issue 580](https://github.com/Joseph-Cursio/SwiftMutator/issues/580), [outcome 4](#4-a-pull-request-cant-weaken-my-tests-without-my-knowing).
3. **The workflow in the docs installs an old SwiftMutator.** Whoever copies it gets the version of 8 November 2026, without the fixes since, so it can give wrong results that today's version doesn't. No record was found of the workflow having run on GitHub, either. *Docs, small: one line names the version.* Then run it once on GitHub, which may show more to fix. [Issue 295](https://github.com/Joseph-Cursio/SwiftMutator/issues/295), [outcome 4](#4-a-pull-request-cant-weaken-my-tests-without-my-knowing).
4. **There is nothing to download.** You have to build SwiftMutator yourself, which needs macOS 26.2, though the built program runs on macOS 13. Someone with an older Mac can't start. *Decision first:* should the first release be signed and checked by Apple, or is a plain download enough? *Fix, medium: the release script still publishes Muter, the version number is fixed, and no workflow builds a release.* [Issue 121](https://github.com/Joseph-Cursio/SwiftMutator/issues/121), [outcome 6](#6-i-can-get-a-first-report-on-my-own-project-or-a-plain-reason-why-not).
5. **No scenario shows the main check on a pull request.** It fails a change that adds survivors, which are mistakes the tests don't notice. If it matched old and new survivors wrongly, bad changes would pass. It has unit tests, and did what the docs say in four small tries. *Feature to write, medium: scenarios have no way yet to say which survivors an earlier run had, so that has to be added too.* [Issue 583](https://github.com/Joseph-Cursio/SwiftMutator/issues/583), [outcome 4](#4-a-pull-request-cant-weaken-my-tests-without-my-knowing).

For the order to write features in, see [what to write next](#what-to-write-next).

## 1. I can see what my tests would let through

- **Features:** all of [operators/](Features/operators).
- **Gaps:**
  - each survivor's source line [before and after the change](../Docs/reports.md);
  - [which files are mutated](../Docs/configuration.md#choosing-the-files) at all, planned.
- **Met when:** most survivors on a real project lead to a useful test. Not measured.

## 2. I spend time only on survivors worth a decision, and decide each once

- **Features:** all of [exclusions/](Features/exclusions).
- **Gaps:**
  - [triage labels](../Docs/reports.md#triaging-survivors), and how a label follows code that moves;
  - [testing one mutant again](../Docs/running.md#testing-one-mutant) after writing a test for it;
  - `exclude`, and [choosing the operators](../Docs/configuration.md#choosing-the-operators), both planned.
- **Met when:** few survivors are mutants no test could kill. Only a small sample is recorded: [2 of `SwapRangeOperator`'s 7 survivors](../Docs/mutation_operators.md) on two projects change nothing.

## 3. I can believe the verdicts and the score

- **Features:** all of [outcomes/](Features/outcomes).
- **Gaps:**
  - [testing a suspect test's kills again alone](../Docs/results-and-logs.md#kills-tested-again-alone), when the tests then pass;
  - [control runs](../Docs/results-and-logs.md#control-runs), and the score without suspect tests, both planned;
  - taking out [mutants that don't compile](../Docs/what-gets-mutated.md#mutants-that-dont-compile), and building again;
  - keeping one worker's tests from [failing another's](../Docs/configuration.md#tests-that-share-state-across-workers).
- **Met when:** verdicts hold on another run, and agree with another tool's. In October 2026, swift-mutation-testing gave [the same verdict for 2,289 of 2,361 shared mutants](../Docs/smt-trial-2026-10.md), 97%. Across repeated runs of one project, [21 of 2,463 mutants](../Docs/release-and-workers-2026-10.md) changed verdict.

## 4. A pull request can't weaken my tests without my knowing

- **Features:** all of [checks/](Features/checks).
- **Gaps:**
  - [failing on new survivors](../Docs/ci-checks.md#failing-on-new-survivors), the main check on a pull request;
  - which survivors count as the same one after an edit.
- **Met when:** a pull request that deletes an assertion some mutant's kill depends on fails.
  - **Not met by [the recommended job](../Docs/running-in-ci.md#what-the-workflow-does).** It uses `--since`, so a pull request that changes only tests mutates nothing and passes. The whole run on `main` can show the survivor, after the merge. [#580](https://github.com/Joseph-Cursio/SwiftMutator/issues/580) is to change that.
  - A whole run on the pull request, with `--baseline`, can catch it first, but takes much longer. On a made-up package, with one assertion deleted, the job's command exited with 0 and the whole run with 2.
  - **Not met by a copy of [the workflow](../Docs/running-in-ci.md#the-workflow) as it stands.** It installs SwiftMutator as it was on 8 November 2026, with 8 of today's 12 operators ([#295](https://github.com/Joseph-Cursio/SwiftMutator/issues/295)). On made-up packages, that version called a mutant that ends the test process early a survivor, which today's counts as killed. It also refused a baseline file that today's version wrote. The workflow [hadn't been run on GitHub](https://github.com/Joseph-Cursio/SwiftMutator/issues/297) when it was written, and no later record of a run was found.
  - **Failing on new survivors worked in four small tries.** On a made-up package, a survivor that moved down a line wasn't new. The same line in a second function, a renamed file and a function no test calls each gave new survivors, as [the docs say](../Docs/ci-checks.md#failing-on-new-survivors).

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
  - **Not met on a Mac older than macOS 26.2.** There is no release, so [installing](../README.md#install) means building from source, which needs Xcode 26.6 and so macOS 26.2. The program it builds runs on macOS 13 or later. [#121](https://github.com/Joseph-Cursio/SwiftMutator/issues/121) is to make releases.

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
  - **Not met when a mutant sends your code to your real files.** The tests run as you, with your home folder. Take a store that uses `folder ?? usersFolder`, whose tests pass a temporary folder and empty it. The [`ReplaceNilCoalescing`](../Docs/mutation_operators.md#replace-nil-coalescing) mutant always uses `usersFolder`. On a made-up package, a run with the default operators deleted every file in that folder, and reported a score of 100%. [What to check before a long run](../Docs/getting-started.md#before-a-long-run) doesn't mention it. Until it is settled, [leave such code out](../Docs/what-gets-mutated.md#leaving-code-out). A simulator has its own files, so this is about tests that run on the Mac itself.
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

This list is only of features. [What to work on next](#what-to-work-on-next) also has fixes, docs and decisions, and comes first.

[#376](https://github.com/Joseph-Cursio/SwiftMutator/issues/376) tracks the planned features. Its plan follows how the tool works, and has none of these, which are in [#583](https://github.com/Joseph-Cursio/SwiftMutator/issues/583):

1. New survivors against a baseline file, and those now killed (outcomes 4 and 8)
2. What `--since` and `--changed-lines` select (outcomes 4 and 5)
3. Triage labels (outcome 2)
4. Testing one mutant again (outcome 2)
5. A first run (outcome 6)
6. What a run leaves behind, finished or stopped (outcome 7)
7. The kills only property tests made (outcome 9)

The first two are worth writing before the planned `shared/` and `schemata/` features, as they are what a pull request relies on.
