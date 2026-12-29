# Living-docs review, December 2026

Writing Gherkin specs for SwiftMutator started with a map of what the tool does: five readers, one each for the comparison operators, the other operators, the shared rules and exclusions, and the outcomes and score. Each checked the prose docs against the code and the tests, and found 175 behaviours worth a scenario. This file keeps what the map found that the specs alone won't show: where the docs and the code disagree, and the questions a spec has to settle before it can state a rule.

**How far to trust it.** The readers worked from the code alone and ran nothing. Items marked **(verified)** were checked against the code by a second agent. Items marked **(run)** were confirmed by running them, on 2026-12-10 unless their section gives another date. Treat every other item as a lead to check before acting on it. On 2026-12-10 every item under "Where the docs and the code disagree" was re-checked against main, by running it where it is about behaviour, and filed as an issue (#378-#396). Each item now names its issue, and says which of its parts didn't hold up.

README.md line numbers below are those of commit be6b5034 (`git show be6b5034:README.md`), before the README was split into pages under Docs/.

Confirmed by running, for RelationalBoundary:

- A `for … where` filter is mutated (item 5). **(run)**
- In `expect(x) < 1`, `while a <= b` and `{ $0 > 1 }`, RelationalBoundary still gives its mutant and RelationalOperatorReplacement gives no constant, so such a comparison gets two mutants, not three (item 1). **(run)** Now pinned in Specs/Features/operators/relational_boundary.feature.
- A `// muter:disable` between a comparison's left operand and its operator was ignored, and so was a `// muter:enable` there. Fixed on 2026-12-10 (open question 1). **(run)**
- A comment beside the operator is part of the change's text, as `changed < /* edge */ to <=`. **(run)**

Confirmed by running, for RelationalOperatorReplacement, and now pinned in Specs/Features/operators/relational_operator_replacement.feature:

- Every comparison that gets no constant has its operator swapped, `==` and `!=` included (item 7): a statement of its own, a function's one statement when it writes no return type, a closure's only `$0`, a sequence with an unknown operator, a `try` over more than the comparison (`&&` or a ternary), and `try?`. **(run)**
- `!=`'s two mutants come out `true` first, then `false`, as each is placed (item 6). **(run)**
- A loop's condition loses the constant that would keep it going through `||` and `!`, and keeps both beside `&&` or after a comma. **(run)**
- A `muter:disable-next-line` that leaves out only the line where a comparison ends leaves out its swap on the line before too. When the comparison is a whole condition, NegateConditional's negation comes back. **(run)**
- Corrected on 2026-12-10, found while checking the feature: Docs/mutation_operators.md said only a loop's condition changes the mutant counts, left `unsafe` out beside `try` and `await`, and didn't say that a directive brings NegateConditional back. ROROperator.swift said the constant is what an ordering comparison gives when its operands are "apart"; it is what it gives when they are equal. Comparison.swift's list of comparisons with no constant left out `try` and `try?`.

Confirmed by running on 2026-12-18, for NegateConditional, and now pinned in Specs/Features/operators/negate_conditional.feature:

- The plan's behaviours all hold: each expression of a condition list is negated, and conditions that aren't expressions, literals, `repeat`-`while`, ternaries, a `case`'s `where` and `#_hasSymbol` are left alone; `try` and `await` stay inside the parentheses; a condition touching its keyword or comma gets a space. **(run)**
- A `for … where` filter is left alone (open question 12), though RelationalBoundary and RelationalOperatorReplacement mutate a comparison there. Docs/mutation_operators.md didn't say so, and now does. **(run)**
- NegateConditional didn't look through `unsafe`, as it does through `try` and `await`, so in a run `if unsafe (a == b)` got a negation beside RelationalOperatorReplacement's two constants, and `while unsafe true` was negated. ReplaceBooleanValue gave `return unsafe (a == b)` its pair for the same reason. Fixed for #423, and the feature pins NegateConditional's side. **(run)**

Confirmed by running on 2026-12-18, for ReplaceBooleanValue, and now pinned in Specs/Features/operators/replace_boolean_value.feature:

- The plan's behaviours all hold: each value gets `true`, placed where it starts, and `false`, placed where it ends; a value counts by a type written as `Bool`, or by its last operator; `try`, `try!` and `await` are looked through, and `try?` isn't. **(run)**
- A `let` that holds a closure's only `$0` gets its pair, and both mutants build in a run (open question 2). **(run)**
- The literal a `??` falls back on is left to ReplaceNilCoalescing only when that operator mutates the `??`. `return try load() ?? false`, a file that declares a `??` of its own, and a `??` whose mutant a `muter:` comment leaves out all keep both. Docs/mutation_operators.md didn't say so, and now does. **(run)**
- `unsafe` wasn't looked through when deciding whether a value is a Bool. `let x = unsafe (a && b)` got no mutant, where `try` in its place gives the pair, and `return unsafe true` got the pair, whose `true` no test can kill. ReplaceReturnValue, which shares the code, gave `return unsafe 0` a `0`, and `return try 0` one too. Fixed for #426, and the feature pins ReplaceBooleanValue's side. **(run)**
- Nor was a `try` or `unsafe` on the fallback of a `??`, so in a run `return b() ?? (unsafe false)` got `false` from both ReplaceNilCoalescing and ReplaceBooleanValue, and `return n() ?? (unsafe 0)` got `0` from ReplaceReturnValue too. Fixed for #460, and the feature pins ReplaceBooleanValue's side. ReplaceNilCoalescing's own checks of the fallback had the same gap, so `let config = cached ?? (try? .load())` got a mutant that doesn't compile. Fixed with it. **(run)**

Confirmed by running on 2026-12-18, for ChangeArithmeticOperator, and now pinned in Specs/Features/operators/change_arithmetic_operator.feature:

- The plan's behaviours all hold: each operator and its assignment form changes as the table says, one mutant for each operator of a chain; `+` and `+=` need a sign of numbers in their run, and the others don't; a string or array literal in the run leaves every operator alone. Its coverage is left to exclusions/coverage.feature. **(run)**
- `x % 1` is mutated and `x /= -1` isn't (open question 11). **(run)**
- `a * 1 << n` got no mutant, nor did `a / 1 << n` and `a * -1 << n`. A shift binds tighter than `*`, so the code is `a * (1 << n)`, and its mutant gives another value: with `a` 5 and `n` 3, 40 becomes 0. Fixed for #431. **(run)**
- `a + b << 1`, `total += 1 << n` and `total += bits & 1` got no mutant, though only integers take `<<` and `&`. Decided for #431: an operator that only integers take is a sign of numbers, `~` and the wrapping ones included. **(run)**
- `folder / (name + ".json")` got `folder * (name + ".json")`, which doesn't compile for a path. A string or array literal was seen in parentheses only when it was alone there. Fixed for #431. **(run)**
- An assignment that takes more than the literal is mutated, as `x *= 1 + y`. Docs/mutation_operators.md didn't say so, and now does. **(run)**
- Only a comment right after a `*` keeps it from being mutated, not one that touches it from before, as in `a /* why */* b`. And `x * 0` is left alone for a `Double` too, where `x / 0` would compile. Docs/mutation_operators.md now says both. **(run)**

Confirmed by running on 2026-12-23, for ChangeLogicalConnector, and now pinned in Specs/Features/operators/change_logical_connector.feature:

- The plan's behaviours all hold: each connector is swapped where it is, one mutant for each of a chain; text of more than one byte a character doesn't move the swap; a comment beside the connector is part of the change; a `#if` condition is left alone, and a `muter:` comment in it is still read. CRLF line endings are left to the unit tests, as a feature file has one kind. **(run)**
- No parentheses are added, so the second mutant of `a || b || c` means `a || (b && c)`. Docs/mutation_operators.md didn't say so, and now does, with what is left alone. **(run)**
- A `muter:disable-next-line` above `&& b` also leaves out a `|| c` on the line after, which is reported on the line the comment leaves out. It is the documented rule, which gave only a ternary as an example, and Docs/what-gets-mutated.md now names these operators too. **(run)**
- A `muter:disable` at the end of `return a && b` didn't leave out the connector, though the docs say it covers the statement it ends. Every operator that changes a binary expression, a `??` or a ternary did the same. Fixed for #456. **(run)**
- A changed `&&` can make a loop endless, and its mutant then times out. Docs/mutation_operators.md didn't say so, and now does. **(run)**

Confirmed by running on 2026-12-23, for FlipBooleanLiteral, and now pinned in Specs/Features/operators/flip_boolean_literal.feature:

- The plan's behaviours all hold: every literal is flipped but a whole condition, a whole clause of one, a pattern and what is in a `#if` condition; the mutant is placed at the literal; a `muter:` comment beside the literal is read. Its coverage is left to exclusions/coverage.feature, and the values that aren't dropped to exclusions/no_place_for_a_switch.feature. **(run)**
- What a pattern is matched against is flipped, as in `if case true = check(false)`. Docs/mutation_operators.md didn't say so, or where a report places the mutant, and now says both. **(run)**
- Flipped, `while !false` and `let on = true; while on {}` leave a function without the `return` it needs, and `case true:` leaves a `switch` that isn't exhaustive, as the docs say. Checked with the compiler. **(run)**
- `while unsafe true`, and the same with `try` or `await`, was flipped, and the mutant didn't compile where the code relies on the loop. Fixed for #457. **(run)**
- Patterns are all left alone, but most would compile flipped: only a `switch` with no `default` needs the rule. The docs and the feature now say so. Checked with the compiler. **(run)**

Confirmed by running on 2026-12-23, for ReplaceNilCoalescing, and now pinned in Specs/Features/operators/replace_nil_coalescing.feature:

- The plan's behaviours all hold: each link of a chain gets a mutant; the term goes by the standard precedence; a marker stays and must still cover something; a fallback that takes its type from its place is left alone where the place gives none. Its coverage, judged at the `??`, is left to exclusions/coverage.feature. **(run)**
- Any operator that isn't Swift's own keeps a `??` in its sequence from being replaced, even one the file declares with its precedence, and `return(a) ?? .low` becomes `return.low`. Docs/mutation_operators.md said neither (#385), and now does. **(run)**
- Docs/mutation_operators.md said that a test which only ever gives the left side a value can't tell `a ?? b` from `b`. It can, when the value differs from the fallback. It also said that everything left alone wouldn't compile, where `let y = 0` and `([]).isEmpty` do. Both are now put right. Checked with the compiler. **(run)**
- A `muter:` comment that left out only the line with the `??` left `return a ?? 0` with no mutant from any operator. Fixed with #460. **(run)**
- A ternary or an array made only of implicit members, as `on ? .zero : .unit` or `[.zero]`, is put where nothing gives it a type, and doesn't compile. Fixed since, for #465: it is left alone, as is a tuple with such a value in it, and the feature pins it. **(run)**

Confirmed by running on 2026-12-23, for SwapTernary, and now pinned in Specs/Features/operators/swap_ternary.feature:

- The plan's behaviours all hold. Docs/mutation_operators.md didn't say that a ternary in another's first branch gets its own mutant too, and now does. A link's coverage is left to exclusions/coverage.feature. **(run)**
- The first link's text does include what the ternary is assigned to, as `x = a ? 1 : 2` (question 10 below). **(run)**
- A ternary followed by an assignment compiles only with a `+=` the project declares that takes its left side by value. One with a cast among its terms is left alone though its swap would compile. Checked with the compiler. **(run)**

Confirmed by running on 2026-12-23, for ReplaceReturnValue, and now pinned in Specs/Features/operators/replace_return_value.feature:

- The plan's behaviours all hold. Docs/mutation_operators.md now also says that any attribute in a `#if`, a project's own global actor, and an attribute in a closure's signature count as a possible builder, though Swift takes no builder in a closure's signature, and Docs/why-a-fork.md names subscripts (item 14 below, #386). Since #386 was settled, an attribute in a closure's signature no longer counts. **(run)**
- An empty value that isn't a literal, as `[Int]()`, `String()` or `.zero`, got a mutant that changes nothing, which a run counted as survived. Fixed since (#471): such a value is left alone. **(run)**
- The one expression of a `#if` clause, which the function returns, gets no mutant from this operator or ReplaceBooleanValue. The docs now say so. **(run)**

Confirmed by running on 2026-12-23, for RemoveSideEffects, and now pinned in Specs/Features/operators/remove_side_effects.feature:

- The plan's behaviours all hold, but for a lock made in code the tests never ran, which needs a step for coverage and is left to exclusions/coverage.feature. **(run)**
- Open question 4 below is still open. Its first five cases are `@undecided` in the feature, so a change to any of them shows there. The builder one is settled (#386): RemoveSideEffects now takes code that gives a value with no `return` for a builder's, whatever its attribute, so the two operators agree on a builder of several lines. **(run)**
- What the last-line rules are for was checked with the compiler: a `guard` body that falls through, a constant or a stored property left unset, an empty case, `break` in a result builder, and an `if` in a scene, widget bundle, app shortcuts or regex builder all fail to build. `do {}` in a SwiftUI builder builds. **(run)**
- A report's `before` keeps the `;` that ends a removed line. **(run)**

Confirmed by running on 2026-12-23, for `muter:` comments, and now pinned in Specs/Features/exclusions/muter_directives.feature:

- The plan's behaviours all hold, and Docs/what-gets-mutated.md describes them rightly, but for one word: a `muter:disable` at the end of a `switch` case covered only the case's last statement, not the case. That is corrected there. That code left out this way isn't counted as dropped needs a step for dropped mutants, and is left to exclusions/compiler_directives.feature; what a removed line's report says is in operators/remove_side_effects.feature. **(run)**

Confirmed by running on 2026-12-23, for `#if`, and now pinned in Specs/Features/exclusions/compiler_directives.feature:

- The plan's behaviours all hold, and Docs/what-gets-mutated.md describes them rightly. Code a `muter:` comment leaves out isn't counted as dropped, in a `#if` or outside one. **(run)**
- The feature says what the build is and what follows from it. How a run works out what the build is, from `swift` or `xcodebuild`, is left to the unit tests in Tests/BuildConditions. **(run)**
- Open question: a condition with a part a run can't tell is undecided even where its other part settles it, as `os(iOS) && WIDGET` for macOS, but for a `canImport` on the right. The compiler leaves one branch out, so its mutants can only survive, unless coverage leaves them out. That is `@undecided` in the feature, and the docs now say it. **(run)**

Confirmed by running on 2026-12-23, for code with no place for a switch, and now pinned in Specs/Features/exclusions/no_place_for_a_switch.feature:

- The plan's behaviours all hold, and so do the lists in Docs/what-gets-mutated.md, but for the bugs below. The docs said a `main.swift`'s top level is switched statement by statement when it has an `import`; every file has one by the time a run looks for mutants, and the docs now say so. **(run)**
- Bugs found. Three are fixed, and pinned in the feature: a default of a non-escaping function type wasn't dropped when the type was in parentheses or behind a typealias (#480), though one behind another file's typealias still isn't; some bodies of a `some` type, as one with a `return`, got nested switches that didn't compile (#482); in a `#if` clause a `defer` ran too early, and a `guard let` or a `#Preview` didn't compile (#481). Two rarer ones that no step can show: a throwing value (#483) and a macro in parentheses (#484). **(run)**
- Open question: in a body of a `some` type, a mutant in a closure passed to another function, as `filter { … }`, is dropped, though only a builder's needs to be. That is `@undecided` in the feature. **(run)**
- How a dropped mutant's count is printed is left to the unit tests, and how many are dropped in code no test ran (item 21 below, #390) to exclusions/coverage.feature. **(run)**

Confirmed by running on 2026-12-23, for how a test run is classified, and now pinned in Specs/Features/outcomes/classifying_a_test_run.feature:

- The plan's behaviours all hold. The summaries, crashes, known issues and warnings are as Swift 6.4 prints them in a sample package. The words of a summary that counts only known issues, warnings, expected failures or skipped tests are no kill. **(run)**
- A run left to go to its end, with a failed test and then a crash, has no summary to count the failure, so it is a kill by the crash. Docs/results-and-logs.md didn't say so, and now does. **(run)**
- Bug found, since fixed, and pinned in the feature: once a passing baseline printed XCTest's line for a failed test, or SwiftPM's for a crash, such a line still made a timed-out run a kill (#488). **(run)**
- Open question 5's first part, on a status other than 0 with no failure, is `@undecided` in the feature. `exit(0)` was too, filed as a bug (#494) and since fixed: a test run that starts and never ends is a crash. Its second part is settled: a counted failure outranks a build error's marker. Words such as `with 1 failure` that a passing test prints no longer count either (#493). A passing test's marker on a line of its own decides nothing either when `swift` or `xcodebuild` itself exits with 0 (#529). In a script's run it still makes a build error, which is `@undecided`. **(run)**
- A mutant's run with xcodebuild ends with `** TEST EXECUTE FAILED **` for a failed test and a crash alike, and never with `** TEST FAILED **`, so the summary's count decides. Parallel testing prints none, so a failed test is a runtime error there, `@wip` for #356. Real runs on macOS with Xcode 27.3. **(run)**
- Bug found, since fixed, that the feature can't show, as the character is invisible: under xcodebuild, some of Swift Testing's lines start with a zero-width space, and a failed test's line that did wasn't recognised (#492). **(run)**

Checked on 2026-12-23, for how the score is counted, and now pinned in Specs/Features/outcomes/mutation_score.feature:

- The plan's behaviours all hold: given the same results, the plain, HTML, Markdown, Xcode and JSON reports and summary.json show one score and the same counts. A real run of a sample package, with mutants of every outcome, did too. A comment in a unit test still called truncating undecided, though #89 settled it. **(run)**
- Bug found, and since fixed: the HTML report listed a file no test ran by its path, where the others list it last (#498). The feature pins that they agree. One that no step shows: in a terminal, the plain report shows a timeout in green, as if it were a kill (#497). **(run)**
- Docs/test_report_json_example.md's sample plain report is an older version's, with no counts by outcome and no list of survivors, and now says so.
- Left to other features: the score without suspect tests, the exact score `--fail-under` compares, and how a survivor's code is found never to have run. Open question 5's third part, on a timeout that comes to a build error when run again, belongs to outcomes/timeouts_run_again.feature.
- Fixed since: in a terminal, the plain report shows a timeout in red, as it does a survivor (#497), and a file no test ran without a color.

Checked on 2026-12-23, for `--fail-under`, and now pinned in Specs/Features/checks/fail_under.feature:

- The plan's behaviours all hold, for a run's own results: the exact score is compared, a mutant taken out of the build with others counts as not killed, a run whose every mutant was a build error fails, the verdict shows as many decimals as the threshold, one mutant's run and a shard's aren't checked, and the same values are taken by the flag and the key. Real runs of small packages did the same. **(run)**
- Docs/ci-checks.md said that a run with nothing to mutate exits with 0, which is so only of a `--since` change and a `--shard`: any other exits with 255. It also called the verdict the run's last line, though the other checks' verdicts follow it, and didn't say that a shard is checked when no other holds a mutant. It says so now. **(run)**
- Left to the unit tests: `report --fail-under`, for a results file, one of a run that didn't finish, or several shards'.

Checked on 2026-12-24, for `--max-score-drop`, and now pinned in Specs/Features/checks/max_score_drop.feature:

- The plan's behaviours both hold, for a run's own results: the exact scores are compared, and the drop is shown as the difference of the two scores shown, with more decimals when it would seem within the limit. Real runs of a small package, 20 in all, did the same, for every kind of partial run but a stopped one. **(run)**
- Docs/ci-checks.md didn't say that a shard is compared when no other holds a mutant, nor that the verdict gives the baseline file's whole path. It says both now. **(run)**
- The same exception for a shard was missing from Docs/partial-runs.md and, for `report`, from Docs/results-file.md. Docs/ci-checks.md and Docs/results-file.md called the verdict on new survivors the last line, but the score drop's follows it, and Docs/ci-checks.md didn't say that a run with only mutants of code no test ran writes no baseline file. All are fixed. **(run)**
- Fixed since: a `--sample` that holds every mutant is compared, and the feature says so (#506). **(run)**
- Bug found, and since fixed: the `report` command a shard's run suggests didn't quote the baseline file's path, so it failed for one with a space (#504). **(run)**
- Bugs found beside it, which the feature doesn't cover: a `--sample` that holds every mutant isn't compared (#506), and a run with only mutants of code no test ran doesn't say that `--write-baseline` saved no file (#507). **(run)**
- Left to the unit tests: `report --max-score-drop`, a baseline file that records no mutant scored, and a run with only mutants of code no test ran.
- Fixed since: a run with only mutants of code no test ran says that `--write-baseline` saved no file (#507). **(run)**

Checked on 2026-12-24, for `--max-doubtful-kills`, and now pinned in Specs/Features/checks/max_doubtful_kills.feature:

- The plan's behaviours both hold, for a run's own results: a kill is doubtful when only suspect tests failed for it and no rerun alone settled it, or when its code never ran, and one that is both counts once. Real runs of a small package with a test made to fail or crash in chosen runs did the same, for a whole run, a sample and `--files-to-mutate`. **(run)**
- Docs/ci-checks.md didn't say that a kill only suspect tests made stays doubtful when the tests didn't pass alone with no mutant on, as then a run tests none again. It says so now. **(run)**
- The flag and the key differ on a few spellings: the key is read as YAML, so it takes `0x10` and `1_000`, which the flag refuses. A key of another kind, such as `three`, is refused in the decoder's words, not in those `-1` gets. **(run)**
- Left to the unit tests: `report --max-doubtful-kills`, for a results file, one of a run that didn't finish, or several shards'; a reused kill; and a test that failed alone some of the times.

Checked on 2026-12-24, for timeouts run again, and now pinned in Specs/Features/outcomes/timeouts_run_again.feature:

- The plan's behaviours all hold: a run on several workers tests each timeout once more, after every other mutant, in the mutants' order, on a quarter of the workers it uses and under the same limit; what that run comes to replaces the timeout; and the last line counts what changed. **(run)**
- Docs/configuration.md said that a run on one worker runs nothing again. It does run a timeout whose code never ran, as Docs/running.md says. It also didn't say that five build errors in a row don't stop the run while it tests timeouts again. It says both now. **(run)**
- Open question 5's third part, on a timeout that comes to a build error when run again, is `@undecided` in the feature. **(run)**
- These scenarios run SwiftMutator's own mutation testing, from the baseline to the report, with only the test command scripted. The features still to come under outcomes/ can use the same steps.
- Left to the unit tests: what the results file and the logs keep of both runs, a stop while timeouts are tested again, and `--resume` with a longer `--timeout`. The third run of a timeout that fails when tested again, with its code run neither time, is in outcomes/code_that_never_ran.feature.

Checked on 2026-12-24, for mutants whose code never ran, and now pinned in Specs/Features/outcomes/code_that_never_ran.feature:

- The plan's behaviours all hold: a survivor whose code never ran is "not covered" and counts against the score, and a kill whose code never ran is tested again, and kept with a warning if its code runs neither time. **(run)**
- A kill tested again can come to anything a first run can, and a build error then takes the mutant out of the score, as for a timeout (open question 5). The feature marks it `@undecided`. **(run)**
- A run that shows nothing, in a session whose others show whether code ran, is read in two ways: a kill's, a timeout's or a second run's as not having run its code, and a survivor's first run as not known, so it stays a survivor. A new part of open question 5, `@undecided` in the feature. **(run)**
- Left to the unit tests: that the results line of a mutant not covered still says `passed`, what the results file and the logs keep of both runs, a stop before these kills are tested again, and `--mutant`, which tests nothing again.
- The stop once the first five `swift test` runs show nothing, though coverage says the tests reach the mutants, is in outcomes/stopping_a_run.feature.

Checked on 2026-12-24, for what stops a run, and now pinned in Specs/Features/outcomes/stopping_a_run.feature:

- The plan's behaviours all hold: a failed baseline tests no mutant and exits with 3, five build errors in a row stop the run with 4, as do five `swift test` runs that show no mutant switched on when there is coverage, and each kind of error has the status Docs/ci-checks.md gives it. **(run)**
- Docs/running.md didn't say which build errors count toward the five in a row, nor that the fifth stops a run that has no mutant left to test. It says both now. **(run)**
- The statuses are those of errors the scenarios make, not of runs that meet them, but for a failed baseline, the build errors and the mutants never switched on, which run SwiftMutator's own mutation testing. **(run)**
- Left to the unit tests: a stop by a signal, the build errors that don't count because the mutant was taken out of the build or because the run was resumed, that a run with xcodebuild or of a test plan goes on when no run shows whether code ran, the fallback to one worker when the default count's copies fail, what the results file and `summary.json` record of a stop, and the statuses of `report`.

Checked on 2026-12-25, for code no test ran, and now pinned in Specs/Features/exclusions/coverage.feature:

- The plan's behaviours all hold: coverage is judged by the code a mutant changes, so a ternary with one branch unrun is still swapped, and a `??` whose fallback never ran is still replaced; RemoveSideEffects goes by the statement it removes; and a file at or below `coverageThreshold` is left out. **(run)**
- The code in the scenarios about code no test ran was also compiled and run with Swift's own coverage, which left out the same mutants. **(run)**
- Coverage doesn't show all code that never ran: a later condition of an `if` or `guard`, and the arguments of an optional call, have no count of their own, so their mutants are made when the code around them ran. **(run)**
- Docs/configuration.md said that a file with no lines to run is never left out. With `swift test` the data doesn't name such a file, as one of protocols alone, so it is left out, though it has nothing to mutate. It also said that only the files the data names are kept, and left out the exception for values. Both are corrected. **(run)**
- A file the coverage data doesn't name is left out, unless it holds only globals' and static properties' values and is beside one the data names, as Docs/what-gets-mutated.md says. **(run)**
- Open question: a mutant with no place for a switch in code no test ran is counted nowhere, though without coverage it is counted as dropped (item 21 below, #390). That is `@undecided` in the feature. **(run)**
- Left to the unit tests: that a file the data names with no lines to run isn't at or below any threshold, that a file of values in a folder the tests don't use is left out, that a run with `--baseline` compares the mutants coverage left out, how the counts Swift gets wrong, as in a result builder, are worked out again; code that ran inside code that didn't, as a local function's; code shared by two binaries; and that a file coverage leaves out whole reports no drops.

## Where the docs and the code disagree

**Operators**

1. **"Three mutants per ordering operator" is often wrong.** Claimed at Docs/mutation_operators.md:110 and README.md:313-314, 389-390. ROR gives only the swap for a statement of its own (Comparison.swift:173-179; ROROperatorTests+NoConstant.swift:10-11). A loop condition loses a constant (Comparison.swift:132-171; NoConstant.swift:46-54). The $-closure case gives only the swap (NoConstant.swift:84-85), and so do `try` over more than the comparison and `try?` (ROROperatorTests+Constants.swift:45-53, 69-71). RB has no such exclusions (RelationalBoundaryOperator.swift:6-34), so these comparisons get 2 mutants, not 3. No test pins RB in those positions. **(#378; Docs/mutation_operators.md now says which get two.)**
2. **README.md:390-391 says "a closure's only `$0`".** The code checks the closure's highest `$` argument (Comparison.swift:182-205), as Docs/mutation_operators.md:47 correctly says. Counter-examples are pinned: `$0.a < $1.a` keeps its constant, and `{ $0 < $1 }` gets only the swap (NoConstant.swift:85, 90-91). **(#378; Docs/why-a-fork.md, where that text now is, says so too.)**
3. **Docs/mutation_operators.md:46** attributes unfoldable sequences to project-declared precedence only. A chain of standard comparisons like `a < b == c` (non-associative) also gets only swaps (NoConstant.swift:75; Comparison.swift:35-37). **(Not filed: re-checked on 2026-12-10, line 46 states the general rule, and `a < b == c` doesn't compile.)**
4. **NegateConditional's "one comparison" (Docs/mutation_operators.md:255)** doesn't say it sees through `!`, parentheses, `try` and `await` (NegateConditionalOperator.swift:91-111; NegateConditionalOperatorTests+RelationalOperatorReplacement.swift:14-17, 20). ReplaceBooleanValue does the opposite and keeps `!(a < b)` (Docs/mutation_operators.md:380; ReplaceBooleanValueOperatorTests+RelationalOperatorReplacement.swift:47, 50). The asymmetry is undocumented. (#379; ReplaceBooleanValue now leaves a comparison under a `!` to RelationalOperatorReplacement too, so there is no asymmetry, and Docs/mutation_operators.md says what both look through.)
5. **"where" wording.** Docs/mutation_operators.md:51 and :112 say only declarations and generic constraints are left alone, which is correct. But RelationalBoundaryOperatorTests.swift:5-7 says "`where` clause", and a `for…where` is mutated (MuterVisitorTests+ControlFlow.swift:86, 101-104). Also, :112 doesn't mention generic constraints for RB, though the test pins them (RelationalBoundaryOperatorTests.swift:66-74). **(#378; the test's header now says "generic constraint". The generic-constraint part didn't hold, as a constraint can't hold an ordering operator.)**
6. **Order of `!=`'s constants.** Docs/mutation_operators.md:16 lists `!=`'s constants as false, then true. Mutants are re-sorted by position (ROROperator.swift:178), so the observable order is true then false (ROROperatorTests.swift:160). **(#378; the table now gives that order.)**
7. **ROR explanation (MutationOperator.swift:81-82)** omits that `==` / `!=` are swapped where they get no constant (ROROperator.swift:180; NoConstant.swift:8-9). **(#378; it now says so.)**
8. **FlipBooleanLiteral's scope is understated.** Docs/mutation_operators.md:338 lists value / argument / default / return. The code flips any literal that isn't a whole condition, a pattern or a #if condition (FlipBooleanLiteralOperator.swift:19-71). Pinned flips of `??` operands, ternary conditions, `==` operands, elements, case-where, switch subjects and closures in patterns (FlipBooleanLiteralOperatorTests.swift:43-50, 94-105). Exclusions not named in :344-345: `guard true`, `if a, true`, the if-expression, `for case true` (Tests :61, 66-67, 80). Claimed at :347 but unpinned: `if !false` / `while !false` are flipped. **(#380; Docs/mutation_operators.md now says so, and a test pins the flip under `!`.)**
9. **ChangeArithmeticOperator.** Docs/mutation_operators.md:298 (`&+` and shifts not mutated) is unpinned. Signs not listed at :302-305 but pinned: literals under `try` / `await` / `unsafe`, force-unwrapped counts, all-arithmetic parenthesised groups (ChangeArithmeticOperator.swift:144-163; SignsOfNumbers.swift:47-51, 65). The run also ends at `is`, `??` and `&`, not only at casts (:307; SignsOfNumbers.swift:121-127). "A negative number" (:304) is really any prefix `-` expression (ChangeArithmeticOperator.swift:141-143). **(#381; Docs/mutation_operators.md now lists these signs, and a test pins `&+`, the shifts and their assignment forms. The last two points didn't hold, as :307 and :304 already cover them.)**
10. **Placement and snapshot conventions differ between token operators, undocumented.** Arithmetic is placed after the trivia and snapshots only the token. Connector / ROR / RB are placed before the trivia and keep an adjacent comment (TokenAwareVisitor.swift:16-20; ChangeArithmeticOperatorTests.swift:111-127 vs ChangeLogicalConnectorOperatorTests.swift:96-117). **(#382; kept, as recorded results name the older operators' mutants by them. Docs/mutation_operators.md now has a section on it, and a test pins all four.)**
11. **SwapTernary.** The report text has a double space after the colon, unlike the doc table (Docs/mutation_operators.md:233 vs SwapTernaryOperatorTests.swift:57-58). Undocumented but pinned: then-branch nesting (Tests :70-117), later links placed at their `?` and spanning the chain (+Chains.swift:36-48, 144-154), parenthesising an assigning then-branch (+Chains.swift:119-141). The cast exemptions at Docs :242 are unpinned. Untested: a cast in the condition, and `is` (code checks only `as`, SwapTernaryOperator.swift:175-178). **(#383; the report text now has one space, the docs say where a later link is reported, when a branch gets parentheses and that a cast in the condition counts, and tests pin the casts and `is`. The span of a later link already is documented.)**
12. **RemoveSideEffects.** **(#384; the end position is documented in Docs/reports.md, and the unpinned cases are left out.)**
    - README.md:857's sample survivor `print(line) → removed line` is impossible, because `print` is always kept (RemoveSideEffectsOperator.swift:15; CallsItKeeps.swift:38, 59-65).
    - Docs :161 says "a function call discarding its result", but any `_ = x` / `let _ = x` is removed (RemoveSideEffectsOperator.swift:205-228); the doc's own `_ = self.view` example at :192-205 shows it.
    - Not said at :184: a lock made in unrun code isn't recognised (RemoveSideEffectsOperator.swift:94-99; MuterVisitorTests+CodeThatNeverRan.swift:191-214).
    - Where the mutant is reported (the statement's END) is undocumented (RemoveSideEffectsOperator.swift:138; RemoveSideEffectsOperatorTests.swift:26).
    - The explanation at MutationOperator.swift:88 omits non-call discards and whole closure statements (+Bodies.swift:47).
    - Documented but unpinned: :182 (closure-end and `repeat` cases that still fail to build), :176 (`forEach { reset($0) }`), :170 (`self.print`), :184 (a same-named non-lock is kept).
13. **ReplaceNilCoalescing.** `return(a) ?? .low` → `return.low` is undocumented (Docs :493; ReplaceNilCoalescingOperatorTests.swift:216). Docs :481 says "an operator the project declares", but any non-standard operator blocks it, declared or not (NilCoalescing.swift:208; +WhatIsLeftOut.swift:230-233). **(#385; Docs/mutation_operators.md now says both.)**
14. **ReplaceReturnValue.** Builder attributes inside `#if` or in a closure signature count, undocumented at :449 (+ResultBuilders.swift:14, 45; ReplaceReturnValueOperator.swift:134, 254-259). RemoveSideEffects (`…Builder` / `some`, Docs :182; CodeBlockItemListSyntax+OpaqueBodies.swift:124-127) and ReplaceReturnValue (any unlisted attribute, :449; ReplaceReturnValueOperator.swift:245-260) disagree about what may be a builder. README.md:355 omits subscripts (Docs :426; Tests :146-150). (#386) The docs gaps are fixed since, and #386 is settled: RemoveSideEffects goes by the code too, and ReplaceReturnValue no longer counts an attribute in a closure's signature.
15. **Test-readability nit:** ChangeLogicalConnectorOperatorTests.swift:35-55 pairs `source:` labels with the wrong mutations. It passes only because of how `==` compares (SchemataMutationMapping.swift:248-254). **(#387; the labels are now right, and `==` compares which block holds each mutant.)**

**Shared rules**

16. README.md:1886-1888 lists accessor and enum case under disable-declaration. Neither is pinned (DirectiveTests+DisableDeclaration.swift:7-121). **(#388; both are now pinned, as is a property observer.)**
17. README.md:2218-2246 ("Choosing the operators") never says that dropping ROR or RNC **adds** mutants (DiscoverMutationPoints+Discovery.swift:140-143, 157-160; DiscoverMutationPointsTests+Operators.swift:118-150). This is documented only per operator (Docs :39, :255, :380-381, :446, :491). **(#388; "Choosing the operators" now says so. Other operators' mutants appear, but the run seldom gets bigger, so "adds" overstates it.)**
18. README.md:1090-1174 never says #if conditions are not mutated. Only Docs/mutation_operators.md:4 does (MuterVisitor.swift:101-105; GeneratedCodeShapesTests+FileScope.swift:35-41). **(#388; "Code an `#if` leaves out" now says so.)**
19. README.md:2179-2187: `?` and `[…]` are wildcards only when the entry also contains `*` (SourceFileExcludes.swift:63-64). They're tested only through `ExcludeGlob` directly (ExcludeGlobTests.swift:45-58), never through the matcher. **(#389; Docs/configuration.md now says so, and SourceFileExcludesTests pins it through the matcher.)**
20. README.md:2189-2190: the empty-entry refusal applies to the `exclude` key, not to `--exclude` (LoadConfiguration+Overriding.swift:3). A `!` alone is accepted and keeps nothing (SourceFileExcludesTests.swift:53-56). **(#389; the docs now say both, and LoadConfigurationTests pins that the flag takes an empty entry and a lone `!`.)**
21. Dropped counts can differ between coverage and `--skip-coverage` runs. A no-switch-place mutant in unrun code is neither dropped nor uncovered (MuterVisitor.swift:228-241, :48-50), and a file excluded whole by coverage reports no drops (DiscoverMutationPoints+Discovery.swift:102-108). README.md:1081-1086 doesn't say so, and nothing pins it. **(#390; the whole-file case is pinned on purpose.)**
22. A directive's text can appear in a RemoveSideEffects snapshot: `"// muter:enable work(2)"` (DisableTagTests.swift:181-194). Undocumented (Docs/Architecture.md:95; README.md:1898-1901). **(#388; `before` now leaves out the comments above the statement, so it reads `"work(2)"`. A comment beside it stays, as the mutant is placed after it.)**

**Outcomes and checks**

23. **Score order of operations is backwards (verified).** Docs/results-file.md:588 says divide then multiply, and its jq (:591, `$killed / $scored * 100 | floor`) gives 28 for 29/100. The code multiplies first (mutationScoring.swift:18-22), and Tests/TestReporting/MuterTestReportTests.swift:131 pins 29. (#391)
24. **README.md:972 (verified):** "79.9% is 2.8 points below … 82.6%". The shown drop is the difference of the shown scores (ScoreDropCheck.swift:207-214; README.md:976-977), so the line would read 2.7. (#392)
25. **"Headline score".** README.md:664, :722, :1985 and ExitCode+ExitStatus.swift:15 say --fail-under checks the headline score. ScoreGate counts with-others build errors as not killed (ScoreGate.swift:79-83): a run with a 100% headline exits 2 with gate score 25% (ScoreGateTests.swift:105-125). Only README.md:742-745 mentions it. **(#393; other pages do mention the stricter gate score.)**
26. README.md:664-665 says "exit 2 with every mutant a build error, whatever the threshold". That happens only when failUnder is set (MutationTestObserver+RunEnd.swift:78-80); without it the run exits 0 (README.md:1286-1287). (#393)
27. A run of only build errors shows a 0% headline (mutationScoring.swift:24-31; MuterTestReportTests.swift:119) but "none" in the file tables and no `mutationScore` in summary.json (README.md:1246-1248, 1287-1288). One situation, two answers. **(#394; the reports that show a score now say "none", and the JSON report leaves it out. So does a report of a run with no results yet, whose headline was -1%.)**
28. **Broken link (verified):** Docs/Architecture.md:184 points to `MutationSteps/ControlRuns.swift`; the real file is `PerformMutationTesting+ControlRuns.swift`. **(#395; this link and three others now point to the renamed files.)**
29. README.md:750-751 (`--sample` and `--since` runs are gate-checked) is unpinned. ScoreGateTests covers only oneMutant and shard (ScoreGateTests.swift:153-172). (#396) **(#396; ScoreGateTests now pins both.)**
30. **Classification rules pinned but undocumented** (README.md:2270-2283 covers only timeouts): (#396) **(#396; Docs/results-and-logs.md now gives the rules as they are, and a test pins them in order. Whether to change any is open question 5.)**
    - A non-zero exit with no failure is a crash kill (TestSuiteOutcome.swift:79-81; +SkippedTests.swift:36).
    - A Fatal error line with status 0 is a survivor (TestSuiteResultParsingTests.swift:34-37).
    - A build-error marker outranks a failed footer (TestSuiteOutcome.swift:73-77; Tests :53-55). (#493) **(since #493, a counted failure outranks the marker)**
31. README.md:1538: the "skipped (no coverage)" row carries a file score of 0 (MuterTestReport.swift:190-204). Unpinned. (#396) **(#396; the row now counts no mutant and has no score, and a test pins it in every report.)**
32. **(new, verified)** The README's running example mutant `Sources/Lint/Rules.swift:42:17 RelationalBoundary` is shown as `< → <=` at README.md:856 and :1018, but as `changed >= to >` at :1754. (#392)

---

## Open questions

**Intent and bugs**

1. ~~TokenAwareVisitor's disable-state ordering.~~ **Settled: a bug, fixed on 2026-12-10.** `TokenAwareVisitor.visit` and `ROROperator.visit` added their mutants before `super.visit` reached `visitAny`, where `isDisabled` is worked out, so a `muter:disable` or `muter:enable` on its own line between a left operand and its operator was missed, for RelationalBoundary, RelationalOperatorReplacement (swap and constants), ChangeLogicalConnector and ChangeArithmeticOperator. Both now call `checkNodeForDisableTag(node)` first, and DisableTagTests pins it for all four.
2. ~~ReplaceBooleanValue has no $-closure guard, so `items.map { let big = $0 > 1; return big }` would seem to get `let big = true`, dropping `$0`.~~ **Settled on 2026-12-18: it gets its pair, and needs no guard.** By itself the mutated closure doesn't compile, but in a run the switch keeps the original line, and its `$0`, in the closure. A run on a small package built both mutants and killed them. replace_boolean_value.feature pins the pair.
3. Is RB on Nimble's `expect(x) < 1` (and in loops and $-closures) intended, given ROR deliberately refuses constants there?
4. RemoveSideEffects:
   - It only considers top-level call expressions (RemoveSideEffectsOperator.swift:163), so `obj.load()!`, `(refresh())` and `a() ?? b()` are never removed. Intended?
   - Any method on a lock-named value is kept (`methods: nil`, :250-258). Intended?
   - A type-member call in an untyped Void closure is kept as a possible builder part (:163-164, 196-202). Intended?
   - `record(flag)` before an all-returning #if is kept (+LastStatements.swift:107-109). Limitation or spec?
   - `continuation.finish()` is removed, as only `resume` is known, though a loop over the stream then waits until the time limit. Should `finish` be kept too?
   - Its builder detection differs from ReplaceReturnValue's. Deliberate? (Settled, #386: it goes by the code too, see above.)
5. Outcomes:
   - Should any non-zero exit with no failure count as a kill (TestSuiteOutcome.swift:79-81)?
   - ~~Should "Command failed with exit code 1." printed by a test turn a real failure into a build error (TestSuiteOutcome.swift:168-174)?~~ **Settled on 2026-12-24: no, fixed for #493.** A failure that a test framework counts now outranks the marker.
   - Should a timeout rerun that comes to a build error take the mutant out of the score (TimeoutReruns.swift:36-47)? And the rerun of a kill whose code never ran?
   - Should a survivor whose run showed nothing be "not covered" in a session whose other runs show whether code ran, as a kill's rerun is (PerformMutationTesting+Activation.swift:66)?
   - ~~All-build-error runs: 0% or "none"?~~ **Settled on 2026-12-23: "none", as nothing was measured.**
6. ~~Should a config exclude entry of `!` alone be refused (SourceFileExcludes.swift:52-57)?~~ **Settled on 2026-12-27: no, it is accepted and keeps nothing,** as Docs/configuration.md now says (#389).
7. With coverage on, should no-switch-place mutants in unrun code be counted anywhere (MuterVisitor.swift:228-241, vs README.md:809-821)?

**What to freeze in specs**

8. Do the specs fix ROR's per-comparison mutant order (true / swap / false by position), or compare as sets? Recommendation: fix it.
9. ~~SwapTernary's double space after the colon.~~ **Settled: an accident, fixed for #383.** The moved branch and the `:` each brought a space.
10. ~~For `_ = flag ? 1 : 2`, does the first link's `snapshot.before` include `_ = ` (SwapTernaryOperator.swift:37-41)?~~ **Settled on 2026-12-23: it does, and swap_ternary.feature pins it.**
11. ~~`%` identity: `x % 1` → `x * 1` is mutated, and `a /= -1` is excluded but untested.~~ **Settled on 2026-12-18: both are right, and change_arithmetic_operator.feature pins them.** `x % 1` is 0 and `x * 1` is `x`, so a test can tell them apart, and `a / -1` is `a * -1`.
12. Unpinned candidates:
    - ~~NegateConditional on a `for…where` filter.~~ **Settled on 2026-12-18: it is left alone,** as negate_conditional.feature now pins.
    - `#Preview` at top level as a dropped mutant (only "no schemata" is pinned, RewriterTests+Macros.swift:91-101).
    - disable-declaration inside one #if clause.
    - ~~The timeout-rerun cap of min(max(workers/4, 1), timeouts) (PerformMutationTesting+MutantRuns.swift:253; README.md:2253 omits the cap).~~ **Settled on 2026-12-24: timeouts_run_again.feature pins it.**
13. Which `run` reaches `ScoreGate` with zero mutations (NothingToMutate and EmptyShard exit earlier, ExitCode+ExitStatus.swift:71-72)? Specify that scenario at the `report` level only?
14. Runtime outcome claims in the operator docs, such as overflow or divide-by-zero crashes counting as killed and `+=` / `-=` timeouts (Docs/mutation_operators.md:316-323, :347), can't be shown at visitor level. Specify them in outcomes/ with logs, or leave them as prose?
15. The connector rewriter snapshot copies a leading comment five times (Tests/MutationOperators/__Snapshots__/ChangeLogicalConnectorOperatorTests/test_rewriter.1.txt:28-40). Expected schemata behaviour, or an artefact? It should stay out of living docs either way.

## Planned feature files (`Tests/MutatorSpecs/Features/`)

### operators/ (one per operator)

| File | Purpose | Behaviours (titles from the maps) |
|---|---|---|
| `operators/relational_boundary.feature` | Moves an ordering comparison's boundary by one value | Mapping table; == / != untouched; mutated code keeps its operands; declarations and generic where-constraints untouched; #if condition untouched; ROR's no-constant rules don't apply (unpinned); a `for…where` filter is mutated (unpinned) |
| `operators/relational_operator_replacement.feature` | Swaps a comparison and replaces it with constants | Rules: **Mapping** (ordering outline; equality gives true/false and no swap; identity and non-standard operators untouched; snapshot, columns and distinct ids). **How much a constant replaces** (precedence outline; parentheses and call arguments; try/await marker; try? gives only the swap; comments; multi-line comparisons). **When there is no constant** (statement of its own / Nimble; value-giving body is the exception; loop-condition rule and its limits; $-closure rule; unfoldable sequences). **Shared** (declarations and where-constraints; disable reaching any one mutant removes all; #if) |
| `operators/negate_conditional.feature` | Wraps each if / guard / while condition element in `!( )` | Negates each list element; leaves non-expression conditions, literals, repeat-while, ternaries, case-where and `#_hasSymbol` alone; try/await stay inside; a condition touching its keyword gets spaced |
| `operators/replace_boolean_value.feature` | Replaces a Bool value with true and with false | true/false pair, placement and snapshot; what counts as a Bool with no types (outline); sees through try / try! / await, not try? |
| `operators/change_arithmetic_operator.feature` | Swaps + and -, * and /, % → * | Rules: **Mapping** (each operator and its assignment form; snapshot names only the token; each operator in a chain separately; non-binary operators untouched). **Signs of numbers** (bare + untouched, bare - mutated; numeric signs outline; another arithmetic operator is a sign; every + in a run with a number; what ends the run; += needs the whole rest; parenthesised group; string or array literal blocks every operator; literals inside calls don't block). **Unchanged values** (identity operands; integer vs float zero). **Layout** (`*` touching a comment; placed at the operator itself). Coverage |
| `operators/change_logical_connector.feature` | Swaps && and \|\| | Swap with placement; snapshot keeps an adjacent comment; multi-byte text and CRLF; muter:disable inside a #if condition still applies; #if conditions untouched |
| `operators/flip_boolean_literal.feature` | Flips true ↔ false | Flips every literal but those it leaves alone (operands, `!false`, ternary conditions, elements, a switch's subject); placement and snapshot; a whole condition, or a clause of one, isn't flipped; patterns aren't, what surrounds them is; disable on the literal; property values and defaults aren't dropped; coverage |
| `operators/swap_ternary.feature` | Swaps a ternary's branches | Report text; each link in a chain gets its own mutant; a nested then-branch too; identical branches (token by token) are skipped; a cast among the terms blocks it; assignments; a multi-term else-branch moves whole; layout stays valid; coverage and disable tags per link |
| `operators/remove_side_effects.feature` | Removes a call statement whose result is unused | Rules: **What is removed** (each statement separately; every kind of body; a closure statement plus its lines; discards; placed at the END). **What is kept** (top level and #if; declarations and assignments; always-kept calls; delegating init; locks and continuations; lock made in unrun code). **excludeCalls** (by called name; by-name, super., `?` entries). **Keeping it compiling** (empty case gets `do {}`; one-line statements; closure / getter / value-branch values; last line where control mustn't fall off; returning closures; line before a #if; init / let-without-value; result-builder parts; builders without `if`; lookalike builder parts) |
| `operators/replace_return_value.feature` | Replaces a returned value with the empty value of its written type | Placement and snapshot; empty value by type (outline); other types skipped; where values are found; what is left alone; builder bodies; try / await in closures |
| `operators/replace_nil_coalescing.feature` | Replaces `a ?? b` with `b` | Each link in a chain; precedence and try / await; spacing and `return.low`; contextual-type fallbacks; other cases left alone; coverage judged at `??` |

### shared/ (rules between operators)

| File | Purpose | Behaviours |
|---|---|---|
| `shared/operator_interplay.feature` | How operators split the work, and why choosing fewer can add mutants | RB and ROR at the same place with distinct ids; NegateConditional hands one comparison to ROR, and the limits of that; the hand-off is undone by a disable; ReplaceBooleanValue hands off one comparison too, under a `!` or not, but keeps one under && / \|\|; `--mutant` turns the hand-off off; `return n() ?? 0` gets one mutant (RNC) while RNC is on |
| `shared/where_mutants_are_reported.feature` | One page that answers "which line and column does a report show?" | Token at the operator (arithmetic) vs. before the operator's trivia (connector, ROR, RB); ROR's true at the start and false at the end; RemoveSideEffects at the statement's end; a ternary's first link at the end, later links at their `?`; RRV / RNC where the value starts; ReplaceBooleanValue's true where it starts and its false where it ends, as ROR's constants |

### exclusions/

| File | Purpose | Behaviours |
|---|---|---|
| `exclusions/muter_directives.feature` | muter:disable / enable / disable-next-line / disable-declaration | Read in any comment kind as the first word; mentions and misspellings do nothing; disable…enable and the last tag wins; trailing disable / enable semantics; next-line (blank line, last line, multi-line statement, ternary); disable-declaration (past attributes; type vs extension; case / element / argument; beside code; above #if; all operators); left-out code isn't counted as dropped; a RemoveSideEffects snapshot leaves out the comments above the statement, a directive too |
| `exclusions/compiler_directives.feature` | #if conditions and inactive branches | Conditions are never mutated; mutants in inactive branches are dropped and counted; unknown build conditions keep every branch; a file's own custom conditions decide |
| `exclusions/no_place_for_a_switch.feature` | Top-level code | Dropped with a reason and a printed line; global / static / stored initial values are switched in place |
| `exclusions/coverage.feature` | Code no test ran | Judged node by node; ternary with one branch unrun; RemoveSideEffects checks the removed statement; files at or under coverageThreshold; 0-line files |
| `exclusions/source_file_excludes.feature` | Which files are mutated at all | Default excludes as path fragments; `!` re-includes except manifest and build folders; glob rules; an unquoted `- !/Stubs/` is refused |
| `exclusions/choosing_operators.feature` | operators / skipOperators keys and flags | How they combine; skipping everything; unknown or empty lists refused |

### schemata/

| File | Purpose | Behaviours |
|---|---|---|
| `schemata/one_build_many_switches.feature` | Mutant schemata as users see them | Switch id format, so same-named files differ; two mutants of one operator at one place share a switch, so `--mutant` refuses them; a #if clause that declares a name is switched as a whole (observable only in the rewriter's output, so better kept as a unit test) |

### outcomes/ and checks/

| File | Purpose | Behaviours |
|---|---|---|
| `outcomes/classifying_a_test_run.feature` | Killed / crash / survived / build error / timeout from log and exit status | A counted failure outranks a build error's marker, which outranks `** TEST FAILED **`; a non-zero exit with no failure is a crash kill; Fatal error with status 0 survives; skipped-then-failures summary; timeouts unless the log shows a kill or crash; only real trap lines count; unreliable baseline lines; stopped-at-first-failure is always a kill |
| `outcomes/code_that_never_ran.feature` | Activation markers | A survivor whose code never ran is "not covered" (results line still says passed); not covered counts against the score; a kill with no activation is retested and kept with a warning |
| `outcomes/mutation_score.feature` | Headline, per-file, counts | Formula and truncation; all build errors, and no results ("none", never 0% or -1); counts by outcome and their order; score line when nothing was tested; survivors to act on vs. not covered |
| `outcomes/timeouts_run_again.feature` | Timeout reruns | When, on how many workers, which verdict replaces which; summary line |
| `outcomes/stopping_a_run.feature` | Aborts and exit statuses | Five build errors in a row (and what doesn't count); five `swift test` runs that show no mutant switched on; baseline failure → 3; the exit-status table |
| `outcomes/flaky_and_suspect_tests.feature` | Control runs and suspect-only kills | A failed control run marks a test flaky; score without suspect-only kills |
| `checks/fail_under.feature` | --fail-under | Exact comparison; with-others build errors count as not killed; nothing scored; verdict line decimals; not checked for --mutant / shard; accepted values |
| `checks/max_score_drop.feature` | --max-score-drop | Exact comparison; how the drop is shown |
| `checks/max_doubtful_kills.feature` | --max-doubtful-kills | What counts as doubtful; counted once |

---
