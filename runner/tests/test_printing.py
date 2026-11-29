import contextlib
import io
import json
import tempfile
import unittest
from dataclasses import replace
from pathlib import Path

from spit_bash.cli import _parser
from spit_bash.model import Review, Target
from spit_bash.report.reviews import review_lines, review_reports
from support import artifact, document, job_entry, read, UPPER
from test_cli import call


class PrintingTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        (self.root / "source.txt").write_text("hello")

    def test_worker_commands_are_hidden_but_still_parse(self):
        parser = _parser()
        help = parser.format_help()
        self.assertNotIn("job,probe", help)
        self.assertNotRegex(help, r"(?m)^    job ")
        self.assertNotRegex(help, r"(?m)^    probe ")
        self.assertIn("release", help)
        self.assertEqual(parser.parse_args(["job", "batch.json", "2"]).entry, "job")
        self.assertEqual(parser.parse_args(["probe", "folder", "2"]).index, 2)
        for command in ("job", "probe"):
            with contextlib.redirect_stdout(io.StringIO()) as out, self.assertRaises(SystemExit) as exited:
                parser.parse_args([command, "--help"])
            self.assertEqual(exited.exception.code, 0)
            self.assertIn("Run task INDEX", out.getvalue())

    def test_explain_help_describes_hypothetical_actions(self):
        with contextlib.redirect_stdout(io.StringIO()) as out, self.assertRaises(SystemExit):
            _parser().parse_args(["explain", "--help"])
        help = out.getvalue()
        for text in ("as if", "no files are moved", "without submitting jobs", "how a file counts as unchanged"):
            self.assertIn(text, help)
        self.assertNotIn("this run submits and watches", help)

    def test_legacy_saved_dag_counts_repeated_consumer_attachments_once(self):
        jobs = [job_entry(i, ["source.txt"], f"out{i}.txt", UPPER) for i in range(1, 4)]
        for job in jobs:
            job["operation"] = "consume"
        data = document(self.root, jobs, ["source.txt"])
        csv = self.root / "qc.csv"
        data["reviews"] = [
            {
                "name": "quality",
                "file": str(csv),
                "dimensions": ["sub"],
                "targets": [{"artifact": artifact("source.txt"), "input": {"job": i, "port": 0}} for i in range(1, 4)],
            }
        ]
        for target in data["reviews"][0]["targets"]:
            target["artifact"]["entities"] = {"sub": "01"}
            target["artifact"]["under"] = "root"
        for job in data["jobs"]:
            job["inputs"]["input"][0]["entities"] = {"sub": "01"}
        data["external_inputs"][0]["entities"] = {"sub": "01"}
        saved = self.root / "legacy.spitdag"
        saved.write_text(json.dumps(data))
        for verdict, counts in (("", "0 rejected, 1 held"), ("fail", "1 rejected, 0 held")):
            csv.write_text(f"sub,verdict\n01,{verdict}\n")
            for action in ("plan", "run"):
                with self.subTest(verdict=verdict, action=action):
                    code, out, err = call(action, str(saved))
                    self.assertEqual(code, 0, err)
                    report = out + err
                    self.assertIn(counts, report)
                    if verdict:
                        self.assertEqual(report.count("  rejected "), 1)
                        self.assertNotIn("record verdicts", report)
                        self.assertNotIn("  verdict:", report)
                    else:
                        self.assertEqual(report.count("ready to inspect:"), 1)
                        self.assertIn("verdict: pass = approve, fail = reject, blank = awaiting review", report)

    def test_distinct_candidates_evidence_and_ports_remain_visible(self):
        dag = read(document(self.root, [], ["source.txt"]))
        target = Target("candidate", "source.txt", True, None, False, None, None)
        evidence = ("a.txt", "b.txt")
        for name in evidence:
            (self.root / name).write_text("evidence")
        other = replace(target, identity="another")
        with_evidence = replace(target, evidence=evidence, evidence_makers=((), ()))
        scoped = replace(target, port=("consume", "input"))
        review = Review("quality", self.root / "qc.csv", True, 0, (), (with_evidence, with_evidence, other, scoped))
        reports = review_reports(replace(dag, reviews=(review,)), ())
        text = "\n".join(review_lines(reports))
        self.assertIn("0 rejected, 3 held", text)
        for name in evidence:
            self.assertEqual(text.count(str(self.root / name)), 1)
        self.assertEqual(text.count("ready to inspect: " + str(self.root / "source.txt")), 1)
        rejected = replace(review, targets=tuple(replace(t, rejected=True, line=2) for t in review.targets))
        text = "\n".join(review_lines(review_reports(replace(dag, reviews=(rejected,)), ())))
        self.assertIn("3 rejected, 0 held", text)
        self.assertIn("candidate at consume.input", text)


if __name__ == "__main__":
    unittest.main()
