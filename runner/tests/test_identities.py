import os
import subprocess
import tempfile
import unittest
from pathlib import Path

from test_cli import call

PIPELINE = """\
flag: motion
source scan: FILE(Text, ext: ".txt", dims: [sub, ses], flag: [motion])
    path: "data/{sub}_{ses}"
operation pool: (sessions: MANY(FILE(Text, ext: ".txt"), min: 2)) -> FILE(Text, ext: ".txt")
    command: cat {sessions} > {output}
operation report: (subjects: MANY(FILE(Text, ext: ".txt")), roster: IDENTITIES) -> FILE(Text, ext: ".txt")
    command: python3 -c "import sys; print(*sys.argv[1:], sep='\\\\n')" {JOIN(VALUE(roster, dim: sub))} {JOIN(STATUS(roster))} {JOIN(REASON(roster), separator: ";")} {JOIN(AT(roster))} > {output}
product subject: pool(scan[vary: [ses]])
    path: "out/{sub}"
product summary: report(subject[vary: [sub]], IDENTITIES(subject[vary: [sub]]@status@))
    path: "summary"
"""

RECIPE = """\
pipeline: "pipeline.spit"
root: "."
flag motion: "qc.csv"
exclude: GROUPS([sub], when: COUNT(scan) < 2)
    reason: "fewer than two sessions"
"""


class IdentityTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name).resolve()
        (self.root / "data").mkdir()
        for sub, sessions in (("01", "ab"), ("02", "ab"), ("03", "a")):
            for ses in sessions:
                (self.root / f"data/{sub}_{ses}.txt").write_text(f"{sub}{ses}\n")
        (self.root / "recipe.spitin").write_text(RECIPE)
        (self.root / "qc.csv").write_text("sub,ses,reason\n02,b,moved during the scan\n")

    def run_with(self, status=""):
        spit = os.environ.get("SPIT")
        if not spit:
            self.skipTest("set SPIT to the compiler")
        (self.root / "pipeline.spit").write_text(PIPELINE.replace("@status@", status))
        dag = self.root / "jobs.spitdag"
        process = subprocess.run(
            [spit, "dag", str(self.root / "recipe.spitin"), "-o", str(dag)], capture_output=True, text=True
        )
        self.assertEqual(process.returncode, 0, process.stderr)
        code, out, err = call("run", str(dag))
        self.assertEqual(code, 0, err)
        return (self.root / "summary.txt").read_text().splitlines()

    def test_the_roster_gives_each_identity_its_fate_reason_and_where_it_was_dropped(self):
        subs, statuses, reasons, places = self.run_with()
        self.assertEqual(subs, "01,02,03")
        self.assertEqual(statuses, "kept,dropped,dropped")
        self.assertEqual(reasons, ";1 of 2 members dropped; 2 needed (moved during the scan);fewer than two sessions")
        self.assertEqual(places, ",subject,recipe")

    def test_status_keeps_only_the_identities_asked_for(self):
        self.assertEqual(self.run_with(", status: kept")[0], "01")
        self.assertEqual(self.run_with(", status: dropped")[0], "02,03")

    def test_a_changed_flag_runs_the_report_again(self):
        self.run_with()
        (self.root / "qc.csv").write_text("sub,ses,reason\n")
        self.assertEqual(self.run_with()[1], "kept,kept,dropped")

    def test_a_member_waiting_for_review_holds_the_job(self):
        spit = os.environ.get("SPIT")
        if not spit:
            self.skipTest("set SPIT to the compiler")
        pipeline = PIPELINE.replace("@status@", "").replace(
            "report(subject[vary: [sub]],", "report(scan[vary: [sub, ses]],"
        )
        pipeline = pipeline.replace('    path: "out/{sub}"\n', '    path: "out/{sub}"\n    review: true\n')
        (self.root / "pipeline.spit").write_text(pipeline)
        (self.root / "recipe.spitin").write_text(RECIPE + 'review subject: "checked.csv"\n')
        dag = self.root / "jobs.spitdag"
        process = subprocess.run(
            [spit, "dag", str(self.root / "recipe.spitin"), "-o", str(dag)], capture_output=True, text=True
        )
        self.assertEqual(process.returncode, 0, process.stderr)
        code, out, err = call("run", str(dag))
        self.assertEqual(code, 0, err)
        self.assertFalse((self.root / "summary.txt").exists())
        self.assertIn("held for review", out + err)


if __name__ == "__main__":
    unittest.main()
