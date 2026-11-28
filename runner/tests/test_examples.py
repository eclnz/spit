import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SPIT = os.environ.get("SPIT") or shutil.which("spit")
EXAMPLES = Path(__file__).parents[2] / "examples" / "runnable"


def spit_bash(*args, stdin=None):
    env = dict(os.environ, PYTHONPATH=str(Path(__file__).parents[1] / "src"), SPIT=SPIT or "spit", COPYFILE_DISABLE="1")
    return subprocess.run(
        [sys.executable, "-m", "spit_bash", *args], input=stdin, env=env, capture_output=True, text=True
    )


@unittest.skipUnless(SPIT and EXAMPLES.is_dir(), "set SPIT, or put spit on PATH")
class ExampleTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.examples = Path(directory.name).resolve() / "examples"
        shutil.copytree(EXAMPLES, self.examples)

    def test_weather_versions_run_and_then_stay_current(self):
        folder = self.examples / "weather"
        results = {
            "v1_means": ("output/v1/climates/coast/dune.txt", "7.30\n"),
            "v2_checked": ("output/v2/summary/against_region/region=coast_site=dune.txt", "0.05\n"),
            "v3_scenarios": ("output/v3/report/written_summary.txt", "8 results, warmest dune under warm\n"),
            "v4_survey": ("output/v4/region_total/region=coast_alert=frost.txt", "1\n"),
        }
        for version, (output, text) in results.items():
            recipe = str(folder / version / f"{version}.spitin")
            result = spit_bash("run", recipe, "-j", "2")
            self.assertEqual(result.returncode, 0, f"{version}: {result.stderr}")
            self.assertEqual((folder / output).read_text(), text, version)
            again = spit_bash("plan", recipe)
            self.assertEqual(again.returncode, 0, f"{version}: {again.stderr}")
            self.assertIn("are current", again.stdout, version)
        self.assertEqual((folder / "output/v2/rank/ranking.txt").read_text(), "6.57\n6.47\n5.97\n5.77\n")

    def test_weather_survey_withholds_the_sites_a_review_has_not_passed(self):
        recipe = str(self.examples / "weather" / "v4_survey" / "v4_survey.spitin")
        result = spit_bash("run", recipe)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("review `looked_at`: 1 rejected, 1 held", result.stderr)
        made = {path.name for path in (self.examples / "weather/output/v4/alert_days").iterdir()}
        self.assertEqual(len(made), 4, made)
        self.assertFalse(any("alder" in name or "willow" in name for name in made), made)

    def test_a_declared_script_source_invalidates_its_operation(self):
        folder = self.examples / "declared-script"
        folder.mkdir()
        (folder / "scripts").mkdir()
        (folder / "scripts/transform.py").write_text(
            "import sys\nfrom pathlib import Path\nprint(Path(sys.argv[1]).read_text().upper(), end='')\n"
        )
        (folder / "input.txt").write_text("Hello\n")
        pipeline = folder / "analysis.spit"
        pipeline.write_text(
            'source script: FILE(Script, ext: ".py")\n'
            '    path: "scripts/transform"\n'
            'source lines: FILE(Lines, ext: ".txt")\n'
            '    path: "input"\n'
            'default path: "out/{PRODUCT()}"\n'
            'operation prepare: (lines: FILE(Lines, ext: ".txt")) -> FILE(Lines, ext: ".txt")\n'
            "    command: cp {lines} {output}\n"
            'operation process: (script: FILE(Script, ext: ".py"), lines: FILE(Lines, ext: ".txt")) -> FILE(Lines, ext: ".txt")\n'
            "    command: python3 {script} {lines} > {output}\n"
            "product prepared: prepare(lines)\n"
            "product result: process(script, prepared)\n"
        )

        result = spit_bash("run", str(pipeline), "--root", str(folder))

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((folder / "out/result.txt").read_text(), "HELLO\n")
        result = spit_bash("plan", str(pipeline), "--root", str(folder), "--verbose")
        self.assertIn("[1] current prepare: current", result.stdout)
        self.assertIn("[2] current process: current", result.stdout)

        script = folder / "scripts/transform.py"
        script.write_text(script.read_text().replace(".upper()", ".lower()"))
        result = spit_bash("plan", str(pipeline), "--root", str(folder), "--verbose")
        self.assertIn("[1] current prepare: current", result.stdout)
        self.assertIn("[2] ready   process: input changed", result.stdout)
        result = spit_bash("run", str(pipeline), "--root", str(folder))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((folder / "out/result.txt").read_text(), "hello\n")

    def test_a_weather_plan_can_be_read_from_stdin_and_select_one_site(self):
        folder = self.examples / "weather"
        recipe = str(folder / "v1_means/v1_means.spitin")
        dag = subprocess.run([SPIT, "dag", recipe], check=True, capture_output=True, text=True).stdout
        result = spit_bash("run", "-", "--entity", "site=dune", "-j", "3", stdin=dag)
        self.assertEqual(result.returncode, 0, result.stderr)
        output = folder / "output/v1/climates/coast/dune.txt"
        self.assertEqual(output.read_text(), "7.30\n")
        self.assertFalse((folder / "output/v1/climates/coast/kelp.txt").exists())
        result = spit_bash("plan", recipe, "--entity", "site=dune", "--verbose")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.count(" current "), 4, result.stdout)

    def test_a_bad_weather_review_stops_before_any_job(self):
        folder = self.examples / "weather"
        recipe = str(folder / "v4_survey/v4_survey.spitin")
        verdicts = folder / "survey/qc/looked_at.csv"
        saved = folder / "review.spitdag"
        subprocess.run([SPIT, "dag", recipe, "-o", str(saved)], check=True, capture_output=True)
        for held, problem in [
            (b"region,site,verdict\ncoast,dune,maybe\n", "verdict `maybe`"),
            (b"", "expected a header row"),
            (b"region,site,verdict\ncoast,dune,\xff\n", "invalid start byte"),
            (b"region,site,verdict\ncoast,dune,pass\ncoast,dune,fail\n", "conflicts with"),
        ]:
            with self.subTest(problem=problem):
                verdicts.write_bytes(held)
                for source in (recipe, str(saved)):
                    result = spit_bash("run", source)
                    self.assertEqual(result.returncode, 2, result.stderr)
                    self.assertIn(problem, result.stderr)
                    self.assertFalse((folder / "output").exists())


if __name__ == "__main__":
    unittest.main()
