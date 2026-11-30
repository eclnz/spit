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
operation copy: (input: FILE(Text, ext: ".txt")) -> FILE(Text, ext: ".txt")
    command: cp {input} {output}
operation total: (items: MANY(FILE(Text, ext: ".txt"))) -> FILE(Text, ext: ".txt")
    command: cat {items} > {output}
product copied: copy(scan)
    path: "out/{sub}_{ses}"
product all: total(copied[vary: [sub, ses]])
    path: "all"
"""


class FlagTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name).resolve()
        (self.root / "data").mkdir()
        for sub in ("01", "02", "03"):
            for ses in ("a", "b"):
                (self.root / f"data/{sub}_{ses}.txt").write_text(f"{sub}{ses}\n")
        (self.root / "pipeline.spit").write_text(PIPELINE)
        (self.root / "recipe.spitin").write_text('pipeline: "pipeline.spit"\nroot: "."\nflag motion: "qc.csv"\n')
        self.sheet = self.root / "qc.csv"

    def dag(self):
        spit = os.environ.get("SPIT")
        if not spit:
            self.skipTest("set SPIT to the compiler")
        path = self.root / "jobs.spitdag"
        process = subprocess.run(
            [spit, "dag", str(self.root / "recipe.spitin"), "-o", str(path)], capture_output=True, text=True
        )
        self.assertEqual(process.returncode, 0, process.stderr)
        return str(path)

    def test_without_a_sheet_nothing_is_flagged_and_nothing_waits(self):
        code, out, err = call("run", self.dag())
        self.assertEqual(code, 0, err)
        self.assertEqual(len((self.root / "all.txt").read_text().split()), 6)
        self.assertNotIn("held", out + err)
        self.assertFalse(self.sheet.exists())

    def test_a_row_drops_what_it_names_and_the_rest_go_through(self):
        written = "sub,ses,reason\n02,b,moved during the scan\n03,,withdrew\n"
        self.sheet.write_text(written)
        code, out, err = call("run", self.dag())
        self.assertEqual(code, 0, err)
        self.assertEqual((self.root / "all.txt").read_text().split(), ["01a", "01b", "02a"])
        self.assertIn("flag `motion`: 3 dropped", out + err)
        self.assertIn("dropped scan[sub=02,ses=b] (line 2): moved during the scan", out + err)
        self.assertEqual(self.sheet.read_text(), written)

    def test_removing_a_row_runs_what_it_dropped(self):
        self.sheet.write_text("sub,ses,reason\n02,b,moved during the scan\n")
        dag = self.dag()
        call("run", dag)
        self.sheet.write_text("sub,ses,reason\n")
        code, out, err = call("run", dag)
        self.assertEqual(code, 0, err)
        self.assertIn("02b", (self.root / "all.txt").read_text())

    def test_a_flag_sheet_has_no_verdict_column(self):
        self.sheet.write_text("sub,verdict,reason\n02,fail,moved\n")
        code, _, err = call("run", self.dag())
        self.assertEqual(code, 2)
        self.assertIn("a flag sheet lists what fails, so it has no `verdict` column", err)


if __name__ == "__main__":
    unittest.main()
