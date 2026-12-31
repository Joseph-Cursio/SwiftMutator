# What gets mutated

## Mutants outside function bodies

Every mutant is a branch of a switch around a copy of its code, usually its statement list. A file's top level can't
hold one: an `if` around an `import` or a type doesn't compile, and SwiftMutator adds an `import` of Foundation to a
file without one, as a switch needs it. So the switch goes around less:

| Code | What the switch goes around |
|---|---|
| A stored property's or a global's initial value: `static let isLarge = size > 1` | The value, as an `if` expression, or as an `if` expression in a closure called on the spot when the value or a type around it has an attribute, which may be a macro that copies the value into a call, as `@State` does |
| A default argument: `func load(retry: Bool = count > 1)` | The value, as an `if` expression in a closure called on the spot, since a default argument can't be an `if` expression |
| A statement in a `main.swift`: `if count > 1 { … }`, `total = count > 1 ? 1 : 2`, or a `guard` with neither `let` nor `case` | The statement |

A `#if` isn't a scope, so a name its clause declares is there after the `#endif`, and a `defer` in it runs at the end of
the code around the `#if`. A switch inside the clause would end both early. So when the clause holds a declaration, a
`defer`, another `#if`, a macro by itself other than `#warning` and `#error`, or a `guard` with a `let`, a `case` or an
`#available`, the switch goes around the code the `#if` is in. When that code is a file's top level, the switch goes
around one statement or value of the clause, as above.

Your tests see the same code either way: the original branch holds the code as it was, and each mutant's holds it with
the one change. An initial value that is a macro alone, such as `#Predicate { $0 > 1 }`, in parentheses or not, is
returned from each branch of a closure called on the spot, as a macro can't be a branch's value by itself. A function or
a getter whose value is a macro alone, or one alone in a clause of a `#if`, returns it from each branch too, unless it is
marked `@…Builder` or gives an array. So does a closure, but for a `#if` in one whose type isn't written.

Coverage says less about this code. Swift's coverage has a region for an instance property's initial value, and for the
right-hand side of `&&`, `||` or `??` anywhere, but none for the rest of a global's or a `static` property's value, or
of a default argument. So it can't show that a test never reached those, and their mutants are tested either way. One
no test reaches is [not covered](running.md#whether-a-mutants-code-ran), and counts against the score, so `// muter:disable` or `exclude` can leave out a default that
is there for callers your tests aren't. Two more things follow:

- A file with nothing but such values is named by no coverage data. SwiftMutator keeps it when a file the data does name
  shares its folder, or a folder inside or around it, as that looks like a target the tests ran. Other such files are
  left out with the rest of what the tests don't reach, as a file at 0% is, however many values it has.
- A SwiftPM test doesn't run an executable's `main.swift`, so with coverage that file reads 0% and is left out. Its
  statements are mutated with `--skip-coverage`, or when tests do run it.

Some code still has nowhere to put a switch, and its mutants are dropped:

- a macro that is a statement or a declaration by itself at a file's or a type's top level, such as `#Preview { … }`,
  which can declare anything;
- an attribute's arguments, as in `@Wrapper(limit > 1) var value`;
- a `guard let` or `guard case` at a file's top level, which may bind a name the code after it uses;
- a value that starts with `#line`, which a branch would read as a directive;
- the default of a parameter of a non-escaping function type, which a closure's result can't convert to. A typealias of
  one is followed when the same file declares it, at its top level or in the type or an extension of it. Behind one from
  another file, or one a type inherits, such a mutant is a build error;
- the code of a closure with a postfix `#if` in its capture list, after a value it captures, as swift-syntax misreads
  where such a closure starts;
- a closure in a body of a `some` type that has mutants of its own, and a closure passed to what looks like a type's
  initializer, `VStack { … }`, in a value that has mutants of its own and a type left open. The closure may be a result
  builder's, and a nested switch in one gives a branch of the `if` expression around it another type. SwiftMutator goes
  by the shape of the code:
  - A builder's own body takes nested switches, so nothing is dropped there. That is one marked `@…Builder`, a `body`
    that isn't a widget's, and, in a type or extension that names the protocol, a `ViewModifier`'s `body(content:)`, a
    `PreviewProvider`'s `previews` and the `makeBody(configuration:)` of one of SwiftUI's styles. A style protocol of
    your own counts only if you mark the function. A `return` turns the builder off, so then they are dropped.
  - A closure that can't change the type keeps its mutants: one that returns its value with a `return` or has its result
    type written; one in an `AnyView` or a condition; one passed to a call that is a statement by itself; and one that
    is run for what it does. SwiftMutator knows those by SwiftUI's names, such as a `Button`'s, a `task`, an `onAppear`
    or an `onDismiss:`. If a view builder of your own has one of these names, its mutants can become build errors.
  - A closure is dropped after all when what it's passed to must have the type of something else, as in a ternary, an
    array or an assignment.
  - In a closure with a `return` of its own, as a `GeometryReader`'s can have, only the closures passed to a type or to
    one of SwiftUI's builder methods, such as `overlay`, are dropped.
  - A value's type is left open when none is named, or it is a `some` type, a generic parameter, or a type named by the
    initializer's name alone, as in `let row: VStack = VStack { … }`. The code doesn't show whether that is generic, so
    with one that isn't the mutants are dropped as well.
- a body of a `some` type whose value can have a type declared in it: a local `struct`, or a local function or variable
  of a `some` type, as in `func title() -> some View { … }; return title().disabled(count > 1)`. Each branch of the
  body's switch would declare a type of its own, and they have to give one. SwiftMutator follows the names from the
  declaration to the value, but not through a string, a comparison, a condition, an `AnyView`, or a member whose type is
  plain, such as `isEmpty` or a property the local type declares as a `String`, nor through `Text(…)` or `String(…)`.
  It can't work out types, so it drops some mutants that would have compiled: writing a variable's type, as in
  `let total: Int = …`, keeps those.
  - The mutants nested in such a body, in the local function or a closure, stay, unless the value they help to give may
    have to share its type with another: the body has more than one `return`, or they are in a part of a ternary, an
    array, an `if` or a `switch`, or in a statement before the `return`, as in `let row = HStack { … }`. All of them stay
    in a builder's own body.

Discovery ends with how many it dropped, `--verbose` lists each one, and the results file's header records the count as
[`mutantsDropped`](results-file.md#header). With `--changed-lines`, only those on changed lines count. A `--mutant`
run says nothing about them, and `--sample` and `--shard` count them for all the code discovery looked at, since a sample
or a shard can't hold a mutant that was dropped.

```text
ℹ️ SwiftMutator left out 3 mutants with nowhere to put a switch, so no report covers them. --verbose lists them.
```

## Code an `#if` leaves out

No operator mutates the condition of a `#if` or `#elseif`, as such a mutant would change which
branch compiles, and a branch written for another platform may not build. The code inside the
clauses is mutated as any other is, but for what the build leaves out.

A mutant in code the build doesn't compile can never be killed, and would count as a survivor. So discovery evaluates
each `#if` against the build the run tests, and drops the mutants in the branches it leaves out. Coverage does some of
this too, but it has no record of a whole declaration in an `#if`, and none at all with `--skip-coverage`.

SwiftMutator works out what the build compiles with from the build itself, so an iOS Simulator run mutates `#if os(iOS)`
and drops `#if os(macOS)`:

| Asked | `swift test` | `xcodebuild` |
|---|---|---|
| `os`, `arch`, `targetEnvironment` | This machine, unless `--triple`, `--arch`, `--swift-sdk`, `--destination` or `--sdk` builds for another | `-showBuildSettings`, which follows `-destination` |
| Custom conditions, such as `DEBUG` | `DEBUG` in a debug build, `SWIFT_PACKAGE`, each target's `.define`s and `-D` flags in `unsafeFlags`, and `-Xswiftc -D` in `arguments` | `SWIFT_ACTIVE_COMPILATION_CONDITIONS` and the `-D` flags in `OTHER_SWIFT_FLAGS` |
| `canImport` | The SDK's modules | The SDK's modules |
| `compiler(…)` | What the same `swift --version` says, unless `--toolchain`, `--toolset`, a Swift SDK or `SWIFT_EXEC` picks another compiler | What `swiftc --version` in the targets' `TOOLCHAIN_DIR` says, with Xcode's own toolchain and no `SWIFT_EXEC` or `-toolchain` |
| `swift(…)` | The language mode every target builds in: its `swiftLanguageMode`, else the latest of the package's `swiftLanguageModes`, else its tools version's, which a plugin always builds in | The `SWIFT_VERSION` every reported target and every build file in the project sets |
| `_pointerBitWidth(…)`, `_endian(…)` | The architecture | The architectures |

A Swift package's scheme under xcodebuild has no build settings to report, so its conditions come from its manifest, as
for `swift test`, with `Xcode` set besides, the platform and SDK of `-destination`, the configuration of
`-configuration`, which `arguments` must give, and the `swift` of the same Xcode. That holds only where nothing else can
set what the build compiles with: `executable` is `/usr/bin/xcodebuild` or an Xcode's own, not a script that runs it,
there's no project or workspace beside the manifest, no build setting or `-xcconfig` in `arguments`, and no
`XCODE_XCCONFIG_FILE`, `OTHER_SWIFT_FLAGS`, `SWIFT_ACTIVE_COMPILATION_CONDITIONS`, `SWIFT_VERSION`, `ARCHS` or `SDKROOT`
in the environment. Otherwise its `#if`s are left to coverage, as they were before. A package with a macro or a plugin
gets the destination's platform only for the Mac itself, as Xcode builds those for the Mac whatever the destination.

Whatever it can't tell, it leaves alone: the branch keeps its mutants, and coverage can still filter them out as before.
So what it can't work out doesn't cost you code your build compiles. These stay undecided:

- `_compiler_version(…)`, `_hasAtomicBitWidth(…)`, `hasFeature(…)`, a feature check such as `$AsyncAwait`, and
  `hasAttribute(…)`, and `canImport` of a submodule or with a version;
- `compiler(…)` where the compiler can't be told, as above, or with xcodebuild, a build file SwiftMutator didn't read
  may pick it, and `_pointerBitWidth(…)` in a build for a 32-bit architecture, whose macros are built for the 64-bit
  machine that builds;
- `swift(…)` where the compiler can't be told, or isn't a Swift 6 one, whose modes SwiftMutator knows; where targets
  build in different modes, or one's can't be told, as when a flag or a trait sets it; and with xcodebuild, in a
  project that holds a package, whose targets' modes its manifest sets, or where a build file SwiftMutator didn't
  read may set one, as an `.xcconfig` outside the project, even one `-xcconfig` or `XCODE_XCCONFIG_FILE` names;
- `canImport` of a module in no SDK, which may be a package's, and any `canImport` in a Mac Catalyst build;
- `arch(…)` in a build for several architectures, as a generic destination is, unless it is none of them, and in a
  package's scheme under xcodebuild, unless `-destination` names one with `arch=`;
- a condition only some targets set. SwiftPM says which targets compile each file, so there it's only those targets'.
  After the coverage run, xcodebuild says too, in the list of files each target compiled that the build leaves in
  derived data, so a file only reported targets compiled has only theirs. A file another target compiled too, as a
  framework the app embeds or a local package, has all the targets xcodebuild reports, for the test bundles and for
  the scheme, as does every file with `--skip-coverage`, or where something can compile files out of the lists' sight:
  intermediate files outside derived data, a setting for an architecture or build variant, another project, a target
  an external tool builds, a script that runs the compiler or another build, or one SwiftMutator can't read, or a
  build configuration file outside the project, even from `-xcconfig` or `XCODE_XCCONFIG_FILE`. A list an earlier
  run left in the mutated copy's derived data, of another configuration or a target since renamed, counts as another
  target's until that folder is deleted;
- with xcodebuild, a condition no reported target sets but that a `project.pbxproj`, `.xcconfig` or package manifest in
  the project, or a `NAME=value` setting of the test command or an environment variable one of those names, names,
  as it may be set for a target that wasn't reported, except in a file only reported targets compiled; any condition
  no reported target sets where a build file SwiftMutator didn't read may set one for such a target: an `.xcconfig`
  outside the project, or one whose path it can't follow, even one `-xcconfig` or `XCODE_XCCONFIG_FILE` names, or a
  project or package outside it, or one it can't place, that a workspace or project references; any condition no
  reported target sets where a setting the conditions come from may put one together, as `EDITION_$(EDITION)` or
  `$(NAME:upper)` does, or refers to one Xcode sets for each target, as `-D$(TARGET_NAME)` does; and any other
  `SWIFT_` condition, as Xcode sets `SWIFT_PACKAGE` for a local package's code;
- with SwiftPM, a package's traits, and a `.define` that a trait enables;
- a condition that holds any of these, even where its other part settles the answer, as `os(iOS) && SOME_TRAIT` does
  for macOS. Only a `canImport` on the right of such a part is passed over, as in `os(iOS) && canImport(SomePackage)`,
  or anything if that part is a `compiler(…)` or `swift(…)` check, as in `compiler(<6) && SOME_TRAIT`.

A later clause can still be decided after an undecided one: after `#if canImport(SomePackage)`, an `#elseif os(iOS)` is
left out of a macOS build, and an `#elseif os(macOS)` rules out the `#else` after it.

`canImport` reads a module that only another platform's SDK has as absent, so a package of yours named after one, say
`CarPlay` on macOS, would have its `canImport` branch read as left out.

If the conditions can't be read at all, as for a test command that isn't `swift`, a Swift package's scheme under
xcodebuild whose manifest can't say what it builds with, or `-xctestrun`, SwiftMutator says so and every branch keeps
its mutants:

```text
ℹ️ SwiftMutator couldn't tell which `#if` branches the build compiles: xcodebuild reported no build settings.
Every branch keeps its mutants, unless coverage shows that the build left it out.
```

Otherwise discovery ends with how many it dropped, `--verbose` lists each one, and they count towards
[`mutantsDropped`](results-file.md#header), as those [with nowhere to put a switch](what-gets-mutated.md#mutants-outside-function-bodies)
do. Code under `// muter:disable` isn't counted. A mutant in such a branch no longer exists for `--mutant` to name.

```text
ℹ️ SwiftMutator left out 15 mutants in `#if` branches this build doesn't compile, so no report covers them. --verbose lists them.
```

## Mutants that don't compile

All of a run's mutants are compiled into one build, so one that doesn't compile would fail the build
of all the others. A mutant can fail to compile where the rewrite is right: `<` to `<=` on a type that
defines only `<`.

So when a run's baseline fails to compile, SwiftMutator matches each error in a rewritten file to the
mutants at fault, writes the file again without them, and builds again, until the build passes, no
mutant can be blamed, or 20 builds have failed:

```
🔁 The build failed where 1 mutant is, so SwiftMutator is building again without it.
💾 SwiftMutator saves each mutant's result as it finishes, in /Users/me/Foo_muter_logs/…/results.jsonl
⚠️ 1 mutant doesn't compile, so SwiftMutator took it out of the build, and won't test it. The score leaves it out, the reports list it as a build error, and --resume tries it again:
  Sources/Foo/Version.swift:9:19 RelationalBoundary (changed < to <=): binary operator '<=' cannot be applied to two 'Version' operands
```

- **What it records.** Each one is a build error, in the results file and in every report, with a log
  of its own that gives the compiler's error. Its tests never ran, so it counts for neither the score
  nor the 5 build errors in a row that stop a run. The run ends by saying how many there were. A
  file whose every mutant was a build error has no score in the reports' file tables, which show
  "none", and the JSON report leaves out its `mutationScore`.
- **Which mutants it blames.** An error in a mutant's own code takes out that mutant. An error on a
  list of mutants as a whole takes out the list. An error elsewhere, such as a missing `return`, takes
  out the mutants around it that remove a statement, and if it stays, the other mutants of the
  function, accessor or closure around it, or if it has none, of its file. The warning says how many
  went with others, and may compile, and `--fail-under` counts those as not killed. The compiler can report one error of many per build, and each
  build takes time, so after 5 failed builds errors are blamed on the code around them, and after 10
  on their files.
- **Result builders without `buildEither`.** A switch is an `if` with an `else`, which a result
  builder takes only if it has `buildEither`. SwiftUI's builders do, but a project's own may not:
  "closure containing control flow statement cannot be used with result builder". Which builder a
  closure gets can't be told from its code, so the build finds out. When the closure holds one
  expression, SwiftMutator then switches it in a closure called on the spot, which the builder takes
  as one expression, and builds again with its mutants still in:

  ```
  🔁 The build failed where a result builder can't take an `if`, so SwiftMutator is building again with the switch of 3 mutants in a closure called on the spot.
  ```

  A closure of more than one expression, or one that reads `$0`, can't be switched that way, so its
  mutants are taken out.
- **Generic code that names no `some` type.** A switch in a builder's closure changes the type of what it builds, and
  the code doesn't always show that this matters: a function that returns `Button<Text>`, or a value made by a generic
  function, `let row = stack { … }`. Such a mutant is taken out, at times with those of the code around it. Returning
  `some View` instead of `Button<Text>` avoids it.
- **Copies in closures that don't compile.** What the code can't show, such as a value a call sends to
  another isolation domain from a closure, is a compile error in the closures that hold a list's copies
  (see [When the baseline crashes](running.md#when-the-baseline-crashes)). An error in the closure that holds the
  code as it was, around the function, or in at least half of the copies, switches that list in an
  `if`/`else if` chain instead, and the build runs again with its mutants still in:

  ```
  🔁 The build failed in the closures that held copies of mutated code, so SwiftMutator is building again with 2 mutants switched in an if/else chain instead.
  ```

  An error in fewer of the copies is those mutants' own, and takes them out.
- **What still stops a run.** An error in a file with no mutants left, in a file SwiftMutator didn't
  rewrite, or in an `import`, is your project's own: the run stops as it would have, exiting with 3,
  with the log of the last build. Earlier SwiftMutators exited with 255 for xcodebuild. An error in the code SwiftMutator adds
  to a file, a switch's condition or the environment it reads, stops the run too. No mutant is to
  blame for it, and it is a bug in SwiftMutator: please report it. So does a 21st failed build, which
  can take a project with mutants that don't compile in very many files: leave those files out with
  `--files-to-mutate` or `exclude`, or their operators with `--skip-operators`.
- **The failed builds' logs** are in the run's log folder, as `failed build 1.log` and so on. The
  last build's is too, as `baseline run.log` when it was a baseline.
- **Resuming.** `--resume` tests build errors again, so each session finds these mutants again, which
  costs the failed builds again, even with nothing else left to test.
- **Test plans.** A test plan's run tests its copy as it is, and stops at a compile error: fix it in
  the copy, or make the plan again without its operator (`--skip-operators`). See
  [The test plan](test-plan.md).
- **Limit.** Under `-diagnostic-style=llvm` the compiler doesn't count a lone carriage return as a
  line break, so in a file that has any, an error can be blamed on the wrong mutants. They are still
  reported as build errors.

If every mutant fails to compile, nothing is tested, and a run with a threshold fails. A run with none
exits with 0, as a finished run does, having said it tested nothing. The plain, HTML, Markdown
and Xcode reports then show "none" for the score, the JSON report has no `globalMutationScore` and
`summary.json` no `mutationScore`, and the Xcode format lists the warning as an issue.

## Leaving code out

A comment that starts with a `muter:` directive leaves code out of a run:

```swift
// muter:disable-declaration
func render() {          // render and all it holds are left out
    draw()
}

func update() {
    // muter:disable-next-line
    cache.removeAll()    // this line is left out
    recompute()          // this one is mutated
}

// muter:disable
func a() { … }           // left out, as is everything up to the muter:enable
// muter:enable

// muter:disable-next-line SwapTernary, RemoveSideEffects: only a log message
log(isOn ? "on" : "off") // only these two operators' mutants are left out
```

- `muter:disable-declaration` leaves out the declaration it is above, past any doc comment, attribute
  (a `#if` of attributes too) or modifier between them: a function, initializer, type, extension,
  property, subscript, accessor, enum case or `#if`. Above anything else, it leaves out the statement,
  `switch` case, element or argument that starts there. Beside code, it leaves out the declaration
  that starts the line, a multi-line string's first line included.
- `muter:disable-next-line` leaves out the mutants on the line after the comment's own, beside code
  or not: those whose code starts there, and those reported there, as a ternary's swap is at its end,
  and a changed `&&`, `||` or comparison operator that starts a line is on the line above.
  A later link of a ternary chain goes by the line of its `?` alone. A blank line after the comment
  leaves out nothing.
- `muter:disable` leaves out what follows, until a `muter:enable` or the end of the file. Beside code,
  a `disable` also covers the whole statement, member, element or argument it ends, whatever is turned
  back on inside, and an `enable` starts after the code it's beside. Beside a line that opens a block,
  as `if ready { // muter:disable`, it ends none, so that line stays in. Each value of
  `let a = 1, b = 2` is an element of its own, and so is each statement of a `switch` case. Of several
  together, the last one decides.

To leave out only some [operators](mutation_operators.md)' mutants, name them right after any of these
words, as reports and `--operators` do, with commas or spaces between them:

- The names end at a colon, or at the first word that isn't an operator's name, and the rest is a
  reason. With no name there, the comment is about every operator.
- `muter:enable` can name operators too, and turns only those back on. Without names it turns every
  operator back on, those a `muter:disable` named included. For each operator, the last comment about
  it decides.
- A misspelled name counts as the start of the reason, so `// muter:disable SwapTernery` leaves out
  every operator's mutants. A run warns of a word that close to an operator's name, with its file and
  line.
- Some operators leave a mutant to another that does the same job: `NegateConditional` and
  `ReplaceBooleanValue` leave comparisons to `RelationalOperatorReplacement`, for one. Naming only the
  other brings those mutants back, so name both to leave out both.

A directive is the comment's first word, so `// muter:disable because it's generated` counts, and
`// see muter:disable` or `// muter:disabled` doesn't. Any kind of comment works: `//`, `///`,
`/* */` and `/** */`. Code a directive leaves out has no mutants, and isn't counted among those
dropped. A file is left out by [`exclude`](configuration.md#choosing-the-files).
