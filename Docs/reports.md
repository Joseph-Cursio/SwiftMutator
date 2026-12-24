# Reports

`-f` chooses the format of the report a run prints, or saves with `-o`, and `--report format:path`
saves more (see [Several reports, and the Markdown report](#several-reports-and-the-markdown-report)):

- `plain`, the default, for reading in a terminal or a log;
- `html`, the same as a page, with each mutant's change;
- `json`, every mutant and count, for scripts;
- `markdown`, a short report for a GitHub job summary;
- `stryker`, for Stryker's report viewer and dashboard, and `sarif`, for GitHub code scanning (see
  [The Stryker and SARIF reports](#the-stryker-and-sarif-reports));
- `xcode`, warnings Xcode lists in its Issue Navigator (see [The Xcode format](#the-xcode-format)).

The plain and HTML reports start with the mutants to act on: those that survived, and those that
timed out, which the score counts as survivors too, then any [no test reached](running.md#whether-a-mutants-code-ran),
in a section of their own. They are listed by path, line and column, each with the line it changes,
before and after:

```
Sources/Lint/Rules.swift:42:17 survived: RelationalOperatorReplacement (changed < to !=)
    -42:         while i < limit {
    +42:         while i != limit {
```

- **Paths in the project.** The tables of mutants and of files name each file by its path relative
  to the project, and a mutant by `path:line:column`, so two files called `Rules.swift` are told
  apart. A file outside the project keeps its absolute path. The Killing Tests table names a test's
  file as its log recorded it. The Xcode format keeps the absolute paths Xcode needs. The JSON
  report gives each file its `path` in the project, and each mutant its `path`, its `key`, which
  `--mutant` takes, and its `durationSeconds`; `mutationPoint.filePath` is still its path in the
  mutated copy.
- **Durations.** The plain and HTML reports' table of mutants has a Duration column: how long each
  mutant's run took, as its results line records it.
- **The changed line** comes from the original file, never the mutated copy, whose code holds
  every switch. It is shown only while the file is as it was tested: its SHA-256 must match the
  one the run recorded, so an edit made since, which could move the line, shows the change as the
  mutant's snapshot gives it instead. So does a change that spans lines, as a multi-line ternary
  does. A logical or comparison operator that starts a line is shown on that line, though its mutant
  is placed at the end of the line above. Where no hash can be checked, the line is shown only if
  the change starts exactly at the mutant's line and column, or is such an operator just below. That
  is the case for `swift-mutator report` of a test plan's run, whose session records the plan's
  rewritten copy, and for a file that is a symbolic link, which the run records by where it points.
  A merged report shows no line from a file that `--merge-ignoring` let differ between the shards.
  The HTML report shows the line in its Changes column for every mutant. The JSON report holds it as
  `sourceChange`: `line`, `before` and `after`, which a removed statement that leaves nothing on its
  line doesn't have.
- **Counts by outcome.** Every report but the Stryker and SARIF ones, which list mutants alone, counts
  the mutants by outcome as the progress lines do, with
  a crash counted as a kill: `By outcome: 98 killed, 15 survived, 4 timed out, 3 build errors, 2 not covered` in
  the plain and HTML reports, `Mutants by outcome:` in the Xcode format, and `mutantsByOutcome` in
  the JSON report, with every count, zeros included.
- **What coverage leaves out.** With coverage on, a mutant in code that coverage says no test ran is
  never made, so no report, count, `--verbose` list or results file has it, and the score leaves it
  out. A file no test ran shows as one `skipped (no coverage)` row, which counts no mutant and has no
  score: in the plain and HTML reports' lists of mutants, and, with 0 mutants, in the file tables of
  the plain, HTML and Markdown reports. They, and the JSON report, list such files after those with
  mutants. "Not covered" counts only the mutants that were made and tested, but whose block didn't
  run. `--skip-coverage` makes them all.
- **The score when a run ends.** A run that saves its report with `-o` doesn't print it, so it
  prints the score and the counts before saying where the report went:

  ```
  📊 Mutation score: 83% (98 killed, 15 survived, 4 timed out, 3 build errors)
  📝 Report generated: report.html
  ```

  `swift-mutator report -o` says the same on standard error, without the emoji, before
  `Report saved to`.
- **When there is no score.** When every mutant with a result was a build error, or no mutant has a
  result yet, nothing was measured. That isn't a score of 0, which says your tests ran and killed
  nothing. So the plain, HTML, Markdown and Xcode reports show "none" for the score, the JSON report
  leaves out `globalMutationScore`, and `summary.json` leaves out `mutationScore`. The line above says
  why:

  ```
  📊 Mutation score: none, as no mutant was scored (3 build errors)
  📊 Mutation score: none, as no mutant was tested
  ```
- **Where the results came from.** The plain and HTML reports end with a Run section, and the JSON
  report has `run`: the results file, or each shard's for a merged report, how many sessions made
  the results, then the SwiftMutator version and its executable's SHA-256, as no commit is built
  in, the toolchain, the workers and the time limit, as the last session that tested a mutant
  recorded them. A resumed or reusing session with nothing left to test doesn't count; when no
  session tested any, as for a `--reuse` of an unchanged project, it says `Workers: none`. For a
  merged report, the sessions are every shard's added up, and the rest is the first shard's. The
  JSON's `run` also has the configuration as loaded. A run whose results file couldn't be made, or
  written in full, has no Run section.

  ```
  Results file: /Users/me/code/SwiftProjectLint_muter_logs/Oct 4, 2026 at 1:16 PM/results.jsonl (2 sessions)
  SwiftMutator: 1.4.0, executable SHA-256 3f9a…
  Toolchain: Apple Swift version 6.2 (swiftlang-6.2.0.19.9 clang-1700.3.19.1)
  Workers: 4; time limit per mutant: 24 s, the default
  ```

## Several reports, and the Markdown report

`-f` picks the format of the report a run prints, or saves with `-o`. `--report format:path` also
saves a report in another format, as `markdown:summary.md`, `html:report.html` or `json:report.json`;
give it once for each. A run without `--report` saves those the `reports:` key lists, such as
`reports: [markdown:summary.md, html:report.html]`; `--report` takes their place. Either way `-f`'s
report is still the one printed when there is no `-o`, and the others are only saved, each said with
its own `📝 Report generated:` line, or a warning when it couldn't be saved, which changes no exit
status. A folder on the way to a report's path, `-o`'s too, is made if it isn't there, so
`--report sarif:out/mutants.sarif` needs no `mkdir out` first; one that can't be made, as where a file is,
leaves the report unsaved. A relative path in a flag is resolved against the current folder, the one
the command is given in, even with `--project-folder`, and one in `reports:` against the project's
folder. A leading `~` is your home folder, for `-o` too, which a shell doesn't expand after
`markdown:` or `--output=`. Two reports can't share a file, nor can a run's take the path of
another's partial report, and a path that is a folder is refused before the run starts: saving would
replace it. Two spellings of one file, such as `Report.md` and `report.md` on a volume that ignores
case, are found only once the first is saved, so the second isn't saved, and is said as not saved.
`xcode` isn't taken: its warnings are printed as each mutant finishes, which only `-f xcode` does.

`swift-mutator report` takes `--report` too, never the `reports:` its results file's header records,
which would replace the run's own files. Each report is checked as `-o`'s is, and said with its own
`Report saved to` on standard error; none goes to standard output.

`-f markdown` is short enough for a GitHub job summary: the score, the score without suspect tests,
the coverage and what part of the project was tested, the warnings the run ends with, the verdicts of
`--fail-under` and `--baseline`, when either was given, a table of the
counts by outcome, the scores by file, and the surviving mutants and those not covered, by file, up
to 100 of each, as the JSON report lists them all. With coverage gathered it ends with a line on what
coverage leaves out. In GitHub Actions:

```yaml
- run: swift-mutator --report markdown:"$GITHUB_STEP_SUMMARY" -o report.html -f html
```

Each step has a summary file of its own, so earlier steps' summaries are kept, but saving replaces
the step's file, and so whatever the same step wrote there before. To add to that, make the report of
the run's results file instead:

```yaml
- run: swift-mutator report -f markdown "path/to/results.jsonl" >> "$GITHUB_STEP_SUMMARY"
```

## The Stryker and SARIF reports

Both are JSON for other tools, with keys sorted, so a report of the same results and files is the
same each time. Both give each mutant's place with columns in UTF-16 code units, as those tools count
them, where SwiftMutator's other reports count bytes, as SwiftSyntax does: an `é` before a mutant is
one column here and two there. A mutant's place covers the code it changes, from its first character
to just past its last, over several lines where the code spans them. It is found in the file from
where the operator puts the mutant, which isn't always where the code starts: a removed statement,
a swapped ternary or a Bool replaced with `false` is put where it ends, but a later link of a
ternary chain at its `?`, and a logical or comparison operator that starts a line
[at the end of the line above](mutation_operators.md#where-a-changed-operator-is-placed). Where the
file no longer holds that code, as one changed since the run may not, the place is the mutant's whole
line.

`-f stryker` writes [mutation-testing-elements](https://github.com/stryker-mutator/mutation-testing-elements)
JSON, schema version 2, which Stryker's dashboard and report viewer read. Each file is listed by its
path in the project, a file outside it by its absolute path, with its source, so the viewer shows
each mutant in its code. Each mutant has its key as its `id`, the same from run to run, its operator,
what it puts in place of the code, its description, its place, its status, every test recorded
killing it, up to 20, and its duration in milliseconds. A kill and a crash are `Killed`, with
`statusReason` saying a crash was one; a survivor is `Survived`, a timeout `Timeout`, a build error
`CompileError`, with `statusReason` when it was left out with others and may compile, and a mutant no
test reached `NoCoverage`. A file no test ran is listed without mutants. The tests are under
`testFiles` by name, all under the file `""`, as a results file records no test's file. The source is
read when the report is made, so `swift-mutator report` of an old results file shows the code as it is
now, even if it has changed since the run, and its mutants may no longer line up with it.

**Stryker's score counts timeouts as detected**, as its `Timeout` status is, where SwiftMutator's
counts them as survivors. So when a mutant timed out, the score Stryker's viewer shows is higher than
the one SwiftMutator prints.

To look at the report, put it beside an HTML page that loads the viewer, and serve the folder, as by
`python3 -m http.server`, since a browser won't let a page opened as a file read the report:

```html
<!DOCTYPE html>
<html>
<body>
  <mutation-test-report-app src="mutants.json" title-postfix="SwiftMutator"></mutation-test-report-app>
  <script defer src="https://www.unpkg.com/mutation-testing-elements"></script>
</body>
</html>
```

`-f sarif` writes SARIF 2.1.0 for GitHub code scanning. Each mutant that survived or timed out is a
`warning`, and each no test reached a `note`, under a rule for its operator, with the message the
Xcode format gives and `(timed out)` after a timeout's. Kills and build errors aren't results. A path
is relative to `%SRCROOT%`, the root of the git work tree the project is in, as GitHub reads a
relative path from the repository's root, so a package in a folder of its repository has that folder
in its paths. Outside a work tree, `%SRCROOT%` is the project's folder. `swift-mutator report` finds
the work tree from the project's folder the run recorded, or, where that folder is gone, as for a
results file from another machine, from the current folder, so run it in the project's folder there. A
file outside the project has its absolute `file://` URI. A result's `region` is the code the mutant
changes, with that code as its `snippet`, and its `contextRegion` the lines that code is on, whole.

Each result's `partialFingerprints` has its fingerprint, a SHA-256 of its file's path, its operator,
the text of the line its code starts on, what it changes, how many lines above in the file read the
same, and where on its line, after the indent, its code starts. It leaves out the line's number, so an
edit above a survivor keeps its alert. The repeats are counted in the file, not among the mutants a
run tested, so a shard or a `--since` run gives a mutant the fingerprint a whole run does. Upload a
report of the whole run to the branch whose alerts it tracks, though: GitHub closes, as fixed, each
alert of the same `category` that its latest upload there leaves out, so a shard's report, or a
`--since` or stopped run's, would close the alerts of every mutant it didn't test. Merge the shards
first, with `swift-mutator report -f sarif` of every shard's results file, or give each upload a
`category` of its own. GitHub reads only `primaryLocationLineHash`, which `upload-sarif` would
otherwise fill with a hash of the line, alike for two mutants on one line, so the report puts the
fingerprint there, and as `swiftMutatorMutant/v1` for other tools. GitHub takes at most 25,000 results
from a run and shows the 5,000 most severe, so the report keeps the warnings first, then the notes,
and past 25,000 says how many it left out in `resultsLeftOut` under the run's `properties`, and in a
notification. In GitHub Actions:

```yaml
permissions:
  security-events: write
  # Only in a private repository: to check out the code, and for upload-sarif to read the run.
  contents: read
  actions: read

steps:
  # ...check out and build, as for any run...
  - run: swift-mutator --report sarif:mutants.sarif
  - uses: github/codeql-action/upload-sarif@v4
    if: always() && hashFiles('mutants.sarif') != ''
    with:
      sarif_file: mutants.sarif
      category: mutation-testing
```

`if: always()` uploads the alerts when `--fail-under` or `--baseline` fails the step too, and `hashFiles` skips the
upload when the run wrote no report: one whose build or baseline failed writes none, and one stopped
partway writes only `mutants.partial.sarif`, which would close the alerts of the mutants it didn't
test.

## The Xcode format

`-f xcode` prints a warning for each mutant that survived or that no test reached as soon as it is
tested, in the form Xcode reads from a build step's output, with the file's absolute path:

```
/Users/me/MyApp/Sources/Core.swift:10:22: warning: Your test suite did not kill this mutant: changed >= to ==
```

A timeout and a build error get no warning of their own. At the end it prints the score and the
counts by outcome, and a warning without a place when mutants didn't compile, when kills' code
never ran, or when suspect tests made kills. It can't be saved with `--report`.

Muter ran it from a Run Script build phase of an aggregate target, so that building the target
tested the project and listed the survivors in the Issue Navigator and beside their code:

```sh
swift-mutator --format xcode --skip-update-check
```

That setup hasn't been tested with SwiftMutator: Xcode's build settings reach the test command
through the script's environment, and its `PATH` may not hold the folder `swift-mutator` is in, so
give its full path. The build log isn't a terminal, so progress comes as lines (see
[Progress](running.md#progress)).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Images/muter-in-xcode-dark.png">
  <img alt="Survivors shown as warnings beside their code in Xcode" src="Images/muter-in-xcode-light.png">
</picture>

## Triaging survivors

A survivor is a missing test, or a mutant no test could kill, or code you don't mean to test, and
only a person can say which. `swift-mutator triage` records what you decided, in
`muter.triage.yml` beside `muter.conf.yml`, and the reports show it from then on
([#105](https://github.com/Joseph-Cursio/SwiftMutator/issues/105)). Commit the file, so the labels
carry across runs and to the people you work with.

```
swift-mutator triage 'Sources/Lint/Rules.swift:42:17 RelationalBoundary' --results '/…/results.jsonl' --label equivalent --note 'count never equals limit here'
swift-mutator triage 'Sources/Lint/Rules.swift:42:17 RelationalBoundary' --remove
```

- **The labels.** `missing-test`, `equivalent`, `out-of-scope` and `tool-limitation`.
- **Which mutants take one.** Those that survived, timed out or no test reached in the run `--results` names, its
  results file or a log folder. The mutant is named as `--mutant` names one, and a name that fits
  several lists them, quoted, ready to paste, and says which take no label. Labelling a mutant again
  replaces its label, and keeps every other, saving those that followed their code at their new
  places.
- **It changes no score.** Not the headline score, not `--fail-under`, not `summary.json`. A label
  is someone's word, which a CI job's threshold shouldn't rest on, and `equivalent` is often wrong.
- **What the reports show.** The plain text, HTML and JSON reports mark each labelled survivor, and
  add a Triage section. The Xcode format and `summary.json` don't.

  ```
  Sources/Lint/Rules.swift:42:17 survived: RelationalBoundary (changed < to <=)
      -42:     if count < limit {
      +42:     if count <= limit {
      Triaged: equivalent: count never equals limit here
  ```

  ```
  Of the 15 mutants that survived or timed out, 9 are triaged in muter.triage.yml, and 6 aren't.
  By label: 4 missing test, 3 equivalent, 1 out of scope, 1 tool limitation.
  ```
- **When code moves.** A mutant's key holds its line and column, which any edit above it changes, so
  an entry also holds what its mutant changes and the line it's on. A label applies at its key while
  those still match. Otherwise it follows its code to the one mutant in its file with the same
  operator, change and line, whatever the line's indent, and keeps following it with no need to save
  it again. It labels nothing rather than guess: with no such mutant, or two, or another label on that
  one or after it, or a change to the line itself, the report lists it as matching no mutant, and you
  decide again.
- **An operator that starts a line.** For a logical or comparison operator that starts a line, the
  entry's `line` isn't the one the report shows. It is the nearest line above with the same
  operator, or is left out when none is within a few lines, or that line holds it more than once. So
  a label follows that line, or stays at its place without one. Entries have always been saved so,
  and changing it would move labels you already have to other mutants.
- **What that can't tell apart.** Two identical lines in a file. A label can follow to the other
  one, if its own was removed and only that one is left. And a label at its key can't be told from
  an identical line that an edit shifted onto that key, so identical lines an equal distance apart
  can each take the next one's label. The note is there to catch this.
- **What the report asks you to look at.** Labels that followed their code, labels on mutants that
  no longer survive, as a test now kills them, labels on mutants that weren't tested, as they were build errors, and labels that match no mutant, up to 10 of each. The
  JSON report lists them all.
- **Results of part of a project.** Results that leave out some of a file's mutants say nothing about
  those, so no label follows its code in them, and a label whose mutant isn't in them matches nothing.
  That goes for `--mutant`, `--shard`, a `--sample` that left mutants out, `--since --changed-lines`
  and a run that stopped.
  A plain `--since` tests whole files, so its labels in those files follow as usual.
- **Removing a label.** `--remove` with `--results` removes the label on the mutant at the place those
  results show, or a label matching no mutant in them. Without `--results` it takes the key the file
  holds, which is older than what a report shows if the code moved: the report gives that key for a
  label that followed its code. An absolute path is then taken from the folder of a
  `muter.triage.yml`, unless only the current folder has a `muter.conf.yml`. For a file with another
  name it is taken from the current folder, so run it in the project's own folder, not in one inside
  it. Either way it says what it removed.
- **Where the file is looked for.** A run reads `muter.triage.yml` in the folder it runs in.
  `swift-mutator report` reads the one in the run's project, then the current folder's, or the file
  `--triage <path>` names. `swift-mutator triage` writes to the run's project, or the current folder
  if that's gone, or `--file <path>`, and `--remove` without `--results` to the current folder or
  `--file`. A file that is a symbolic link stays one.
- **A broken file** refuses a run as it starts, so a typo doesn't wait for the end of a long one, and
  refuses `report` and `triage`, which leaves the file as it was. That's YAML that won't parse, a key
  it doesn't know, as a misspelling would be, a label it doesn't know, two labels for one key, text
  that isn't UTF-8, and a file it can't open. If it breaks during a run, the report is made without
  labels and says so.
- **It's only read for reports.** The default file isn't one of the project's files as a resume or a
  `--reuse` sees them, so labelling a mutant refuses no `--resume` and tests nothing again. Keep a
  file you name with `--triage` outside the project, or it counts as a changed file.
- **The file** is YAML you can edit, though `triage` writes it in order and doesn't keep comments;
  keep your reasons in `note`. An entry needs only `mutant`, a whole key as the reports give it, and
  `label`. Without `before`, `after` and `line`, it applies at its key alone, whatever is there now,
  and can't follow its code; a change that spans lines has no `line`, and neither has a mutant whose
  file changed since the run you labelled it from, so those stay at their place too.

  ```yaml
  mutants:
  - mutant: Sources/Lint/Rules.swift:42:17 RelationalBoundary
    label: equivalent
    note: count never equals limit here
    before: <
    after: <=
    line: if count < limit {
  ```

## summary.json

Once its baseline has passed, a run writes `summary.json` beside its results file when it finishes
or stops, replacing an earlier session's, so a script can read the outcome without parsing a
report. It is written without `-o` too. A resumed run's file stays in the first session's log
folder, and so does its summary. So a resume whose `-o`, `--report` or `--write-baseline` names that
`summary.json` is refused, as the summary would replace it. A run whose results file couldn't be made, or written in full,
writes it in its own log folder, without `run`. One killed, or stopped at once by a second Ctrl-C,
may not get to write it. A run whose baseline fails, or that is stopped before its baseline has
passed, writes none, so a resumed run leaves the earlier session's summary as it was: its exit
status and its log say why it stopped.

```json
{
  "durationSeconds" : 1712.4,
  "ended" : "finished",
  "formatVersion" : 2,
  "mutants" : 1103,
  "mutantsByOutcome" : { "buildErrors" : 0, "killed" : 1024, "notCovered" : 0, "survived" : 75, "timedOut" : 4 },
  "mutationScore" : 92,
  "report" : "report.html",
  "reports" : [ "summary.md" ],
  "run" : { "resultsFiles" : [ "…/results.jsonl" ], "sessions" : 1, "workers" : 4, … }
}
```

| Key | Meaning |
|---|---|
| `ended` | `finished`, `interrupted` or `aborted`, as the results file's end line says. Left out when the last session has no end line, for `report` of a run still going or killed. For merged shards, see [`report --summary`](results-file.md). |
| `endDetail` | Why it stopped early: the signal's name or the abort's code. Left out otherwise. |
| `mutationScore` | The headline score. Left out when no mutant was scored: none was tested, or every one was a build error. |
| `mutationScoreWithoutSuspectTests` and `scoreWithoutSuspectsIsALowerBound` | When there are suspect tests: the score without them, and whether it is a lower bound. |
| `mutants` | How many mutants have a result |
| `mutantsByOutcome` | As the JSON report's |
| `durationSeconds` | How long mutation testing took, over every session, less any time the Mac slept or SwiftMutator was suspended. A session with no end line, as one that was killed, counts from its start to its last mutant's finish, sleep included. |
| `codeCoverage` | The project's coverage, percent. Left out when it wasn't gathered. |
| `codeCoverageNotGathered` | Why there is no `codeCoverage`: `skipped`, by `--skip-coverage` or a run of one mutant, or `failed`, when SwiftMutator couldn't gather it. Left out when there is coverage. |
| `mutant` | For a run of one mutant (`--mutant`), its key. |
| `shards` | When it covers only some shards of a `--shard` split, so its score isn't the whole run's: `indices`, `count` and `mutantsInAllShards`, as the JSON report's. |
| `report` | The report `-o` saved, or a stopped run's partial report beside it. Left out when none was saved. |
| `reports` | The other reports saved, in order: those `--report` or `reports:` asked for, or a stopped run's partial reports beside them. Left out when none was saved. |
| `run` | As the JSON report's. Left out when the results file couldn't be made, or written in full. |
| `newSurvivors` | With `--baseline` or `baseline`, the verdict on the survivors against its file: `baseline`, the file's path, made absolute, a key's against the project's folder; `maxNewSurvivors`; `passed`; `new`, how many are new, and `newMutants`, each by its key; `newNotCovered`, how many of them no test ran the code of; `stillSurvive`, `fixed` and `notTested`, of the file's entries; and `matchedWithoutLine`. When they weren't compared, `notChecked`, one of `oneMutant`, `endedEarly`, `stoppedOnAnError` and `lacksResults`, without `passed`. Left out without `--baseline` or `baseline`. See [Failing on new survivors](ci-checks.md#failing-on-new-survivors). |
| `scoreDrop` | With `--max-score-drop` or `maxScoreDrop`, the verdict on the score against the baseline file's: `baseline`, the file's path, as `newSurvivors`'; `maxScoreDrop`; `baselineScore`, the file's exact score, and `score`, the run's, as `gate`'s; `drop`, how many points the run's fell below the file's, negative for a rise, worked out exactly from the counts, so it is above `maxScoreDrop` just when the check failed; and `passed`. When they weren't compared, `notChecked`, one of `oneMutant`, `shard`, `sample`, `since`, `filesToMutate`, `unfinished`, `nothingScored`, `endedEarly`, `stoppedOnAnError`, `lacksResults` and `discoveriesDiffer`, without the scores and `passed`. Left out without `--max-score-drop` or `maxScoreDrop`. See [Failing on a score drop](ci-checks.md#failing-on-a-score-drop). |
| `doubtfulKills` | With `--max-doubtful-kills` or `maxDoubtfulKills`, the verdict on the kills the run's evidence doesn't back: `maxDoubtfulKills`; `passed`; `count`, how many kills are doubtful, each once, of which `suspectOnly` only suspect tests made and `codeNeverRan` never ran their code, which may be the same ones; and `mutants`, each by its key. When they weren't counted, `notChecked`, one of `endedEarly`, `stoppedOnAnError`, `lacksResults` and `unfinished`, without `passed`. Left out without `--max-doubtful-kills` or `maxDoubtfulKills`. See [Failing on doubtful kills](ci-checks.md#failing-on-doubtful-kills). |
| `gate` | With a `--fail-under` or `failUnder`, the verdict on the score: `failUnder`, the threshold checked; `score`, the exact score compared, which is `mutationScore`'s but with any mutant taken out of the build with others counted as not killed; `passed`; or, when it wasn't checked, `notChecked`, one of `oneMutant`, `shard`, `endedEarly`, `stoppedOnAnError` and `lacksResults`, without `score` and `passed`. A run whose every mutant was a build error has `passed` false and no `score`. Left out without a threshold. See [Failing on a low score](ci-checks.md#failing-on-a-low-score). |
| `formatVersion` | 2, since `mutantsByOutcome.survived` no longer holds [mutants no test reached](running.md#whether-a-mutants-code-ran), which are in `notCovered`. It goes up only when a key is taken out or changes its meaning. |

`swift-mutator report --summary <path>` writes one from a results file, or from shards' files
merged. It never replaces the results file or a report.
