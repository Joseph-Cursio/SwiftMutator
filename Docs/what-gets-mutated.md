# What gets mutated

## Mutants outside function bodies

Every mutant is a branch of a switch around a copy of its code, usually its statement list. A file's top level can't
hold one when it has a declaration: an `if` around an `import` or a type doesn't compile. So the switch goes around
less:

| Code | What the switch goes around |
|---|---|
| A stored property's or a global's initial value: `static let isLarge = size > 1` | The value, as an `if` expression, or as an `if` expression in a closure called on the spot when the value or a type around it has an attribute, which may be a macro that copies the value into a call, as `@State` does |
| A default argument: `func load(retry: Bool = count > 1)` | The value, as an `if` expression in a closure called on the spot, since a default argument can't be an `if` expression |
| A statement in a `main.swift` with an `import`: `if count > 1 { … }`, `total = count > 1 ? 1 : 2`, or a `guard` with neither `let` nor `case` | The statement |

Your tests see the same code either way: the original branch holds the code as it was, and each mutant's holds it with
the one change. An initial value that is a macro alone, such as `#Predicate { $0 > 1 }`, is returned from each branch of
a closure called on the spot, as a macro can't be a branch's value by itself.

Coverage says less about this code. Swift's coverage has a region for an instance property's initial value, and for the
right-hand side of `&&`, `||` or `??` anywhere, but none for the rest of a global's or a `static` property's value, or
of a default argument. So it can't show that a test never reached those, and their mutants are tested either way. One
no test reaches is [not covered](../README.md#whether-a-mutants-code-ran), and counts against the score, so `// muter:disable` or `exclude` can leave out a default that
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
- the default of a parameter of a non-escaping function type, which a closure's result can't convert to;
- a block nested in a `some` body that has mutants of its own, and a closure passed to what looks like a type's
  initializer, `VStack { … }`, in a value that has mutants of its own and no type of its own named. In each, a nested
  switch could give one branch of the `if` expression around it another type.

Discovery ends with how many it dropped, `--verbose` lists each one, and the results file's header records the count as
[`mutantsDropped`](results-file.md#header). With `--changed-lines`, only those on changed lines count. A `--mutant`
run says nothing about them, and `--sample` and `--shard` count them for all the code discovery looked at, since a sample
or a shard can't hold a mutant that was dropped.

```text
ℹ️ SwiftMutator left out 3 mutants with nowhere to put a switch, so no report covers them. --verbose lists them.
```

## Code an `#if` leaves out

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
- with SwiftPM, a package's traits, and a `.define` that a trait enables.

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
