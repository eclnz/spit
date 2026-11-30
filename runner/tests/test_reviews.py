import csv, io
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
    command: printf "%s\\\\n" {JOIN(VALUE(first, dim: sub), separator: ",")} {VALUE(first, dim: sub)} {VALUE(second, dim: sub)} > {output}
product made: copy_raw(raw)
    path: "work/{sub}"
product other: finish(raw)
    path: "other/{sub}"
product last: finish(made)
    path: "last/{sub}"
product total: merge(made[vary: [sub]], other[vary: [sub]])
    path: "total"
"""
PRODUCT_PIPELINE = """\
source raw: FILE(Text, ext: ".txt", dims: [sub])
    path: "data/{sub}"
operation copy_raw: (input: FILE(Text, ext: ".txt")) -> FILE(Text, ext: ".txt")
    command:
        cp {input} {output}
operation finish: (input: FILE(Text, ext: ".txt")) -> FILE(Text, ext: ".txt")
    command:
        cp {input} {output}
operation merge: (first: MANY(FILE(Text, ext: ".txt")), second: MANY(FILE(Text, ext: ".txt"))) -> FILE(Text, ext: ".txt")
    command:
        printf "%s\\\\n" {JOIN(VALUE(first, dim: sub), separator: ",")} {VALUE(first, dim: sub)} {VALUE(second, dim: sub)} > {output}
product made: copy_raw(raw)
    review: true
    path: "work/{sub}"
product other: finish(raw)
    path: "other/{sub}"
product last: finish(made)
    path: "last/{sub}"
product total: merge(made[vary: [sub]], other[vary: [sub]])
    path: "total"
"""
QC_PIPELINE = """\
source raw: FILE(Text, ext: ".txt", dims: [sub])
    path: "data/{sub}"
operation fit: (input: FILE(Text, ext: ".txt")) -> FILE(Fit, ext: ".txt")
    command:
        cp {input} {output}
operation plot: (input: FILE(Fit, ext: ".txt")) -> FILE(Figure, ext: ".txt")
    command:
        cp {input} {output}
operation compose: (input: FILE(Figure, ext: ".txt")) -> FILE(Evidence, ext: ".txt")
    command:
        cp {input} {output}
operation cohort: (items: MANY(FILE(Fit, ext: ".txt"))) -> FILE(Table, ext: ".txt")
    command:
        cat {items} > {output}
product fits: fit(raw)
    review: [overview]
    path: "work/{sub}"
product plots: plot(fits)
    path: "plots/{sub}"
product overview: compose(plots)
    path: "qc/{sub}"
stage analysis:
    product total: cohort(fits[vary: [sub]])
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

    def saved(self, pipeline=PIPELINE, *, reviewed=None):
        spit = os.environ.get("SPIT")
        if not spit:
            self.skipTest("set SPIT to the compiler")
        path = self.root / "jobs.spitdag"
        (self.root / "pipeline.spit").write_text(pipeline)
        recipe = (self.root / "recipe.spitin").read_text()
        if reviewed is None and "review: looked_at" not in pipeline:
            reviewed = ("made",)
        if reviewed is not None:
            lines = []
            for line in recipe.splitlines(keepends=True):
                if line.startswith("review looked_at:"):
                    lines.extend((f'review {product}: "qc.csv"\n' for product in reviewed))
                else:
                    lines.append(line)
            recipe = "".join(lines)
        compiled = self.root / "compiled.spitin"
        compiled.write_text(recipe)
        process = subprocess.run([spit, "dag", str(compiled), "-o", str(path)], capture_output=True, text=True)
        self.assertEqual(process.returncode, 0, process.stderr)
        return str(path)

    def run_saved(self, dag, *flags):
        code, out, err = call("run", dag, "--cores", "2", *flags)
        self.assertEqual(code, 0, err)
        return err + out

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
        return (dag, out + err)

    def explain_merge(self, dag):
        code, out, _ = call("plan", dag, "--json")
        merge = next((job["id"] for job in json.loads(out)["jobs"] if job["operation"] == "merge"))
        code, out, err = call("explain", dag, "--job", str(merge))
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
        dag = self.saved(
            """\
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
"""
        )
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
            "review: looked_at", "review: looked_at\nscreen usable:\n    command: grep -qx 01 {ARTIFACT()}"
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
            code, out, err = call("clean", dag, "--folder", str(last), *flags)
            self.assertEqual(code, 0, err)
            self.assertIn("1 path", out)
            self.assertIn("stray.txt", out)
            for protected in (record, rejected, review):
                self.assertNotIn(protected.name, out)
                self.assertTrue(protected.is_file())
        self.assertFalse(stray.exists())

    def test_bare_relative_screen_script_invalidates_both_cached_verdicts(self):
        pipeline = PIPELINE.replace(
            "review: looked_at", "review: looked_at\nscreen usable:\n    command: python3 decide.py {ARTIFACT()}"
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
                "review: looked_at", "review: looked_at\nscreen usable:\n    command: grep -qx 01 {ARTIFACT()}"
            )
            .replace("FILE(Text, review: [looked_at])", "FILE(Text)")
            .replace(
                'merge: (first: MANY(FILE(Text, ext: ".txt")), second: MANY(FILE(Text, ext: ".txt")))',
                'merge: (first: MANY(FILE(Text, ext: ".txt", review: [looked_at])), second: MANY(FILE(Text, ext: ".txt", screen: [usable])))',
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
                merge = next((job for job in data["jobs"] if job["operation"] == "merge"))
                part = next(
                    (
                        part
                        for arg in merge["commands"][0]["command"]
                        for part in arg
                        if isinstance(part, dict) and kind in part
                    )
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
                'operation publish_one: (input: FILE(Text, ext: ".txt", review: [publish])) -> FILE(Text)\n    command: cp {input} {output}\nproduct last: publish_one(made)',
            )
        )
        dag = self.saved(pipeline)
        self.assertIn("screen `usable` rejected", self.run_saved(dag))
        record = self.root / "work/made.screens.csv"
        self.assertIn("02,usable,fail,exit status 1", record.read_text())

        def launches():
            logs = (self.root / ".spit-bash/runs").glob("*/jobs/**/*.log")
            return sum((log.read_text().count("$ grep -qx 01 ") for log in logs))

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
            "review: looked_at", "review: looked_at\nscreen usable:\n    command: grep -qx 01 {ARTIFACT()}"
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
        pipeline = 'source extra: FILE(Text, ext: ".txt", dims: [sub])\n    path: "extra/{sub}"\n' + PIPELINE.replace(
            "product other: finish(raw)", "product other: finish(extra)"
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
        pipeline = """\
review: looked_at
default ext: ".txt"
source raw: FILE(Text, ext: ".txt", dims: [sub, ses])
    path: "data/{sub}_{ses}"
source extra: FILE(Text, ext: ".txt", dims: [sub, ses])
    path: "extra/{sub}_{ses}"
operation copy_raw: (input: FILE(Text, ext: ".txt")) -> FILE(Text, review: [looked_at])
    command: cp {input} {output}
operation finish: (input: FILE(Text, ext: ".txt")) -> FILE(Text)
    command: cp {input} {output}
operation merge: (first: MANY(FILE(Text, ext: ".txt")), second: MANY(FILE(Text, ext: ".txt"))) -> FILE(Text)
    command: printf "%s\\\\n" {VALUE(first, dim: sub)} {VALUE(second, dim: ses)} > {output}
product made: copy_raw(raw)
    path: "work/{sub}_{ses}"
product other: finish(extra)
    path: "other/{sub}_{ses}"
product total: merge(made[vary: [sub, ses]], other[vary: [ses, sub]])
    path: "total"
"""
        dag = self.saved(pipeline)
        jobs = json.loads(Path(dag).read_text())["jobs"]
        merge = next((job for job in jobs if job.get("collection")))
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
            "review: looked_at", "review: looked_at\nscreen usable:\n    command: test -s {ARTIFACT()}"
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
                "review: looked_at", "review: looked_at\nscreen usable:\n    command: grep -qx 01 {ARTIFACT()}"
            )
            .replace("review: [looked_at]", "screen: [usable]")
            .replace("product other: finish(raw)", "product other: finish(extra)")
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
                "review: looked_at", "review: looked_at\nscreen usable:\n    command: grep -qx never {ARTIFACT()}"
            )
            .replace("review: [looked_at]", "screen: [usable]")
            .replace(
                "product last: finish(made)",
                'operation rejected: (input: FILE(Text, ext: ".txt")) -> FILE(Text)\n    command: missing-screened-job-command {input} {output}\nproduct last: rejected(made)',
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

        pipeline = """\
review: looked_at
default ext: ".txt"
source raw: FILE(Text, ext: ".txt", dims: [sub])
    path: "data/{sub}"
operation gated: (input: FILE(Text, ext: ".txt")) -> FILE(Text, review: [looked_at])
    command: cp {input} {output}
""" + "".join((step(index) for index in range(1, 7)))
        dag = self.saved(pipeline)
        self.run_saved(dag, "--bypass-verdicts")
        self.assertTrue((self.root / "p6/02.txt").exists())
        self.csv.write_text("sub,verdict\n01,pass\n02,fail\n")
        self.assertIn(" failed, 5 not required, ", self.run_saved(dag))
        self.assertTrue((self.root / "p6/02.txt").exists())

    def test_one_input_port_attaches_checks_screens_and_reviews(self):
        pipeline = """\
review: looked_at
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

    def test_selected_analysis_runs_evidence_then_filters_the_cohort(self):
        dag = self.saved(QC_PIPELINE.replace("review: [overview]", "review: [plots, overview]"), reviewed=("fits",))
        report = self.run_saved(dag, "--stage", "analysis")
        self.assertIn("held for review", report)
        self.assertFalse((self.root / "total.txt").exists())
        with self.csv.open(newline="") as source:
            reader = csv.DictReader(source)
            header = reader.fieldnames
            rows = list(reader)
        self.assertEqual([row["@artifact"] for row in rows], ["fits[sub=01]", "fits[sub=02]"])
        for row, sub in zip(rows, ("01", "02")):
            paths = [Path(path) for path in row["@evidence"].splitlines()]
            self.assertEqual([path.parent.name for path in paths], ["plots", "qc"])
            self.assertEqual([path.read_text() for path in paths], [sub + "\n", sub + "\n"])
        rows[0]["verdict"] = "pass"
        rows[1]["verdict"] = "fail"
        with self.csv.open("w", newline="") as output:
            writer = csv.DictWriter(output, header)
            writer.writeheader()
            writer.writerows(rows)
        self.run_saved(dag, "--product", "total")
        self.assertEqual((self.root / "total.txt").read_text(), "01\n")

    def chain(self):
        dag = self.saved()
        self.run_saved(dag)
        with self.csv.open(newline="") as source:
            reader = csv.DictReader(source)
            header = reader.fieldnames
            rows = list(reader)
        for row in rows:
            row["verdict"] = "pass"
        with self.csv.open("w", newline="") as output:
            writer = csv.DictWriter(output, header)
            writer.writeheader()
            writer.writerows(rows)
        self.run_saved(dag)
        self.assertEqual((self.root / "last/01.txt").read_text(), "01\n")
        return dag

    def test_a_reviewed_output_made_again_unchanged_keeps_its_verdict_in_the_summary(self):
        dag = self.chain()
        (self.root / "work/01.txt").write_text("edited by hand\n")
        report = self.run_saved(dag)
        self.assertIn("gates held", report)
        summary = next(line for line in report.splitlines() if " done, " in line)
        self.assertNotIn("held for review", summary)
        self.assertIn("2 jobs held as this run started no longer wait for a review", report)
        self.assertNotIn("ready to inspect", report)
        _, out, _ = call("plan", dag)
        self.assertIn("are current", out)

    def test_a_held_jobs_outputs_are_not_left_over_while_a_move_waits_for_review(self):
        dag = self.chain()
        pipeline = PIPELINE.replace('path: "work/{sub}"', 'path: "moved/{sub}"').replace(
            'path: "last/{sub}"', 'path: "moved_last/{sub}"'
        )
        dag = self.saved(pipeline)
        code, _, err = call("plan", dag)
        self.assertEqual(code, 0, err)
        self.assertNotIn("left over", err)

    def test_quiet_leaves_out_spits_notes_and_each_jobs_lines(self):
        self.saved()
        recipe = str(self.root / "compiled.spitin")
        code, out, err = call("run", recipe, "-q")
        self.assertEqual(code, 0, err)
        self.assertNotIn("note: ", err)
        self.assertNotIn("] start", out + err)
        self.assertIn(" done, ", out)

    def test_log_counts_the_jobs_a_review_holds(self):
        dag = self.saved()
        self.run_saved(dag)
        code, _, err = call("log", dag, "--product", "last")
        self.assertEqual(code, 0, err)
        self.assertIn("chose 2 of 7 jobs", err)

    def verdicts(self, *words):
        with self.csv.open(newline="") as source:
            reader = csv.DictReader(source)
            header = reader.fieldnames
            rows = list(reader)
        for row, word in zip(rows[-len(words) :], words):
            row["verdict"] = word
        with self.csv.open("w", newline="") as output:
            writer = csv.DictWriter(output, header, lineterminator="\n")
            writer.writeheader()
            writer.writerows(rows)
        return rows

    def test_a_new_sheet_has_plain_line_endings_and_an_old_one_keeps_its_own(self):
        dag = self.saved()
        self.run_saved(dag)
        self.assertNotIn(b"\r", self.csv.read_bytes())
        self.csv.write_bytes(self.csv.read_bytes().replace(b"\n", b"\r\n"))
        (self.root / "data/03.txt").write_text("03\n")
        dag = self.saved()
        self.run_saved(dag)
        text = self.csv.read_bytes()
        self.assertIn(b"made[sub=03]", text)
        self.assertEqual(text.count(b"\n"), text.count(b"\r\n"))

    def test_moving_a_reviewed_output_keeps_its_verdict(self):
        dag = self.saved()
        self.run_saved(dag)
        self.verdicts("pass", "pass")
        self.run_saved(dag)
        before = self.csv.read_bytes()
        pipeline = PIPELINE.replace('path: "work/{sub}"', 'path: "moved/{sub}"').replace(
            'path: "last/{sub}"', 'path: "moved_last/{sub}"'
        )
        dag = self.saved(pipeline)
        _, out, _ = call("plan", dag)
        self.assertIn("4 jobs will move their outputs, 3 jobs are current", out)
        code, out, err = call("move", dag)
        self.assertEqual(code, 0, err)
        self.assertIn("4 jobs moved; every output is at the path the pipeline gives", out)
        self.assertIn("updated the evidence paths of 2 rows in the review sheets", err)
        moved = self.csv.read_bytes()
        self.assertEqual(moved, before.replace(b"/work/", b"/moved/"))
        self.assertNotEqual(moved, before)
        self.assertEqual((self.root / "moved/01.txt").read_text(), "01\n")
        self.assertEqual((self.root / "moved_last/01.txt").read_text(), "01\n")
        _, out, _ = call("plan", dag)
        self.assertIn("are current", out)

    def test_a_verdict_bound_to_the_paths_of_an_earlier_sheet_still_holds(self):
        from spit_bash.load import load_dag
        from spit_bash.review_evidence import revisions

        dag = self.saved()
        self.run_saved(dag)
        loaded = load_dag(io.StringIO(Path(dag).read_text()), None)
        with self.csv.open(newline="") as source:
            reader = csv.DictReader(source)
            header = reader.fieldnames
            rows = list(reader)
        for row in rows:
            path = "work/" + row["@artifact"].split("=")[1].rstrip("]") + ".txt"
            row["@revision"] = revisions(loaded, (path,), {})[1]
            row["verdict"] = "pass"
        header = [*header[: header.index("verdict")], "@revision", "verdict", "reason"]
        (self.root / ".spit-bash" / "reviews.json").unlink()
        with self.csv.open("w", newline="") as output:
            writer = csv.DictWriter(output, header)
            writer.writeheader()
            writer.writerows(rows)
        before = self.csv.read_bytes()
        self.run_saved(dag)
        self.assertEqual(self.csv.read_bytes(), before)
        self.assertEqual((self.root / "last/01.txt").read_text(), "01\n")

    def test_plan_warns_before_making_again_what_a_review_judged(self):
        dag = self.saved()
        self.run_saved(dag)
        self.verdicts("pass", "fail")
        self.run_saved(dag)
        (self.root / "data/01.txt").write_text("changed\n")
        _, out, err = call("plan", dag)
        self.assertIn("1 job will make again what a review has judged", err)
        self.assertIn("where 2 artifacts have a verdict on the last row", out)
        report = self.run_saved(dag)
        summary = next(line for line in report.splitlines() if " done, " in line)
        self.assertIn("(1 made what a review rejected)", summary)

    def test_a_long_list_of_ready_artifacts_is_cut_to_a_few(self):
        for sub in ("03", "04", "05"):
            (self.root / f"data/{sub}.txt").write_text(sub + "\n")
        dag = self.saved()
        report = self.run_saved(dag)
        self.assertEqual(report.count("ready to inspect: "), 3)
        self.assertIn("and 2 more ready to inspect, each with its evidence in", report)
        self.assertEqual(self.run_saved(dag, "--verbose").count("ready to inspect: "), 5)

    def test_the_sheet_holds_no_revision_and_the_runner_keeps_it(self):
        dag = self.saved()
        self.run_saved(dag)
        self.assertNotIn(b"@revision", self.csv.read_bytes())
        record = json.loads((self.root / ".spit-bash" / "reviews.json").read_text())
        self.assertEqual(sorted(record["sheets"][str(self.csv.resolve())]), ["made[sub=01]", "made[sub=02]"])

    def test_losing_the_runners_folder_asks_for_each_verdict_once_more(self):
        dag = self.saved()
        self.run_saved(dag)
        self.verdicts("pass", "pass")
        self.run_saved(dag)
        (self.root / ".spit-bash").rename(self.root / "lost")
        call("adopt", dag)
        report = self.run_saved(dag)
        self.assertIn("on the 2 rows this run added", report)
        rows = list(csv.DictReader(io.StringIO(self.csv.read_text())))
        self.assertEqual([row["verdict"] for row in rows], ["pass", "pass", "", ""])
        self.verdicts("pass", "pass")
        report = self.run_saved(dag)
        self.assertNotIn("held for review", report)

    def test_a_row_deleted_by_hand_asks_again(self):
        dag = self.saved()
        self.run_saved(dag)
        self.verdicts("pass", "pass")
        self.run_saved(dag)
        (self.root / "data/01.txt").write_text("changed\n")
        self.run_saved(dag)
        lines = self.csv.read_text().splitlines()
        self.assertEqual(len(lines), 4)
        self.csv.write_text("\n".join(lines[:-1]) + "\n")
        report = self.run_saved(dag)
        self.assertIn("on the 1 row this run added", report)
        self.assertFalse((self.root / "last/01.txt").read_text() == "changed\n")

    def test_changed_review_inputs_require_a_fresh_verdict(self):
        pipeline = (
            QC_PIPELINE.replace(
                'source raw: FILE(Text, ext: ".txt", dims: [sub])\n    path: "data/{sub}"',
                'source raw: FILE(Text, ext: ".txt", dims: [sub])\n    path: "data/{sub}"\nsource labels: FILE(Text, ext: ".txt", dims: [sub])\n    path: "labels/{sub}"',
            )
            .replace(
                'operation compose: (input: FILE(Figure, ext: ".txt")) -> FILE(Evidence, ext: ".txt")\n    command:\n        cp {input} {output}\n',
                'operation compose: (input: FILE(Figure, ext: ".txt"), label: FILE(Text, ext: ".txt")) -> FILE(Evidence, ext: ".txt")\n    command:\n        cat {input} {label} > {output}\n',
            )
            .replace("product overview: compose(plots)", "product overview: compose(plots, labels)")
        )
        (self.root / "labels").mkdir()
        for sub in ("01", "02"):
            (self.root / f"labels/{sub}.txt").write_text("ready\n")
        dag = self.saved(pipeline, reviewed=("fits",))
        self.run_saved(dag, "--stage", "analysis")

        def revise(*verdicts):
            with self.csv.open(newline="") as source:
                reader = csv.DictReader(source)
                header = reader.fieldnames
                rows = list(reader)
            for row, verdict in zip(rows[-len(verdicts) :], verdicts):
                row["verdict"] = verdict
            with self.csv.open("w", newline="") as output:
                writer = csv.DictWriter(output, header)
                writer.writeheader()
                writer.writerows(rows)
            return rows

        original = revise("pass", "fail")
        self.run_saved(dag, "--stage", "analysis")
        cohort = self.root / "total.txt"
        self.assertEqual(cohort.read_text(), "01\n")
        for path, contents in (("labels/01.txt", "adjusted\n"), ("data/01.txt", "revised fit\n")):
            (self.root / path).write_text(contents)
            self.assertIn("gates held 1 job(s)", self.run_saved(dag, "--stage", "analysis"))
            self.assertEqual(cohort.read_text(), "01\n")
            self.assertIn(contents, (self.root / "qc/01.txt").read_text())
            with self.csv.open(newline="") as source:
                rows = list(csv.DictReader(source))
            self.assertEqual(rows[:2], original)
            self.assertEqual(rows[-1]["@artifact"], "fits[sub=01]")
            self.assertEqual(rows[-1]["verdict"], "")
            saved = self.csv.read_bytes()
            self.run_saved(dag, "--stage", "analysis")
            self.assertEqual(self.csv.read_bytes(), saved)
            revise("pass")
            self.run_saved(dag, "--stage", "analysis")
        self.assertEqual(cohort.read_text(), "revised fit\n")

    def test_multi_output_call_records_each_products_own_verdict(self):
        pipeline = """\
source raw: FILE(Text, ext: ".txt", dims: [sub])
    path: "data/{sub}"
default path: "out/{PRODUCT()}/{sub}"
operation split: (input: FILE(Text, ext: ".txt")) -> (one: FILE(Text, ext: ".txt"), two: FILE(Text, ext: ".txt"))
    command:
        cp {input} {one}
        cp {input} {two}
operation finish: (input: FILE(Text, ext: ".txt")) -> FILE(Text, ext: ".txt")
    command:
        cp {input} {output}
product first, second: split(raw)
    review: true
product first_done: finish(first)
product second_done: finish(second)
"""
        (self.root / "recipe.spitin").write_text(
            """\
pipeline: "pipeline.spit"
root: "."
review first: "first.csv"
review second: "second.csv"
"""
        )
        dag = self.saved(pipeline)
        self.run_saved(dag, "--product", "first_done")
        first = self.root / "first.csv"
        second = self.root / "second.csv"
        self.assertIn("first[sub=01]", first.read_text())
        self.assertIn("second[sub=01]", second.read_text())
        first.write_text("sub,verdict\n01,pass\n")
        second.write_text("sub,verdict\n01,fail\n")
        self.run_saved(dag)
        self.assertTrue((self.root / "out/first_done/01.txt").exists())
        self.assertFalse((self.root / "out/second_done/01.txt").exists())

    def test_a_bare_review_builds_the_candidate_for_selected_stage(self):
        pipeline = PRODUCT_PIPELINE.replace(
            'product last: finish(made)\n    path: "last/{sub}"',
            'stage analysis:\n    product last: finish(made)\n        path: "last/{sub}"',
        )
        dag = self.saved(pipeline)
        self.assertEqual(json.loads(Path(dag).read_text())["version"], 20)
        report = self.run_saved(dag, "--stage", "analysis")
        self.assertIn("held for review", report)
        self.assertTrue(self.csv.exists())
        self.assertTrue((self.root / "work/01.txt").exists())
        self.assertFalse((self.root / "last/01.txt").exists())
        self.assertFalse((self.root / "other").exists())
        self.csv.write_text("sub,verdict\n01,pass\n")
        self.run_saved(dag, "--stage", "analysis")
        self.assertEqual((self.root / "last/01.txt").read_text(), "01\n")
        self.assertFalse((self.root / "last/02.txt").exists())

    def test_evidence_can_run_again_after_rejection(self):
        dag = self.saved(QC_PIPELINE, reviewed=("fits",))
        self.csv.write_text("sub,verdict\n01,fail\n02,pass\n")
        self.run_saved(dag, "--product", "overview")
        self.assertEqual((self.root / "qc/01.txt").read_text(), "01\n")
        self.assertFalse((self.root / "total.txt").exists())

    def test_another_review_still_gates_the_evidence_reader(self):
        second = self.root / "independent.csv"
        (self.root / "recipe.spitin").write_text(
            """\
pipeline: "pipeline.spit"
root: "."
review fits: "qc.csv"
review independent: "independent.csv"
"""
        )
        dag = self.saved(
            QC_PIPELINE.replace(
                'operation plot: (input: FILE(Fit, ext: ".txt"))',
                'operation plot: (input: FILE(Fit, ext: ".txt"), other: FILE(Fit, ext: ".txt"))',
            ).replace(
                "product plots: plot(fits)",
                'product independent: fit(raw)\n    review: true\n    path: "independent/{sub}"\nproduct plots: plot(fits, independent)',
            )
        )
        self.run_saved(dag, "--product", "total")
        self.assertTrue(second.exists())
        self.assertFalse(self.csv.exists())
        self.assertFalse((self.root / "plots/01.txt").exists())
        second.write_text("sub,verdict\n01,pass\n02,pass\n")
        self.run_saved(dag, "--product", "total")
        self.assertTrue(self.csv.exists())
        self.assertFalse((self.root / "total.txt").exists())

    def test_evidence_failure_does_not_publish_a_stale_figure(self):
        dag = self.saved(
            QC_PIPELINE.replace(
                'operation compose: (input: FILE(Figure, ext: ".txt")) -> FILE(Evidence, ext: ".txt")\n    command:\n        cp {input} {output}\n',
                'operation compose: (input: FILE(Figure, ext: ".txt")) -> FILE(Evidence, ext: ".txt")\n    command:\n        false {input} {output}\n',
            ),
            reviewed=("fits",),
        )
        stale = self.root / "qc/01.txt"
        stale.parent.mkdir()
        stale.write_text("stale")
        code, _, err = call("run", dag, "--product", "total")
        self.assertEqual(code, 1, err)
        self.assertFalse(self.csv.exists())

    def test_a_fit_restored_to_a_judged_revision_keeps_its_verdict(self):
        dag = self.saved(QC_PIPELINE, reviewed=("fits",))
        self.run_saved(dag, "--stage", "analysis")
        with self.csv.open(newline="") as source:
            reader = csv.DictReader(source)
            header = reader.fieldnames
            rows = list(reader)
        for row in rows:
            row["verdict"] = "pass"
        with self.csv.open("w", newline="") as output:
            writer = csv.DictWriter(output, header)
            writer.writeheader()
            writer.writerows(rows)
        self.run_saved(dag, "--stage", "analysis")
        cohort = self.root / "total.txt"
        self.assertEqual(cohort.read_text(), "01\n02\n")

        (self.root / "data/01.txt").write_text("revised fit\n")
        self.assertIn("gates held 1 job(s)", self.run_saved(dag, "--stage", "analysis"))
        with self.csv.open(newline="") as source:
            self.assertEqual(len(list(csv.DictReader(source))), 3)

        (self.root / "data/01.txt").write_text("01\n")
        self.assertIn("gates held 1 job(s)", self.run_saved(dag, "--stage", "analysis"))
        self.assertNotIn("gates held", self.run_saved(dag, "--stage", "analysis"))
        self.assertEqual(cohort.read_text(), "01\n02\n")
        with self.csv.open(newline="") as source:
            self.assertEqual(len(list(csv.DictReader(source))), 3)

    def test_run_creates_and_extends_a_sheet_of_ready_artifacts(self):
        relative = "qc/human_review.csv"
        (self.root / "recipe.spitin").write_text(f'pipeline: "pipeline.spit"\nroot: "."\nreview made: "{relative}"\n')
        sheet = self.root / relative
        dag = self.saved(PRODUCT_PIPELINE)
        code, _, err = call("plan", dag)
        self.assertEqual(code, 0, err)
        self.assertFalse(sheet.exists())
        report = self.run_saved(dag, "--entity", "sub=01")
        self.assertIn(f"record verdicts in {self.root.resolve() / relative}, created by this run", report)
        header, row = list(csv.reader(io.StringIO(sheet.read_text())))
        self.assertEqual(header, ["sub", "@artifact", "@evidence", "verdict", "reason"])
        self.assertEqual(row[:3], ["01", "made[sub=01]", str(self.root.resolve() / "work/01.txt")])
        self.assertEqual(row[3:], ["", ""])
        row[0] = "1"
        row[-2:] = ["pass", "checked, by QC"]
        with sheet.open("w", newline="") as output:
            csv.writer(output).writerows([header, row])
        saved = sheet.read_bytes()
        self.run_saved(dag)
        self.assertTrue(sheet.read_bytes().startswith(saved))
        rows = list(csv.reader(io.StringIO(sheet.read_text())))
        self.assertEqual(rows[:2], [header, row])
        self.assertEqual(len(rows), 3)
        self.assertEqual(rows[2][:3], ["02", "made[sub=02]", str(self.root.resolve() / "work/02.txt")])
        self.assertEqual(rows[2][3:], ["", ""])
        self.assertTrue((self.root / "last/01.txt").exists())
        self.assertFalse((self.root / "last/02.txt").exists())
        populated = sheet.read_bytes()
        self.run_saved(dag)
        self.assertEqual(sheet.read_bytes(), populated)

    def test_existing_verdict_file_is_left_as_written(self):
        dag = self.saved(PRODUCT_PIPELINE)
        existing = b"sub,verdict,reason\r\n01,pass,looked good\r\n"
        self.csv.write_bytes(existing)
        self.run_saved(dag)
        self.assertEqual(self.csv.read_bytes(), existing)

    def test_bypassing_verdicts_does_not_write_a_sheet(self):
        dag = self.saved(PRODUCT_PIPELINE)
        self.run_saved(dag, "--bypass-verdicts")
        self.assertFalse(self.csv.exists())

    def test_failed_artifacts_are_not_added_to_the_sheet(self):
        dag = self.saved(PRODUCT_PIPELINE.replace("cp {input} {output}", "grep -x 01 {input} > {output}", 1))
        code, _, err = call("run", dag)
        self.assertEqual(code, 1, err)
        rows = list(csv.DictReader(io.StringIO(self.csv.read_text())))
        self.assertEqual([row["@artifact"] for row in rows], ["made[sub=01]"])

    def test_review_sheet_cannot_take_a_planned_output_path(self):
        (self.root / "recipe.spitin").write_text('pipeline: "pipeline.spit"\nroot: "."\nreview made: "work/02.txt"\n')
        dag = self.saved(PRODUCT_PIPELINE)
        code, _, err = call("run", dag, "--entity", "sub=01")
        self.assertEqual(code, 2, err)
        self.assertIn("review file overlaps an artifact", err)
        self.assertFalse((self.root / "work/02.txt").exists())

    def test_generated_row_can_record_a_verdict_without_dimensions(self):
        pipeline = """\
source raw: FILE(Text, ext: ".txt")
    path: "data/01"
operation make: (input: FILE(Text, ext: ".txt")) -> FILE(Text, ext: ".txt")
    command:
        cp {input} {output}
operation finish: (input: FILE(Text, ext: ".txt")) -> FILE(Text, ext: ".txt")
    command:
        cp {input} {output}
product made: make(raw)
    review: true
    path: "made"
product last: finish(made)
    path: "last"
"""
        dag = self.saved(pipeline)
        self.run_saved(dag)
        header, row = list(csv.reader(io.StringIO(self.csv.read_text())))
        self.assertEqual(header, ["@artifact", "@evidence", "verdict", "reason"])
        self.assertEqual(row[0], "made")
        row[-2] = "pass"
        with self.csv.open("w", newline="") as output:
            csv.writer(output).writerows([header, row])
        self.run_saved(dag)
        self.assertTrue((self.root / "last.txt").exists())

    def test_one_call_attaches_checks_and_screens(self):
        (self.root / "recipe.spitin").write_text('pipeline: "pipeline.spit"\nroot: "."\n')
        pipeline = """\
check sound:
    command: test -s {ARTIFACT()}
screen usable:
    command: grep -qx 01 {ARTIFACT()}
source raw: FILE(Text, ext: ".txt", dims: [sub])
    path: "data/{sub}"
operation gated_copy: (input: FILE(Text, ext: ".txt", check: [sound], screen: [usable])) -> FILE(Text, ext: ".txt")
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


if __name__ == "__main__":
    unittest.main()
