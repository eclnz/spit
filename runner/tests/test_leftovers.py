import json
import tempfile
import unittest
from pathlib import Path

from support import sample, state_at
from test_cli import call


class LeftoverTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        (self.root / "source.txt").write_text("hello")
        self.data = sample(self.root)
        self.dag = self.root / "jobs.spitdag"
        self.dag.write_text(json.dumps(self.data))
        code, _, err = call("run", str(self.dag))
        self.assertEqual(code, 0, err)
        self.data["jobs"] = self.data["jobs"][:1]
        self.data["jobs"][0]["dependents"] = []
        self.dag.write_text(json.dumps(self.data))

    def test_plan_reports_them_and_changes_nothing(self):
        code, _, err = call("plan", str(self.dag))
        self.assertEqual(code, 0, err)
        self.assertIn("1 output (", err)
        self.assertIn(
            "left over from jobs the pipeline no longer has; run --remove-leftovers to delete "
            "those unchanged since their run, or --verbose to list them",
            err,
        )
        _, _, err = call("plan", str(self.dag), "--verbose")
        self.assertRegex(err, r"\n  final\.txt \(\d+ bytes\)\n")
        self.assertTrue((self.root / "final.txt").exists())

    def test_a_run_reports_them_and_deletes_them_only_when_asked(self):
        code, _, err = call("run", str(self.dag))
        self.assertEqual(code, 0, err)
        self.assertIn("left over from jobs the pipeline no longer has", err)
        self.assertTrue((self.root / "final.txt").exists())
        code, _, err = call("run", str(self.dag), "--remove-leftovers")
        self.assertEqual(code, 0, err)
        self.assertIn("; removing those unchanged since their run", err)
        self.assertFalse((self.root / "final.txt").exists())
        state = state_at(self.root)
        self.assertEqual(len(state.jobs), 1)
        state.close()
        _, _, err = call("plan", str(self.dag))
        self.assertNotIn("left over", err)

    def test_an_output_changed_since_its_run_is_kept(self):
        (self.root / "final.txt").write_text("edited by hand, and longer than before")
        code, _, err = call("run", str(self.dag), "--remove-leftovers", "--verbose")
        self.assertEqual(code, 0, err)
        self.assertIn("removing those unchanged since their run, keeping 1 changed", err)
        self.assertIn("final.txt (38 bytes, changed since its run)", err)
        self.assertEqual((self.root / "final.txt").read_text(), "edited by hand, and longer than before")
        _, _, err = call("plan", str(self.dag))
        self.assertIn("left over", err)

    def test_a_partial_dag_reports_none(self):
        self.data["left_out"] = [{"identity": "final[]", "reasons": ["missing input"]}]
        self.dag.write_text(json.dumps(self.data))
        code, _, err = call("plan", str(self.dag))
        self.assertIn("partial DAG", err)
        self.assertNotIn("left over", err)


class ChangedPathTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        (self.root / "source.txt").write_text("hello")
        self.data = sample(self.root)
        self.dag = self.root / "jobs.spitdag"
        self.write()
        code, _, err = call("run", str(self.dag))
        self.assertEqual(code, 0, err)

    def write(self):
        self.dag.write_text(json.dumps(self.data))

    def give_final(self, path):
        final = self.data["jobs"][1]
        final["outputs"]["output"]["path"] = path
        final["commands"][0]["command"][-1] = [{"path": path}]
        self.write()

    def test_a_rerun_at_a_new_path_reports_the_old_output(self):
        self.give_final("final.md")
        code, _, err = call("plan", str(self.dag))
        self.assertEqual(code, 0, err)
        self.assertIn("1 output (6 bytes) left over at paths the pipeline no longer writes", err)
        self.assertIn("`spit-bash clean` lists them then", err)
        code, _, err = call("run", str(self.dag))
        self.assertEqual(code, 0, err)
        self.assertIn("left over at paths the pipeline no longer writes", err)
        self.assertTrue((self.root / "final.txt").exists())
        self.assertEqual((self.root / "final.md").read_text(), "HELLO!")
        _, _, err = call("plan", str(self.dag))
        self.assertNotIn("left over", err)

    def test_remove_leftovers_deletes_the_old_output_and_keeps_the_record(self):
        self.give_final("final.md")
        code, _, err = call("run", str(self.dag), "--remove-leftovers")
        self.assertEqual(code, 0, err)
        self.assertIn("left over at paths the pipeline no longer writes; removing those unchanged", err)
        self.assertFalse((self.root / "final.txt").exists())
        self.assertEqual((self.root / "final.md").read_text(), "HELLO!")
        _, out, err = call("plan", str(self.dag))
        self.assertIn("all 2 jobs are current", out)
        self.assertNotIn("left over", err)

    def test_an_output_that_will_be_moved_is_not_reported(self):
        self.give_final("final.md")
        code, _, err = call("plan", str(self.dag), "--move-files")
        self.assertEqual(code, 0, err)
        self.assertNotIn("left over", err)

    def test_a_move_removes_the_folders_it_empties(self):
        self.give_final("deep/er/final.txt")
        code, _, err = call("run", str(self.dag), "--move-files")
        self.assertEqual(code, 0, err)
        self.give_final("final.txt")
        code, out, err = call("run", str(self.dag), "--move-files")
        self.assertEqual(code, 0, err)
        self.assertIn("1 moved", out)
        self.assertEqual((self.root / "final.txt").read_text(), "HELLO!")
        self.assertFalse((self.root / "deep").exists())
        self.assertTrue((self.root / "work").is_dir())


if __name__ == "__main__":
    unittest.main()
