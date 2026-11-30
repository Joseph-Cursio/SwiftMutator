"""The slow acceptance tier's checks: reads SwiftMutator results files, builds the reference from whole runs, and
compares a run with it. Run as `python3 -I verdicts.py <command> ...`; each command exits 1 when its check fails.

A results file is read as SwiftMutator reads it (Docs/results-file.md): in order, a `mutant` line setting its key's
result and a `retired` line dropping the keys it lists, so the results left are those the run stands by.
"""
import argparse
import collections
import json
import os
import re
import statistics
import subprocess
import sys
import types

FORMAT_VERSIONS = {1, 2, 3, 4}
VERDICTS = {"failed": "killed", "runtimeError": "killed", "passed": "survived", "timeout": "timedOut"}
# Signals a stopped run's test process can end by, and the shell's 128 + n form of them: a run recorded with one of
# these was cancelled, not tested.
STOP_STATUSES = {2, 9, 15, 130, 137, 143}
# The target's tests now and then hang, or slow down past the time limit, under some random mutant: a run may differ
# from the reference by this many timeouts alone. Any other difference fails at once.
MAX_TIMEOUT_FLIPS = 3
# SwiftMutator's own excludes, as Sources/muterCore/MutationSteps/SourceFileExcludes.swift lists them, `alwaysExcluded`
# then `excludedByDefault`; a selftest keeps the two the same. The tier's EXCLUDES keep nothing with a `!` entry.
DEFAULT_EXCLUDES = ["/.swiftpm/", "/.build/", "/muter_tmp/",
                    "/Package.swift", "/Package@swift-", "/Build/", "/DerivedData/", "/Carthage/", "/Pods/", "/fastlane/",
                    "/Spec/", "/Tests/", "Tests.swift", "Spec.swift", "/Mocks/", "/Stubs/", "/Fakes/", "/TestHelpers/",
                    "/TestSupport/", "Mock.swift", "/Snippets/"]
# Under a minute, a time measured in whole seconds gives no ratio worth reading, and `since-nothing`'s is 0.
MINIMUM_TIMED_SECONDS = 60


class Results:
    """A results file's headers, end lines and the results it stands by, by key."""

    def __init__(self, path):
        self.path = path
        self.headers, self.ends, self.retired = [], [], collections.defaultdict(list)
        self.latest, self.lines = {}, []
        with open(path) as file:
            for text in file:
                try:
                    record = json.loads(text)
                except ValueError:
                    continue  # A line a stopped run left half-written.
                kind = record.get("kind")
                if kind == "header":
                    if record.get("formatVersion") not in FORMAT_VERSIONS:
                        sys.exit(f"{path}: formatVersion {record.get('formatVersion')} isn't one this reads")
                    self.headers.append(record)
                elif kind == "mutant":
                    self.lines.append(record)
                    self.latest[key(record)] = record
                elif kind == "retired":
                    for retired in record.get("keys", []):
                        self.retired[record["session"]].append(key(retired))
                        self.latest.pop(key(retired), None)
                elif kind == "end":
                    self.ends.append(record)

    def session_lines(self, session):
        return [line for line in self.lines if line["session"] == session]


def key(record):
    return f"{record['path']}:{record['line']}:{record['column']}:{record['mutationOperatorId']}:{record.get('occurrence', 0)}"


def place(record_key):
    """A key without its occurrence: what `ResumePlan` counts repeats of."""
    return record_key.rsplit(":", 1)[0]


def verdict(record):
    """SwiftMutator's verdict: a survivor whose code it saw didn't run (`activated: false`) is not covered, as its
    reports count it, though the line says `passed`. A line that doesn't say stays a survivor."""
    if record["outcome"] == "passed" and record.get("activated") is False:
        return "notCovered"
    return VERDICTS.get(record["outcome"], record["outcome"])


def mutation(record):
    snapshot = record.get("snapshot") or {}
    return {"before": snapshot.get("before"), "after": snapshot.get("after")}


def load_json(path):
    with open(path) as file:
        return json.load(file)


def allowlist(path):
    return load_json(path).get("mutants", {}) if path else {}


def fail(problems, title):
    if problems:
        print(f"FAIL {title}: {len(problems)}")
        for problem in problems[:60]:
            print(f"  {problem}")
        if len(problems) > 60:
            print(f"  … and {len(problems) - 60} more")
    return 1 if problems else 0


def timeout_only(verdicts):
    """Whether verdicts differ only by timeouts: without them, at most one verdict is left."""
    return len(set(verdicts) - {"timedOut"}) <= 1


def timeouts_not_rerun(run):
    """The keys of the timeouts a finished session on more than one worker left without running them again at lower
    load, which it does before it ends: each session's workers from the last header of its number, as SwiftMutator
    reads them."""
    workers = {header["session"]: header.get("workers", 1) for header in run.headers}
    finished = {end["session"] for end in run.ends if end.get("reason") == "finished"}
    return sorted(k for k, record in run.latest.items()
                  if record["outcome"] == "timeout" and not record.get("rerun")
                  and record["session"] in finished and workers.get(record["session"], 1) > 1)


def operators(run):
    """The operators a run mutated with, as its first header records them, sorted."""
    return sorted(run.headers[0].get("operators") or []) if run.headers else []


def operator_problems(run, reference):
    """One problem when a run mutated with other operators than the reference's: every mutant would differ, so it
    names the cause once, ahead of them."""
    expected = reference.get("operators")
    if expected is None:
        return ["the reference records no operators: it was made before they were pinned, so make it again"]
    found = operators(run)
    if found == expected:
        return []
    added, dropped = sorted(set(found) - set(expected)), sorted(set(expected) - set(found))
    return [f"the run mutated with other operators than the reference's (added {added}, missing {dropped}): "
            "the target's OPERATORS changed, so make a new reference"]


def unfinished(run):
    """Why a run can't stand for a whole run: its last session didn't finish, or left timeouts it never ran again."""
    problems = []
    last = run.headers[-1]["session"] if run.headers else None
    ending = next((end for end in reversed(run.ends) if end.get("session") == last), None)
    if not ending or ending.get("reason") != "finished":
        problems.append(f"the last session ended {ending.get('reason') if ending else 'without an end line'}")
    return problems + [f"{k}: a timeout its session never ran again at lower load" for k in timeouts_not_rerun(run)]


def killers(record):
    return ", ".join(f"{test.get('name')} ({test.get('location')})" for test in (record.get("killedBy") or [])[:3])


# MARK: - reference

def command_reference(args):
    """The majority verdict of each mutant over whole runs, with its mutation. Refuses runs that discover different
    mutants or mutations, and verdicts the runs disagree on that the allowlist doesn't explain, unless they differ
    only by a minority of timeouts or by a timeout of the majority's."""
    runs = [Results(path) for path in args.runs]
    keys = [set(run.latest) for run in runs]
    pinned = sorted(set(args.operators)) if args.operators is not None else None
    problems = [f"{run.path} mutated with {operators(run)}, not {pinned} as the target pins"
                for run in runs if pinned is not None and operators(run) != pinned]
    # A run a check would refuse can't vote either.
    problems += [f"{run.path}: {problem}" for run in runs for problem in unfinished(run)]
    problems += [f"{run.path} mutated with {operators(run)}, unlike {runs[0].path}'s {operators(runs[0])}"
                 for run in runs[1:] if operators(run) != operators(runs[0])]
    # Skipped tests or workers that differ make verdicts differ for no reason a mutant gives.
    problems += [f"{run.path} ran with another configuration than {runs[0].path}" for run in runs[1:]
                 if run.headers and runs[0].headers and run.headers[0].get("configuration") != runs[0].headers[0].get("configuration")]
    for run, found in zip(runs[1:], keys[1:]):
        if found != keys[0]:
            problems.append(f"{run.path} discovers {len(found ^ keys[0])} mutants unlike {runs[0].path}'s")
    explained = allowlist(args.allowlist)
    mutants, tolerated = {}, []
    for record_key in sorted(keys[0]):
        records = [run.latest[record_key] for run in runs if record_key in run.latest]
        mutations = {json.dumps(mutation(record), sort_keys=True) for record in records}
        if len(mutations) > 1:
            problems.append(f"{record_key}: the runs made different mutations {sorted(mutations)}")
        counts = collections.Counter(verdict(record) for record in records)
        majority, votes = counts.most_common(1)[0]
        if len(counts) > 1 and record_key not in explained:
            if timeout_only(counts) and votes * 2 > len(records):
                tolerated.append(f"{record_key}: {dict(counts)}")
            else:
                problems.append(f"{record_key}: the runs disagree {dict(counts)}, and the allowlist doesn't explain it")
        mutants[record_key] = {"verdict": majority, **mutation(records[0])}
    for line in tolerated:
        print(f"  timeouts only, the majority's verdict kept: {line}")
    # What a check of each run against this reference would count as timeout flips, against MAX_TIMEOUT_FLIPS.
    for run in runs:
        flips = sum(verdict(record) != mutants[k]["verdict"] and timeout_only({verdict(record), mutants[k]["verdict"]})
                    for k, record in run.latest.items() if k in mutants and k not in explained)
        print(f"  {run.path}: {flips} timeout flips against the majority (a check allows {MAX_TIMEOUT_FLIPS})")
    if fail(problems, "reference"):
        return 1
    reference = {
        "pin": args.pin,
        "packageResolvedSHA256": args.resolved_sha256,
        "operators": operators(runs[0]),
        "runs": [{"resultsFile": run.path, "swiftMutatorSHA256": run.headers[0]["provenance"]["swiftMutator"].get(
            "executableSHA256"), "mutantsDiscovered": run.headers[0]["mutantsDiscovered"]} for run in runs],
        "mutants": mutants,
    }
    with open(args.out, "w") as file:
        json.dump(reference, file, indent=1, sort_keys=True)
        file.write("\n")
    print(f"reference: {len(mutants)} mutants from {len(runs)} runs, {dict(collections.Counter(m['verdict'] for m in mutants.values()))}")
    return 0


# MARK: - check

def compare(run, reference, explained, keys_to_check, against="the reference's"):
    """Each mutation unlike the reference's, which nothing excuses, and each verdict unlike it the allowlist doesn't
    explain. Up to MAX_TIMEOUT_FLIPS verdicts that differ from it only by a timeout are reported, not failed.
    `against` names the reference in the messages."""
    problems, flips = [], []
    for record_key in sorted(keys_to_check):
        record, expected = run.latest[record_key], reference["mutants"][record_key]
        if mutation(record) != {"before": expected["before"], "after": expected["after"]}:
            problems.append(f"{record_key}: mutation {mutation(record)} is not {against} "
                            f"{ {'before': expected['before'], 'after': expected['after']} }")
        if verdict(record) != expected["verdict"] and record_key not in explained:
            difference = f"{record_key}: verdict {verdict(record)}, {against} {expected['verdict']}; {killers(record)}"
            (flips if timeout_only({verdict(record), expected["verdict"]}) else problems).append(difference)
    if len(flips) > MAX_TIMEOUT_FLIPS:
        problems += [f"{flip} (one of {len(flips)} timeout flips, more than {MAX_TIMEOUT_FLIPS})" for flip in flips]
    else:
        for flip in flips:
            print(f"  a timeout flip, tolerated: {flip}")
    return problems


def command_check(args):
    """A run's results against the reference: the same mutants, each with its mutation and verdict."""
    run, reference = Results(args.results), load_json(args.reference)
    expected, found = set(reference["mutants"]), set(run.latest)
    problems = operator_problems(run, reference)
    problems += [f"{k}: not discovered" for k in sorted(expected - found)]
    problems += [f"{k}: not in the reference" for k in sorted(found - expected)]
    problems += compare(run, reference, allowlist(args.allowlist), found & expected)
    problems += unfinished(run)
    # A result `--reuse` kept keeps the `rerun` it was tested with, though its own session never ran it again.
    reruns = [line for line in run.lines if line.get("rerun", {}).get("because") == "timeout" and not line.get("reusedFrom")]
    unproven = sum(line.get("rerun", {}).get("because") == "codeNotShownRunning" and not line.get("reusedFrom") for line in run.lines)
    alone = sum(line.get("rerun", {}).get("because") == "onlySuspectTestsFailed" and not line.get("reusedFrom") for line in run.lines)
    print(f"check {args.results}: {len(found)} mutants, {dict(collections.Counter(verdict(r) for r in run.latest.values()))}, "
          f"{len(reruns)} timeouts run again, {sum(line['outcome'] != 'timeout' for line in reruns)} changed, "
          f"{unproven} failed runs run again for not showing their code ran, "
          f"{alone} kills tested again alone")
    return fail(problems, "check")


def command_expect_operators(args):
    """The reference was made with the operators the target pins: the driver's check before any run, as every run
    would otherwise fail on each mutant."""
    reference = load_json(args.reference)
    expected = reference.get("operators")
    if expected is None:
        return fail([f"{args.reference} records no operators: it was made before they were pinned"], "expect-operators")
    pinned = sorted(set(args.operators))
    if pinned == expected:
        return 0
    return fail([f"the target's OPERATORS add {sorted(set(pinned) - set(expected))} and drop "
                 f"{sorted(set(expected) - set(pinned))}, against the reference's"], "expect-operators")


# MARK: - shards

def command_expect_shards(args):
    """A split's shards' results files against the reference: every shard of one split given once, each finished,
    each mutant in one shard only, and together the reference's mutants, each with its mutation and verdict, as
    `report` of them would merge them."""
    runs, reference = [Results(path) for path in args.results], load_json(args.reference)
    problems, shards, latest = [], [], {}
    for run in runs:
        shard = run.headers[-1].get("shard") if run.headers else None
        if not shard:
            problems.append(f"{run.path}: not a shard's results file")
            continue
        shards.append((shard["index"], shard["count"]))
        problems += [f"{run.path}: {problem}" for problem in operator_problems(run, reference) + unfinished(run)]
        for record_key, record in run.latest.items():
            if record_key in latest:
                problems.append(f"{record_key}: a result in more than one shard's file")
            latest[record_key] = record
    counts = {count for _, count in shards}
    if len(counts) > 1:
        problems.append(f"shards of different splits: {sorted(shards)}")
    elif counts and sorted(index for index, _ in shards) != list(range(1, counts.pop() + 1)):
        problems.append(f"not every shard of the split once: {sorted(shards)}")
    merged = types.SimpleNamespace(latest=latest)  # what `compare` reads of a run
    expected, found = set(reference["mutants"]), set(latest)
    problems += [f"{k}: not discovered" for k in sorted(expected - found)]
    problems += [f"{k}: not in the reference" for k in sorted(found - expected)]
    problems += compare(merged, reference, allowlist(args.allowlist), found & expected)
    sizes = ", ".join(f"shard {index} of {count}: {len(run.latest)}" for (index, count), run in zip(shards, runs))
    print(f"expect-shards: {len(found)} mutants ({sizes}), "
          f"{dict(collections.Counter(verdict(r) for r in latest.values()))}")
    return fail(problems, "expect-shards")


# MARK: - targets

class TargetGraph:
    """Which mutants' results a change to one file can change, by a SwiftPM package's targets, as SwiftMutator's
    `TargetGraph` documents it (#285), worked out here on its own from `swift package describe`: a change can change a
    result only if the mutant's target depends on the changed file's, at any depth, or a test target of the tested
    package depends on both, counting as a dependency of every test target an executable no test target depends on.
    Only Swift files that one library, executable or test target compiles narrow anything; any other change, and any
    change for a mutant outside such a target, can change any result.

    `packages` is what `describe` writes: each package's folder in the project ("" for the tested one, which comes
    first) and its `describe --type json` output."""

    NARROWING = {"library", "executable", "test"}

    def __init__(self, packages):
        targets, index_of = [], {}
        for number, package in enumerate(packages):
            folder, description = package["folder"], package["description"]
            for target in description.get("targets", []):
                if target.get("type") in ("plugin", "snippet"):
                    continue
                index_of[(number, target["name"])] = len(targets)
                files = [os.path.normpath(os.path.join(folder, target.get("path", ""), source))
                         for source in target.get("sources", []) if source.endswith(".swift")]
                targets.append({"package": number, "type": target.get("type"),
                                "files": [f for f in files if not f.startswith("..")],
                                "targets": target.get("target_dependencies", []),
                                "products": target.get("product_dependencies", [])})
        products = collections.defaultdict(list)
        for number, package in enumerate(packages):
            for product in package["description"].get("products", []):
                products[product["name"]] += [(number, name) for name in product.get("targets", [])]
        dependencies = []
        for target in targets:
            names = [(target["package"], name) for name in target["targets"]]
            names += [reference for product in target["products"] for reference in products.get(product, [])]
            dependencies.append({index_of[name] for name in names if name in index_of})
        self.reach = []
        for start in range(len(targets)):
            reached, to_follow = set(), [start]
            while to_follow:
                current = to_follow.pop()
                if current not in reached:
                    reached.add(current)
                    to_follow += dependencies[current]
            self.reach.append(reached)
        tests = [i for i, t in enumerate(targets) if t["package"] == 0 and t["type"] == "test"]
        run_as_processes = [i for i, t in enumerate(targets)
                            if t["type"] == "executable" and not any(i in self.reach[test] for test in tests)]
        self.test_reach = [set().union(self.reach[test], *(self.reach[e] for e in run_as_processes)) for test in tests]
        listed = collections.Counter(f for t in targets for f in t["files"])
        self.target_of = {f: i for i, t in enumerate(targets) for f in t["files"] if listed[f] == 1}
        self.narrows = [t["type"] in self.NARROWING for t in targets]

    def can_affect(self, mutant_path, changed_path):
        changed, mutant = self.target_of.get(changed_path), self.target_of.get(mutant_path)
        if changed is None or mutant is None or not self.narrows[changed] or not self.narrows[mutant]:
            return True
        return changed in self.reach[mutant] or any(changed in r and mutant in r for r in self.test_reach)


def target_graph(path):
    return TargetGraph(load_json(path)) if path else None


def command_describe(args):
    """Writes the tested package at `clone`, and the local packages in it that it depends on, at any depth, as
    `swift package describe --type json` gives them, each with its folder in the project: what TargetGraph reads."""
    clone = os.path.realpath(args.clone)
    packages, to_describe, seen = [], [""], set()
    while to_describe:
        folder = to_describe.pop(0)
        if folder in seen:
            continue
        seen.add(folder)
        output = subprocess.run(["swift", "package", "describe", "--type", "json"], cwd=os.path.join(clone, folder),
                                capture_output=True, text=True)
        if output.returncode != 0:
            return fail([f"swift package describe failed in {folder or '.'}: {output.stderr.strip()[:500]}"], "describe")
        description = json.loads(output.stdout[output.stdout.index("{"):])
        packages.append({"folder": folder, "description": description})
        for dependency in description.get("dependencies", []):
            path = dependency.get("path")
            relative = os.path.relpath(os.path.realpath(path), clone) if path else ".."
            if not relative.startswith(".."):
                to_describe.append("" if relative == "." else relative)
    with open(args.out, "w") as file:
        json.dump(packages, file)
    print(f"describe: {len(packages)} packages")
    return 0


# MARK: - reuse

def expected_kept(full, changed_paths=()):
    """What a reuse of `full` keeps, by `ResumePlan`'s rules with nothing else changed: every result but timeouts,
    build errors, mutants at a place discovered more than once, and those in `changed_paths`."""
    places = collections.Counter(place(k) for k in full.latest)
    return {k for k, record in full.latest.items()
            if record["outcome"] not in ("timeout", "buildError") and places[place(k)] == 1
            and record["path"] not in changed_paths}


def reused(run):
    return {k for k, record in run.latest.items() if record.get("reusedFrom")}


def command_expect_reuse(args):
    """A reuse of `full` kept exactly what `ResumePlan`'s rules keep, and its header says so. With `--also-full`, a
    reuse of several shards' files, `full` and those, whose results are taken together; `full`'s header is the one
    compared."""
    full, run = Results(args.full), Results(args.reuse)
    for path in args.also_full or []:
        full.latest.update(Results(path).latest)
    expected = expected_kept(full, set(args.changed_path or []))
    header = run.headers[-1]
    problems = [f"{k}: tested again, though nothing it depends on changed" for k in sorted(expected - reused(run))]
    problems += [f"{k}: kept, though it should be tested again" for k in sorted(reused(run) - expected)]
    if header.get("mutantsReused") != len(expected):
        problems.append(f"mutantsReused is {header.get('mutantsReused')}, not {len(expected)}")
    if header.get("mutantsToTest") != header["mutantsDiscovered"] - len(expected):
        problems.append(f"mutantsToTest is {header.get('mutantsToTest')}, not {header['mutantsDiscovered'] - len(expected)}")
    problems += same_setup(full, run, waived=args.waived or [])
    return fail(problems, "expect-reuse")


def command_expect_narrowed(args):
    """A reuse after a change to a file other than a test keeps what a reuse with nothing changed keeps, but the results
    the change can reach by the package's targets (`--targets`), and without them nothing: its header plans that, and
    any kept line it wrote before it was stopped is one of them."""
    full, run = Results(args.full), Results(args.reuse)
    if not run.headers:
        return fail(["no header: the run stopped before its baseline passed"], "expect-narrowed")
    graph = target_graph(args.targets)
    expected = {k for k in expected_kept(full)
                if graph is not None and not graph.can_affect(full.latest[k]["path"], args.changed_path)}
    header = run.headers[-1]
    problems = [f"{k}: kept, though the change can reach it" for k in sorted(reused(run) - expected)]
    if header.get("mutantsReused", 0) != len(expected):
        problems.append(f"mutantsReused is {header.get('mutantsReused', 0)}, not {len(expected)}")
    if header.get("mutantsToTest") != header["mutantsDiscovered"] - len(expected):
        problems.append(f"mutantsToTest is {header.get('mutantsToTest')}, not {header['mutantsDiscovered'] - len(expected)}")
    print(f"expect-narrowed: {len(expected)} of {len(full.latest)} results out of the change's reach")
    return fail(problems, "expect-narrowed")


def test_sources(clone):
    """The text of every Swift file under `clone` in a folder whose name ends in Tests, by its path."""
    sources = {}
    for folder, folders, files in os.walk(clone):
        folders[:] = [f for f in folders if not f.startswith(".")]
        if any(part.endswith("Tests") for part in os.path.relpath(folder, clone).split(os.sep)):
            for name in files:
                if name.endswith(".swift"):
                    with open(os.path.join(folder, name), errors="replace") as file:
                        sources[os.path.join(folder, name)] = file.read()
    return sources


def command_expect_test_change(args):
    """A reuse after a test file changed: no kill only that file's tests made is kept, and kills by other files' tests
    are; no survivor the file can reach by the package's targets (`--targets`, and without them any survivor) is kept;
    its verdicts are those of a full run of the same edited tree. With --xctest, a clone whose test files say which
    file declares a test's class, as XCTest's names carry none. The run must have reused `full`, and its console must
    say it tested mutants again as test files changed, never as other project files did: a reuse that saw the edit as
    some other change, or no reuse at all, keeps nothing too."""
    full, run, fresh = Results(args.full), Results(args.reuse), Results(args.fresh)
    name = args.test_file.rsplit("/", 1)[-1]
    graph = target_graph(args.targets)
    sources = test_sources(args.xctest) if args.xctest else None
    problems = []
    kept = reused(run)
    killed = {k for k, record in full.latest.items() if record["outcome"] in ("failed", "runtimeError")}
    for k, record in full.latest.items():
        locations = (list(xctest_files(record, sources)) if sources is not None and record.get("killedBy")
                     else [(test.get("location") or "").split(":")[0] for test in record.get("killedBy") or []])
        if record["outcome"] in ("failed", "runtimeError") and locations and all(loc == name for loc in locations):
            if k in kept:
                problems.append(f"{k}: kept, though only {name}'s tests killed it")
    if not kept & killed:
        problems.append("no kill was kept: every kill was tested again")
    for k in sorted(kept):
        record = full.latest[k]
        if record["outcome"] == "passed" and (graph is None or graph.can_affect(record["path"], args.test_file)):
            problems.append(f"{k}: a survivor kept, though the changed test file can reach it")
    reused_from = run.headers[-1].get("reusedFrom") if run.headers else None
    if not reused_from:
        problems.append("the run's header names no results it reused")
    elif os.path.realpath(reused_from) != os.path.realpath(args.full):
        problems.append(f"the run's header says it reused {reused_from}, not {args.full}")
    if args.console:
        with open(args.console, errors="replace") as file:
            console = file.read()
        if "as test files changed" not in console:
            problems.append("the console names no mutant tested again as test files changed")
        if "as other project files changed" in console:
            problems.append("the console says it tested mutants again as other project files changed")
    found, expected = set(run.latest), set(fresh.latest)
    problems += [f"{k}: not discovered" for k in sorted(expected - found)]
    problems += [f"{k}: not in the full run" for k in sorted(found - expected)]
    # The full run of the edited tree stands in for the reference.
    edited = {"mutants": {k: {"verdict": verdict(r), **mutation(r)} for k, r in fresh.latest.items()}}
    problems += compare(run, edited, allowlist(args.allowlist), found & expected, "the full run of the edited tree's")
    moved = [k for k in expected if verdict(fresh.latest[k]) != verdict(full.latest[k])] if expected else []
    if not moved:
        problems.append("the edit changed no verdict, so the check shows nothing")
    print(f"expect-test-change: {len(kept)} kept, {len(moved)} verdicts the edit moved")
    return fail(problems, "expect-test-change")


def same_setup(full, run, waived):
    header, first = run.headers[-1], full.headers[0]
    problems = []
    if header.get("configuration") != first.get("configuration"):
        problems.append("the configuration differs from the full run's")
    if header.get("forced"):
        problems.append(f"forced {header['forced']}")
    if sorted(header.get("waived") or []) != sorted(waived):
        problems.append(f"waived {header.get('waived')}, not {sorted(waived)}")
    return problems


# MARK: - stop and resume

def command_expect_stop_resume(args):
    """A run stopped by SIGINT and resumed: the first session ended by the signal, recorded no cancelled run, and the
    second tested what the first left; the results it stands by then match the reference."""
    run, reference = Results(args.results), load_json(args.reference)
    problems = operator_problems(run, reference)
    first_end = next((end for end in run.ends if end["session"] == 1), None)
    if not first_end or first_end.get("reason") != "interrupted" or first_end.get("detail") != "SIGINT":
        problems.append(f"session 1 ended {first_end}, not interrupted by SIGINT")
    first = run.session_lines(1)
    # A timeout run again has a second line in its session, so the session's mutants are its distinct keys.
    first_keys = {key(line) for line in first}
    for line in first:
        if line.get("endedBy") == "exited" and line.get("exitStatus") in STOP_STATUSES:
            problems.append(f"{key(line)}: session 1 recorded a run that the stop ended (exit {line['exitStatus']})")
    if not first or len(first_keys) >= len(reference["mutants"]):
        problems.append(f"session 1 recorded {len(first_keys)} of {len(reference['mutants'])} mutants: the stop came too late or too early")
    tested_later = {key(line) for line in run.lines if line["session"] >= 2}
    for k in run.retired.get(2, []):
        if k not in tested_later and k in reference["mutants"]:
            problems.append(f"{k}: retired by session 2 and never tested again")
    for k in sorted(set(reference["mutants"]) - first_keys - tested_later):
        problems.append(f"{k}: neither session tested it")
    expected, found = set(reference["mutants"]), set(run.latest)
    problems += [f"{k}: not discovered" for k in sorted(expected - found)]
    problems += [f"{k}: not in the reference" for k in sorted(found - expected)]
    problems += compare(run, reference, allowlist(args.allowlist), found & expected)
    problems += unfinished(run)
    return fail(problems, "expect-stop-resume")


# MARK: - since

def read_diff(diff_path):
    """The new side of `git diff -U0 --no-renames`: each changed file's added or changed lines, and the files it adds."""
    lines, news, current, adding = {}, set(), None, False
    with open(diff_path) as file:
        for text in file:
            if text.startswith("diff --git"):
                current, adding = None, False
            elif text.startswith("new file mode"):
                adding = True
            elif text.startswith("+++ "):
                current = None if text.startswith("+++ /dev/null") else text[6:].rstrip("\n")
                if current is not None:
                    lines.setdefault(current, set())
                    if adding:
                        news.add(current)
            elif text.startswith("@@ ") and current is not None:
                match = re.match(r"@@ -\S+ \+(\d+)(?:,(\d+))? @@", text)
                start, count = int(match.group(1)), int(match.group(2) or 1)
                lines[current].update(range(start, start + count))
    return lines, news


def glob_pattern(glob):
    """An `exclude` glob as SwiftMutator matches one (`ExcludeGlob`): from the project's folder, `*` and `?` within a
    folder, `**/` any number of folders, any other `**` anything, and `[…]` or `[!…]` one of a set of characters."""
    rest = glob
    while rest.startswith(("./", "/")):
        rest = rest[2:] if rest.startswith("./") else rest[1:]
    pattern, index = "", 0
    while index < len(rest):
        negated = rest.startswith("[!", index)
        body = index + (2 if negated else 1)
        close = rest.find("]", body)
        if rest.startswith("**/", index):
            pattern, index = pattern + "(?:.*/)?", index + 3
        elif rest.startswith("**", index):
            pattern, index = pattern + ".*", index + 2
        elif rest[index] == "*":
            pattern, index = pattern + "[^/]*", index + 1
        elif rest[index] == "?":
            pattern, index = pattern + "[^/]", index + 1
        elif rest[index] == "[" and close > body:  # `[]` and an unclosed `[` match themselves
            members = "".join("\\" + c if c in "\\&[" else c for c in rest[body:close])
            pattern, index = pattern + ("[^/" if negated else "[") + members + "]", close + 1
        else:
            pattern, index = pattern + re.escape(rest[index]), index + 1
    return re.compile(f"^{pattern}$")


def excluded(path, excludes):
    return any(("*" not in e and e in "./" + path) or ("*" in e and glob_pattern(e).match(path)) for e in excludes)


def command_expect_since(args):
    """A `--since --changed-lines` run's mutants lie between what the diff requires and the changed files, with the
    reference's verdicts. The diff is git's own, not the run's record of it."""
    run, reference = Results(args.results), load_json(args.reference)
    lines, news = read_diff(args.diff)
    excludes = DEFAULT_EXCLUDES + (args.exclude or [])
    changed = {path for path in lines if path.endswith(".swift") and not excluded(path, excludes)}
    required = {k for k, mutant in reference["mutants"].items()
                if (path := k.split(":")[0]) in changed and (path in news or int(k.split(":")[1]) in lines[path])}
    found = set(run.latest)
    problems = operator_problems(run, reference)
    if not required:
        problems.append("the diff requires no mutant: choose another SINCE_BASE")
    problems += [f"{k}: on a changed line, and not tested" for k in sorted(required - found)]
    problems += [f"{k}: not in a changed file" for k in sorted(k for k in found if k.split(":")[0] not in changed)]
    problems += [f"{k}: not in the reference" for k in sorted(found - set(reference["mutants"]))]
    problems += compare(run, reference, allowlist(args.allowlist), found & set(reference["mutants"]))
    spanned = sorted(found - required)
    print(f"expect-since: {len(found)} tested, {len(required)} required, {len(spanned)} selected by their span")
    for k in spanned[:20]:
        print(f"  span: {k}")
    return fail(problems, "expect-since")


# MARK: - choices made with the reference

XCTEST_NAME = re.compile(r"^-\[(?:\w+\.)?(\w+) \w+\]$")


def xctest_files(record, sources):
    """The files declaring the classes of an XCTest kill's tests, `-[Module.Class testA]`, by name: "" for a class no
    single test file declares. `sources` holds each test file's text by its path."""
    files = set()
    for test in record.get("killedBy") or []:
        match = XCTEST_NAME.match(test.get("name") or "")
        declaring = [path for path, text in sources.items()
                     if match and re.search(rf"\bclass\s+{match.group(1)}\b", text)]
        files.add(declaring[0].rsplit("/", 1)[-1] if len(declaring) == 1 else "")
    return files


def command_pick_test_change(args):
    """A test file whose tests alone killed some mutants, whose name no other test file shares, and which leaves
    other files' kills: the test-change scenario empties it. With --xctest, a test's file is the one declaring its
    class, as XCTest's names carry none."""
    full = Results(args.full)
    sole = collections.Counter()
    sources = {}
    for path in args.test_files if args.xctest else []:
        with open(path, errors="replace") as file:
            sources[path] = file.read()
    for record in full.latest.values():
        locations = (xctest_files(record, sources) if args.xctest else
                     {(test.get("location") or "").split(":")[0] for test in record.get("killedBy") or []})
        if record["outcome"] in ("failed", "runtimeError") and len(locations) == 1 and "" not in locations:
            sole[locations.pop()] += 1
    names = collections.Counter(path.rsplit("/", 1)[-1] for path in args.test_files)
    for name, count in sole.most_common():
        if names[name] == 1 and count >= args.minimum:
            print(next(path for path in args.test_files if path.endswith("/" + name)), count)
            return 0
    return fail(["no test file alone kills enough mutants"], "pick-test-change")


# MARK: - times

def command_times(args):
    """Each run's times against its scenario's median from earlier idle runs. Never fails: times are tracked."""
    # A new pin's first reference has no times yet.
    baseline = load_json(args.baseline) if args.baseline and os.path.exists(args.baseline) else {}
    rows = list(csv_rows(args.runs))
    for row in rows:
        medians = baseline.get(row["name"])
        wall = float(row["wall_s"])
        note = "no baseline yet"
        if medians and medians["wall_s"] < MINIMUM_TIMED_SECONDS:
            note = "its median is under a minute: no ratio"
        elif medians:
            ratio = wall / medians["wall_s"]
            note = f"{ratio:.2f}× its median {medians['wall_s'] / 60:.1f} min"
            if ratio > 1.2 and float(row["load_at_start"]) < 4:
                note += "  ⚠️ more than 20% slower, from idle"
        print(f"{row['name']:24} {wall / 60:6.1f} min  {note}")
    if args.update:
        # A scenario's time, once recorded, stays until the next reference starts the file again; a reference run's
        # own row is part of `full`'s time, which the reference records.
        for name in {row["name"] for row in rows} - set(baseline):
            if re.fullmatch(r"reference-\d+", name):
                continue
            walls = [float(r["wall_s"]) for r in rows if r["name"] == name and float(r["load_at_start"]) < 4]
            if walls:
                baseline[name] = {"wall_s": statistics.median(walls), "runs": len(walls)}
        with open(args.baseline, "w") as file:
            json.dump(baseline, file, indent=1, sort_keys=True)
            file.write("\n")
    return 0


def csv_rows(path):
    with open(path) as file:
        header = file.readline().rstrip("\n").split("\t")
        for line in file:
            yield dict(zip(header, line.rstrip("\n").split("\t")))


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    commands = parser.add_subparsers(dest="command", required=True)

    reference = commands.add_parser("reference")
    reference.add_argument("runs", nargs="+")
    reference.add_argument("--pin", required=True)
    reference.add_argument("--resolved-sha256", required=True)
    reference.add_argument("--operators", nargs="+")
    reference.add_argument("--allowlist")
    reference.add_argument("--out", required=True)

    check = commands.add_parser("check")
    check.add_argument("results")
    check.add_argument("--reference", required=True)
    check.add_argument("--allowlist")

    expect_operators = commands.add_parser("expect-operators")
    expect_operators.add_argument("reference")
    expect_operators.add_argument("operators", nargs="+")

    reuse = commands.add_parser("expect-reuse")
    reuse.add_argument("full")
    reuse.add_argument("reuse")
    reuse.add_argument("--changed-path", action="append")
    reuse.add_argument("--waived", action="append")
    reuse.add_argument("--also-full", action="append")

    shards = commands.add_parser("expect-shards")
    shards.add_argument("results", nargs="+")
    shards.add_argument("--reference", required=True)
    shards.add_argument("--allowlist")

    narrowed = commands.add_parser("expect-narrowed")
    narrowed.add_argument("full")
    narrowed.add_argument("reuse")
    narrowed.add_argument("--changed-path", required=True)
    narrowed.add_argument("--targets")

    describe = commands.add_parser("describe")
    describe.add_argument("clone")
    describe.add_argument("--out", required=True)

    test_change = commands.add_parser("expect-test-change")
    test_change.add_argument("full")
    test_change.add_argument("reuse")
    test_change.add_argument("fresh")
    test_change.add_argument("--test-file", required=True)
    test_change.add_argument("--targets")
    test_change.add_argument("--xctest")
    test_change.add_argument("--console")
    test_change.add_argument("--allowlist")

    stop = commands.add_parser("expect-stop-resume")
    stop.add_argument("results")
    stop.add_argument("--reference", required=True)
    stop.add_argument("--allowlist")

    since = commands.add_parser("expect-since")
    since.add_argument("results")
    since.add_argument("--reference", required=True)
    since.add_argument("--diff", required=True)
    since.add_argument("--exclude", action="append")
    since.add_argument("--allowlist")

    pick = commands.add_parser("pick-test-change")
    pick.add_argument("full")
    pick.add_argument("test_files", nargs="+")
    pick.add_argument("--minimum", type=int, default=3)
    pick.add_argument("--xctest", action="store_true")

    times = commands.add_parser("times")
    times.add_argument("runs")
    times.add_argument("--baseline")
    times.add_argument("--update", action="store_true")

    args = parser.parse_args()
    handlers = {
        "reference": command_reference, "check": command_check,
        "expect-operators": command_expect_operators, "expect-reuse": command_expect_reuse,
        "expect-narrowed": command_expect_narrowed, "expect-test-change": command_expect_test_change,
        "describe": command_describe,
        "expect-stop-resume": command_expect_stop_resume, "expect-since": command_expect_since,
        "expect-shards": command_expect_shards,
        "pick-test-change": command_pick_test_change, "times": command_times,
    }
    sys.exit(handlers[args.command](args))


if __name__ == "__main__":
    main()
