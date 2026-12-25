# Running in CI

SwiftMutator has no release yet ([#121](https://github.com/Joseph-Cursio/SwiftMutator/issues/121)),
so a CI job builds it from source, at a commit it pins. The workflow below does that once and keeps
the binary in the cache. On a pull request it mutates only the Swift files the pull request
changed, and fails on survivors it adds. On the main branch it mutates the whole project, checks
the score, and writes a new baseline file for pull requests to compare with. Either way it saves
its reports and results before it fails the job.

## The workflow

Save it as `.github/workflows/mutation-testing.yml`, with your project's `muter.conf.yml`
committed. It assumes the package is at the repository's root.

```yaml
name: Mutation testing

on:
  pull_request:
    branches: [main]
  push:
    branches: [main]
    paths-ignore: [muter.baseline.yml]
  workflow_dispatch:

permissions:
  contents: read

concurrency:
  # A newer push to a pull request cancels its older run. Runs on main each get a group of their own.
  group: ${{ github.workflow }}-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
  cancel-in-progress: true

defaults:
  run:
    shell: bash # bash --noprofile --norc -eo pipefail

env:
  # A commit of SwiftMutator's main branch. Change it to upgrade.
  SWIFTMUTATOR_REF: ce724fe448987f076918fa1ba70182b22c61a99d

jobs:
  mutation-testing:
    runs-on: macos-26
    timeout-minutes: 120
    permissions:
      contents: read
      security-events: write # for upload-sarif
      actions: read # for upload-sarif, in a private repository with Code Security
    steps:
      - name: Check out
        uses: actions/checkout@v7
        with:
          persist-credentials: false
          fetch-depth: 0 # --since needs the base branch's history

      - name: Set up
        run: |
          echo "$RUNNER_TEMP/swiftmutator-bin" >> "$GITHUB_PATH"
          # SwiftMutator keeps its logs beside the project: here, beside the checkout.
          echo "MUTER_LOGS=$(dirname "$PWD")/$(basename "$PWD")_muter_logs" >> "$GITHUB_ENV"
          echo "OUT=$RUNNER_TEMP/mutation" >> "$GITHUB_ENV"

      - name: Restore SwiftMutator
        id: swiftmutator
        uses: actions/cache/restore@v6
        with:
          path: ${{ runner.temp }}/swiftmutator-bin
          key: swiftmutator-${{ runner.os }}-${{ runner.arch }}-${{ env.SWIFTMUTATOR_REF }}

      - name: Build SwiftMutator
        if: steps.swiftmutator.outputs.cache-hit != 'true'
        timeout-minutes: 20
        run: |
          src="$RUNNER_TEMP/swiftmutator-src"
          git init -q "$src"
          git -C "$src" fetch -q --depth 1 https://github.com/Joseph-Cursio/SwiftMutator.git "$SWIFTMUTATOR_REF"
          git -C "$src" checkout -q FETCH_HEAD
          swift build --package-path "$src" -c release --product swift-mutator
          mkdir -p "$RUNNER_TEMP/swiftmutator-bin"
          cp "$src/.build/release/swift-mutator" "$RUNNER_TEMP/swiftmutator-bin/"

      - name: Save SwiftMutator
        if: github.event_name != 'pull_request' && steps.swiftmutator.outputs.cache-hit != 'true'
        uses: actions/cache/save@v6
        with:
          path: ${{ runner.temp }}/swiftmutator-bin
          key: ${{ steps.swiftmutator.outputs.cache-primary-key }}

      - name: Run mutation testing
        id: mutate
        timeout-minutes: 90
        run: |
          args=(--skip-update-check
            -f html -o "$OUT/report.html"
            --report "markdown:$OUT/summary.md"
            --report "sarif:$OUT/mutants.sarif"
            --max-doubtful-kills 0)
          # A missing baseline file is refused, so the first runs go without one,
          # and a run started by hand only writes a new one.
          compare=false
          if [ -f muter.baseline.yml ] && [ "$GITHUB_EVENT_NAME" != workflow_dispatch ]; then
            compare=true
          fi
          if $compare; then
            args+=(--baseline muter.baseline.yml)
          fi
          if [ "$GITHUB_EVENT_NAME" = pull_request ]; then
            args+=(--since "origin/$GITHUB_BASE_REF")
          else
            args+=(--fail-under 80 --write-baseline muter.baseline.yml)
            if $compare; then
              args+=(--max-score-drop 2)
            fi
          fi
          swift-mutator run "${args[@]}" && status=0 || status=$?
          echo "status=$status" >> "$GITHUB_OUTPUT"

      - name: Collect results
        id: collect
        if: always()
        run: |
          mkdir -p "$OUT/logs"
          # A log folder is named for when its run started, as "Nov 8, 2026 at 1:43 PM", and
          # upload-artifact refuses a path with a colon, so each is copied under a name without one.
          shopt -s nullglob
          for dir in "$MUTER_LOGS"/*/; do
            name=$(basename "$dir")
            cp -R "$dir" "$OUT/logs/${name//[^A-Za-z0-9._-]/_}"
          done
          if [ -f "$OUT/mutants.sarif" ]; then
            echo "sarif=true" >> "$GITHUB_OUTPUT"
          fi
          if [ -f "$OUT/summary.md" ]; then
            cat "$OUT/summary.md" >> "$GITHUB_STEP_SUMMARY"
          elif [ -f "$OUT/summary.partial.md" ]; then
            echo "The run stopped before it finished. What it tested:" >> "$GITHUB_STEP_SUMMARY"
            cat "$OUT/summary.partial.md" >> "$GITHUB_STEP_SUMMARY"
          else
            echo "SwiftMutator wrote no report. Its step's log says why." >> "$GITHUB_STEP_SUMMARY"
          fi
          if [ -n "$(git status --porcelain -- muter.baseline.yml)" ]; then
            cp muter.baseline.yml "$OUT/"
            echo "muter.baseline.yml changed. The artifact holds the new one, to commit." >> "$GITHUB_STEP_SUMMARY"
          fi

      - name: Upload alerts to code scanning
        if: always() && steps.collect.outputs.sarif == 'true' && github.ref == 'refs/heads/main'
        uses: github/codeql-action/upload-sarif@v4
        with:
          sarif_file: ${{ runner.temp }}/mutation/mutants.sarif
          category: mutation-testing

      - name: Upload reports and results
        if: always()
        uses: actions/upload-artifact@v7
        with:
          name: mutation-testing-attempt-${{ github.run_attempt }}
          path: ${{ runner.temp }}/mutation/
          if-no-files-found: ignore
          retention-days: 14

      - name: Fail on SwiftMutator's exit status
        if: always()
        env:
          STATUS: ${{ steps.mutate.outputs.status }}
        run: |
          case "$STATUS" in
            0) exit 0 ;;
            "") echo "::error::SwiftMutator didn't run to the end: an earlier step failed, or its step timed out or was cancelled."
                exit 1 ;;
            2) echo "::error::A check failed: the score, new survivors, the score drop or doubtful kills. The job summary says which." ;;
            3) echo "::error::The tests failed with no mutant on, or ran past buildTimeout. Nothing was tested." ;;
            4) echo "::error::An error stopped mutation testing partway. The results so far are in the artifact." ;;
            8) echo "::error::SwiftMutator refused muter.baseline.yml. Its step's log lists why." ;;
            *) echo "::error::SwiftMutator exited with $STATUS. See Exit status in its Docs/ci-checks.md." ;;
          esac
          exit "$STATUS"
```

## What the workflow does

- **Building SwiftMutator.** It fetches the one commit `SWIFTMUTATOR_REF` names and builds the
  release product, as [Install](../README.md#install) does. On `main` and on a run started by hand it saves the
  binary in the cache right after the build, under a key holding that commit, whatever the run's
  result, so that pull requests and later runs restore it and skip the build. A pull request doesn't
  save it, as its cache would be visible to that pull request alone. The source and the binary are
  in the runner's temporary folder, never in the checkout: a whole run copies the project, and
  `--since` counts new files git doesn't ignore as changed. Pin a full commit SHA; this repository
  has no tags of its own yet.
- **`--skip-update-check`.** Each run's first step asks GitHub's API for SwiftMutator's latest
  release, and says whether there is a newer one. A CI job has nothing to do with the answer, so the
  flag skips the request. When the request fails, the run goes on anyway.
- **Where SwiftMutator writes.** The copy it tests in, `<project>_mutated.noindex`, and its log
  folder, `<project>_muter_logs`, are beside the folder the command runs in, so on GitHub's runners
  they are beside the checkout, in the folder above `$GITHUB_WORKSPACE`, and nothing is written in
  the checkout but what you ask for, such as the baseline file. The run's results file and
  `summary.json` are in a folder of the log folder named for when the run started, such as
  `Nov 8, 2026 at 1:43 PM/results.jsonl`, and the run prints the path. No flag names that folder,
  but a GitHub-hosted job starts on a fresh machine, so the log folder holds only this run's.
  upload-artifact refuses a path with a colon, so the workflow copies each folder under a name
  without one, such as `Nov_8__2026_at_1_43_PM`. On a self-hosted runner the folders pile up across
  jobs: set `keepLogFolders` (see [Results file](results-and-logs.md#results-file)). A run in the runner's checkout
  started by other means, such as by hand on its machine, while a job is testing exits with 6.
- **The reports** go to `$RUNNER_TEMP/mutation`, out of the project: the HTML report with `-o`, and
  the Markdown and SARIF reports with `--report`. A folder on a report's path is made, and a
  relative path would be the project's (see
  [Several reports, and the Markdown report](reports.md#several-reports-and-the-markdown-report)). A run
  stopped partway writes `report.partial.html`, `summary.partial.md` and `mutants.partial.sarif`
  instead (see [Stopping a run](running.md#stopping-a-run)). A pull request that changed no Swift file to
  mutate writes no report or results file, and passes.
- **The job summary** gets the Markdown report, or the partial one with a line that says so. Its
  Checks section gives the verdicts of `--fail-under`, `--baseline`, `--max-score-drop` and
  `--max-doubtful-kills`.
- **Code scanning** gets the SARIF report of the whole run on `main` alone. GitHub closes, as
  fixed, each alert that the latest upload to a branch leaves out, so a pull request's report, of
  only the files it changed, would close every other survivor's alert (see
  [The Stryker and SARIF reports](reports.md#the-stryker-and-sarif-reports)). Its paths are relative to the
  root of the git work tree, as code scanning reads them, so a package in a folder of its
  repository has that folder in its paths. A pull request from a fork has no
  `security-events: write`, which is one more reason to upload on `main` only. In a private
  repository code scanning needs GitHub Code Security; without it upload-sarif fails the job, so
  remove the step and the two permissions it needs (`security-events: write`, `actions: read`).
- **The artifact** holds the reports, the copied log folders with `results.jsonl`, `summary.json`
  and the logs the run kept, and the new baseline file when it changed. `swift-mutator report`
  makes any report from that `results.jsonl` (see [Results file](results-and-logs.md#results-file)).
- **The exit status.** The run's step records SwiftMutator's status and passes, so that every
  step after it runs with the run's results, and the last step fails the job with that status
  (see [Exit status](ci-checks.md#exit-status)):

  | Status | The job | What to do |
  |---|---|---|
  | 0 | passes | Nothing: the checks passed, or the change had nothing to mutate |
  | 2 | fails | A check failed: the summary's Checks section says which |
  | 3 | fails | The tests failed with no mutant on, or ran past `buildTimeout`: nothing was tested |
  | 4 | fails | An error stopped the run partway, such as 5 build errors in a row: see its log |
  | 8 | fails | `muter.baseline.yml` was refused: its log lists why |
  | 130, 143 | fails | The run was stopped, as by a cancelled job |
  | 64, 255 | fails | A usage error, or another error, such as a configuration that doesn't parse |

  The workflow doesn't use `--resume`, `--reuse` or a test plan, so it never sees 5 or 7, and a
  fresh runner has no other run to hold the lock, which gives 6.
- **The checks on a pull request.** `--since origin/<base>` mutates the Swift files that changed
  since the merge base, after the excludes and the coverage filter (see
  [Mutating only what a branch changed](partial-runs.md#mutating-only-what-a-branch-changed)). `--baseline` fails
  it on a survivor it adds, and `--max-doubtful-kills 0` on a kill that only a suspect test made or
  whose code never ran, which points to a flaky test (see
  [Failing on doubtful kills](ci-checks.md#failing-on-doubtful-kills)). It leaves out `--max-score-drop`, which
  a `--since` run doesn't compare, and `--fail-under`, which would check the score of the changed
  files alone: a pull request that touches one file with weak tests would fail. A `failUnder` in
  `muter.conf.yml` still applies there.
- **The checks on `main`.** The whole run checks `--fail-under 80`, and, once there is a baseline
  file, the same `--baseline` and `--max-doubtful-kills 0` a pull request does over the whole
  project, and `--max-score-drop 2`, as a pull request can lower the score without adding a
  survivor (see [Failing on a score drop](ci-checks.md#failing-on-a-score-drop)). A pull request that changes
  only tests mutates nothing and passes, so a survivor its change makes shows up here. Choose the
  numbers for your project: flaky tests move a score a point or two between runs and turn a kill
  into a survivor now and then; add `--max-new-survivors <n>` here to allow for that. These fail
  after the merge, so they say when to look, not what to block.
- **The baseline file.** `--write-baseline muter.baseline.yml` replaces the file at the end of each
  whole run, checks or no checks, and the job summary says when it changed. The job doesn't push:
  commit the artifact's file, by hand or with a step of your own. Until the first one is committed,
  pull requests run without `--baseline`, as a missing file would be refused with 8. That is why
  the workflow gives the checks as flags: a `baseline` key in `muter.conf.yml` would apply to every
  run, the first ones and the one started by hand included, and no flag turns it off. A pull request
  that changes what the file's scope records, such as `exclude`, `operators` or `arguments` in
  `muter.conf.yml`, is refused with 8 too, until a whole run with the new configuration writes a
  new file: run the workflow on its branch by hand (`workflow_dispatch`), and commit the file from
  its artifact. A run started by hand compares with no baseline file and only writes a new one, so
  the old file doesn't refuse it; the same run on `main` replaces the file after an upgrade of
  `SWIFTMUTATOR_REF` that changes what the scope records, as one that adds an operator does. A
  push that changes only the baseline file doesn't start a run. Give pull requests and `main` the
  same flags that change the scope, such as `--skip-coverage`, `--operators` and `--exclude` (see
  [Failing on new survivors](ci-checks.md#failing-on-new-survivors)).
- **The configuration** is the committed `muter.conf.yml`. `init` writes the test command's full
  path in `executable`, such as `/usr/bin/swift`, which has to exist on the runner too; the
  baseline file doesn't compare it. To test with another Xcode than the runner's default, set
  `DEVELOPER_DIR`, as this repository's [ci.yml](../.github/workflows/ci.yml) does. An Xcode project
  that uses package plugins or macros needs `-skipPackagePluginValidation`, `-skipMacroValidation`
  or both in `arguments`, as no one on the runner can trust them (see
  [Plugins and macros](getting-started.md#plugins-and-macros)).
- **The log.** Standard output isn't a terminal, so the run prints a line as each mutant finishes,
  with the counts so far and the time left, in place of the progress bar (see
  [Progress](running.md#progress)). By default a SwiftPM project tests as many mutants at once as half the
  runner's processors, at most 4, and a run that tests several at once says how many.
  `--workers` sets another count (see [Workers and release mode](configuration.md#workers-and-release-mode)).
- **Sleep.** The run keeps a Mac from sleeping by itself (see
  [Keeping the Mac awake](running.md#keeping-the-mac-awake)), which a self-hosted Mac may need.

## Long runs in CI

The job allows 120 minutes and the run's step 90 of them, so the steps after it have time to
save what it tested. A GitHub-hosted job can run for at most 6 hours. A whole run takes as long as
its mutants do: measure it once with `workflow_dispatch` on `main`, and set the limits from that.
A pull request's `--since` run is much shorter; `--changed-lines` shortens it again (see
[Mutating only what a branch changed](partial-runs.md#mutating-only-what-a-branch-changed)). Every result is in
`results.jsonl` as soon as its mutant is tested, so a run stopped by the step's limit keeps what it
tested, and the artifact has it.

When a whole run is too long for one job:

- **Run it less often**, on a `schedule` instead of on every push to `main`. The baseline file is
  then as old as the last scheduled run.
- **Split it** with `--shard k/n`, one job per shard in a matrix, and merge the shards in a job
  after them (see [Splitting a run across machines](partial-runs.md#splitting-a-run-across-machines)). Each
  shard job runs `swift-mutator run --skip-update-check --shard ${{ matrix.shard }}/4` and uploads
  its `results.jsonl`, allowing for none, as a shard with no mutant writes none. The merging job
  checks out the project, downloads them all, and gives them to `swift-mutator report`, with the
  checks and reports the whole run had: `--fail-under`, `--baseline`, `--max-score-drop`,
  `--max-doubtful-kills`, `--write-baseline` and `--report`, each as a flag: `report` reads no
  configuration, and never the gate keys a results file recorded. The shard jobs check none of
  those flags. With `baseline` and its keys in `muter.conf.yml`, though, each shard gates its own
  part, as a `--baseline` run of one shard does: it exits with 8 as it starts if the file is
  missing or of another scope, and with 2 at its end on a new survivor among the mutants it tested
  or more doubtful kills than `maxDoubtfulKills` allows, and says its score isn't compared, which
  only a whole run's is. A refusal, 8, stops every shard alike before it tests anything, so there is
  nothing to merge. A shard that exits with 2 has its results, but by GitHub's defaults its failed
  job cancels the other shards still running, and the merging job, which `needs` them, is skipped.
  For the merging job to check the whole run, give the matrix `strategy: fail-fast: false`, have
  each shard record its status and upload its `results.jsonl` before failing, as the workflow above
  does with `if: always()`, and give the merging job `if: ${{ !cancelled() }}`. To keep the shards
  ungated, keep the gates out of `muter.conf.yml`, and give them to `report` alone as flags, as
  here.
  Every shard needs the same SwiftMutator build, which the cache gives them; build it in a job of
  its own before the matrix, so the shards don't each build it on a cache miss. An xcodebuild
  project's shards also need one destination, the one the baseline file was written with: pin it
  with the same `--destination` in every job.

## Muter's CI one-liner

Muter's README suggested passing the files the last commit changed to `--files-to-mutate`:

```sh
swift-mutator --files-to-mutate "$(git diff --name-only HEAD~1 HEAD -- '*.swift' | paste -sd, -)"
```

Use `--since origin/<base>` instead. The one-liner has these problems in CI:

- **It can mutate the whole project.** `actions/checkout` fetches one commit by default, so
  `HEAD~1` doesn't exist: git fails, the list is empty, and an empty `--files-to-mutate` is no
  list, so the run mutates every file. So does a commit that changed no Swift file. `--since`
  needs `fetch-depth: 0`, fails with 255 on a ref git doesn't know or a history with no merge
  base, and exits with 0 at once when no Swift file changed.
- **It sees only the last commit.** On a push of several commits it misses all but the last. A
  pull request's checkout is a merge commit whose parent is the base branch, so there it sees
  the whole change, but only with a deeper fetch. `--since` compares the working tree with the
  merge base, so every commit on the branch counts, and so do uncommitted and new files.
- **A change to tests alone fails.** When every file in the list is a test file, a manifest or
  excluded, `--files-to-mutate` stops with an error, 255, as it found no file to mutate. Its
  removed files are said to name no Swift file. `--since` leaves out removed files, says that the
  excludes left nothing, and exits with 0.
- **`--since` does more.** `--changed-lines` narrows it to the changed lines, its results file
  records the merge base, so a resume checks it, and the reports say which ref the code changed
  since.
