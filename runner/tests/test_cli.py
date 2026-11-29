import contextlib
import io
import json
import sys
import tempfile
import unittest
from importlib.metadata import version
from pathlib import Path
from unittest import mock

from spit_bash.cli import _parser, main
from spit_bash.load import blob_id
from spit_bash.schema import VERSION as DAG_VERSION
from support import artifact, document, job_entry, sample, UPPER, placed, job_log


def call(*argv, stdin=None):
    out, err = io.StringIO(), io.StringIO()
    with (
        contextlib.redirect_stdout(out),
        contextlib.redirect_stderr(err),
        mock.patch.object(sys, "stdin", io.StringIO(stdin or "")),
    ):
        code = main(list(argv))
    return code, out.getvalue(), err.getvalue()


class CliTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        (self.root / "source.txt").write_text("hello")
        self.data = sample(self.root)
        self.dag = self.root / "jobs.spitdag"

    def write(self):
        self.dag.write_text(json.dumps(placed(self.data)))
        return str(self.dag)

    def test_version_flags_need_no_subcommand(self):
        release = f"spit-bash {version('spit-bash')}\n"
        for flag, expected in (("-V", release), ("--version", release), ("--dag-version", f"{DAG_VERSION}\n")):
            with (
                self.subTest(flag=flag),
                contextlib.redirect_stdout(io.StringIO()) as out,
                self.assertRaises(SystemExit) as exited,
            ):
                main([flag])
            self.assertEqual(exited.exception.code, 0)
            self.assertEqual(out.getvalue(), expected)

    def test_local_core_default_is_four_and_allows_an_override(self):
        parser = _parser()
        self.assertEqual(parser.parse_args(["run", "jobs.spitdag"]).cores, 4)
        self.assertEqual(parser.parse_args(["run", "jobs.spitdag", "-j", "12"]).cores, 12)

    def test_a_saved_dag_warns_when_its_pipeline_files_changed(self):
        pipeline = self.root / "pipeline"
        (pipeline / "libs").mkdir(parents=True)
        (pipeline / "main.spit").write_text("source a : Text .txt\n")
        (pipeline / "libs/lib.spit").write_text("operation f(x: Text) -> Text\n")
        self.data["pipeline_folder"] = str(pipeline)
        self.data["pipeline_files"] = [
            {"path": "main.spit", "blob": blob_id((pipeline / "main.spit").read_bytes())},
            {"path": "libs/lib.spit", "blob": blob_id((pipeline / "libs/lib.spit").read_bytes())},
        ]
        _, _, err = call("plan", self.write())
        self.assertNotIn("warning", err)
        (pipeline / "main.spit").write_text("source a : Text .csv\n")
        (pipeline / "libs/lib.spit").unlink()
        code, _, err = call("plan", str(self.dag))
        self.assertEqual(code, 0, err)
        self.assertIn(
            "warning: the pipeline changed since this DAG was written: main.spit, libs/lib.spit (missing). "
            "Run the recipe, or spit dag again.",
            err,
        )

    def test_blob_id_is_what_git_hash_object_prints(self):
        self.assertEqual(blob_id(b"hello\n"), "ce013625030ba8dba906f756967f9e9ca394464a")

    def test_dir_holds_the_state_and_the_logs(self):
        folder = self.root / "elsewhere"
        code, _, err = call("run", self.write(), "--dir", str(folder))
        self.assertEqual(code, 0, err)
        self.assertTrue((folder / "state.jsonl").exists())
        self.assertTrue(any((folder / "runs").iterdir()))
        self.assertFalse((self.root / ".spit-bash").exists())
        code, out, _ = call("plan", str(self.dag), "--dir", str(folder))
        self.assertIn("2 jobs are current", out)

    def test_the_replaced_flags_are_gone(self):
        for argv in (
            ("run", "--state", "s.jsonl"),
            ("run", "--logs", "logs"),
            ("plan", "--job", "1"),
            ("run", "--only", "id=final"),
        ):
            with self.subTest(argv=argv), self.assertRaises(SystemExit):
                call(argv[0], self.write(), *argv[1:])

    def usage_error(self, *argv):
        err = io.StringIO()
        with contextlib.redirect_stderr(err), self.assertRaises(SystemExit) as exited:
            main(list(argv))
        self.assertEqual(exited.exception.code, 2)
        return err.getvalue()

    def test_a_usage_error_shows_the_commands_own_usage_and_the_nearest_option(self):
        dag = self.write()
        err = self.usage_error("plan", dag, "--verbse")
        self.assertTrue(err.startswith("usage: spit-bash plan "), err)
        self.assertIn("spit-bash plan: error: unrecognized argument `--verbse`; did you mean `--verbose`?", err)
        err = self.usage_error("run", dag, "--dry-run")
        self.assertIn("`--dry-run`; `spit-bash plan` shows what `run` would do", err)
        err = self.usage_error("run", dag, "-j", "0")
        self.assertTrue(err.startswith("usage: spit-bash run "), err)
        self.assertIn("-j/--cores must be at least 1", err)
        self.assertIn("unrecognized argument `--partial`", self.usage_error("plan", dag, "--partial"))

    def test_the_help_leaves_out_the_commands_for_slurm_alone(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out), self.assertRaises(SystemExit):
            main(["--help"])
        self.assertIn("COMMAND", out.getvalue())
        self.assertIn("check-site", out.getvalue())
        self.assertNotRegex(out.getvalue(), r"\b(job|probe)\b.*for Slurm")

    def test_a_missing_file_is_named_without_a_python_error_number(self):
        code, _, err = call("plan", str(self.root / "absent.spitdag"))
        self.assertEqual(code, 2)
        self.assertEqual(err, f"error: {self.root / 'absent.spitdag'}: No such file or directory\n")

    def test_explain_chooses_its_job_as_the_other_commands_do(self):
        dag = self.write()
        code, out, err = call("explain", dag, "--product", "final.txt")
        self.assertEqual(code, 0, err)
        self.assertIn("Job 2: op2", out)
        code, _, err = call("explain", dag)
        self.assertEqual(code, 2)
        self.assertIn("name the job to explain with --job ID", err)
        code, out, err = call("explain", dag, "--job", "1")
        self.assertEqual(code, 0, err)

    def test_run_json_gives_the_counts_and_each_jobs_outcome_on_stdout(self):
        code, out, err = call("run", self.write(), "--json")
        self.assertEqual(code, 0, err)
        result = json.loads(out)
        self.assertEqual(result["summary"]["done"], 2)
        self.assertEqual([(job["id"], job["outcome"]) for job in result["jobs"]], [(1, "done"), (2, "done")])
        self.assertTrue(all(job["log"] for job in result["jobs"]))
        self.assertIn("2 done, 0 checked, 0 failed, 0 current, 0 blocked", err)
        code, out, _ = call("run", self.write(), "--json")
        self.assertEqual([job["outcome"] for job in json.loads(out)["jobs"]], ["current", "current"])

    def test_plan_then_run_then_plan(self):
        code, out, _ = call("plan", self.write(), "--verbose")
        self.assertEqual(code, 0)
        self.assertIn("[1] ready   op1: output missing", out)
        code, out, err = call("run", str(self.dag))
        self.assertEqual(code, 0, err)
        self.assertIn("2 done, 0 checked, 0 failed, 0 current, 0 blocked", out)
        self.assertEqual((self.root / "final.txt").read_text(), "HELLO!")
        self.assertEqual(call("plan", str(self.dag))[1], "all 2 jobs are current\n")

    def test_run_counts_current_jobs_and_lists_them_only_when_asked(self):
        call("run", self.write())
        code, _, out = call("run", str(self.dag))
        self.assertEqual(code, 0)
        self.assertEqual(out.splitlines()[0], "all 2 jobs are current")
        self.assertNotIn("op1", out)
        _, _, out = call("run", str(self.dag), "--verbose")
        self.assertIn("[1] current op1", out)
        self.assertIn("[2] current op2", out)

    def test_run_counts_the_jobs_that_will_do_something_and_lists_them_only_when_asked(self):
        code, _, out = call("run", self.write())
        self.assertEqual(out.splitlines()[0], "1 job can start, 1 job will wait for it")
        self.assertNotIn("output missing", out)

    def test_a_partial_run_says_which_jobs_it_left_out_of_date(self):
        call("run", self.write())
        (self.root / "source.txt").write_text("changed")
        code, _, err = call("run", str(self.dag), "--product", "work/upper.txt")
        self.assertEqual(code, 0, err)
        self.assertIn("1 job outside the selection read outputs this run changed", err)
        self.assertEqual((self.root / "final.txt").read_text(), "HELLO!")
        code, _, err = call("run", str(self.dag))
        self.assertNotIn("outside the selection", err)

    def test_no_upstream_requires_the_files_but_never_runs_their_producer(self):
        args = (self.write(), "--product", "final.txt", "--no-upstream")
        code, out, _ = call("plan", *args, "--json")
        self.assertEqual(code, 1)
        jobs = json.loads(out)["jobs"]
        self.assertEqual([job["id"] for job in jobs], [2])
        self.assertEqual(jobs[0]["status"], "blocked")
        self.assertIn("work/upper.txt", jobs[0]["reason"])
        for flag in ("--force", "--partial"):
            with self.subTest(flag=flag):
                self.assertEqual(call("run", *args, flag)[0], 1)
                self.assertFalse((self.root / "work/upper.txt").exists())
                self.assertFalse((self.root / "final.txt").exists())

        existing = self.root / "work/upper.txt"
        existing.parent.mkdir()
        existing.write_text("existing")
        code, _, err = call("run", *args, "--force")
        self.assertEqual(code, 0, err)
        self.assertEqual(existing.read_text(), "existing")
        self.assertEqual((self.root / "final.txt").read_text(), "existing!")

    def test_no_upstream_keeps_dependencies_between_matching_jobs(self):
        self.data["jobs"][0]["stage"] = ["analysis"]
        self.data["jobs"][1]["stage"] = ["analysis", "report"]
        self.data["jobs"].append(job_entry(3, ["source.txt"], "other.txt", UPPER))
        args = (self.write(), "--stage", "analysis", "--no-upstream")
        code, out, _ = call("plan", *args, "--json")
        self.assertEqual(code, 0)
        jobs = json.loads(out)["jobs"]
        self.assertEqual([job["id"] for job in jobs], [1, 2])
        self.assertEqual(jobs[1]["waits_for"], [1])
        code, _, err = call("run", *args)
        self.assertEqual(code, 0, err)
        self.assertEqual((self.root / "final.txt").read_text(), "HELLO!")

    def test_no_upstream_does_not_move_an_excluded_jobs_file(self):
        code, _, err = call("run", self.write())
        self.assertEqual(code, 0, err)
        report = self.data["jobs"][1]
        report["outputs"]["output"]["path"] = "new.txt"
        report["commands"][0]["command"][-1] = [{"path": "new.txt"}]
        self.data["jobs"].append(job_entry(3, ["source.txt"], "final.txt", UPPER))
        self.data["jobs"][-1]["outputs"]["output"]["product"] = "other"
        args = (self.write(), "--product", "final.txt", "--no-upstream", "--move-files")
        code, out, err = call("plan", *args, "--json")
        self.assertEqual(code, 0, err)
        self.assertEqual(json.loads(out)["jobs"][0]["status"], "run")
        code, _, err = call("run", *args)
        self.assertEqual(code, 0, err)
        self.assertEqual((self.root / "final.txt").read_text(), "HELLO!")
        self.assertEqual((self.root / "new.txt").read_text(), "HELLO!")

    def test_plan_says_why_jobs_will_replace_outputs_on_disk_and_not_for_new_ones(self):
        _, out, _ = call("plan", self.write())
        self.assertNotIn("replace", out)
        call("run", str(self.dag))
        (self.root / "final.txt").unlink()
        _, out, _ = call("plan", str(self.dag), "--force")
        self.assertEqual(
            out.splitlines(),
            [
                "1 job can start, 1 job will wait for it",
                "1 job will replace existing outputs:",
                "  op1: forced",
            ],
        )
        _, out, _ = call("plan", str(self.dag), "--force", "--verbose")
        self.assertNotIn("will replace", out)

    def test_a_job_log_starts_with_why_it_ran(self):
        call("run", self.write())
        log = job_log(self.root / ".spit-bash", "work/upper.txt")
        self.assertEqual(log.read_text().splitlines()[0], "spit-bash: planned to run: output missing")
        call("run", str(self.dag), "--force")
        rerun = job_log(self.root / ".spit-bash", "work/upper.txt")
        self.assertNotEqual(rerun, log)
        self.assertEqual(rerun.read_text().splitlines()[0], "spit-bash: planned to run: forced")
        self.assertEqual(log.read_text().splitlines()[0], "spit-bash: planned to run: output missing")

    def test_a_partial_run_that_rewrites_the_same_bytes_leaves_nothing_out_of_date(self):
        call("run", self.write())
        code, out, err = call("run", str(self.dag), "--product", "work/upper.txt", "--force")
        self.assertEqual(code, 0, err)
        self.assertIn("1 done", out)
        self.assertIn("1 output was rewritten with the same content; nothing outside the selection needs to run", err)
        self.assertNotIn("out of date", err)
        self.assertEqual(call("plan", str(self.dag))[1], "all 2 jobs are current\n")

    def test_a_partial_run_with_compare_stat_counts_every_rewritten_output_as_changed(self):
        call("run", self.write())
        _, _, err = call("run", str(self.dag), "--product", "work/upper.txt", "--force", "--compare", "stat")
        self.assertIn("1 job outside the selection read outputs this run changed", err)

    def test_reads_stdin_and_needs_root_when_dag_has_none(self):
        self.data["root"] = None
        code, _, err = call("plan", "-", stdin=json.dumps(placed(self.data)))
        self.assertEqual(code, 2)
        self.assertIn("pass --root", err)
        code, out, _ = call("plan", "-", "--root", str(self.root), stdin=json.dumps(placed(self.data)))
        self.assertEqual(code, 0)
        self.assertIn("1 job can start, 1 job will wait for it", out)

    def test_blocked_job_does_not_stop_independent_jobs(self):
        self.data["external_inputs"].append(artifact("missing.txt"))
        self.data["jobs"].append(job_entry(3, ["missing.txt"], "other.txt", UPPER))
        code, out, err = call("run", self.write(), "--partial")
        self.assertEqual(code, 1)
        self.assertIn("blocked: op3: missing external input: missing.txt", err)
        self.assertEqual((self.root / "final.txt").read_text(), "HELLO!")
        self.assertIn("2 done, 0 checked, 0 failed, 0 current, 1 blocked", out)

    def test_failure_prints_the_end_of_the_log(self):
        self.data["jobs"][0]["commands"][0]["command"][2] = ["import sys; print('something broke'); sys.exit(4)"]
        code, _, err = call("run", self.write())
        self.assertEqual(code, 1)
        self.assertIn("[1] failed: command exited with status 4", err)
        self.assertIn("    something broke", err)
        self.assertIn("[1] held up 1 other job", err)
        self.assertNotIn("[2] failed", err)

    def test_plan_json_and_partial_dag(self):
        self.data["left_out"] = [{"identity": "report[id=1]", "reasons": ["missing input"]}]
        code, out, err = call("plan", self.write(), "--json")
        self.assertEqual(code, 0)
        self.assertIn("partial DAG: 1 output(s) left out", err)
        plan = json.loads(out)
        self.assertEqual(plan["left_out"], ["report[id=1]"])
        self.assertEqual(
            plan["jobs"][0],
            {
                "id": 1,
                "operation": "op1",
                "status": "run",
                "reason": "output missing",
                "code": "output_missing",
                "waits_for": [],
                "caused_by": None,
                "holds_up": 0,
            },
        )

    def test_the_command_list_gives_each_command_one_line(self):
        from spit_bash.cli import SUMMARY

        for action, summary in SUMMARY.items():
            with self.subTest(action=action.value):
                self.assertLessEqual(len(summary), 56)
                self.assertNotIn("\n", summary)

    def test_adopt(self):
        (self.root / "work").mkdir()
        (self.root / "work/upper.txt").write_text("HELLO")
        (self.root / "final.txt").write_text("HELLO!")
        code, out, _ = call("adopt", self.write())
        self.assertEqual(code, 0)
        self.assertEqual(out, "adopted 2 jobs\n")
        self.assertEqual(call("plan", str(self.dag))[1], "all 2 jobs are current\n")

    def test_adopt_counts_what_it_leaves_and_lists_jobs_when_asked(self):
        (self.root / "work").mkdir()
        (self.root / "work/upper.txt").write_text("HELLO")
        code, out, _ = call("adopt", self.write())
        self.assertEqual(code, 0)
        self.assertEqual(
            out.splitlines(), ["adopted 1 job; left 1", "  op2 x1: output missing", "  --verbose lists every job"]
        )
        _, out, _ = call("adopt", str(self.dag), "--verbose")
        self.assertIn("[2] left    op2: output missing", out)

    def test_only_runs_the_chosen_jobs_and_what_they_need(self):
        self.data["jobs"][1]["outputs"]["output"]["entities"] = {"id": "final"}
        code, out, err = call("run", self.write(), "--entity", "id=final")
        self.assertEqual(code, 0, err)
        self.assertIn("chose 1 of 2 jobs, and 1 they need", err)
        self.assertEqual((self.root / "final.txt").read_text(), "HELLO!")
        code, _, err = call("plan", str(self.dag), "--entity", "id=other")
        self.assertEqual(code, 2)
        self.assertIn("no output has id=other; id takes final", err)
        code, _, err = call("plan", str(self.dag), "--entity", "id")
        self.assertEqual(code, 2)
        self.assertIn("expected DIMENSION=VALUE", err)

    def test_plan_accepts_an_entity_value_list(self):
        self.data["jobs"][0]["outputs"]["output"]["entities"] = {"id": "upper"}
        self.data["jobs"][1]["outputs"]["output"]["entities"] = {"id": "final"}
        path = self.write()

        shorthand = call("plan", path, "--entity", "id=upper,final")
        self.assertEqual(shorthand[0], 0, shorthand[2])
        self.assertEqual(shorthand, call("plan", path, "--entity", "id=upper", "--entity", "id=final"))

    def test_product_and_stage_lists_mean_the_same_as_repeated_options(self):
        self.data["jobs"][0]["outputs"]["output"]["entities"] = {"id": "upper"}
        self.data["jobs"][1]["outputs"]["output"]["entities"] = {"id": "final"}
        self.data["jobs"][0]["stage"] = ["prepare"]
        self.data["jobs"][1]["stage"] = ["report", "final"]
        path = self.write()

        for option, listed, values in [
            ("--product", "work/upper.txt,final.txt", ["work/upper.txt", "final.txt"]),
            ("--stage", "prepare,report/final", ["prepare", "report/final"]),
        ]:
            with self.subTest(option):
                shorthand = call("plan", path, option, listed, "--entity", "id=final")
                self.assertEqual(shorthand[0], 0, shorthand[2])
                repeated = call(
                    "plan", path, *(part for value in values for part in (option, value)), "--entity", "id=final"
                )
                self.assertEqual(shorthand, repeated)
        code, _, err = call("plan", path, "--product", "final.txt,,work/upper.txt")
        self.assertEqual(code, 2)
        self.assertIn("expected a product between each comma, got `final.txt,,work/upper.txt`", err)
        code, _, err = call("plan", path, "--stage", "prepare,report/other")
        self.assertEqual(code, 2)
        self.assertIn("no job is in stage `report/other`", err)

    def test_force_only_reruns_the_matching_job_and_leaves_current_prerequisites_alone(self):
        self.data["jobs"][1]["outputs"]["output"]["entities"] = {"id": "final"}
        self.assertEqual(call("run", self.write())[0], 0)
        upstream = self.root / "work/upper.txt"
        upstream_stamp = upstream.stat().st_mtime_ns

        code, out, err = call("run", str(self.dag), "--entity", "id=final", "--force")

        self.assertEqual(code, 0, err)
        self.assertIn("1 job can start, 1 job is current", err)
        self.assertEqual(upstream.stat().st_mtime_ns, upstream_stamp)
        self.assertEqual((self.root / "final.txt").read_text(), "HELLO!")

    def test_force_selected_job_still_runs_when_a_prerequisite_is_stale(self):
        self.data["jobs"][1]["outputs"]["output"]["entities"] = {"id": "final"}
        self.assertEqual(call("run", self.write())[0], 0)
        (self.root / "source.txt").write_text("goodbye")

        code, out, err = call("run", str(self.dag), "--entity", "id=final", "--force")

        self.assertEqual(code, 0, err)
        self.assertIn("1 job can start, 1 job will wait for it", err)
        self.assertEqual((self.root / "work/upper.txt").read_text(), "GOODBYE")
        self.assertEqual((self.root / "final.txt").read_text(), "GOODBYE!")

    def test_force_without_a_selection_still_reruns_every_command_job(self):
        self.assertEqual(call("run", self.write())[0], 0)

        code, out, err = call("run", str(self.dag), "--force")

        self.assertEqual(code, 0, err)
        self.assertIn("1 job can start, 1 job will wait for it", err)

    def test_force_with_product_or_stage_only_forces_matching_jobs(self):
        self.data["jobs"][1]["outputs"]["output"]["product"] = "final"
        self.data["jobs"][0]["outputs"]["output"]["entities"] = {"id": "upper"}
        self.data["jobs"][1]["outputs"]["output"]["entities"] = {"id": "final"}
        self.data["jobs"][0]["stage"] = ["prepare"]
        self.data["jobs"][1]["stage"] = ["finish"]
        self.assertEqual(call("run", self.write())[0], 0)

        for selection in (("--product", "final"), ("--stage", "finish")):
            with self.subTest(selection=selection):
                code, out, err = call("run", str(self.dag), *selection, "--force")
                self.assertEqual(code, 0, err)
                self.assertIn("1 job can start, 1 job is current", err)

    def test_a_spitdag_is_given_alone(self):
        code, _, err = call("plan", self.write(), str(self.dag))
        self.assertEqual(code, 2)
        self.assertIn("expected one .spitdag, got 2 files", err)
        code, _, err = call("plan", "study.spitin", "--spit", str(self.root / "no-spit"))
        self.assertEqual(code, 2)
        self.assertIn("put spit on PATH, or pass --spit or set SPIT", err)

    def test_corrupt_state_and_bad_jobs_count(self):
        (self.root / ".spit-bash").mkdir()
        (self.root / ".spit-bash/state.jsonl").write_text("garbage\n")
        code, _, err = call("plan", self.write())
        self.assertEqual(code, 2)
        self.assertIn("cannot read state", err)
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            main(["run", str(self.dag), "-j", "0"])

    def test_a_job_needing_more_cores_than_the_run_has_runs_alone_with_a_note(self):
        self.data["jobs"][0]["cores"] = 4
        code, out, err = call("run", self.write(), "-j", "2")
        self.assertEqual(code, 0, err)
        self.assertIn("[1] needs 4 cores where the run has 2; it will run alone", err)
        self.assertEqual((self.root / "final.txt").read_text(), "HELLO!")

    def test_a_job_declaring_more_memory_than_the_run_has_is_refused(self):
        self.data["jobs"][1]["memory"] = 64 * 2**20
        code, out, err = call("run", self.write(), "--memory", "32M")
        self.assertEqual(code, 2)
        self.assertIn("[2] op2 needs 64M of memory where the run has 32M", err)
        self.assertIn("pass --no-enforce-memory to run it alone", err)
        self.assertNotIn("Running", out)
        self.assertFalse((self.root / "work/upper.txt").exists())
        code, out, err = call("run", self.write(), "--memory", "32M", "--no-enforce-memory")
        self.assertEqual(code, 0, err)
        self.assertIn("[2] needs 64M of memory where the run has 32M; it will run alone", err)
        self.assertEqual((self.root / "final.txt").read_text(), "HELLO!")

    def test_memory_takes_a_size_with_a_unit(self):
        for bad in ("lots", "1.5G", "0", "-2G"):
            with self.subTest(bad=bad), contextlib.redirect_stderr(io.StringIO()) as err, self.assertRaises(SystemExit):
                main(["run", self.write(), f"--memory={bad}"])
            self.assertIn("expected a size such as 512M or 32G", err.getvalue())
        code, _, err = call("run", self.write(), "--memory", "64m")
        self.assertEqual(code, 0, err)


if __name__ == "__main__":
    unittest.main()


class VariedOutputTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        (self.root / "source.txt").write_text("hello")

    def dag(self, script):
        path = self.root / "jobs.spitdag"
        path.write_text(
            json.dumps(document(self.root, [job_entry(1, ["source.txt"], "out.txt", script)], ["source.txt"]))
        )
        return str(path)

    def test_a_forced_rerun_that_changes_its_output_is_noted(self):
        dag = self.dag("import os, sys; open(sys.argv[2], 'wb').write(os.urandom(16))")
        self.assertEqual(call("run", dag)[0], 0)
        code, _, err = call("run", dag, "--force")
        self.assertEqual(code, 0, err)
        self.assertIn(
            "note: op1 gave different output from the same inputs (1 job); what reads it will rerun every time\n", err
        )

    def test_a_forced_rerun_that_repeats_its_output_is_not(self):
        dag = self.dag(UPPER)
        self.assertEqual(call("run", dag)[0], 0)
        code, _, err = call("run", dag, "--force")
        self.assertEqual(code, 0, err)
        self.assertNotIn("different output", err)
