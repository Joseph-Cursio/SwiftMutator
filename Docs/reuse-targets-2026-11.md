# Measured: `run --reuse` narrowed by the package's targets

On 29–30 November 2026, for [#285](https://github.com/Joseph-Cursio/SwiftMutator/issues/285), the slow acceptance tier's SwiftProjectLint (1,128 mutants) was reused after three edits, by main and by the branch that narrows `--reuse` by the package's targets. Each scenario ran once, so read the times as indicative.

- **After one test file changed, the branch took 77.8 min against main's 98.2 min, 21% less.** It kept 891 results where main kept 633, and tested 237 mutants where main tested 495. The parallel testing took 30.0 min against 54.4 min; the rest of both runs was the same 21 timeouts tested again one at a time, about 40 min, which narrowing can't skip.
- **After a CLI source file changed, the branch kept 365 results and took 79.2 min, where main keeps none.** Main tests all 1,128 again; full runs of this tree took 101–102 min on 17–18 November.
- **After an engine source file changed, both kept nothing**, as every test target reaches the engine. Describing the package cost the branch no measurable time: each run wrote its header 86–94 s after starting.
- **Every result the branch kept but main tested again had the same verdict, apart from one timeout flip.** The flip is `RuleDocView.swift:59:27`, which this pin's runs have killed 5 times and timed out 3 times; the slow tier counts such flips against `MAX_TIMEOUT_FLIPS` rather than failing them.

## Setup

| | |
|---|---|
| Machine | Apple M5 Pro, 64 GB, macOS 27.3, Xcode with Swift 6.4.2. |
| SwiftMutator | Release builds, copied out of `.build` before the runs: main at `c28276f9` and the branch at `343af5d7`, which is that main merged into #285's branch. Neither binary made the base run, so every reuse needed `--force-reuse`, which marks every kept result "despite changes". |
| Project | The slow tier's clone of SwiftProjectLint at `b674e29a`, with its full-run configuration: 4 workers, the tier's operators, skipped tests and excludes, `--skip-coverage`. |
| Base | The tier's full run of 17 November 2026, 7:55 PM, made by main at `7fa520f5`. |
| Edits | The tier's test change: `Tests/CoreTests/Testability/DependencyConformancesTests.swift` with its suites disabled. A comment at the end of `Sources/CLI/CLITargetType.swift`, which has no mutants. The tier's source change: a comment at the end of the engine's `ProjectAnalyzerProtocol.swift`. The clone was restored after each. |
| Runs | One after another, each once the 1-minute load average was under 4: the branch then main for each edit. Main's CLI run and both engine runs were stopped once their results file had its header, which holds the plan. Processes outside the clone used 106–216% of a core on average during the full runs; the branch's test-change run had the most, so if anything its time is overstated. |

## Results

| Run | Whole run | Setup | Parallel testing | Timeouts again and report | Kept | Tested |
|---|---|---|---|---|---|---|
| Test change, branch | 77.8 min | 1.6 min | 30.0 min | 46.2 min | 891 | 237 |
| Test change, main | 98.2 min | 1.4 min | 54.4 min | 42.3 min | 633 | 495 |
| CLI change, branch | 79.2 min | 1.4 min | 37.5 min | 40.3 min | 365 | 763 |
| CLI change, main | stopped | | | | 0 | 1,128 |
| Engine change, branch | stopped | | | | 0 | 1,128 |
| Engine change, main | stopped | | | | 0 | 1,128 |

Each timeout gets the limit set by that run's baseline, 110–122 s, so the timeouts' share differs a little between runs. Main tested 22 timeouts again where the branch tested 21: its retest timed out `RuleDocView.swift:59:27`, which the base run killed.

**What the targets left out.** SwiftProjectLint's App and CLI are executables that depend on Core, which depends on the engine packages. Only AppTests depends on App, and only CLITests on CLI.

- **The test change** is in CoreTests, which reaches Core and the packages but neither executable. The branch kept 237 of App's results and 21 of CLI's that main tested again: 142 survivors, 105 not covered and 11 kills. The other 216 it tested again are in the packages and Core, where both tested the same mutants.
- **The CLI change** is reached only by CLITests, which reaches every target but App, so the branch kept all 368 of App's results but its 3 timeouts, which a reuse always tests again.

**How the kept results were checked.** `compare.py` in the measurement's folder compared each run with an expected verdict per mutant.

- The branch's test-change run against the tier's full run of the same edited tree (18 November, 3:11 AM): of 891 kept, 2 differ. One is `CrossFileAnalysisEngine.swift:58:35`, whose kill depends on a dictionary's order and which the tier's allowlist names; main kept it too. The other is the `RuleDocView.swift:59:27` timeout flip.
- The 258 results the branch kept and main tested again, against main's verdicts from the same night: 257 match, and the one that doesn't is the same flip.
- The branch's CLI-change run against the tier's reference for `b674e29a`: of 365 kept, only the same flip differs.

<details><summary>Where the runs are</summary>

The measurement's folder is `~/Library/Caches/SwiftMutatorSlowTier/285-reuse-measure`, with `measure.sh` (the driver), `compare.py`, `runs.tsv` (start, end, wait and load per run), `driver.log`, and each run's console and per-minute load in `logs/`. The results files are under `SwiftProjectLint_muter_logs/`: 29 November 9:38 PM (test change, branch), 11:51 PM (test change, main), 30 November 1:30 AM (CLI change, branch), 2:51 AM, 2:56 AM and 3:03 AM (the stopped runs).

</details>
