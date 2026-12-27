# Results and logs

## Results file

SwiftMutator saves each mutant's result as soon as it is tested, as one line of JSON in
`results.jsonl` in the run's log folder, `<project>_muter_logs/<run>/`. A run that is stopped or
crashes keeps every result it finished. The file's first line records the SwiftMutator build, the
toolchain and the settings the run used, and each killed mutant's line names the tests that failed.
`run --resume` continues a stopped run from it (see [Resuming a run](partial-runs.md#resuming-a-run)).
[Docs/results-file.md](results-file.md) describes the format, with `jq` recipes such as the
tests that killed the most mutants.

Each test run writes its output to `running/` in the log folder while it runs, never to the mutated
project or a worker clone, where your tests would see it. Once SwiftMutator has read it back and
recorded the run, it moves that file to the name the log folder keeps the log under, such as
`baseline run.log`, so each log is written once. A run that finished but wasn't recorded, because a
stop or an abort came first, leaves its output in `running/`. A process your tests started that
outlives the test command and still writes to its output adds those lines to the kept log.

The log folder keeps the logs you would open: those of the mutants that survived, crashed, timed out
or didn't build, and of a kill whose results line names no failed test. A mutant killed by a failed
test its line names keeps no log, as the line's `killedBy` and `firstFailedTestLine` say what the
log would, and its line has no `log`. Every other log is kept: the baselines', the timed and control
runs', the coverage run's, and those of runs the simulator failed to launch or found gone.
`keepAllLogs: true` in `muter.conf.yml`, or `--keep-all-logs` for one run, keeps every mutant's log,
as before, and so does `--mutant`, whose log the end of the run names; `--no-keep-all-logs` turns
the key off for one run. Which logs are kept changes no result, so a resume lets `keepAllLogs`
change. A results file whose lines may have no `log` is in results format 4, which an older
SwiftMutator refuses as a newer format rather than lose those mutants' results (see
[Compatibility](results-file.md#compatibility)).
A run that keeps nothing there, such as a refused `--resume` or a `--since` run with no Swift file
changed, leaves no folder of its own in `<project>_muter_logs`. A resumed session's folder holds no
results file, but `resumed session.txt`, a note naming the file it adds to.

Log folders pile up: SwiftMutator removes none unless you set `keepLogFolders` in `muter.conf.yml`,
or give `--keep-log-folders`. With `keepLogFolders: 5`, a run keeps the folders of the newest 5
runs, itself included, and removes older ones once nothing can refuse it or find nothing to test:
after its configuration, `--since`, `--resume` or `--reuse` checks, the project's lock, a test
plan's checks of its code and copy, and the discovery of the files and mutants to test, and before
the build. A run that ends before then removes nothing. It says what it removed and what it left:

```
🧹 Removed the log folders of 3 earlier runs, 1.9 GB, from /Users/me/code/SwiftProjectLint_muter_logs, keeping the newest 5 runs (keepLogFolders: 5):
  Oct 9, 2026 at 9:00 AM
  Oct 9, 2026 at 9:00 AM (2)
  Oct 10, 2026 at 8:00 AM
⚠️ Left Oct 1, 2026 at 8:12 AM: another SwiftMutator run is using it.
⚠️ Left Sep 30, 2026 at 4:02 PM: it holds files SwiftMutator didn't write: notes.txt
```

When it removes none but leaves some, a first line says where they are instead:
`🧹 Left the log folders of 2 earlier runs in /Users/me/code/SwiftProjectLint_muter_logs, beyond the newest 5 runs (keepLogFolders: 5):`.

- **What counts as a run.** A run's folders are those of each of its sessions: a resumed session's
  folder goes with the first session's, whose results file its note names. Only a run with a
  results file that holds results counts toward the 5. Folders without one, such as a run that
  stopped before its first mutant, whose file says only why, or a `mutate-without-running` run, and
  `--mutant` runs, are kept while they are newer than the oldest
  earlier run kept, and removed once older, however few runs there are; with no earlier run, none
  is removed. Runs are dated by when their folders were made and their results files last written,
  never by their names, so opening an old run's folder in Finder, or deleting a log from it, doesn't
  make it newer.
- **What is never removed.** This run's folders, a resumed run's earlier sessions included, and
  those of the run `--reuse` reads, which are kept besides the 5. A `--mutant` run removes nothing.
- **What is left alone.** A folder a run still uses: every run holds a lock on a hidden file,
  `.swiftmutator-run`, in its folder until it exits, and on its results file while it writes it. A
  folder an older SwiftMutator made, which has no such file, counts as in use for a day after its
  `running/` was last written to. A run that `--reuse` reads is left while the reusing run goes,
  which holds a shared lock on the same files until it ends. A folder holding a file SwiftMutator
  didn't write, one whose locks can't be checked, as on a volume without `flock`, and any folder
  SwiftMutator didn't make, are left too, and so is a resumed session's folder whose first session's
  folder SwiftMutator didn't make.
- **Shards.** Each `--shard` is a run of its own. To merge shards run one after another on one
  machine, set `keepLogFolders` above the number of shards: the message names a removed shard,
  `(shard 2 of 4)`.
- **A removed run is gone.** Its results file and logs go with it, so it can no longer be reported,
  resumed or reused.

A SwiftPM mutant's run adds `--quiet`, so Swift Testing prints no line for each test or suite that
starts or passes. `--quiet` doesn't touch XCTest's, so SwiftMutator drops XCTest's
`Test Case '…' started.` and `Test Case '…' passed (…)` lines from the log itself, once the run
ends. Its log keeps each recorded issue and failed test, a skipped test's line, the suites' lines and
counts, the run's summary, your tests' own output and any crash; on SwiftProjectLint a survivor's
log went from about 960 KB to about 2 KB. Put `-v` or `--verbose` in `arguments` for full logs.
Baselines run with `arguments` as they are, and keep every line.

Each mutant's kept log starts with a heading that says what it is a run of, before the test
command's output:

```text
Mutant:    Sources/Lint/Rules.swift:42:17
Operator:  RelationalOperatorReplacement
Change:    count < limit → count >= limit
Run:       first
Outcome:   mutant killed (test failure)
Duration:  4.21 s
────────────────────────────────────────
```

`Run:` says which of the mutant's runs it was: `first`, `again, after timing out`,
`property tests alone` and so on. `Outcome:` is what that run came to, which a later run can
change, as the results file then shows. The heading is added once the run is recorded, so nothing
reads it as test output.

`swift-mutator report` makes a run's report from its results file, in any format. The log folder
is beside the project, not in it, so from the project's folder, where `run` is run or that
`--project-folder` names:

```bash
swift-mutator report "../SwiftProjectLint_muter_logs/Oct 4, 2026 at 1:16 PM" -f html -o report.html
```

- **What it takes.** The results file, or a log folder of any of the run's sessions. `-f`, `-o` and
  `--report` work as in `run`, but the `reports:` the run's header records are never saved again:
  that would replace the run's own files. Without `-o` the report goes to standard output alone, so
  `-f json > report.json` gives valid JSON; a `--report` never writes there. `--summary <path>` also
  saves the run's [summary.json](reports.md#summaryjson) there.
- **A finished run** gets its own report back, in any format. Only what depends on when and where a
  report is made can differ, such as the time in the HTML report's footer. A run by an older
  SwiftMutator, which tested a file's mutants by operator and put line 10 before line 9, gets them
  in line order.
- **A run that was stopped, crashed or is still going** gets a report of the mutants it has tested.
- **On standard error** it says how many of the run's mutants the report covers, how the run ended,
  and where it saved the report. A run that stopped on its fifth build error in a row, for example,
  gives `Report of 1103 of 2497 mutants, from …: the run stopped on an error (tooManyBuildErrors).`
  For a resumed or reused run, the next line says which sessions tested its results and how many
  were kept by `--reuse`: `Of these, 1394 were tested in the last session, session 2, and 1103 in
  session 1.`
- **It exits with status 1** when the file can't be read or isn't a results file.
- **It exits as the run did** once the report is made of a run that stopped on an error: with 4 for
  an abort, such as 5 build errors in a row, and 255 for any other error, so a script that checks
  the report fails as one that checked the run would. A run that stopped before its first mutant
  has a results file that says only why: `report` says it, and exits with 3 for a failed or timed-out
  build or baseline, or 4 for a signal, and `--resume` and `--reuse` refuse it (see
  [Docs/results-file.md](results-file.md#stopped)).
- **It exits with status 2** when `--fail-under` is given and the score is below it, every mutant
  was a build error, or a run that didn't finish has no results, once the report
  is made (see [Failing on a low score](ci-checks.md#failing-on-a-low-score)), or when `--baseline` is given and
  more survivors are new than `--max-new-survivors` allows (see
  [Failing on new survivors](ci-checks.md#failing-on-new-survivors)). A run's error status wins, and then
  nothing is checked. It exits with 8 when it refuses `--baseline`'s file, before any report.

[Reports from the file](results-file.md#reports-from-the-file) has the details.

### How a test run is classified

A mutant's verdict comes from its test run's log and exit status. When the run ends by itself, the
first of these that applies decides:

| What the run shows | Verdict |
|---|---|
| Its log counts a failed test or an issue in a whole summary, or in Swift Testing's line for a failed test or suite | Killed by a failed test, whatever the exit status |
| A line of its log starts with a build error's marker: `xcodebuild: error:`, `error: terminated(`, `error: … failed with a nonzero exit code`, `Command … failed with a nonzero exit code`, `Testing cancelled because the build failed` or `Command failed with exit code 1.` | Build error, even when the log ends with `** TEST FAILED **`, unless `swift` or `xcodebuild` itself exits with 0 |
| Its log says `** TEST FAILED **` | Killed by a failed test, whatever the exit status |
| It exits with a status other than 0 | Killed by a crash, even when the log shows no crash, or nothing at all |
| It exits with 0, but a test run its log shows starting never ends, or a Swift Testing run finishes neither its report nor its log, unless the tests run with xcodebuild | Killed by a crash |
| It exits with 0 | Survived, whatever else the log shows, or not covered when [its code never ran](running.md#whether-a-mutants-code-ran) |

- **A `Fatal error` line decides nothing here.** A test process that crashes makes the test command
  exit with a status other than 0, and that is what counts. A test that catches a crash can print the
  same line and pass, so with a status of 0 the line kills no mutant.
- **A test that fails before another crashes** may be counted by no summary, as the crash ends the
  tests first. A run left to go to its end is then killed by the crash.
- **A test command that exits with another status for its own reasons** counts as a crash: a wrapper
  script that fails after the tests pass, for example, seems to kill the mutant. If it does so with no
  mutant on, the baseline fails and the run stops.
- **Only the test command's own text counts.** A whole summary is one such as `Executed 3 tests, with 1
  failure (0 unexpected) in 0.1 (0.1) seconds` or `Test run with 3 tests failed after 0.1 seconds with 1
  issue.`, at the end of a line. So a passing test that prints `done with 1 failure` doesn't kill its
  mutant. A marker can also follow SwiftPM's progress, as in `[7 / 88] Lib`, or what xcbeautify puts
  before an error, such as a cross.
- **A counted failure outranks a build error's marker**, as a failed test's message can hold one.
- **A passing test can print a marker** at the start of a line, too, or have one in the message of a
  failure it expects. When `executable` is `swift` or `xcodebuild`, a status of 0 shows that the build
  didn't fail, so the marker decides nothing. A script can drop its test command's status, as one that
  pipes the output to another command does without `set -o pipefail`. So there the marker still makes the
  run a build error, which the score leaves out.
- **A marker the passing baseline printed too doesn't count** when `swift` or `xcodebuild` exits with
  another status, so a crash is still a kill. SwiftMutator goes by which marker it is, not by the rest
  of its line, which can hold a path or a time that differs in each run. A script's markers all count,
  so one whose tests print one with no mutant on usually fails its baseline, and the run stops.
- **`** TEST FAILED **` is what `xcodebuild test` prints.** SwiftMutator runs mutants with
  `test-without-building`, which prints `** TEST EXECUTE FAILED **` for a failed test and for a crash. So
  there the count decides. With parallel testing there is no count, and a failed test is reported as a
  crash ([#356](https://github.com/Joseph-Cursio/SwiftMutator/issues/356)). It is a kill either way.
- **Code that calls `exit(0)`** ends its test process early, and the rest of that process's tests never
  run, but `swift test` goes on to the next process and still exits with 0. So SwiftMutator looks for a
  test run that starts and doesn't end: a `Test Suite 'All tests' started` with no `passed` or `failed` to
  match, or a `Test run started.` with no `Test run with …`. Its mutant is killed by a crash, and its log
  ends with a note that says so. Only more of them than the passing baseline left undone count, as a test
  can print such a line. With xcodebuild such a run exits with another status.
- **Swift Testing's runs are judged by a report instead** when SwiftMutator starts [the test bundles
  itself](why-a-fork.md), unless `arguments` has `--xunit-output`. Each run writes a report that it finishes
  only once all its tests have ended. So one that exits with 0 before that is killed by a crash, even if it
  never said that it started, as when a test's arguments or an `.enabled(if:)` call `exit(0)`. And one that
  finishes its report passed, even if the mutant left standard error redirected and the log doesn't show the
  end. A report that a mutant closed counts for nothing when the log shows every run's end. First the run
  with no mutant on has to finish every report: a project whose own tests end their process is judged by the
  lines above.
- **The lines alone don't show everything**
  ([#538](https://github.com/Joseph-Cursio/SwiftMutator/issues/538)). They are all there is for XCTest's
  tests, and for Swift Testing's when they run through `swift test`, as with `--mutant`. There, code that exits before the test
  run starts leaves no line, so its mutant survives. So does one that ends an XCTest test early under
  `--parallel`, where `swift test` shows XCTest's lines only if a test fails, or with `-v` or `--verbose` in
  `arguments`. And the lines go to standard error, so a mutant that leaves it redirected or closed is killed
  by a crash, though its tests may all have passed. So can one be that changes which such lines the code
  itself prints, as in a tool that formats test logs.
- **A run SwiftMutator stops** has no exit status of its own. One [stopped at its first failed
  test](configuration.md#stopping-at-the-first-failed-test) is killed by it, and one stopped at a
  crash is killed by that. A run that ends within about 0.1 seconds of such a line isn't stopped, and is
  judged by its end. One stopped at the time limit is a timeout, unless its log shows a failed
  test or a crash, and there a `Fatal error` line can count (see [Timeouts are run
  again](configuration.md#timeouts-are-run-again)).
- **A test command that couldn't start** is a build error.

Some mutants are tested again: [timeouts](configuration.md#timeouts-are-run-again), [kills only
suspect tests made](#kills-tested-again-alone) and [kills whose code never
ran](running.md#whether-a-mutants-code-ran). Each of those runs is classified the same way, and those
sections say when its verdict replaces the first.

### Killing tests and suspect tests

The plain text, HTML and JSON reports name the tests that failed for each killed mutant, as its log
shows them, and add a Killing Tests section. That section lists the 10 tests that failed for the
most killed mutants, how many files those mutants are in, and how many of them recorded the test as
their only failure. No extra test runs are needed. `swift-mutator report` reads the names from the
results file, and a resumed run keeps those of the results it reuses, so both name the tests the
run named. A mutant a crash killed shows its tests but isn't counted in the section, because a
crash kills a mutant whichever tests failed.

- **Plain text.** The Applied Mutation Operators table gets a Killed By column. A cell gives the
  first test that failed, cut at 60 characters, then `(+N)` when N more failed, and
  `(suspect only)` when only suspect tests did (see below). `(none named)` is a kill whose log
  names no test. `-` is a mutant that wasn't killed, or whose tests weren't recorded.
  `grep -E 'survived|suspect only' report.txt` lists the mutants to look at first.
- **HTML.** The same column and section. A cell that names more than one test opens to each of
  them, with where it failed.
- **JSON.** Each killed or timed-out mutant has `killingTests`: up to 20 tests, how many failed in
  all, and whether the list is complete. A top-level `killingTestSummary` holds the section. The
  [example](test_report_json_example.md#killing-tests-in-the-json-report) shows the keys.
- **Xcode.** Only what it says of suspect tests.

A list is complete when the run exited by itself and named every test that failed. With
`stopAtFirstFailure`, which is on by default for SwiftPM, and for xcodebuild on a simulator or on
a Mac whose tests no app hosts (see [Stopping at the first failed
test](configuration.md#stopping-at-the-first-failed-test)), a killed mutant's run stops at its first failed test,
so its list can stop there too.

Some tests print text shaped like a failed test's line or a crash's, such as a test of a test
reporter. When the passing baseline prints such a line, no line like either stops a run. The tests
those lines name are left out of every mutant's list, and the results file's header names them in
`failedTestLookalikes`. The other tests that fail are still named.

A run that reaches the time limit is killed if its log shows a failed test or a crash, but for what
the passing baseline printed too:

- **A failed test** counts unless the baseline showed the same test failing.
- **A crash** names no test, so it counts unless the baseline printed text of its kind. SwiftPM's
  report of a signal is one kind. The other is a crash's message or xcodebuild's restart line, which
  a baseline prints when a passing test catches a trap.

XCTest's line for a failed test and SwiftPM's report of a signal don't start a new line first, so they
count after other text too, if they end the line. In the baseline, such text inside a line keeps itself
from counting in the same way, but doesn't keep runs from stopping at their first failed test.

**Suspect tests.** Some tests fail whatever the mutant, because they are timing-sensitive or flaky
under the load of several workers. Such a test makes a mutant count as killed when no test checks
it, which raises the score. SwiftMutator calls a test *suspect* when it failed for mutants in at
least 15% of the files that have a killed mutant naming a test, and in at least 10 of those files.
A test that is timing-sensitive or flaky does that, and so can a broad test of the mutated code. With fewer than 10 such files the report gives no
verdict, and says so. `suspectTestFilePercent` and `suspectTestMinimumFiles`, or
`--suspect-test-file-percent` and `--suspect-test-minimum-files` for one run, change the 15% and
the 10. They change no result already recorded, only what the reports say and which kills a later
session [tests again alone](#kills-tested-again-alone), so a resume lets them change. The results
file records them, and `swift-mutator report` uses those of the run's last session.

A kill that no longer fails when tested again alone counts as a survivor, in the headline score and
for `--fail-under`. Any other kill by suspect tests still counts, for `--fail-under` too.
Every report also gives the score without the suspect tests, which counts each kill that
only suspect tests were recorded failing for as a survivor:

```
Of the 1103 mutants introduced into your code, your test suite killed 1024.
By outcome: 1024 killed, 75 survived, 4 timed out
Mutation Score of Test Suite: 92%
Mutation Score without suspect tests: 72%
Suspect tests: 2 (testAnalyzeProjectPerformance(), everyFormatRendersTheSameBytesForAnyArrivalOrder()); see Killing Tests above
```

- **Where it's said.**
  - Plain text adds the two lines above under the score. Their prefixes don't change, so a script
    can look for them. The Killing Tests section says more.
  - HTML adds a "Without Suspect Tests" box beside the score, and the warning below to its
    summary.
  - The Xcode format adds `Mutation score without suspect tests: 72` (`at least 72` when it is a
    lower bound) and the warning as one `warning: SwiftMutator: …` line, with no file or line.
  - JSON marks each such kill `"killedOnlyBySuspectTests": true`, and gives the score in
    `killingTestSummary`.
- **The warning.** The console says it too:
  - A finished run prints it after its report, or after where it saved the report.
  - A run that stops early prints it on standard error, after the score so far.
  - `swift-mutator report` prints it on standard error without the emoji, so standard output holds
    the report alone.

  ```
  ⚠️ 2 tests may fail whatever the mutant: they failed for mutants in at least 15% of the 132 files with a killed mutant (testAnalyzeProjectPerformance() in 128, everyFormatRendersTheSameBytesForAnyArrivalOrder() in 60). Without their failures, the mutation score would be 72%, not 92%.
  ```
- **"At least".** A kill that only suspect tests were recorded failing for may have stopped at its
  first failed test, so another test might have failed for it too. The score without suspect tests
  is then a lower bound, and the reports say "at least 72%".
- **What to do.** A test marked `yes` is a suspicion, not a verdict: a broad end-to-end or
  golden-output test can fail for mutants in that many files, and be right to. One marked `flaky`
  fails whatever the mutant: it failed in a control run, or didn't fail again often enough alone. If a
  suspect test also fails without a mutant, leave it out of mutation runs. SwiftMutator sets the
  environment variable `IS_MUTER_RUNNING` to `YES` for the baseline and every mutant's test run, so
  a test can skip itself there:

  ```swift
  @Test(.disabled(if: ProcessInfo.processInfo.environment["IS_MUTER_RUNNING"] == "YES", "Flaky under load"))
  func analyzesTheProjectInTime() async throws { … }
  ```

  In XCTest, start the test with
  `try XCTSkipIf(ProcessInfo.processInfo.environment["IS_MUTER_RUNNING"] == "YES")`.
- **Limits.**
  - The rule alone can't tell a broad test from a flaky one. In SwiftProjectLint's runs, no test of
    the mutated code reached more than 8.8% of the files, and tests that failed under load reached
    23–97%. But on 6 November 2026, good tests reached 37% of SwiftCloneDetector's 30 files and 42%
    of SwiftEffectInference's 19, which only the 10-file floor kept most of from being suspect. So
    the rule chooses which kills to [test again alone](#kills-tested-again-alone), and that settles
    it. A test with too few kills to judge stays as the rule has it.
  - The rule misses a test that fails in fewer than about 3% of runs, or about 5% when runs stop
    at their first failed test. Such a test is worth about 1 point of score at most: on
    SwiftProjectLint, 0.16. A control run catches one only if it fails there: 25 control runs
    give a test that fails in 3% of runs about an even chance.

#### Kills tested again alone

Once every mutant is tested, each kill only suspect tests failed for is tested again, one at a time
with no other mutant running and with no stop at its first failed test. A kill a test really makes
fails again. One a flaky test made mostly doesn't. On SwiftCloneDetector on 6 November 2026, all 7
kills the rule blamed on a good test failed again, in all 21 runs. With a test added that fails 5% of
the time, 7 of its 11 kills survived, and the test failed again in only 1.

- **The verdict.** The rerun replaces the first run in the results file and every report. A kill
  that no longer fails is a survivor, or not covered if its code didn't run, so the headline score and
  `--fail-under` can go down. One that fails again or crashes stays killed, and now names every test
  that failed. A rerun that times out or fails to build says nothing of the mutant, so the kill stands.
- **The test.** A test the log shows failing failed. One it doesn't show passed, if the run exited by
  itself with no crash and named what failed. A run a crash cut short says nothing of a test it doesn't
  name, and neither does a failure by another test of the same name.
  - It is *flaky*, however few files it reached, when it passed alone, or failed with the mutant's
    code not running, more than once for every 4 times it failed again.
  - It is *cleared*, and no longer suspect, when it failed again at least 3 times and never didn't.
    A test that fails 30% of the time whatever the mutant does that only 2.7% of the time.
  - Otherwise the rule decides. Nothing clears a test that failed in a control run.
- **How many.** At most `suspectKillReruns`, 100 by default, in a whole run, however many sessions it
  takes. Each suspect test gets 3 first, from other kills that name it if it has too few of its own,
  so that it can be judged and no test uses up the limit. The rest of the limit goes to the kills only
  suspect tests failed for, spread evenly in job order. Past it, a kill counts on the first run's word,
  and the report says how many did. `suspectKillReruns: 0`, or `--suspect-kill-reruns 0`, tests
  none.
- **The cost.** Each rerun takes as long as a survivor's run, one at a time, plus one run at the start
  with no mutant on: if the tests don't pass alone, no kill is tested again, and the run says so. So
  the most it adds is `suspectKillReruns` runs of your whole test suite. On SwiftProjectLint's 6.9 s for
  a survivor, that is about 12 minutes on a run of about 8 hours. It can be much more of a small run:
  SwiftEffectInference's 100 reruns at 11 s took 19 minutes on an 18-minute run, with
  `suspectTestMinimumFiles` lowered to 5 so that the rule flagged dozens of its good tests, all of which
  they cleared. With the default 10, no test there is suspect, and it adds nothing. On SwiftCloneDetector
  it added about a second. `--mutant` runs none.
- **Measuring reach.** A test's reach counts each mutant's first run, so a rerun's longer list or a flip
  can't change which tests are suspect.
- **Resuming.** A resumed run tests the kills an earlier session didn't, up to what is left of the
  limit, but only if it has a mutant left to test: with none, it has no baseline to start from, as
  property reruns don't either. So a run stopped during these reruns, with no other mutant left, keeps
  the kills it hasn't tested.
- **Reuse and shards.** `--reuse` tests no reused kill again, and doesn't count what a test did alone
  on code that may have changed, as it doesn't count a reused run's control runs. A flip stays. Each
  shard chooses by what it alone reaches, so a merged report's flips can differ from a whole run's;
  `--max-doubtful-kills` judges each merged kill by its own shard's suspect tests.
- **Limits.**
  - A rerun alone can't tell a mutant that makes a test fail only under load from a flaky test: both
    pass alone, so such a kill becomes a survivor.
  - Only a kill the rule picks is tested. A test that fails 5% of the time reached 9 to 13 of
    SwiftCloneDetector's 30 files, so the 10-file floor let one of 3 runs through, and its kills
    stood. Lowering `suspectTestMinimumFiles` catches more, at the cost above.

#### Control runs

Every so often, among the mutants, SwiftMutator runs the tests with no mutant on: a *control run*.
It runs on whichever worker is free, under the mutants' time limit and the same load as theirs, and
never stops at its first failed test. A passing baseline shows the tests pass alone. A control run
shows whether they still pass beside the other workers' runs. A test that fails in one is *flaky*:
it is suspect however few files it failed for mutants in, and a kill only suspect tests were
recorded failing for counts as one without them, as above.

- **How many.** One for each 100 mutants a session tests, by default, so none below 100. Control
  run k starts halfway through its stretch of 100, so none runs as the workers start or drain.
  `controlRunEvery: 50` runs one for each 50, and `controlRunEvery: 0` none, as do
  `--control-run-every 50` and `--control-run-every 0` for one run. `--mutant` runs none.
- **The cost.** A control run takes as long as a survivor's run. On SwiftProjectLint on 31
  October, a survivor took 6.9 s and a mutant 2.4 s on average, so one for each 100 mutants adds
  about 3%.
- **What it says.** A control run that doesn't pass is said as it ends, with its first failed test:

  ```
  ⚠️ Control run 2 of 24, with no mutant on, failed: testAnalyzeProjectPerformance() at ProjectLinterTests.swift:98:9. A test that fails with no mutant on is flaky, and the reports count a kill only such tests failed for as suspect. Its log is control run 2.log.
  ```

  The Killing Tests section says how many control runs didn't pass and names the flaky tests, and
  the Suspect column says `flaky` for one. The warning names them apart from the tests the 15% rule
  found: `1 test may fail whatever the mutant: it failed in a control run, with no mutant on
  (testAnalyzeProjectPerformance() in 3 of 24).`
- **The record.** Each control run is a `control` line in the results file, with the tests it
  failed (see [the results file](results-file.md#control)), and its log is kept as
  `control run <k>.log`. A resumed run's report counts every session's, and a merge of shards'
  every shard's. A run that `--reuse` starts doesn't count the reused run's.
- **Lookalike lines.** The tests the passing baseline's lines showed failing aren't flaky, as they
  aren't a mutant's killing tests.

### Example tests and property tests

With `propertyTests` set, or `--property-tests` given, the plain text, HTML and JSON reports split
the kills between example tests and property tests, in an Examples and Properties section
([#105](https://github.com/Joseph-Cursio/SwiftMutator/issues/105)). A property's value is the
mutants only it kills: two scores, one for each kind, would overlap and hide them.

```yaml
propertyTests:
  - "*Properties*"
  - SortSpec.swift
```

- **Which tests are properties.** A glob matches a test when it matches the whole of its name, as
  the Killed By column gives it, or the whole of the file its issue was recorded in. `*` stands for
  any characters, and `?` for one; anything else matches itself, case included. So `*Properties*`
  matches Swift Testing's `ordered()` recorded in `SortProperties.swift`, and XCTest's
  `-[AppTests.ParseProperties testRoundTrip]`, whose lines name no file. Every other test is an
  example.
- **What it says.** The kills only examples made, only properties made, and both made, each as a
  share of the mutants the headline score is of, every one but a build error, so the parts add up
  to the killed count. A kill that names no test, as a crash's may not, counts as neither. Then the
  10 properties that failed for the most killed mutants, and how many of them each was the only
  test recorded failing for. With made-up counts:

  ```
  Of the 1103 mutants scored, examples alone were recorded killing 812 (73%), properties alone 61 (5%), and both 151 (13%).
  ```
- **Fail-fast hides kills.** A run stopped at its first failed test, the default, records that
  test alone. An example that fails first hides a property that would also have failed, so "only
  by examples" may be "by both". The section says how many kills that may be: the count by both is
  then a lower bound, and the counts by one kind alone may be high. `stopAtFirstFailure: false`
  records every failed test, up to 20, at the cost of a longer run, and so does
  `propertyTestFilter`, at the cost of one more run for each kill of examples alone.
- **Testing a kill again with the properties alone.** With `propertyTestFilter`, once every
  mutant is tested, each kill whose recorded tests include no property test is tested again with
  only the tests the filter selects, on as many workers. Its entries are what your test command
  takes: `swift test` gets `--filter <entry>` for each, which matches test identifiers such as
  `SortingTests.SortProperties/ordered()`, and xcodebuild gets `-only-testing:<entry>`, such as
  `SortingTests/SortProperties`. So the property tests must be selectable by name, for example in
  suites of their own. A property that fails makes the kill one by both; every property passing
  makes it one by examples alone, whatever the first run stopped at. A crash that names no test
  isn't tested again.

  ```yaml
  propertyTests: ["*Properties*"]
  propertyTestFilter: [SortProperties]
  ```

  ```
  🧪 Running the property tests again for 4 kills only examples were recorded making, one at a time.
  🧪 Ran the property tests again for 4 kills: a property test failed too for 3, and every one passed for 1.
  ```

  First the filtered tests run once with no mutant on. If they ran no test, as a filter that matches
  none doesn't, or didn't pass, no kill is tested again, and the run says why. A `propertyRerun`
  line in the results file records each run (see
  [the results file](results-file.md#propertyrerun)). `--property-test-filter`, repeatable,
  takes its place for one run. `propertyTestFilter` needs `propertyTests`, and a SwiftPM or
  xcodebuild project; `--mutant` runs none. On a small sorting package whose three properties wait
  0.4 s before their checks, fail-fast stopped three kills at an example, and the reruns found a
  property failing for each, which matched a run that stopped at none.
- **Testing a kill again with the examples alone.** Under SwiftPM, `propertyTestFilter` also
  settles the other direction: each kill only property tests were recorded making, whose run
  stopped at its first failed test, or named more tests than its list holds, is
  tested again with every test but those the filter selects, as `swift test --skip <entry>` for
  each entry. A test the `propertyTests` globs don't match that fails makes the kill one by both;
  every test passing keeps it one by properties alone, and settles it. The tests left may hold
  property tests the filter doesn't select, whose failure settles nothing. This is the count most
  quoted for property tests, the mutants only they kill, which fail-fast would otherwise flatter.

  ```
  🧪 Running every test but the property tests again for 2 kills only properties were recorded making, one at a time.
  🧪 Ran every test but the property tests again for 2 kills: an example failed too for 1, and every test passed for 1.
  ```

  First every test but the property tests runs once with no mutant on, which costs close to a
  whole test run; if it ran no test or didn't pass, no kill is tested again, and the run says
  why. Each rerun that no example kills runs every example test. An `exampleRerun` line in the
  results file records each run (see [the results file](results-file.md#examplererun)).
  These reruns don't run for xcodebuild, so there a kill only properties were recorded making
  stays one by properties alone, though a run on a simulator, or on a Mac whose tests no app
  hosts, stops at its first failed test by default; `stopAtFirstFailure: false` records every
  failed test, up to 20.
- **It changes no result.** It only reads what the runs recorded, so a resume lets it change, and
  `swift-mutator report --property-tests '<glob>'` splits an earlier run's kills, in place of the
  globs its header records. The JSON report's `propertyKillSummary` holds the section (see
  [the example](test_report_json_example.md#propertykillsummary)).

### Testing survivors again with the property tests

A survivor of a property test may only have missed the input that tells it apart: each run of a
property tries a sample of inputs, 100 by default in swift-property-based, from a fresh seed.
`propertySurvivorReruns: k` tests each survivor whose code ran again with only the property tests,
up to k times, stopping at the first run that doesn't pass, so you can tell a weak generator from a
weak law.
It changes no result: a survivor a property told apart stays a survivor in the score,
`--fail-under` and `--baseline`. It needs `propertyTestFilter`; `--mutant` runs none.
`--property-survivor-reruns k` and `--property-survivor-rerun-limit n` take the place of
`propertySurvivorReruns` and `propertySurvivorRerunLimit` for one run.

```yaml
propertyTests: ["*Properties*"]
propertyTestFilter: [SortProperties]
propertySurvivorReruns: 10
```

- **What it says.** "A property failed on run 3 of 10" means the law holds the change and the
  generator rarely reaches an input that shows it: try edge cases in the generator. "Every run
  passed" means no property reaches the change, or the mutant is equivalent: a stronger law, an
  example test, or triage. Neither proves equivalence.

  ```
  🧪 Running the property tests again for 12 survivors, up to 10 times each, 4 at a time.
  🧪 Ran the property tests again for 12 survivors: a property test failed on a later run for 3, and every one of 10 runs passed for 9. They stay survivors in the score.
  ```

  The plain and HTML reports' Survivors and Properties section says the same, and lists each
  survivor a property told apart, with the run it failed on and the property that failed. The
  JSON report's `propertySurvivorReruns` holds the counts (see
  [the example](test_report_json_example.md#propertysurvivorreruns)).
- **How it runs.** Once every mutant is tested, and after the kills' property reruns, in rounds on
  as many workers as the mutants had: each round tests again the survivors every run so far
  passed. The property tests' run with no mutant on, which the kills' reruns make too, comes
  first; if it ran no test or didn't pass, no survivor is tested again, and the run says why. A
  run that times out or doesn't build ends a survivor's runs too, and settles nothing. A survivor
  whose code didn't run isn't tested, nor one a resumed session already tested. A survivor whose
  run couldn't show whether its code ran is tested.
- **What it costs.** Up to k runs of the property tests for each survivor. At most
  `propertySurvivorRerunLimit` survivors, 100 by default, are tested in a whole run, however many
  sessions it takes, spread evenly over the files; the run says how many it left out, also when
  the limit leaves none to test.
- **In the results file.** A `propertySurvivorRerun` line follows each survivor's own line once
  its runs end, with the run that ended them and how many it was to be given (see
  [the results file](results-file.md#propertysurvivorrerun)). A resume keeps them, and a
  merge of shards carries them; a resume or a merge lets either key change. These runs come last,
  after every mutant, so a run stopped during them leaves some survivors without a line, and a
  resume with nothing left to test runs no reruns: start the run again without `--resume` to test
  them.
