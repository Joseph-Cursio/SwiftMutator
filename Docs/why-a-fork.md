# Why a fork of Muter

If you're choosing a mutation tester for Swift, look at Muter too. It's active again: [Muter
17](https://github.com/muter-mutation-testing/muter/releases/tag/17), on 25 November 2026, is its
first release since 16 (September 2023), and it no longer scores SwiftPM projects 0%: the fix for
[muter#307](https://github.com/muter-mutation-testing/muter/issues/307),
[muter#319](https://github.com/muter-mutation-testing/muter/pull/319), is in it. Muter's `master`
has gained more since. If code moves between the two, mind the disable comments, the first note
below.

SwiftMutator forked from Muter's `master` on 21 July 2026, at
[muter#306](https://github.com/muter-mutation-testing/muter/pull/306). Muter's last release was then
16, its `master` scored SwiftPM projects 0% on current toolchains
([muter#307](https://github.com/muter-mutation-testing/muter/issues/307)), and fixes waited months
for review. Some of Muter 17 came from this project:
[muter#312](https://github.com/muter-mutation-testing/muter/pull/312),
[#313](https://github.com/muter-mutation-testing/muter/pull/313),
[#314](https://github.com/muter-mutation-testing/muter/pull/314),
[#315](https://github.com/muter-mutation-testing/muter/pull/315) and
[#318](https://github.com/muter-mutation-testing/muter/pull/318). That work and
[muter#303](https://github.com/muter-mutation-testing/muter/pull/303),
[#319](https://github.com/muter-mutation-testing/muter/pull/319) and
[#323](https://github.com/muter-mutation-testing/muter/pull/323) give Muter 17 every fix in
[muter#309](https://github.com/muter-mutation-testing/muter/pull/309), which **Mutants that actually
apply** cites, but one: removing the module caches copied with a build folder. Muter leaves `.build`
out of its copy instead ([muter#304](https://github.com/muter-mutation-testing/muter/pull/304)),
which covers the usual case.

These notes compare Muter 17 at `9e46bd62` and Muter's `master` at `0ee97490`, on 27 November 2026,
with the items SwiftMutator adds, which are listed after the notes:

- **Only some disable comments carry over.** `// muter:disable` … `// muter:enable` pairs do, and
  with Muter's `master`, so do pairs that name operators both tools have, as
  `// muter:disable SwapTernary` … `// muter:enable SwapTernary`. Muter 17 reads those as if they
  named none. A name only Muter has starts a reason here, so a comment with no other name before it
  leaves out every operator's mutants. So does Muter's `master` form `// muter:disable next-line`, up
  to a `muter:enable` or the end of the file. Muter, 17 and `master` alike, reads SwiftMutator's
  `// muter:disable-next-line` and `// muter:disable-declaration` as a disable that lasts to the next
  `muter:enable` too. In code that both tools run on, use only the pairs.
- **Muter 17 has four of the items, one in full.** It has **Logging through the injected printer**,
  nearly all of **Mutants that actually apply**, as above, and part of **Parallel workers** and **A
  default timeout**. Its workers are for SwiftPM only, off unless `mutationTestWorkers` is set, with
  no `--workers`. Its default time limit is 3 times the baseline run, build included, at least 10 s,
  and timeouts aren't run again.
- **Muter's `master`, since 17, has part of five more.** It negates each comparison
  ([muter#337](https://github.com/muter-mutation-testing/muter/pull/337)), part of **Comparisons**.
  It swaps `true` and `false`
  ([muter#333](https://github.com/muter-mutation-testing/muter/pull/333)), part of **Arithmetic and
  boolean literals**. It writes a Stryker report
  ([muter#345](https://github.com/muter-mutation-testing/muter/pull/345)), part of **Several reports
  from one run**. And it reads a file's disable comments once, by line, with a next-line form
  ([muter#341](https://github.com/muter-mutation-testing/muter/pull/341)), part of both **Disable
  tags act once, by where they are** and **Directives match the word**. The other items have no
  counterpart in Muter yet. Outside them, Muter's `master` also leaves out mutants in `#if` branches
  the test build doesn't compile
  ([muter#347](https://github.com/muter-mutation-testing/muter/pull/347)). It decides only `os`,
  `targetEnvironment(simulator)` and `canImport` of system modules, where SwiftMutator also reads
  the build's custom conditions and the Swift and compiler versions (see [Code an `#if` leaves
  out](what-gets-mutated.md#code-an-if-leaves-out)).
- **Muter has things SwiftMutator doesn't.** Muter 17 has a prebuilt universal binary with the
  release and a Homebrew formula; SwiftMutator has neither yet (see [Install](../README.md#install)). Muter's
  `master` adds mutants under `muter:disable` listed as ignored in the reports
  ([muter#342](https://github.com/muter-mutation-testing/muter/pull/342)), failed tests counted per
  operator ([muter#338](https://github.com/muter-mutation-testing/muter/pull/338)), `init` for a
  Swift package that builds only for iOS
  ([muter#332](https://github.com/muter-mutation-testing/muter/pull/332)), and much less memory per
  mutant ([muter#344](https://github.com/muter-mutation-testing/muter/pull/344)).
- **Muter's `master` scores differently, on purpose.** Muter 17 scores as SwiftMutator does: a
  timeout with no failure or crash in its log isn't caught
  ([muter#324](https://github.com/muter-mutation-testing/muter/pull/324)), and the score is
  truncated. With several workers, SwiftMutator also runs such a timeout again at lower load. Since
  17, Muter's `master` counts every timeout as killed and rounds the score
  ([muter#340](https://github.com/muter-mutation-testing/muter/pull/340)). Its comparison mutant has
  changed too: Muter 17 reverses the operator, `<` to `>`, and `master` negates it, `<` to `>=`
  ([muter#337](https://github.com/muter-mutation-testing/muter/pull/337)). SwiftMutator makes the
  set of mutants that **Comparisons** and [Docs/mutation_operators.md](mutation_operators.md)
  describe. So the same project can score differently under Muter's next release.

Muter's `muter.conf.yml` keys, in 17 and in `master`, all work in SwiftMutator.

SwiftMutator started from Muter's `master` at that fork and adds:

- **Mutants that actually apply:** schemata keyed by stable source position, nested blocks kept,
  ternary swaps that don't corrupt code, and simulator, PATH and module-cache fixes (from
  [muter#309](https://github.com/muter-mutation-testing/muter/pull/309), by John Marshall).
- **Mutants inside macros:** a mutant in a macro's arguments, as in `#Predicate { $0.id == id }`, is
  switched around the macro, not inside it, where the macro would expand the switch along with the
  mutant and fail to build. A body whose value is the macro returns it from each branch. A macro at a
  file's or a type's top level, such as `#Preview`, has nothing around it that can hold a switch, so
  its mutants are left out, and [said to be](what-gets-mutated.md#mutants-outside-function-bodies).
- **Mutants outside function bodies:** a stored property's initial value, a global, a default argument
  and a `main.swift`'s statements are mutated too, each switched by itself
  (see [Mutants outside function bodies](what-gets-mutated.md#mutants-outside-function-bodies)).
- **Parallel workers:** a SwiftPM project tests several mutants at once by default, each in its own
  APFS clone of the mutated project (see [Workers and release mode](configuration.md#workers-and-release-mode)).
  `mutationTestWorkers: N` or `--workers N` chooses how many. Each clone is built once before
  testing, which costs one extra build, and about one build folder of disk, per worker, but keeps
  tests that write files next to their sources from sharing them across workers. A run whose tests
  wrote nothing in the copy, with no mutant on, makes no clones, and its workers test from one build,
  when mutants' test bundles run directly, unless property reruns of XCTest tests need `swift test`.
  Each worker has its own temporary directory too.
  An xcodebuild project that tests on a simulator has one simulator per worker instead, from one
  build: 2 by default on a Mac with 4 or more processors and 32 GB or more, once there are 50 or
  more mutants, unless the baseline shows your destination would be faster, or as many as
  `mutationTestWorkers` or `--workers` asks for (see [xcodebuild workers](configuration.md#xcodebuild-workers)).
  One that tests on a Mac, with no app-hosted or UI test target, as a Swift package does, tests
  from one build on the Mac with as many workers as SwiftPM by default (see [On a Mac](configuration.md#on-a-mac)).
  What tests share outside the copy can still give false kills (see [Tests that share state across
  workers](configuration.md#tests-that-share-state-across-workers)).
- **One environment for every `swift test` run:** a mutant is switched on by its ID in a file
  beside the worker's folder, such as `MyPackage_mutated.active-mutant`, not by a variable of its
  own, so your tests don't find it among the package's files or in its `git status`. For a package
  inside a larger git repository, ignore `*_mutated*` there, which covers the copy, the worker
  clones, the derived data folders and the files beside them, under their `.noindex` names too. If
  you use `run --mutant`, ignore `*_mutant*` as well: its folders, such as its copy,
  `Foo_mutant.noindex`, don't match `*_mutated*`. If you use test plans, ignore `*_plan*` too, for a
  plan's copy, `Foo_plan.noindex`, and its folders. A pattern that ends at `_mutated`, such as `*_mutated` or
  `Foo_mutated/`, no longer covers the copy, `Foo_mutated.noindex`: change it to `*_mutated*`.
  SwiftPM keys its cache of compiled package manifests on the whole environment, so runs no longer
  recompile every `Package.swift`, which saves about 6 s per mutant with 4 workers. A wrapper
  script around `swift test` gets this only with `buildSystem: swift`, and its tests must be able
  to read that file; other wrappers and `xcodebuild` keep a variable per mutant. A SwiftPM test
  plan made by an older SwiftMutator is refused: make it again with
  `swift-mutator mutate-without-running`.
- **Test bundles run directly:** a SwiftPM project's mutants don't go through `swift test`, which
  spends a fixed time of each run loading the package and planning the build it skips: about a
  second on macOS, 0.2 to 0.3 s on Linux. Each test bundle runs with what `swift test --skip-build`
  starts for it, given the same arguments and variables. On macOS, a bundle whose baseline ran
  XCTest tests runs them with Xcode's `xctest`, then every bundle runs its Swift Testing tests with
  SwiftPM's own `swiftpm-testing-helper`, from the toolchain of the `swift` in `executable`. On
  Linux, each test target's `<target>-test-runner` runs twice, for its XCTest tests, if the
  baseline ran any, then for its Swift Testing tests. `--filter` and `--skip` still apply to Swift
  Testing tests. Before the mutants, one such run with no mutant on must pass and run as many
  XCTest and Swift Testing tests in each bundle as the baseline did; it is the run the default
  timeout is based on. Otherwise mutants run `swift test` as before, and a line says why. So do
  they when the build is outside the project, or when the baseline ran XCTest tests and the test
  command filters tests, as only `swift test` turns `--filter` and `--skip` into XCTest's test
  names, or has `--parallel`, `--num-workers`, `--xunit-output`, `--enable-code-coverage` or
  `--experimental-xunit-message-failure`. With XCTest tests, property and example reruns, which add
  a filter, run `swift test` too, so workers don't share one build when `propertyTestFilter` is
  set. A wrapper `executable`, and Linux's native build system, which makes no runners, always run
  `swift test`. A direct run also asks each Swift Testing run for a report, which shows whether its
  tests all ended ([How a test run is classified](results-and-logs.md#how-a-test-run-is-classified)).
  - **Each worker's own `UserDefaults`, for Swift Testing tests on macOS.** The helper has no bundle
    identifier, so its tests keep `UserDefaults.standard`, and `@AppStorage` without a `store:`, in a
    domain named after the helper's file, which every worker shared, and every other `swift test` run
    on the Mac too. A test
    that wrote a fixed key could then fail another worker's tests and kill a mutant they don't check
    ([#92](https://github.com/Joseph-Cursio/SwiftMutator/issues/92)). Direct runs start the helper
    through a link beside the worker's folder, such as
    `MyPackage_mutated_worker1.swiftpm-testing-helper`, which makes that the domain, and empty it
    before each mutant's run, so no mutant sees what an earlier one wrote. The links and domains go
    at the end of the run.
  - **Still shared:** the `UserDefaults` of XCTest tests run by `xctest`, whose bundle identifier
    fixes its domain, and on Linux of every runner, whose domain is its own name in `~/.config`, as
    under `swift test` (a run with more than one worker prints a line); what the baselines and
    `swift test` runs write, a suite you open with a fixed `UserDefaults(suiteName:)`, the keychain,
    fixed temporary paths and ports (see
    [Tests that share state across workers](configuration.md#tests-that-share-state-across-workers)).
- **A default timeout:** without `mutationTestTimeout`, a mutant's test run stops after a limit
  based on how long your tests take, so a mutant that loops forever can't hang the run.
  SwiftMutator times one run of a mutant's test command with no mutant on, just after the
  baseline, and allows 5× that, once more for each worker beyond the first, and at least 20 s.
  For a SwiftPM project that run is the test bundles run directly or `swift test … --skip-build`.
  For an xcodebuild project it is `test-without-building` from `muter.xctestrun`, with no mutant
  switched on, on the first worker, after the workers' runs with no mutant on, so it doesn't pay
  for a simulator's first install and launch. For another build system, or when that run fails, it
  allows 3× the baseline, build included, and at least 10 s, or 3× a lone xcodebuild worker's run
  with no mutant on, on [a simulator of its own](configuration.md#one-worker-on-a-simulator-of-its-own), when that
  took longer: the baseline may have spread its tests over parallel testing's clones, and the
  worker tests one at a time. A timeout counts as a survivor, so if your tests set limits of their
  own, such as Swift Testing's `.timeLimit`, which is at least a minute, set `mutationTestTimeout`
  above them: otherwise a mutant that only your tests' limit would catch ends as a timeout. With
  several workers, each timeout is run again at lower load once the other mutants are tested: see
  [Timeouts are run again](configuration.md#timeouts-are-run-again).
- **Coverage with several test bundles:** Swift 6.4's build system makes a test bundle for each
  test target, which Muter's coverage step can't read, so it tested every mutant, even in code no
  test runs. SwiftMutator exports the coverage of every bundle at once, leaves out the files no
  test runs and skips the mutants in code no test runs. If coverage can't be gathered, it says
  why, and tests every mutant as before. `--skip-coverage` turns the step off. On SwiftPM, coverage
  builds with flags of its own, so the baseline after it builds again without them. That costs
  less than it sounds: SwiftMutator's copy of the project is at a new path, so its first build is
  a full one anyway. On SwiftProjectLint the coverage step took about 82 s, and the baseline with
  the timed run after it about 80 s, of which about 5–15 s was owed to coverage's flags. Building coverage in a clone of
  the copy instead saved that, but copying and removing the clone cost more, about 18 s.
- **No silent survivors from missing switches:** a mutant whose switch isn't in the code would run
  the original code, pass its tests and count as a survivor. After rewriting the copy, SwiftMutator
  reads each rewritten file back and checks that it holds every one of its mutants' IDs as a quoted
  string, and `run-without-mutating` checks a test plan's code the same way, as it may have been
  edited by hand. A gap stops the run before any test, naming the files and mutants, as does a file
  with mutants that can't be read. Under xcodebuild, a mutant whose `muter.xctestrun`, or its
  worker's `muter-worker<n>.xctestrun`, can't be written stops mutation testing, since the file
  left by the run before would switch that mutant on. These prove a switch is there, not that a
  run switched it on: [whether a mutant's code ran](running.md#whether-a-mutants-code-ran) does that.
- **xcodebuild mutant runs leave no derived data behind:** each mutant's `xcodebuild
  test-without-building` keeps its derived data in `<project>_mutated.DerivedData.noindex`, beside
  the copy, emptied before each run and removed when the run ends, and each other worker's in
  `<project>_mutated_worker<n>.DerivedData.noindex`. Muter's runs each add a folder of 3–67 MB
  to `~/Library/Developer/Xcode/DerivedData`, which nothing removes. The runs
  also pass `-collect-test-diagnostics never`, so a failing run doesn't spend seconds collecting
  diagnostics no one reads, but only when `executable` lists that option in its `-help`, which
  SwiftMutator asks once per run. Without it, as for an older Xcode or a wrapper that doesn't pass
  it on, the runs collect diagnostics as before.
- **Spotlight skips the copies:** every folder SwiftMutator makes beside the project has a name
  that ends in `.noindex`: the copy, `<project>_mutated.noindex` (`<project>_mutant.noindex` for
  `--mutant`, `<project>_plan.noindex` for a test plan), the worker clones, `<project>_mutated_worker<n>.noindex`, and the xcodebuild derived
  data folders, `<project>_mutated.DerivedData.noindex` and
  `<project>_mutated_worker<n>.DerivedData.noindex`. Spotlight skips such a folder, `.build` and
  all, while it would otherwise index each copy as the run builds and writes into it. It goes only
  by the folder's own name, so `.noindex` comes last: it would index
  `<project>_mutated.noindex_worker1`. Copying BonMot with its 406 MB `.build` beside it and building
  it, then waiting 90 s, Spotlight (`mdworker_shared`, `mds_stores`, `mds`) used 4.7 s and 7.4 s of
  CPU with the copy named `X_mutated`, and 0.9 s and 0.7 s with it named `X_mutated.noindex` (two
  alternating trials each; the copy took 2 s, the incremental build 6 s). The rest is Spotlight's
  idle level. The lock, the active-mutant files and the helper links keep the names they had, as
  `<project>_mutated.lock` and `<project>_mutated_worker1.active-mutant`. The log folder,
  `<project>_muter_logs`, keeps its name too, so scripts and CI paths that name it still work, and
  Spotlight still indexes it.
- **Boundary mutants:** `RelationalBoundary` turns `<` into `<=`, `<=` into `<`, `>` into `>=` and
  `>=` into `>` ([#102](https://github.com/Joseph-Cursio/SwiftMutator/issues/102)). A boundary
  mutant survives unless some test checks the edge value. It runs by default, beside
  `RelationalOperatorReplacement`, which gives most ordering operators two more mutants (see
  Comparisons, below), so a run has one more mutant for each one it mutates. A `--mutant` that
  gives such a place without an operator names both, so it is refused with each one listed, ready
  to paste ([Testing one mutant](running.md#testing-one-mutant)). So does a place where a
  `RelationalOperatorReplacement` constant starts or ends a condition or a Bool value, as
  `NegateConditional` and `ReplaceBooleanValue` mutate it there too under `--mutant`; give the
  operator, as the refusal lists it. As the run's operators are no longer the four an older
  SwiftMutator recorded, `--resume` and `--reuse` refuse a run it made without `--operators`. To
  continue one, name its four operators, `--operators RelationalOperatorReplacement
  RemoveSideEffects ChangeLogicalConnector SwapTernary`, with the `--force-resume` or
  `--force-reuse` that a run by another SwiftMutator needs anyway. See
  [mutation_operators.md](mutation_operators.md).
- **Negated conditions:** `NegateConditional` wraps each expression condition of `if`, `guard` and
  `while` in `!( )`, which sends the code down the other branch
  ([#106](https://github.com/Joseph-Cursio/SwiftMutator/issues/106)). It runs by default, and adds
  42% to SwiftProjectLint's mutants, of which 1 of 313 sampled timed out. While
  `RelationalOperatorReplacement` is on, a condition that is one comparison is left to that
  operator, whose constant a test can't kill without killing the negation too, and `--mutant` still
  finds such a mutant that a run without that operator reported. A run recorded before it is
  continued as above, by naming that run's operators with `--operators`. See
  [mutation_operators.md](mutation_operators.md).
- **Arithmetic and boolean literals:** `ChangeArithmeticOperator` swaps `+` and `-`, swaps `*` and
  `/`, and turns `%` into `*`, as well as their assignment forms. `FlipBooleanLiteral` turns `true`
  into `false` and back ([#111](https://github.com/Joseph-Cursio/SwiftMutator/issues/111)). Both
  run by default, and add 28% to SwiftProjectLint's mutants and 20% to SwiftCloneDetector's. As `+`
  and `+=` also join strings and arrays, they get a mutant only with a sign that their operands are
  numbers. Of 270 arithmetic mutants on those two projects, 1 didn't compile, and 9 timed out. There
  are no tiers of operators, as the numbers per operator don't call for them. A run recorded before
  these operators is continued as above, by naming that run's operators with `--operators`. See
  [mutation_operators.md](mutation_operators.md#what-each-operator-catches-and-costs).
- **Bool values:** `ReplaceBooleanValue` replaces a Bool value with `true`, and in a second mutant
  with `false`, as PIT's `TRUE_RETURNS` and `FALSE_RETURNS` do: what a function, a getter or a
  closure that writes its return type returns, and a `let` or `var`'s initial value. The tree has
  no types, so a value counts when its type is written as `Bool`, or, unless another type is
  written, when it is a comparison, `&&`, `||` or `!`. So `return items.isEmpty` in a function that
  returns `Bool`, or `let hidden = !visible`, gets mutants that no other operator gives. It runs by
  default. While
  `RelationalOperatorReplacement` is on, a value that is a comparison, under a `!` or not, is left to that operator's
  constants, as below. A run recorded before it is continued as above, by naming that run's
  operators with `--operators`, and a baseline file written before it is refused, as it records the
  run's operators (see [Failing on new survivors](ci-checks.md#failing-on-new-survivors)). See
  [mutation_operators.md](mutation_operators.md#replace-boolean-value).
- **Return values** ([#256](https://github.com/Joseph-Cursio/SwiftMutator/issues/256)):
  `ReplaceReturnValue` replaces what a function, a getter, a subscript or a closure that writes its return type
  returns with an empty value of its written return type, as PIT's `EMPTY_RETURNS`,
  `NULL_RETURNS` and `PRIMITIVE_RETURNS` do: `nil` for an optional, `[]` for an array or a set,
  `[:]` for a dictionary, `""` for a string and `0` for a number. A test that calls a function but
  never checks what comes back lets the mutant survive. The tree has no types, so a type written in
  any other way, as `some`, a typealias or a generic parameter, gets no mutant, and a Bool is
  `ReplaceBooleanValue`'s. It runs by default. A run recorded before it is continued as above, by
  naming that run's operators with `--operators`, and a baseline file written before it is refused,
  as it records the run's operators (see [Failing on new survivors](ci-checks.md#failing-on-new-survivors)). See
  [mutation_operators.md](mutation_operators.md#replace-return-value).
- **Nil coalescing** ([#257](https://github.com/Joseph-Cursio/SwiftMutator/issues/257)):
  `ReplaceNilCoalescing` replaces a nil-coalescing expression, `a ?? b`, with its fallback, `b`, so
  the code always takes the value on the right. The mutant survives unless some test gives the left
  side a value that differs from the fallback. Each link of a chain gets its own mutant, and the
  expression comes from the standard operators' precedence. A fallback that takes its type from
  where it is, as a literal, `nil`, `.zero` or a closure, is left alone where the expression is the
  whole value of a place that gives it no type, as in `let y = x ?? 0`: a `let` or `var` with no
  type written, an `if let`, a capture list, what a `for` loop goes over, and, for `nil`, `[]`,
  `[:]`, `.zero` or a closure, a member's base, as in `(x ?? []).sorted()`, or what a closure with
  no return type written gives. Elsewhere such a mutant may be left out as a build error, as
  `Array(x ?? [])` can be. A `try` or `await` that would cover no call is left alone too, and so is
  a fallback that is what the expression is assigned to, as in `one = other.one ?? one`, since
  Swift won't assign a variable to itself. It runs by default. A run recorded before it is
  continued as above, by naming that run's operators with
  `--operators`, and a baseline file written before it is refused, as it records the run's
  operators (see [Failing on new survivors](ci-checks.md#failing-on-new-survivors)). See
  [mutation_operators.md](mutation_operators.md#replace-nil-coalescing).
- **Ranges:** `SwapRangeOperator` turns `...` into `..<` and back, so a range ends one value earlier
  or later, and the mutant survives unless some test notices where it ends. Muter's `master` has an
  operator of the same name ([muter#335](https://github.com/muter-mutation-testing/muter/pull/335)),
  which swaps every range in a body. The two operators make different types, and much code takes only
  one, so here a range is swapped only where Swift takes either: what a loop goes through, a
  subscript, a pattern, what a member such as `contains` is called on, and a few calls such as
  `Array(0..<count)`. It runs by default. A run recorded before it is continued as above, by naming
  that run's operators with `--operators`, and a baseline file written before it is refused, as it
  records the run's operators (see [Failing on new
  survivors](ci-checks.md#failing-on-new-survivors)). See
  [mutation_operators.md](mutation_operators.md#swap-range-operator).
- **Comparisons:** `RelationalOperatorReplacement` gives an ordering comparison the mutants of
  Kaminski, Ammann and Offutt's sufficient set, whose tests, with `RelationalBoundary`'s, kill every
  other mutant of its operator, and an equality check both constants in place of the set's `<=` and
  `>=`. An ordering comparison's operator is swapped, `<` and `>` for `!=`, `<=` and `>=` for `==`,
  where it used to be reversed, `<` to `>`, and the comparison is replaced with a constant, `false`
  for `<` and `>` and `true` for `<=` and `>=`: `a + 1 < b` becomes `false`. An equality check is
  replaced with `true`, and in a second mutant with `false`, where `==` used to become `!=`. So each
  comparison gets two mutants where it got one, and with `RelationalBoundary`'s an ordering one gets
  three. A comparison that is a statement of its own, as Nimble's `expect(x) == 1`, one in a
  sequence with an operator of the project's own precedence, and one that holds a closure's only use
  of its highest `$` argument, as in `filter { $0 > 1 }`, get only the swap, `==` to `!=` too. While it is on,
  `NegateConditional` and `ReplaceBooleanValue` leave a comparison it gives a constant to it. A
  comparison that decides a `while` or `repeat`-`while` loop gets no constant that would keep the
  loop going until the time limit. The operator keeps its name, but nearly every one of its mutants
  changes, so a baseline file written before sees its old survivors as not tested and its new ones
  as new, and a run fails on them until a whole run writes a new file (see [Failing on new
  survivors](ci-checks.md#failing-on-new-survivors)). A triage label on one of its mutants from before matches
  no mutant now, except on an equality check's swap where it still gets one, as a statement of its
  own, and its mutants need labelling again (see [Triaging survivors](reports.md#triaging-survivors)). A
  `--resume` or `--reuse` of a run recorded before is refused, as by any other SwiftMutator; with
  `--force-resume` or `--force-reuse`, its results for this operator's mutants are tested again, as
  each one's mutation is no longer the one recorded. See
  [mutation_operators.md](mutation_operators.md#relational-operator-replacement).
- **Choosing the files** ([#115](https://github.com/Joseph-Cursio/SwiftMutator/issues/115)): the
  default excludes also leave out test doubles and helpers, `/Mocks/`, `/Stubs/`, `/Fakes/`,
  `/TestHelpers/`, `/TestSupport/`, `Mock.swift` and `Spec.swift`, and `/Snippets/` and
  `/DerivedData/`, so a project whose own code lives in such a folder finds fewer mutants. An
  `exclude` entry that starts with `!` keeps what it matches. `--exclude` adds entries for one run.
  `--files-to-mutate` takes folders, absolute paths in the project and globs as `exclude` reads them,
  keeps the excludes and the coverage filter, which it used to skip, and says which of its entries
  leave no file, which it used to drop without a word; a file named twice is mutated once. An empty
  `exclude` entry, which used to leave out every file, is refused. See
  [Choosing the files](configuration.md#choosing-the-files).
- **Time limits before the first mutant** ([#117](https://github.com/Joseph-Cursio/SwiftMutator/issues/117)):
  `buildTimeout`, which limited only the coverage run, now also limits each xcodebuild build for
  testing, each baseline run and each worker clone's, and gives the timed test run a limit from the
  baseline's time; `--build-timeout` sets it for one run. A build or baseline stopped there exits
  with 3. So does an xcodebuild project that doesn't build for testing, which exited with 255. A
  failed baseline's message lists its failed tests, up to 20, before its log. See
  [Time limits before the first mutant](running.md#time-limits-before-the-first-mutant).
- **Several reports from one run, and Markdown, Stryker and SARIF reports** ([#119](https://github.com/Joseph-Cursio/SwiftMutator/issues/119)):
  `--report format:path`, repeatable, or the `reports:` key, saves more reports beside `-f`'s, each in
  its own format, from one run or one `swift-mutator report`. `-f markdown` makes a short report for a
  GitHub job summary, `-f stryker` the JSON Stryker's report viewer and dashboard read, with every
  killing test, and `-f sarif` the SARIF GitHub code scanning reads, which follows each survivor across
  runs. See [Reports](reports.md).
- **Disable tags act once, by where they are:** the nodes that share a `// muter:disable` or
  `// muter:enable` used to take turns acting on it, so a tag beside code could silently fail,
  depending on how many nodes shared it. Now a tag beside code leaves that code off: a `disable`
  covers what it ends and what follows, and an `enable` starts after it. A `disable` or `enable` on a
  block's last statement no longer reaches its earlier statements, and a tag inside a statement now
  counts for `RemoveSideEffects` on the statements after it. So a file with such tags can find
  different mutants. See [Leaving code out](what-gets-mutated.md#leaving-code-out).
- **Directives match the word, and cover a line or a declaration:** a `muter:` directive counts only
  as the first word of a comment, of any kind: `//`, `///`, `/* */` and `/** */`. A comment that only
  mentions one, as `// TODO: muter:disable`, used to turn off the rest of the file, and one in `///`
  or `/* */` did nothing. A `disable` beside the last element of a list, or its last argument or
  case, no longer reaches the earlier ones. `// muter:disable-next-line` and
  `// muter:disable-declaration` leave out one line or one declaration, with no `muter:enable` to forget
  ([#115](https://github.com/Joseph-Cursio/SwiftMutator/issues/115)). Any of them can name the
  operators it is about, and a run warns of a name that looks misspelled. See
  [Leaving code out](what-gets-mutated.md#leaving-code-out).
- **Logging through the injected printer**, so log output can be captured and tested.

Fixes that apply to Muter are offered upstream too.
