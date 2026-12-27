# Getting started

The [README](../README.md) says how to install SwiftMutator and run it. This page says more of the
first steps: the configuration `init` writes, what to check before a long run, and the copy of your
project that a run tests in.

## Setting up

`swift-mutator init`, in the project's folder, writes `muter.conf.yml` there with the test command
it guesses; `--project-folder <path>` writes it in another folder, for the project there. It leaves
a `muter.conf.yml` that is already there as it is, and says so, unless you add `--force`. It looks
only at the top of the folder, and takes the first of:

- an Xcode workspace, or else an Xcode project: `xcodebuild` with `-workspace` or `-project` and its
  file name, `-scheme`, and `-destination`. The scheme is the one `xcodebuild -list` names after the
  workspace or project, else the only one it lists, else the first, and `init` says when it
  guessed. The destination is an iPhone simulator of the newest iOS runtime, by version, for an iOS
  project, or else the first destination `xcodebuild -showdestinations` lists for that scheme. With
  two workspaces, or no workspace and two projects, it can't tell which one runs your tests, so it
  writes nothing, and says so;
- a `Package.swift`: `swift test`;
- otherwise, an empty `executable` and `arguments` to fill in.

A workspace or project in a folder below, such as an example app's, or a dependency's in
`.build/checkouts`, isn't looked at, so a package with one gets `swift test`. A package with an
Xcode project beside `Package.swift` gets an `xcodebuild` configuration: change it to `swift`, as
below ([#261](https://github.com/Joseph-Cursio/SwiftMutator/issues/261)). Run the command it wrote
yourself, from the project's folder, and check that it runs your tests and they pass.

The file holds every key, each under a comment that says what it does and its default.
`executable` and `arguments` are set, and every other key is commented out, with its default or an
example, so that removing its `# ` sets it. For a package, it starts:

```yaml
# SwiftMutator's configuration, written by `swift-mutator init`. Keep it at the project's root, and
# commit it. A key commented out is at its default: remove its `# ` to set it. SwiftMutator's
# Docs/configuration.md says more of each key.

# The program that runs your tests, such as /usr/bin/swift or /usr/bin/xcodebuild, or a script that
# runs them. It must be set.
executable: /usr/bin/swift

# What executable is given to run the tests. With xcodebuild they must include -destination, unless
# the destination key gives it, and mutants are tested on the first one; the workspace, project,
# scheme and destination keys are added to them. They must be set.
arguments:
- test

# swift or xcodebuild, for an executable whose file name is neither, such as a wrapper script.
# Default: from executable's file name.
# buildSystem: xcodebuild
```

For an iOS app, the arguments are:

```yaml
arguments:
- -project
- MyApp.xcodeproj
- -scheme
- MyApp
- -destination
- platform=iOS Simulator,name=iPhone 17 Pro
- test
```

[Configuration](configuration.md) says more of each key. `executable` is the full path on the Mac
that ran `init`. Commit the file rather than running `init` on each machine. A run in a project
with no `muter.conf.yml` tests with what `init` would write, and says so (see
[Configuration](configuration.md)), so you can try SwiftMutator before writing one.

### Plugins and macros

Xcode asks you to trust each package plugin and macro before a build runs it, and until someone
has, xcodebuild fails the build. A run with no one at the Mac, as on CI, has no one to trust them.
`-skipPackagePluginValidation` skips that check for plugins, and `-skipMacroValidation` for macros:
the build then runs the plugins or macros without asking, so add these arguments only for packages
you trust. For an Xcode project, `init` adds each, after the scheme, when the project seems to use
what it is for, and says so:

- the plugin argument when a `project.pbxproj` names a plugin a target uses (a package product
  `plugin:<name>`), or a manifest has `.plugin(`;
- the macro argument when a `Package.resolved` names swift-syntax, which macro packages depend on,
  or a manifest has `.macro(`.

A manifest is a `Package.swift` or a version's own, such as `Package@swift-6.0.swift`. Files in
`.build` and `SourcePackages` are left out, as they are the dependencies' own. The guess can be
wrong either way: an argument for a check the build doesn't make changes nothing, and a
`Package.resolved` exists only once the packages have been resolved. For a project it missed, or a
`muter.conf.yml` written before `init` added them, add the arguments to `arguments` by hand.
`swift test` makes neither check, so a package's configuration doesn't get them.

## Before a long run

- **Warnings as errors.** A mutant can make code the compiler warns about, and with warnings as
  errors that is a build error: the mutants it is blamed on are taken out of the build, each such
  error costs a build, and one no mutant can be blamed for stops the run (see
  [Mutants that don't compile](what-gets-mutated.md#mutants-that-dont-compile)). For xcodebuild, add
  `SWIFT_TREAT_WARNINGS_AS_ERRORS=NO` to `arguments`; for `swift test`, leave `-warnings-as-errors`
  out of them.
- **Linters in the build.** Each mutated file starts with `// swiftlint:disable all`, yet a SwiftLint
  build phase still runs on every build of the copy, which costs time and can fail the build, as
  `--strict` does with a rule against blanket disables. So for xcodebuild SwiftMutator turns SwiftLint
  off in the copy's build phases, never in your project, and says which: only the command that runs
  it, `swiftlint` by name or path, or through `xcrun`, `mint run`, `swift run`, `mise exec`, `env` and
  the like, gets `: ` before it, the shell's command that does nothing and succeeds, so the rest of
  the script, such as an `if which swiftlint` guard, still runs. `:` still opens the command's
  redirections, and a `tee` after it still runs, so a report SwiftLint wrote, as with `> lint.json`,
  is left empty: a later command that reads it can fail. A phase that names SwiftLint in no command
  SwiftMutator could turn off, as one that runs it from a script of its own or a variable, is named
  as one it may still run in.
  `keepSwiftLintPhases: true`, or `--keep-swiftlint-phases` for one run, keeps them all;
  `run-without-mutating` tests a plan's copy as `mutate-without-running` left it. SwiftLint's build
  tool plugins aren't turned off, nor is any other linter: one that fails the build on style can
  fail it on a mutant's code. Turn it off for the test command, such as with a scheme of its own.
- **Code outside the project.** SwiftMutator copies only the project's folder and makes mutants
  only there. A local package that a `Package.swift` names with `.package(path: "../Shared")` or
  that an Xcode project has as a local package or as a folder, and an Xcode project or package that a
  workspace of yours references outside the folder, such as `../Other/Other.xcodeproj`, are built
  from where they are, unmutated. `run`, `mutate-without-running` and `run-without-mutating` each
  say so once, before anything is built:

  ```text
  ℹ️ Your project's build uses code outside its folder, which SwiftMutator doesn't copy, so it is built from where it is and gets no mutants:
    ../Other/Other.xcodeproj
    ../Shared
  Mutants are made only in the folder SwiftMutator runs in. To mutate that code too, run SwiftMutator from a folder that holds both, such as your repository's root, with arguments naming the project there, or move the code into the project.
  ```

  With `swift test`, a local package that a `Package.swift` names but doesn't use, as in an `if` that
  isn't taken, is left out, unless SwiftMutator [can't tell](partial-runs.md).

  To mutate that code too, run SwiftMutator from a folder that holds both, with `muter.conf.yml`
  there and `arguments` naming the project in it, such as `--package-path App` for `swift test` or
  `-workspace App/App.xcworkspace` for xcodebuild. The copy is then of that whole folder. Only
  literal paths are followed, and the projects outside the folder that a workspace references aren't
  read in turn. Of a workspace or project git ignores, only the packages are said, and only if
  xcodebuild opens it, or a wrapper script may: one at the top of the folder, one whose path is one
  of its `arguments`, alone or after a `=`, or a project that one of those, or a workspace or
  project git doesn't ignore, opens.

  An absolute path names the same folder from the copy, so code in the project that a workspace or
  manifest names by one, such as a workspace reference to your own `.xcodeproj` with the location
  "Absolute Path", is built from your project too, and every mutant in it survives. The run warns of
  it once, with `⚠️ Your project names code in its own folder by an absolute path`. Name it by a
  relative path instead.
- **UI tests.** Every mutant runs the whole test command, so slow tests make a slow run. Start with
  the unit tests: a scheme or test plan without UI tests, `-skip-testing:` in xcodebuild's
  `arguments`, or `--skip` in `swift test`'s.
- **The score.** 100% is rarely reachable: some survivors no test can kill. Label them rather than
  chase them (see [Triaging survivors](reports.md#triaging-survivors)).

## The copy a run tests in

A run tests in a copy of the project beside it, `<project>_mutated.noindex`, so a project has one
run at a time. `run` locks `<project>_mutated.lock`, and `mutate-without-running` and
`run-without-mutating` their plan's copy's lock (below), before they read, remove, copy or test
anything there. One started while another holds the lock is refused, naming the process that holds it and the folder it runs in
when the lock file shows them, and leaves everything as it was. The lock has the name it had
before the copy's name ended in `.noindex`, so an older SwiftMutator, running in
`<project>_mutated`, and this one exclude each other too. This one names the older run's folder,
`<project>_mutated`, but an older one it refuses names its own, not `<project>_mutated.noindex`.
It exits with status 6: run the same command again once that run has ended. A
[test plan](running.md#test-plans) has a copy of its own, `<project>_plan.noindex`, locked by
`<project>_plan.lock`, as [`run --mutant`](running.md#testing-one-mutant) has
`<project>_mutant.noindex`, so a run of the project and a run of its plan don't exclude each other,
and neither removes the other's copy. The lock goes when SwiftMutator exits, however it exits, so it never needs clearing; the
file stays, made with the permissions your umask gives new files, so anyone who can remove the copy
can lock it.
