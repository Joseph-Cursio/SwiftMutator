"""verdicts.py's checks, on small results files written here: `python3 -I -m unittest test_verdicts` in this folder,
or `make slow-acceptance-selftest`. Each check must fail on what it exists to catch, and pass on correct runs."""
import contextlib
import io
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import verdicts  # noqa: E402


OPERATORS = ["RelationalOperatorReplacement", "SwapTernary"]


def header(session=1, discovered=3, to_test=3, reused=None, **extra):
    # As today's runs write them: 4 for a session that tests mutants without keepAllLogs, as the tier's do, and 3 for
    # a resumed one that tests none.
    return {"kind": "header", "formatVersion": 4 if session == 1 or to_test else 3, "session": session,
            "mutantsDiscovered": discovered, "mutantsToTest": to_test, "configuration": {"executable": "swift"},
            "operators": OPERATORS,
            "provenance": {"swiftMutator": {"executableSHA256": "ab"}}, **({"mutantsReused": reused} if reused is not None else {}),
            **extra}


def mutant(line, outcome="failed", session=1, path="Sources/A.swift", after="!=", killed_by=None, **extra):
    return {"kind": "mutant", "session": session, "path": path, "line": line, "column": 5, "occurrence": 0,
            "mutationOperatorId": "RelationalOperatorReplacement", "outcome": outcome,
            "snapshot": {"before": "==", "after": after, "description": "changed"},
            **({"killedBy": killed_by} if killed_by else {}), **extra}


def end(session=1, reason="finished", **extra):
    return {"kind": "end", "session": session, "reason": reason, **extra}


class VerdictsTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.mkdtemp()

    def write(self, name, *records):
        path = os.path.join(self.folder, name)
        with open(path, "w") as file:
            for record in records:
                file.write(json.dumps(record) + "\n")
        return path

    def write_text(self, name, text):
        path = os.path.join(self.folder, name)
        with open(path, "w") as file:
            file.write(text)
        return path

    def run_command(self, *argv):
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            old, sys.argv = sys.argv, ["verdicts.py", *argv]
            try:
                verdicts.main()
            except SystemExit as exit:
                code = exit.code
            finally:
                sys.argv = old
        return code, output.getvalue()

    def reference(self, *runs, allowlist=None, operators=OPERATORS):
        out = os.path.join(self.folder, "reference.json")
        args = ["reference", *runs, "--pin", "abc", "--resolved-sha256", "ff", "--out", out, "--operators", *operators]
        code, output = self.run_command(*args, *(["--allowlist", allowlist] if allowlist else []))
        return code, output, out

    def targets(self):
        """A describe of a package with libraries A, in Sources/A, and B, in Sources/B, each with a test target, in
        Tests/ATests and Tests/BTests, and a local package, Kit, that B depends on by its product."""
        def target(name, kind, path, sources, targets=(), products=()):
            return {"name": name, "type": kind, "path": path, "sources": list(sources),
                    "target_dependencies": list(targets), "product_dependencies": list(products)}
        root = {"targets": [target("A", "library", "Sources/A", ["A.swift"]),
                            target("B", "library", "Sources/B", ["B.swift", "Other.swift"], products=["Kit"]),
                            target("ATests", "test", "Tests/ATests", ["ATests.swift"], targets=["A"]),
                            target("BTests", "test", "Tests/BTests", ["BTests.swift"], targets=["B"])],
                "products": [{"name": "A", "targets": ["A"]}]}
        kit = {"targets": [target("Kit", "library", "Sources/Kit", ["Kit.swift"])],
               "products": [{"name": "Kit", "targets": ["Kit"]}]}
        path = os.path.join(self.folder, "targets.json")
        with open(path, "w") as file:
            json.dump([{"folder": "", "description": root}, {"folder": "Packages/Kit", "description": kit}], file)
        return path

    def full(self, name="full.jsonl"):
        return self.write(name, header(), mutant(1), mutant(2, "passed"), mutant(3, "timeout"), end())

    def shard(self, name, index, *records, count=2):
        return self.write(name, header(shard={"index": index, "count": count}), *records, end())

    # Together the shards are a whole run: every mutant once, each with the reference's verdict.
    def test_theShardsOfASplit_together_areTheReferences(self):
        _, _, reference = self.reference(self.full("a.jsonl"), self.full("b.jsonl"))
        first = self.shard("s1.jsonl", 1, mutant(1), mutant(3, "timeout"))
        second = self.shard("s2.jsonl", 2, mutant(2, "passed"))
        code, output = self.run_command("expect-shards", second, first, "--reference", reference)
        self.assertEqual(code, 0, output)
        self.assertIn("3 mutants", output)

    def test_shardsThatArentTheWholeSplit_orOverlap_fail(self):
        _, _, reference = self.reference(self.full("a.jsonl"), self.full("b.jsonl"))
        first = self.shard("s1.jsonl", 1, mutant(1), mutant(3, "timeout"))
        code, output = self.run_command("expect-shards", first, "--reference", reference)
        self.assertEqual(code, 1, output)
        self.assertIn("not every shard of the split once", output)
        self.assertIn("not discovered", output)
        both = self.shard("s2.jsonl", 2, mutant(2, "passed"), mutant(1))
        code, output = self.run_command("expect-shards", first, both, "--reference", reference)
        self.assertEqual(code, 1, output)
        self.assertIn("a result in more than one shard's file", output)
        whole = self.full("whole.jsonl")
        code, output = self.run_command("expect-shards", first, whole, "--reference", reference)
        self.assertEqual(code, 1, output)
        self.assertIn("not a shard's results file", output)

    # A reuse of both shards' files keeps what a reuse of a whole run's would: all but the timeout.
    def test_aReuseOfEveryShard_keepsWhatAReuseOfTheWholeRunKeeps(self):
        first = self.shard("s1.jsonl", 1, mutant(1), mutant(3, "timeout"))
        second = self.shard("s2.jsonl", 2, mutant(2, "passed"))
        origin = {"resultsFile": first, "session": 1}
        reuse = self.write("reuse.jsonl", header(discovered=3, to_test=1, reused=2),
                           mutant(1, reusedFrom=origin), mutant(2, "passed", reusedFrom={**origin, "resultsFile": second}),
                           mutant(3, "timeout"), end())
        code, output = self.run_command("expect-reuse", first, reuse, "--also-full", second)
        self.assertEqual(code, 0, output)
        code, output = self.run_command("expect-reuse", first, reuse)
        self.assertEqual(code, 1, output)
        self.assertIn("kept, though it should be tested again", output)

    # A retired line drops the results it lists, as SwiftMutator's reader does.
    def test_aRetiredResult_isNoLongerStoodBy(self):
        path = self.write("r.jsonl", header(), mutant(1), mutant(2), end(reason="interrupted"),
                          header(session=2), {"kind": "retired", "session": 2, "keys": [mutant(2)]}, end(session=2))
        self.assertEqual(sorted(verdicts.Results(path).latest), ["Sources/A.swift:1:5:RelationalOperatorReplacement:0"])

    def test_aNewerFormat_isRefused(self):
        path = self.write("r.jsonl", {**header(), "formatVersion": 5})
        with self.assertRaises(SystemExit):
            verdicts.Results(path)

    # Every format SwiftMutator has written reads, and lines of kinds the checks don't use are skipped.
    def test_everyFormatSoFar_reads_andOtherKindsAreSkipped(self):
        for version in (1, 2, 3, 4):
            path = self.write(f"v{version}.jsonl", {**header(), "formatVersion": version}, mutant(1), end())
            self.assertEqual(len(verdicts.Results(path).latest), 1, version)
        others = [{"kind": kind, "session": 1, **{k: v for k, v in mutant(1, "passed").items() if k != "kind"}}
                  for kind in ("control", "propertyRerun", "exampleRerun", "propertySurvivorRerun")]
        path = self.write("kinds.jsonl", header(), mutant(1), *others, end())
        self.assertEqual([verdicts.verdict(r) for r in verdicts.Results(path).latest.values()], ["killed"])

    def test_theReference_takesTheMajority_andRefusesAnUnexplainedDisagreement(self):
        runs = [self.full("a.jsonl"), self.full("b.jsonl"),
                self.write("c.jsonl", header(), mutant(1, "passed"), mutant(2, "passed"), mutant(3, "timeout"), end())]
        code, output, _ = self.reference(*runs)
        self.assertEqual(code, 1, output)
        self.assertIn("disagree", output)
        allowed = self.write("allow.json")
        with open(allowed, "w") as file:
            json.dump({"mutants": {"Sources/A.swift:1:5:RelationalOperatorReplacement:0": "order-dependent test"}}, file)
        code, output, out = self.reference(*runs, allowlist=allowed)
        self.assertEqual(code, 0, output)
        self.assertEqual(verdicts.load_json(out)["mutants"]["Sources/A.swift:1:5:RelationalOperatorReplacement:0"]["verdict"],
                         "killed")

    # A minority of timeouts is the target's tests hanging now and then: the majority's verdict stands. A tie doesn't.
    def test_theReference_keepsTheMajority_overAMinorityOfTimeouts(self):
        hung = self.write("c.jsonl", header(), mutant(1, "timeout"), mutant(2, "passed"), mutant(3, "timeout"), end())
        code, output, out = self.reference(self.full("a.jsonl"), self.full("b.jsonl"), hung)
        self.assertEqual(code, 0, output)
        self.assertIn("timeouts only", output)
        self.assertEqual(verdicts.load_json(out)["mutants"]["Sources/A.swift:1:5:RelationalOperatorReplacement:0"]["verdict"],
                         "killed")
        # The flips a check of each run would count: the hung run's one timeout against a kill, and not mutant 3's
        # timeout, which is the majority's too.
        self.assertIn("a.jsonl: 0 timeout flips", output)
        self.assertIn("c.jsonl: 1 timeout flips", output)
        code, output, _ = self.reference(self.full("a.jsonl"), hung)
        self.assertEqual(code, 1, output)
        self.assertIn("disagree", output)

    # The printed flips are the ones a check counts, so an allowlisted mutant, which a check never counts, isn't one.
    def test_theReferencesFlips_leaveOutAllowlistedMutants(self):
        hung = self.write("c.jsonl", header(), mutant(1, "timeout"), mutant(2, "passed"), mutant(3, "timeout"), end())
        allowed = self.write("allow.json")
        with open(allowed, "w") as file:
            json.dump({"mutants": {"Sources/A.swift:1:5:RelationalOperatorReplacement:0": "varies"}}, file)
        code, output, _ = self.reference(self.full("a.jsonl"), self.full("b.jsonl"), hung, allowlist=allowed)
        self.assertEqual(code, 0, output)
        self.assertIn("c.jsonl: 0 timeout flips", output)

    # Runs with other skipped tests or workers can disagree for no reason a mutant gives: they can't vote together.
    def test_theReference_refusesRunsWithAnotherConfiguration(self):
        other = self.write("b.jsonl", header(configuration={"executable": "swift", "arguments": ["test", "--skip", "x"]}),
                           mutant(1), mutant(2, "passed"), mutant(3, "timeout"), end())
        code, output, _ = self.reference(self.full("a.jsonl"), other)
        self.assertEqual(code, 1, output)
        self.assertIn("another configuration", output)

    # Discovery is deterministic on a pinned tree: another mutation at the same place isn't a flaky verdict.
    def test_theReference_refusesRunsWithDifferentMutations(self):
        other = self.write("b.jsonl", header(), mutant(1, after=">="), mutant(2, "passed"), mutant(3, "timeout"), end())
        code, output, _ = self.reference(self.full(), other)
        self.assertEqual(code, 1)
        self.assertIn("different mutations", output)

    # The reference records the operators its runs mutated with, which must be those the target pins, and the same.
    def test_theReference_recordsItsOperators_andRefusesRunsWithOthers(self):
        code, output, out = self.reference(self.full())
        self.assertEqual(code, 0, output)
        self.assertEqual(verdicts.load_json(out)["operators"], OPERATORS)
        code, output, _ = self.reference(self.full(), operators=[*OPERATORS, "NegateConditional"])
        self.assertEqual(code, 1, output)
        self.assertIn("as the target pins", output)
        fewer = self.write("b.jsonl", header(operators=["SwapTernary"]), mutant(1), mutant(2, "passed"),
                           mutant(3, "timeout"), end())
        code, output, _ = self.reference(self.full(), fewer)
        self.assertEqual(code, 1, output)
        self.assertIn("unlike", output)

    # Another operator list changes every mutant: the check names that cause once, and the driver's own check refuses
    # before any run, as it does a reference from before the operators were recorded.
    def test_otherOperators_failTheChecks_andTheDriversCheck(self):
        _, _, reference = self.reference(self.full())
        added = self.write("added.jsonl", header(operators=[*OPERATORS, "NegateConditional"]), mutant(1),
                           mutant(2, "passed"), mutant(3, "timeout"), end())
        code, output = self.run_command("check", added, "--reference", reference)
        self.assertEqual(code, 1, output)
        self.assertIn("added ['NegateConditional'], missing []", output)
        self.assertEqual(self.run_command("expect-operators", reference, *reversed(OPERATORS))[0], 0)
        code, output = self.run_command("expect-operators", reference, *OPERATORS, "NegateConditional")
        self.assertEqual(code, 1, output)
        self.assertIn("add ['NegateConditional'] and drop []", output)
        old = self.write("old.json")
        with open(old, "w") as file:
            json.dump({k: v for k, v in verdicts.load_json(reference).items() if k != "operators"}, file)
        code, output = self.run_command("expect-operators", old, *OPERATORS)
        self.assertEqual(code, 1, output)
        self.assertIn("records no operators", output)
        code, output = self.run_command("check", self.full("same.jsonl"), "--reference", old)
        self.assertEqual(code, 1, output)
        self.assertIn("records no operators", output)

    # A survivor whose code didn't run is SwiftMutator's "not covered", unlike one whose did; a line that doesn't say,
    # as before SwiftMutator recorded it, stays a survivor.
    def test_aSurvivorWhoseCodeDidntRun_isNotCovered(self):
        self.assertEqual(verdicts.verdict(mutant(1, "passed", activated=False)), "notCovered")
        self.assertEqual(verdicts.verdict(mutant(1, "passed", activated=True)), "survived")
        self.assertEqual(verdicts.verdict(mutant(1, "passed")), "survived")
        # SwiftMutator also writes activated:false on kills it settles: they stay kills, and timeouts stay timeouts.
        self.assertEqual(verdicts.verdict(mutant(1, "failed", activated=False)), "killed")
        self.assertEqual(verdicts.verdict(mutant(1, "timeout", activated=False)), "timedOut")
        _, _, reference = self.reference(self.full())
        uncovered = self.write("u.jsonl", header(), mutant(1), mutant(2, "passed", activated=False), mutant(3, "timeout"), end())
        code, output = self.run_command("check", uncovered, "--reference", reference)
        self.assertEqual(code, 1, output)
        self.assertIn("verdict notCovered, the reference's survived", output)

    # A run a check would refuse can't vote in the reference: one that didn't finish, or left a timeout not run again.
    def test_theReference_refusesARunThatDidntFinish(self):
        stopped = self.write("b.jsonl", header(), mutant(1), mutant(2, "passed"), mutant(3, "timeout"),
                             end(reason="interrupted", detail="SIGINT"))
        code, output, _ = self.reference(self.full(), stopped)
        self.assertEqual(code, 1, output)
        self.assertIn("the last session ended interrupted", output)
        code, output, _ = self.reference(self.full(), self.full("c.jsonl"))
        self.assertEqual(code, 0, output)
        self.assertIn("0 timeout flips against the majority", output)

    # SwiftMutator drops a repeated operator, so a repeat in a target's OPERATORS pins the same list.
    def test_aRepeatedOperator_pinsTheSameList(self):
        code, output, reference = self.reference(self.full(), operators=[*OPERATORS, OPERATORS[0]])
        self.assertEqual(code, 0, output)
        self.assertEqual(self.run_command("expect-operators", reference, *OPERATORS, OPERATORS[0])[0], 0)

    def test_check_failsOnAVerdict_aMutation_aMissingMutant_orAnUnfinishedRun(self):
        _, _, reference = self.reference(self.full())
        self.assertEqual(self.run_command("check", self.full("same.jsonl"), "--reference", reference)[0], 0)
        cases = {
            "verdict": self.write("v.jsonl", header(), mutant(1, "passed"), mutant(2, "passed"), mutant(3, "timeout"), end()),
            "mutation": self.write("m.jsonl", header(), mutant(1, after="<"), mutant(2, "passed"), mutant(3, "timeout"), end()),
            "not discovered": self.write("d.jsonl", header(), mutant(1), mutant(2, "passed"), end()),
            "ended": self.write("e.jsonl", header(), mutant(1), mutant(2, "passed"), mutant(3, "timeout"), end(reason="aborted")),
        }
        for expected, path in cases.items():
            code, output = self.run_command("check", path, "--reference", reference)
            self.assertEqual(code, 1, expected)
            self.assertIn(expected, output)

    # A few verdicts that differ from the reference's by a timeout alone are reported; more than MAX_TIMEOUT_FLIPS fail.
    def test_check_toleratesAFewTimeoutFlips_butNotMore(self):
        many = [mutant(line, "passed") for line in range(1, verdicts.MAX_TIMEOUT_FLIPS + 3)]
        _, _, reference = self.reference(self.write("f.jsonl", header(), *many, end()))
        few = [mutant(line, "timeout" if line <= verdicts.MAX_TIMEOUT_FLIPS else "passed") for line in range(1, len(many) + 1)]
        code, output = self.run_command("check", self.write("few.jsonl", header(), *few, end()), "--reference", reference)
        self.assertEqual(code, 0, output)
        self.assertIn("a timeout flip, tolerated", output)
        too_many = [mutant(line, "timeout") for line in range(1, len(many) + 1)]
        code, output = self.run_command("check", self.write("many.jsonl", header(), *too_many, end()), "--reference", reference)
        self.assertEqual(code, 1, output)
        self.assertIn("timeout flips, more than", output)

    # A finished session on several workers runs its timeouts again before it ends, and the rerun's line has `rerun`.
    # On one worker, or in a session that stopped, a timeout needn't have one.
    def test_check_failsOnATimeoutAFinishedSessionOnSeveralWorkersNeverRanAgain(self):
        _, _, reference = self.reference(self.full())
        rerun = {"rerun": {"because": "timeout", "workers": 1}}
        good = self.write("good.jsonl", header(workers=4), mutant(1), mutant(2, "passed"), mutant(3, "timeout"),
                          mutant(3, "timeout", **rerun), end())
        code, output = self.run_command("check", good, "--reference", reference)
        self.assertEqual(code, 0, output)
        self.assertIn("1 timeouts run again, 0 changed", output)
        self.assertEqual(self.run_command("check", self.full("serial.jsonl"), "--reference", reference)[0], 0)
        bad = self.write("bad.jsonl", header(workers=4), mutant(1), mutant(2, "passed"), mutant(3, "timeout"), end())
        code, output = self.run_command("check", bad, "--reference", reference)
        self.assertEqual(code, 1, output)
        self.assertIn("a timeout its session never ran again at lower load", output)
        stopped = self.write("stopped.jsonl", header(workers=4), mutant(3, "timeout"), end(reason="interrupted"))
        self.assertEqual(verdicts.timeouts_not_rerun(verdicts.Results(stopped)), [])

    # A result `--reuse` kept keeps the `rerun` it was tested with, but its session ran nothing again.
    def test_check_countsNoRerunForAResultItsSessionKept(self):
        _, _, reference = self.reference(self.full())
        kept = {"reusedFrom": {"resultsFile": "full.jsonl", "session": 1},
                "rerun": {"because": "timeout", "workers": 1}}
        reuse = self.write("reuse.jsonl", header(workers=4, to_test=2, reused=1), mutant(1), mutant(2, "passed"),
                           mutant(3, "timeout", **kept), end())
        code, output = self.run_command("check", reuse, "--reference", reference)
        self.assertEqual(code, 0, output)
        self.assertIn("0 timeouts run again, 0 changed", output)

    # A reuse with nothing changed keeps all but timeouts, build errors and repeated places.
    def test_expectReuse_keepsWhatResumePlanKeeps(self):
        full = self.write("full.jsonl", header(discovered=4, to_test=4), mutant(1), mutant(2, "passed"),
                          mutant(3, "timeout"), mutant(4, "buildError"), end())
        kept = {"reusedFrom": {"resultsFile": full, "session": 1}}
        good = self.write("reuse.jsonl", header(discovered=4, to_test=2, reused=2), mutant(1, **kept),
                          mutant(2, "passed", **kept), mutant(3, "timeout"), mutant(4, "buildError"), end())
        self.assertEqual(self.run_command("expect-reuse", full, good)[0], 0)
        over = self.write("over.jsonl", header(discovered=4, to_test=1, reused=3), mutant(1, **kept),
                          mutant(2, "passed", **kept), mutant(3, "timeout", **kept), mutant(4, "buildError"), end())
        code, output = self.run_command("expect-reuse", full, over)
        self.assertEqual(code, 1)
        self.assertIn("kept, though it should be tested again", output)

    # The graph SwiftMutator's TargetGraph documents: a change reaches a mutant only through a test target or the
    # mutant's own dependencies, and any file no narrowing target lists alone reaches every mutant.
    def test_theTargetGraph_reachesThroughDependenciesAndTestTargetsOnly(self):
        graph = verdicts.target_graph(self.targets())
        self.assertFalse(graph.can_affect("Sources/A/A.swift", "Sources/B/B.swift"))
        self.assertFalse(graph.can_affect("Sources/B/B.swift", "Tests/ATests/ATests.swift"))
        self.assertTrue(graph.can_affect("Sources/B/B.swift", "Packages/Kit/Sources/Kit/Kit.swift"))
        self.assertFalse(graph.can_affect("Sources/A/A.swift", "Packages/Kit/Sources/Kit/Kit.swift"))
        self.assertTrue(graph.can_affect("Sources/B/B.swift", "Tests/BTests/BTests.swift"))
        for changed in ("Package.swift", "Sources/B/Gone.swift"):
            self.assertTrue(graph.can_affect("Sources/A/A.swift", changed), changed)
        self.assertTrue(graph.can_affect("Sources/Elsewhere.swift", "Sources/B/B.swift"))

    # After a change to a file other than a test, a plain reuse plans to keep only the results out of the change's reach
    # by the targets, and nothing without them.
    def test_expectNarrowed_keepsOnlyWhatTheChangeCantReach(self):
        full = self.write("full.jsonl", header(), mutant(1, path="Sources/A/A.swift"),
                          mutant(2, "passed", path="Sources/B/B.swift"), mutant(3, "timeout", path="Sources/A/A.swift"),
                          end())
        kept = {"reusedFrom": {"resultsFile": full, "session": 1}}
        targets = ["--changed-path", "Sources/B/Other.swift", "--targets", self.targets()]
        good = self.write("good.jsonl", header(to_test=2, reused=1), mutant(1, path="Sources/A/A.swift", **kept))
        self.assertEqual(self.run_command("expect-narrowed", full, good, *targets)[0], 0)
        over = self.write("over.jsonl", header(to_test=1, reused=2), mutant(1, path="Sources/A/A.swift", **kept),
                          mutant(2, "passed", path="Sources/B/B.swift", **kept))
        code, output = self.run_command("expect-narrowed", full, over, *targets)
        self.assertEqual(code, 1)
        self.assertIn("B.swift:2:5:RelationalOperatorReplacement:0: kept, though the change can reach it", output)
        # Without targets, as for xcodebuild, a plan that keeps any fails.
        none = ["--changed-path", "Sources/B/Other.swift"]
        self.assertEqual(self.run_command("expect-narrowed", full, self.write("a.jsonl", header()), *none)[0], 0)
        self.assertEqual(self.run_command("expect-narrowed", full, good, *none)[0], 1)

    def test_expectTestChange_failsOnAKeptKillOnlyTheChangedFileMade(self):
        only = [{"name": "t()", "location": "ATests.swift:3:5"}]
        other = [{"name": "u()", "location": "BTests.swift:9:5"}]
        full = self.write("full.jsonl", header(), mutant(1, killed_by=only), mutant(2, killed_by=other),
                          mutant(3, "passed"), end())
        fresh = self.write("fresh.jsonl", header(), mutant(1, "passed"), mutant(2, killed_by=other), mutant(3, "passed"), end())
        kept = {"reusedFrom": {"resultsFile": full, "session": 1}}
        good = self.write("good.jsonl", header(reused=1, reusedFrom=full), mutant(1, "passed"),
                          mutant(2, killed_by=other, **kept), mutant(3, "passed"), end())
        args = ["--test-file", "Tests/X/ATests.swift"]
        self.assertEqual(self.run_command("expect-test-change", full, good, fresh, *args)[0], 0)
        # A timeout against the edited tree's survivor is a timeout flip, as against the reference.
        hung = self.write("hung.jsonl", header(reused=1, reusedFrom=full), mutant(1, "passed"), mutant(2, killed_by=other, **kept),
                          mutant(3, "timeout"), end())
        code, output = self.run_command("expect-test-change", full, hung, fresh, *args)
        self.assertEqual(code, 0, output)
        self.assertIn("a timeout flip, tolerated", output)
        bad = self.write("bad.jsonl", header(reused=2, reusedFrom=full), mutant(1, killed_by=only, **kept),
                         mutant(2, killed_by=other, **kept), mutant(3, "passed"), end())
        code, output = self.run_command("expect-test-change", full, bad, fresh, *args)
        self.assertEqual(code, 1)
        self.assertIn("only ATests.swift's tests killed it", output)

    # A survivor out of the changed test file's reach by the package's targets may be kept; one in reach, or any without
    # the targets, may not.
    def test_expectTestChange_keepsOnlySurvivorsOutOfTheChangedFilesReach(self):
        other = [{"name": "u()", "location": "BTests.swift:9:5"}]
        full = self.write("full.jsonl", header(), mutant(1, "passed", path="Sources/A/A.swift"),
                          mutant(2, killed_by=other, path="Sources/B/B.swift"),
                          mutant(3, "passed", path="Sources/B/B.swift"), end())
        fresh = self.write("fresh.jsonl", header(), mutant(1, "passed", path="Sources/A/A.swift"),
                           mutant(2, killed_by=other, path="Sources/B/B.swift"),
                           mutant(3, "passed", path="Sources/B/B.swift"), end())
        kept = {"reusedFrom": {"resultsFile": full, "session": 1}}
        args = ["--test-file", "Tests/BTests/BTests.swift", "--targets", self.targets()]
        good = self.write("good.jsonl", header(reused=2, reusedFrom=full), mutant(1, "passed", path="Sources/A/A.swift", **kept),
                          mutant(2, killed_by=other, path="Sources/B/B.swift", **kept),
                          mutant(3, "passed", path="Sources/B/B.swift"), end())
        code, output = self.run_command("expect-test-change", full, good, fresh, *args)
        self.assertNotIn("a survivor kept", output)
        bad = self.write("bad.jsonl", header(reused=3, reusedFrom=full), mutant(1, "passed", path="Sources/A/A.swift", **kept),
                         mutant(2, killed_by=other, path="Sources/B/B.swift", **kept),
                         mutant(3, "passed", path="Sources/B/B.swift", **kept), end())
        code, output = self.run_command("expect-test-change", full, bad, fresh, *args)
        self.assertEqual(code, 1)
        self.assertIn("B.swift:3:5:RelationalOperatorReplacement:0: a survivor kept", output)
        code, output = self.run_command("expect-test-change", full, good, fresh, "--test-file", "Tests/BTests/BTests.swift")
        self.assertIn("A.swift:1:5:RelationalOperatorReplacement:0: a survivor kept", output)

    # XCTest's names carry no file: a kill's file is the test file declaring its class, so a kill only the changed
    # file's class made is tested again, and another file's may be kept.
    def test_expectTestChange_xctest_mapsKillsToTheirClassesFiles(self):
        clone = os.path.join(self.folder, "clone")
        os.makedirs(os.path.join(clone, "Tests", "YamsTests"))
        for name, text in [("ATests.swift", "final class ATests: XCTestCase {}"),
                           ("BTests.swift", "final class BTests: XCTestCase {}")]:
            with open(os.path.join(clone, "Tests", "YamsTests", name), "w") as file:
                file.write(text)
        a = [{"name": "-[YamsTests.ATests testA]"}]
        b = [{"name": "-[YamsTests.BTests testB]"}]
        full = self.write("full.jsonl", header(), mutant(1, killed_by=a), mutant(2, killed_by=b), mutant(3, "passed"), end())
        fresh = self.write("fresh.jsonl", header(), mutant(1, "passed"), mutant(2, killed_by=b), mutant(3, "passed"), end())
        kept = {"reusedFrom": {"resultsFile": full, "session": 1}}
        args = ["--test-file", "Tests/YamsTests/ATests.swift", "--xctest", clone]
        good = self.write("good.jsonl", header(reused=1, reusedFrom=full), mutant(1, "passed"),
                          mutant(2, killed_by=b, **kept), mutant(3, "passed"), end())
        code, output = self.run_command("expect-test-change", full, good, fresh, *args)
        self.assertEqual(code, 0, output)
        bad = self.write("bad.jsonl", header(reused=2, reusedFrom=full), mutant(1, killed_by=a, **kept),
                         mutant(2, killed_by=b, **kept), mutant(3, "passed"), end())
        code, output = self.run_command("expect-test-change", full, bad, fresh, *args)
        self.assertEqual(code, 1, output)
        self.assertIn("A.swift:1:5:RelationalOperatorReplacement:0: kept, though only ATests.swift's tests killed it", output)

    # Only a reuse of `full` that saw a test file change passes: one that took the edit for another kind of change,
    # reused other results, or never reused, fails.
    def test_expectTestChange_needsAReuseThatSawATestFileChange(self):
        a = [{"name": "a()", "location": "ATests.swift:3:5"}]
        b = [{"name": "b()", "location": "BTests.swift:3:5"}]
        full = self.write("full.jsonl", header(), mutant(1, killed_by=b), mutant(2, killed_by=a), mutant(3, "passed"), end())
        fresh = self.write("fresh.jsonl", header(), mutant(1, killed_by=b), mutant(2, "passed"), mutant(3, "passed"), end())
        kept = {"reusedFrom": {"resultsFile": full, "session": 1}}
        reuse = self.write("reuse.jsonl", header(reused=1, reusedFrom=full), mutant(1, killed_by=b, **kept),
                           mutant(2, "passed"), mutant(3, "passed"), end())
        plain = self.write("plain.jsonl", header(), mutant(1, killed_by=b), mutant(2, "passed"), mutant(3, "passed"), end())
        elsewhere = self.write("elsewhere.jsonl", header(reused=1, reusedFrom=os.path.join(self.folder, "old.jsonl")),
                               mutant(1, killed_by=b, **kept), mutant(2, "passed"), mutant(3, "passed"), end())
        tests = self.write_text("tests.console", "Tested again: 3 as test files changed")
        other = self.write_text("other.console", "Tested again: 3 as other project files changed")
        args = ["--test-file", "Tests/X/ATests.swift"]
        code, output = self.run_command("expect-test-change", full, reuse, fresh, *args, "--console", tests)
        self.assertEqual(code, 0, output)
        code, output = self.run_command("expect-test-change", full, plain, fresh, *args, "--console", tests)
        self.assertEqual(code, 1, output)
        self.assertIn("the run's header names no results it reused", output)
        code, output = self.run_command("expect-test-change", full, elsewhere, fresh, *args, "--console", tests)
        self.assertEqual(code, 1, output)
        self.assertIn("old.jsonl, not", output)
        code, output = self.run_command("expect-test-change", full, reuse, fresh, *args, "--console", other)
        self.assertEqual(code, 1, output)
        self.assertIn("the console names no mutant tested again as test files changed", output)
        self.assertIn("as other project files changed", output)

    # An XCTest kill's file is the test file declaring its class, the only one whose name is unique and that alone
    # killed enough mutants.
    def test_pickTestChange_xctest_mapsClassesToTheirFiles(self):
        tests = os.path.join(self.folder, "Tests")
        os.makedirs(tests)
        for name, text in [("ATests.swift", "final class ATests: XCTestCase {}"),
                           ("BTests.swift", "class BTests: XCTestCase {}\nclass Helper {}")]:
            with open(os.path.join(tests, name), "w") as file:
                file.write(text)
        a, b = [{"name": "-[YamsTests.ATests testA]"}], [{"name": "-[YamsTests.BTests testB]"}]
        full = self.write("full.jsonl", header(discovered=5, to_test=5), *[mutant(n, killed_by=a) for n in (1, 2, 3)],
                          mutant(4, killed_by=a + b), mutant(5, killed_by=b), end())
        files = [os.path.join(tests, name) for name in ("ATests.swift", "BTests.swift")]
        code, output = self.run_command("pick-test-change", full, "--xctest", *files)
        self.assertEqual(code, 0, output)
        self.assertEqual(output.split(), [files[0], "3"])

    # The driver writes SwiftProjectLint's configurations byte for byte as the reference's runs had them: kept runs
    # and the reference's configuration check compare them.
    def test_theDriver_writesSwiftProjectLintsConfigurationsUnchanged(self):
        here = os.path.dirname(os.path.abspath(__file__))
        for kind in ("full", "release", "no-stop"):
            written = subprocess.run([os.path.join(here, "slow-acceptance.sh"), "--print-configuration", kind],
                                     env={**os.environ, "SLOW_TIER_AWAKE": "1"}, capture_output=True, text=True, check=True)
            with open(os.path.join(here, "selftest", f"swiftprojectlint-{kind}.yml")) as file:
                self.assertEqual(written.stdout, file.read(), kind)

    def test_expectStopResume_failsOnACancelledRunRecorded_orAMutantNeitherSessionTested(self):
        _, _, reference = self.reference(self.full())
        good = self.write("good.jsonl", header(), mutant(1), end(reason="interrupted", detail="SIGINT"),
                          header(session=2, to_test=2), mutant(2, "passed", session=2), mutant(3, "timeout", session=2),
                          end(session=2))
        self.assertEqual(self.run_command("expect-stop-resume", good, "--reference", reference)[0], 0)
        cancelled = self.write("bad.jsonl", header(), mutant(1, endedBy="exited", exitStatus=130),
                               end(reason="interrupted", detail="SIGINT"), header(session=2, to_test=2),
                               mutant(2, "passed", session=2), end(session=2))
        code, output = self.run_command("expect-stop-resume", cancelled, "--reference", reference)
        self.assertEqual(code, 1)
        self.assertIn("recorded a run that the stop ended", output)
        self.assertIn("neither session tested it", output)

    # What the resumed session discovers is checked as a whole run's is: no mutant the reference lacks, and a last
    # session that finished.
    def test_expectStopResume_failsOnAMutantTheReferenceLacks_orAnUnfinishedResume(self):
        _, _, reference = self.reference(self.full())
        stopped = [header(), mutant(1), end(reason="interrupted", detail="SIGINT"), header(session=2, to_test=3),
                   mutant(2, "passed", session=2), mutant(3, "timeout", session=2)]
        extra = self.write("extra.jsonl", *stopped, mutant(4, "passed", session=2), end(session=2))
        code, output = self.run_command("expect-stop-resume", extra, "--reference", reference)
        self.assertEqual(code, 1, output)
        self.assertIn("A.swift:4:5:RelationalOperatorReplacement:0: not in the reference", output)
        unended = self.write("unended.jsonl", *stopped)
        code, output = self.run_command("expect-stop-resume", unended, "--reference", reference)
        self.assertEqual(code, 1, output)
        self.assertIn("the last session ended without an end line", output)

    # A timeout run again before the stop has two lines in session 1, but is one mutant: two of three recorded is
    # still a stop in time.
    def test_expectStopResume_countsSessionOnesMutants_notItsLines(self):
        _, _, reference = self.reference(self.full())
        rerun = {"rerun": {"because": "timeout", "workers": 1}}
        good = self.write("good.jsonl", header(workers=4), mutant(1), mutant(3, "timeout"), mutant(3, "timeout", **rerun),
                          end(reason="interrupted", detail="SIGINT"), header(session=2, to_test=1),
                          mutant(2, "passed", session=2), end(session=2))
        code, output = self.run_command("expect-stop-resume", good, "--reference", reference)
        self.assertEqual(code, 0, output)

    def test_expectSince_boundsTheSelectionByGitsOwnDiff(self):
        _, _, reference = self.reference(self.write("f.jsonl", header(), mutant(1), mutant(2, "passed"),
                                                    mutant(7, path="Sources/B.swift"), end()))
        diff = os.path.join(self.folder, "diff")
        with open(diff, "w") as file:
            file.write("diff --git a/Sources/A.swift b/Sources/A.swift\n--- a/Sources/A.swift\n+++ b/Sources/A.swift\n"
                       "@@ -2 +2 @@\n-a\n+b\n"
                       "diff --git a/Tests/ATests.swift b/Tests/ATests.swift\n--- a/Tests/ATests.swift\n"
                       "+++ b/Tests/ATests.swift\n@@ -1,0 +2,3 @@\n+x\n")
        good = self.write("good.jsonl", header(), mutant(2, "passed"), end())
        self.assertEqual(self.run_command("expect-since", good, "--reference", reference, "--diff", diff)[0], 0)
        dropped = self.write("dropped.jsonl", header(), end())
        code, output = self.run_command("expect-since", dropped, "--reference", reference, "--diff", diff)
        self.assertEqual(code, 1)
        self.assertIn("on a changed line, and not tested", output)
        leaked = self.write("leaked.jsonl", header(), mutant(2, "passed"), mutant(7, path="Sources/B.swift"), end())
        code, output = self.run_command("expect-since", leaked, "--reference", reference, "--diff", diff)
        self.assertEqual(code, 1)
        self.assertIn("not in a changed file", output)

    # A new pin's first reference records its times with no times file yet.
    def test_times_makeTheFirstBaseline(self):
        runs = os.path.join(self.folder, "runs.tsv")
        with open(runs, "w") as file:
            file.write("name\twall_s\tload_at_start\n" "full\t100\t1\n" "full\t300\t2\n" "full\t900\t9\n")
        times = os.path.join(self.folder, "times.json")
        self.assertEqual(self.run_command("times", runs, "--baseline", times, "--update")[0], 0)
        self.assertEqual(verdicts.load_json(times), {"full": {"runs": 2, "wall_s": 200}})
        # A suite's update adds the scenarios not yet timed, keeps full's time, and isn't misled by reference rows.
        with open(runs, "a") as file:
            file.write("release\t50\t1\n" "full\t999\t1\n" "reference-1\t5\t1\n")
        self.assertEqual(self.run_command("times", runs, "--baseline", times, "--update")[0], 0)
        self.assertEqual(verdicts.load_json(times), {"full": {"runs": 2, "wall_s": 200}, "release": {"runs": 1, "wall_s": 50}})

    # since-nothing takes no time, and whole seconds give no ratio under a minute: no division by its median.
    def test_times_giveNoRatio_forAMedianUnderAMinute(self):
        runs = os.path.join(self.folder, "runs.tsv")
        with open(runs, "w") as file:
            file.write("name\twall_s\tload_at_start\n" "since-nothing\t0\t1\n" "full\t120\t1\n")
        times = os.path.join(self.folder, "times.json")
        with open(times, "w") as file:
            json.dump({"since-nothing": {"runs": 1, "wall_s": 0.0}, "full": {"runs": 1, "wall_s": 100}}, file)
        code, output = self.run_command("times", runs, "--baseline", times)
        self.assertEqual(code, 0, output)
        self.assertIn("under a minute: no ratio", output)
        self.assertIn("1.20× its median", output)

    # The since check leaves out what SwiftMutator does by default: the same list as its sources'.
    def test_defaultExcludes_areSwiftMutators(self):
        here = os.path.dirname(os.path.abspath(__file__))
        source = os.path.join(here, "..", "..", "Sources", "muterCore", "MutationSteps", "SourceFileExcludes.swift")
        with open(source) as file:
            text = file.read()
        lists = [re.findall(r'"([^"]*)"', re.search(rf"static let {name}: \[FilePath\] = \[(.*?)\]", text, re.S).group(1))
                 for name in ("alwaysExcluded", "excludedByDefault")]
        self.assertEqual(verdicts.DEFAULT_EXCLUDES, lists[0] + lists[1])

    def test_excludes_matchAsSwiftMutatorDoes(self):
        excludes = verdicts.DEFAULT_EXCLUDES + ["**/BuiltInRules.swift"]
        self.assertTrue(verdicts.excluded("Tests/CoreTests/ATests.swift", excludes))
        self.assertTrue(verdicts.excluded("Packages/X/Sources/X/BuiltInRules.swift", excludes))
        self.assertTrue(verdicts.excluded("BuiltInRules.swift", excludes))
        self.assertFalse(verdicts.excluded("Sources/Core/Linter.swift", excludes))
        self.assertFalse(verdicts.excluded("Sources/A/B.swift", ["Sources/*.swift"]))
        self.assertTrue(verdicts.excluded("Packages/Rules/Sources/A/B.swift", ["./Packages/Rules/**"]))
        self.assertFalse(verdicts.excluded("Packages/Visitors/Sources/B.swift", ["Packages/Rules/**"]))
        self.assertTrue(verdicts.excluded("Sources/A2.swift", ["Sources/*[0-9].swift"]))
        self.assertFalse(verdicts.excluded("Sources/Ax.swift", ["Sources/*[!x].swift"]))
        self.assertTrue(verdicts.excluded("Sources/Ay.swift", ["Sources/*[!x].swift"]))
        self.assertTrue(verdicts.excluded("Sources/[]x.swift", ["Sources/[]*.swift"]))


if __name__ == "__main__":
    unittest.main()
