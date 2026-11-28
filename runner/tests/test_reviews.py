import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

from test_cli import call


PIPELINE = """\
review: looked_at
default ext: ".txt"
source raw: FILE(Text, ext: ".txt", dims: [sub])
    path: "data/{sub}"
operation copy_raw: (input: FILE(Text, ext: ".txt")) -> FILE(Text, review: [looked_at])
    command: cp {input} {output}
operation finish: (input: FILE(Text, ext: ".txt")) -> FILE(Text)
    command: cp {input} {output}
operation merge: (first: MANY(FILE(Text, ext: ".txt")), second: MANY(FILE(Text, ext: ".txt"))) -> FILE(Text)
    command: printf "%s\u005c\u005cn" {JOIN(VALUE(first, dim: sub), separator: ",")} {VALUE(first, dim: sub)} {VALUE(second, dim: sub)} > {output}
product made: copy_raw(raw)
    path: "work/{sub}"
product other: finish(raw)
    path: "other/{sub}"
product last: finish(made)
    path: "last/{sub}"
product total: merge(made[vary: [sub]], other[vary: [sub]])
    path: "total"
"""


class ReviewTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.csv = self.root / "qc.csv"
        (self.root / "data").mkdir()
        for sub in ("01", "02"):
            (self.root / f"data/{sub}.txt").write_text(sub + "\n")
        (self.root / "recipe.spitin").write_text('pipeline: "pipeline.spit"\nroot: "."\nreview looked_at: "qc.csv"\n')

    def saved(self, pipeline=PIPELINE):
        spit = os.environ.get("SPIT")
        if not spit:
            self.skipTest("set SPIT to the compiler")
        path = self.root / "jobs.spitdag"
        (self.root / "pipeline.spit").write_text(pipeline)
        process = subprocess.run(
            [spit, "dag", str(self.root / "recipe.spitin"), "-o", str(path)], capture_output=True, text=True
        )
        self.assertEqual(process.returncode, 0, process.stderr)
        return str(path)

    def run_saved(self, dag, *flags):
        code, _, err = call("run", dag, "--cores", "2", *flags)
        self.assertEqual(code, 0, err)
        return err

    def test_a_recipe_named_through_a_symlink_reports_one_spelling_of_the_root(self):
        link = self.root.parent / f"{self.root.name}-link"
        link.symlink_to(self.root)
        self.addCleanup(link.unlink)
        spit = os.environ.get("SPIT")
        if not spit:
            self.skipTest("set SPIT to the compiler")
        (self.root / "pipeline.spit").write_text(PIPELINE)
        dag = str(self.root / "jobs.spitdag")
        process = subprocess.run([spit, "dag", str(link / "recipe.spitin"), "-o", dag], capture_output=True, text=True)
        self.assertEqual(process.returncode, 0, process.stderr)
        real = self.root.resolve()
        err = self.run_saved(dag)
        code, out, plan_err = call("plan", dag, "--json")
        self.assertEqual(code, 0, plan_err)
        self.assertIn(f"record verdicts in {real / 'qc.csv'}", err)
        self.assertIn(f"ready to inspect: {real / 'work'}", err)
        self.assertEqual(json.loads(out)["reviews"][0]["file"], str(real / "qc.csv"))
        for text in (err, out, plan_err):
            self.assertNotIn(str(link), text)

    def swap_verdicts(self):
        dag = self.saved()
        self.csv.write_text("sub,verdict\n01,pass\n02,fail\n")
        self.run_saved(dag)
        self.csv.write_text("sub,verdict\n01,fail\n02,pass\n")
        code, out, err = call("plan", dag)
        self.assertEqual(code, 0, err)
        return dag, out + err

    def explain_merge(self, dag):
        code, out, _ = call("plan", dag, "--json")
        merge = next(job["id"] for job in json.loads(out)["jobs"] if job["operation"] == "merge")
        code, out, err = call("explain", str(merge), dag)
        self.assertEqual(code, 0, err)
        return out

    def test_a_rejected_job_is_still_in_the_dag_and_its_aggregate_reads_other_artifacts(self):
        dag, planned = self.swap_verdicts()
        self.assertNotIn("no longer in the DAG", planned)
        self.assertIn("not the artifacts the record holds, so no file is compared with it", self.explain_merge(dag))

    def test_a_rejected_jobs_record_is_not_handed_to_a_job_with_the_same_bytes(self):
        for sub in ("01", "02"):
            (self.root / f"data/{sub}.txt").write_text("same\n")
        dag, planned = self.swap_verdicts()
        self.assertNotIn("recorded at other paths", planned)
        out = self.explain_merge(dag)
        self.assertNotIn("only touched", out)
        self.assertIn("not the artifacts the record holds", out)
        self.run_saved(dag)
        self.csv.write_text("sub,verdict\n01,pass\n02,pass\n")
        code, out, err = call("plan", dag)
        self.assertEqual(code, 0, err)
        self.assertIn("1 job can start", out)

    def test_same_dag_resumes_and_changes_cached_paired_membership(self):
        dag = self.saved()
        code, out, _ = call("plan", dag, "--json")
        self.assertEqual(code, 0, out)
        self.assertEqual(len(json.loads(out)["reviews"][0]["targets"]), 2)
        err = self.run_saved(dag)
        self.assertIn("ready to inspect", err)
        self.assertFalse((self.root / "total.txt").exists())
        self.csv.write_text("sub,verdict,reason\n01,pass,\n02,pass,\n")
        self.run_saved(dag)
        self.assertEqual((self.root / "total.txt").read_text().splitlines(), ["01,02", "01", "02", "01", "02"])
        self.csv.write_text("sub,verdict,reason\n01,pass,\n02,fail,blurred\n")
        self.assertIn("not required", self.run_saved(dag))
        self.assertEqual((self.root / "total.txt").read_text().splitlines(), ["01"] * 3)
        self.assertTrue((self.root / "last/02.txt").exists())
        self.assertIn("0 done", self.run_saved(dag))

    def test_a_screen_withholds_a_calculation_and_its_consumer(self):
        dag = self.saved("""\
review: looked_at
screen usable:
    command: grep -qx 01 {ARTIFACT()}
source raw: FILE(Scalar, ext: ".txt", dims: [sub])
    path: "data/{sub}"
operation double: (value: FILE(Scalar, ext: ".txt", screen: [usable])) -> FILE(Scalar, ext: ".txt")
    calculate: value * 2
operation finish: (value: FILE(Scalar, ext: ".txt")) -> FILE(Text, ext: ".txt")
    command: printf '%s\\n' {SCALAR(value)} > {output}
product calculated: double(raw)
    path: "calculated/{sub}"
product final: finish(calculated)
    path: "final/{sub}"
""")
        self.run_saved(dag)
        self.assertEqual((self.root / "calculated/01.txt").read_bytes(), b"2.0\n")
        self.assertEqual((self.root / "final/01.txt").read_bytes(), b"2.0\n")
        self.assertFalse((self.root / "calculated/02.txt").exists())
        self.assertFalse((self.root / "final/02.txt").exists())

    def test_bypass_runs_through_missing_or_malformed_verdicts(self):
        dag = self.saved()
        self.csv.write_text("sub,verdict\n01,typo\n")
        code, _, err = call("plan", dag)
        self.assertEqual(code, 2)
        self.assertIn("qc.csv line 2", err)
        self.assertIn("verdicts bypassed", self.run_saved(dag, "--bypass-verdicts"))
        self.assertTrue((self.root / "last/02.txt").exists())
        self.assertTrue((self.root / "total.txt").exists())
        self.csv.write_text("sub,verdict\n01,pass\n02,fail\n")
        self.run_saved(dag)
        self.assertEqual((self.root / "total.txt").read_text().splitlines(), ["01"] * 3)

    def test_clean_keeps_verdict_files_and_rejected_potential_outputs(self):
        recipe = self.root / "recipe.spitin"
        recipe.write_text(recipe.read_text().replace('"qc.csv"', '"last/qc.csv"'))
        pipeline = PIPELINE.replace(
            "review: looked_at",
            "review: looked_at\nscreen usable:\n    command: grep -qx 01 {ARTIFACT()}",
        ).replace(
            'finish: (input: FILE(Text, ext: ".txt")) -> FILE(Text)',
            'finish: (input: FILE(Text, ext: ".txt")) -> FILE(Text, screen: [usable])',
        )
        dag = self.saved(pipeline)
        self.run_saved(dag, "--bypass-verdicts")
        last = self.root / "last"
        review = last / "qc.csv"
        review.write_text("sub,verdict\n01,pass\n02,fail\n")
        self.run_saved(dag)
        record = last / "last.screens.csv"
        rejected = last / "02.txt"
        self.assertTrue(record.is_file())
        self.assertTrue(rejected.is_file())
        stray = last / "stray.txt"
        stray.write_text("unowned\n")
        for flags in ((), ("--yes",)):
            code, out, err = call("clean", dag, str(last), *flags)
            self.assertEqual(code, 0, err)
            self.assertIn("1 path", out)
            self.assertIn("stray.txt", out)
            for protected in (record, rejected, review):
                self.assertNotIn(protected.name, out)
                self.assertTrue(protected.is_file())
        self.assertFalse(stray.exists())

    def test_bare_relative_screen_script_invalidates_both_cached_verdicts(self):
        pipeline = PIPELINE.replace(
            "review: looked_at",
            "review: looked_at\nscreen usable:\n    command: python3 decide.py {ARTIFACT()}",
        ).replace("review: [looked_at]", "screen: [usable]")
        dag = self.saved(pipeline)
        script = self.root / "decide.py"
        record = self.root / "work/made.screens.csv"
        total = self.root / "total.txt"
        script.write_text("raise SystemExit(1)\n")
        self.assertIn("screen `usable` rejected", self.run_saved(dag))
        self.assertFalse(total.exists())
        script.write_text("raise SystemExit(0)\n")
        self.run_saved(dag)
        self.assertIn("01,usable,pass,", record.read_text())
        self.assertEqual(total.read_text().splitlines(), ["01,02", "01", "02", "01", "02"])
        script.write_text("raise SystemExit(1)\n")
        self.assertIn("screen `usable` rejected", self.run_saved(dag))
        self.assertIn("01,usable,fail,", record.read_text())
        self.assertTrue(total.is_file())

    def test_screen_can_reject_a_pair_held_by_review_on_the_other_port(self):
        pipeline = (
            PIPELINE.replace(
                "review: looked_at",
                "review: looked_at\nscreen usable:\n    command: grep -qx 01 {ARTIFACT()}",
            )
            .replace("FILE(Text, review: [looked_at])", "FILE(Text)")
            .replace(
                'merge: (first: MANY(FILE(Text, ext: ".txt")), second: MANY(FILE(Text, ext: ".txt")))',
                'merge: (first: MANY(FILE(Text, ext: ".txt", review: [looked_at])), '
                'second: MANY(FILE(Text, ext: ".txt", screen: [usable])))',
            )
        )
        dag = self.saved(pipeline)
        self.csv.write_text("sub,verdict\n01,pass\n")
        for _ in range(2):
            self.assertIn("screen `usable` rejected", self.run_saved(dag))
            self.assertEqual((self.root / "total.txt").read_text().splitlines(), ["01"] * 3)
        (self.root / "data/02.txt").write_text("01\n")
        self.assertIn("held for review", self.run_saved(dag))
        self.assertEqual((self.root / "total.txt").read_text().splitlines(), ["01"] * 3)

    def test_collection_arguments_cannot_name_a_different_member(self):
        pipeline = PIPELINE.replace(
            '{JOIN(VALUE(first, dim: sub), separator: ",")} {VALUE(first, dim: sub)} {VALUE(second, dim: sub)}',
            "{first} {JOIN(first)} {LIST(first)}",
        )
        dag = Path(self.saved(pipeline))
        original = dag.read_bytes()
        self.csv.write_text("sub,verdict\n01,pass\n02,fail\n")
        for kind in ("member", "join", "list"):
            with self.subTest(kind=kind):
                data = json.loads(original)
                merge = next(job for job in data["jobs"] if job["operation"] == "merge")
                part = next(
                    part
                    for arg in merge["commands"][0]["command"]
                    for part in arg
                    if isinstance(part, dict) and kind in part
                )
                if kind == "member":
                    part[kind]["path"] = "work/02.txt"
                else:
                    part[kind][0] = "work/02.txt"
                dag.write_text(json.dumps(data))
                code, _, err = call("run", str(dag))
                self.assertEqual(code, 2, err)
                self.assertIn(f"job {merge['id']}", err)
                self.assertIn("port 0 offset 0", err)
                self.assertIn("work/02.txt", err)
                self.assertIn("work/01.txt", err)
                self.assertFalse((self.root / "total.txt").exists())

    def test_automatic_screen_reuses_verdict_and_accepts_a_human_override(self):
        (self.root / "data/03.txt").write_text("03\n")
        recipe = self.root / "recipe.spitin"
        recipe.write_text(recipe.read_text() + 'review publish: "release.csv"\n')
        pipeline = (
            PIPELINE.replace(
                "review: looked_at",
                "review: looked_at\nreview: publish\nscreen usable:\n    command: grep -qx 01 {ARTIFACT()}",
            )
            .replace("review: [looked_at]", "review: [looked_at], screen: [usable]")
            .replace(
                "product last: finish(made)",
                'operation publish_one: (input: FILE(Text, ext: ".txt", review: [publish])) -> FILE(Text)\n'
                "    command: cp {input} {output}\n"
                "product last: publish_one(made)",
            )
        )
        dag = self.saved(pipeline)
        self.assertIn("screen `usable` rejected", self.run_saved(dag))
        record = self.root / "work/made.screens.csv"
        self.assertIn("02,usable,fail,exit status 1", record.read_text())

        def launches():
            logs = (self.root / ".spit-bash/runs").glob("*/jobs/**/*.log")
            return sum(log.read_text().count("$ grep -qx 01 ") for log in logs)

        self.assertEqual(launches(), 3)
        self.assertIn("0 done", self.run_saved(dag))
        self.assertEqual(launches(), 3)
        record.unlink()
        self.assertIn("0 done", self.run_saved(dag))
        self.assertEqual(launches(), 6)
        self.csv.write_text("sub,verdict\n02,pass\n")
        (self.root / "release.csv").write_text("sub,verdict\n02,pass\n")
        report = self.run_saved(dag)
        self.assertIn("ready to inspect", report)
        self.assertIn("screen `usable` rejected", report)
        self.assertFalse((self.root / "last/01.txt").exists())
        self.assertTrue((self.root / "last/02.txt").exists())
        self.assertFalse((self.root / "last/03.txt").exists())
        self.assertIn("02,usable,reviewed", record.read_text())
        self.assertEqual((self.root / "total.txt").read_text().splitlines(), ["01,02", "01", "02", "01", "02"])

    def test_no_upstream_requires_the_producer_of_a_pending_screen(self):
        pipeline = PIPELINE.replace(
            "review: looked_at",
            "review: looked_at\nscreen usable:\n    command: grep -qx 01 {ARTIFACT()}",
        ).replace("review: [looked_at]", "review: [looked_at], screen: [usable]")
        dag = self.saved(pipeline)
        (self.root / "work").mkdir()
        (self.root / "work/02.txt").write_text("02\n")
        args = (dag, "--product", "last", "--entity", "sub=02", "--no-upstream")
        for action in ("plan", "run"):
            with self.subTest(action=action):
                code, _, err = call(action, *args)
                self.assertEqual(code, 2, err)
                self.assertIn("needs a screen verdict from an excluded producer", err)
                self.assertFalse((self.root / "last/02.txt").exists())
        self.csv.write_text("sub,verdict\n02,pass\n")
        self.run_saved(dag, *args[1:])
        self.assertEqual((self.root / "last/02.txt").read_text(), "02\n")

    def test_missing_paired_input_only_blocks_a_required_member(self):
        (self.root / "extra").mkdir()
        (self.root / "extra/01.txt").write_text("01\n")
        pipeline = 'source extra: FILE(Text, ext: ".txt", dims: [sub])\n    path: "extra/{sub}"\n' + (
            PIPELINE.replace("product other: finish(raw)", "product other: finish(extra)")
        )
        dag = self.saved(pipeline)
        self.csv.write_text("sub,verdict\n01,pass\n02,fail\n")
        self.run_saved(dag)
        self.assertEqual((self.root / "total.txt").read_text().splitlines(), ["01"] * 3)
        self.csv.write_text("sub,verdict\n01,pass\n02,pass\n")
        code, _, err = call("run", dag)
        self.assertEqual(code, 1, err)
        self.assertIn("nothing was run", err)

    def test_a_missing_mate_over_two_dimensions_varied_in_reverse_blocks_only_its_member(self):
        (self.root / "extra").mkdir()
        for sub in ("01", "02"):
            for ses in ("a", "b"):
                (self.root / f"data/{sub}_{ses}.txt").write_text(sub + "\n")
                if (sub, ses) != ("02", "b"):
                    (self.root / f"extra/{sub}_{ses}.txt").write_text(ses + "\n")
        pipeline = (
            "review: looked_at\n"
            'default ext: ".txt"\n'
            'source raw: FILE(Text, ext: ".txt", dims: [sub, ses])\n'
            '    path: "data/{sub}_{ses}"\n'
            'source extra: FILE(Text, ext: ".txt", dims: [sub, ses])\n'
            '    path: "extra/{sub}_{ses}"\n'
            'operation copy_raw: (input: FILE(Text, ext: ".txt")) -> FILE(Text, review: [looked_at])\n'
            "    command: cp {input} {output}\n"
            'operation finish: (input: FILE(Text, ext: ".txt")) -> FILE(Text)\n'
            "    command: cp {input} {output}\n"
            'operation merge: (first: MANY(FILE(Text, ext: ".txt")), second: MANY(FILE(Text, ext: ".txt"))) -> FILE(Text)\n'
            '    command: printf "%s\u005c\u005cn" {VALUE(first, dim: sub)} {VALUE(second, dim: ses)} > {output}\n'
            "product made: copy_raw(raw)\n"
            '    path: "work/{sub}_{ses}"\n'
            "product other: finish(extra)\n"
            '    path: "other/{sub}_{ses}"\n'
            "product total: merge(made[vary: [sub, ses]], other[vary: [ses, sub]])\n"
            '    path: "total"\n'
        )
        dag = self.saved(pipeline)
        jobs = json.loads(Path(dag).read_text())["jobs"]
        merge = next(job for job in jobs if job.get("collection"))
        self.assertEqual(merge["collection"]["varied"], ["sub", "ses"])
        self.assertEqual([gap["member"] for gap in merge["missing"]], [["02", "b"]])
        self.csv.write_text("sub,verdict\n01,pass\n02,fail\n")
        self.run_saved(dag)
        self.assertEqual((self.root / "total.txt").read_text().splitlines(), ["01", "01", "a", "b"])
        self.csv.write_text("sub,verdict\n01,pass\n02,pass\n")
        code, _, err = call("run", dag)
        self.assertEqual(code, 1, err)
        self.assertIn("nothing was run", err)

    def test_partial_run_does_not_screen_a_blocked_producers_old_output(self):
        pipeline = PIPELINE.replace(
            "review: looked_at",
            "review: looked_at\nscreen usable:\n    command: test -s {ARTIFACT()}",
        ).replace("review: [looked_at]", "screen: [usable]")
        dag = self.saved(pipeline)
        self.run_saved(dag)
        old = self.root / "last/02.txt"
        old.unlink()
        (self.root / "data/02.txt").unlink()
        code, _, err = call("run", dag, "--partial")
        self.assertEqual(code, 1, err)
        self.assertFalse(old.exists(), err)

    def test_screen_rejection_drops_a_paired_members_blocked_producer(self):
        pipeline = (
            PIPELINE.replace(
                "review: looked_at",
                "review: looked_at\nscreen usable:\n    command: grep -qx 01 {ARTIFACT()}",
            )
            .replace("review: [looked_at]", "screen: [usable]")
            .replace(
                "product other: finish(raw)",
                "product other: finish(extra)",
            )
        )
        (self.root / "extra").mkdir()
        for sub in ("01", "02"):
            (self.root / f"extra/{sub}.txt").write_text(sub + "\n")
        dag = self.saved('source extra: FILE(Text, ext: ".txt", dims: [sub])\n    path: "extra/{sub}"\n' + pipeline)
        (self.root / "extra/02.txt").unlink()
        code, _, err = call("run", dag, "--partial")
        self.assertEqual(code, 1, err)
        self.assertIn("screen `usable` rejected", err)
        self.assertTrue((self.root / "total.txt").exists(), err)
        self.assertEqual((self.root / "total.txt").read_text().splitlines(), ["01"] * 3)

    def test_rejected_work_does_not_require_its_executable(self):
        pipeline = (
            PIPELINE.replace(
                "review: looked_at",
                "review: looked_at\nscreen usable:\n    command: grep -qx never {ARTIFACT()}",
            )
            .replace("review: [looked_at]", "screen: [usable]")
            .replace(
                "product last: finish(made)",
                'operation rejected: (input: FILE(Text, ext: ".txt")) -> FILE(Text)\n'
                "    command: missing-screened-job-command {input} {output}\n"
                "product last: rejected(made)",
            )
        )
        dag = self.saved(pipeline)
        self.assertIn("not required", self.run_saved(dag))
        self.assertFalse((self.root / "last/01.txt").exists())
        self.assertTrue((self.root / "other/01.txt").exists())

    def test_reuse_distinguishes_two_different_members_with_identical_bytes(self):
        for sub in ("01", "02"):
            (self.root / f"data/{sub}.txt").write_text("same\n")
        pipeline = PIPELINE.replace(
            '{JOIN(VALUE(first, dim: sub), separator: ",")} {VALUE(first, dim: sub)} {VALUE(second, dim: sub)}',
            "{first}",
        )
        dag = self.saved(pipeline)
        for accepted, rejected in (("01", "02"), ("02", "01")):
            self.csv.write_text(f"sub,verdict\n{accepted},pass\n{rejected},fail\n")
            self.run_saved(dag)
            self.assertEqual((self.root / "total.txt").read_text(), f"work/{accepted}.txt\n")

    def test_review_chain_can_run_ahead_in_one_invocation(self):
        def step(index):
            prior = "raw" if index == 1 else f"p{index - 1}"
            return f'product p{index}: gated({prior})\n    path: "p{index}/{{sub}}"\n'

        pipeline = """review: looked_at
default ext: ".txt"
source raw: FILE(Text, ext: ".txt", dims: [sub])
    path: "data/{sub}"
operation gated: (input: FILE(Text, ext: ".txt")) -> FILE(Text, review: [looked_at])
    command: cp {input} {output}
""" + "".join(step(index) for index in range(1, 7))
        dag = self.saved(pipeline)
        self.run_saved(dag, "--bypass-verdicts")
        self.assertTrue((self.root / "p6/02.txt").exists())
        self.csv.write_text("sub,verdict\n01,pass\n02,fail\n")
        self.assertIn(" failed, 5 not required, ", self.run_saved(dag))
        self.assertTrue((self.root / "p6/02.txt").exists())

    def test_one_input_port_attaches_checks_screens_and_reviews(self):
        pipeline = """review: looked_at
check sound:
    command: test -s {ARTIFACT()}
screen usable:
    command: grep -qx 01 {ARTIFACT()}
source raw: FILE(Text, ext: ".txt", dims: [sub])
    path: "data/{sub}"
operation gated_copy: (input: FILE(Text, ext: ".txt", check: [sound], screen: [usable], review: [looked_at])) -> FILE(Text, ext: ".txt")
    command: cp {input} {output}
operation copy_raw: (input: FILE(Text, ext: ".txt")) -> FILE(Text, ext: ".txt")
    command: cp {input} {output}
product gated: gated_copy(raw)
    path: "gated/{sub}"
product other: copy_raw(raw)
    path: "other/{sub}"
"""
        dag = self.saved(pipeline)
        jobs = json.loads(Path(dag).read_text())["jobs"]
        self.assertEqual([len(job["checks"]) for job in jobs], [1, 1, 0, 0])
        self.run_saved(dag)
        self.assertTrue((self.root / "gated/01.txt").is_file())
        self.assertFalse((self.root / "gated/02.txt").exists())
        self.assertTrue((self.root / "other/02.txt").is_file())
        self.csv.write_text("sub,verdict\n02,fail\n")
        self.run_saved(dag)
        self.assertIn("02,usable,reviewed", (self.root / "raw.screens.csv").read_text())
        self.assertFalse((self.root / "gated/02.txt").exists())
        self.csv.write_text("sub,verdict\n02,pass\n")
        self.run_saved(dag)
        self.assertTrue((self.root / "gated/02.txt").is_file())

    def test_screen_launch_failure_fails_execution(self):
        dag = self.saved(
            PIPELINE.replace(
                "review: looked_at",
                "review: looked_at\nscreen usable:\n    command: missing-screen-command {ARTIFACT()}",
            ).replace("review: [looked_at]", "screen: [usable]")
        )
        code, _, err = call("run", dag)
        self.assertEqual(code, 1, err)
        self.assertIn("screen usable", err)
        self.assertNotIn("screen `usable` rejected", err)
        self.assertFalse((self.root / "total.txt").exists())

    def test_a_signal_is_an_execution_failure_rather_than_a_verdict(self):
        declaration = "screen usable:\n    command: python3 -c 'import os, signal; os.kill(os.getpid(), signal.SIGTERM)' {ARTIFACT()}"
        dag = self.saved(
            PIPELINE.replace("review: looked_at", f"review: looked_at\n{declaration}").replace(
                "review: [looked_at]", "screen: [usable]"
            )
        )
        code, _, err = call("run", dag)
        self.assertEqual(code, 1, err)
        self.assertIn("command terminated by signal 15", err)
        self.assertFalse((self.root / "work/made.screens.csv").exists())

    def test_runtime_screens_fail_closed_on_slurm(self):
        dag = self.saved(
            PIPELINE.replace(
                "review: looked_at", "review: looked_at\nscreen usable:\n    command: test -s {ARTIFACT()}"
            ).replace("review: [looked_at]", "screen: [usable]")
        )
        code, _, err = call("run", dag, "--executor", "slurm")
        self.assertEqual(code, 2)
        self.assertIn("require --executor local", err)
        self.assertFalse((self.root / "work/01.txt").exists())

    def test_bypass_still_runs_artifact_checks(self):
        pipeline = PIPELINE.replace(
            "review: looked_at", "review: looked_at\ncheck sound:\n    command: test ! -s {ARTIFACT()}"
        )
        dag = self.saved(pipeline.replace("review: [looked_at]", "review: [looked_at], check: [sound]"))
        code, _, err = call("run", dag, "--bypass-verdicts")
        self.assertEqual(code, 1, err)
        self.assertIn("check sound", err)
        self.assertFalse((self.root / "last/01.txt").exists())


if __name__ == "__main__":
    unittest.main()
