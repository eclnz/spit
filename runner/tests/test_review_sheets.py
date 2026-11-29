import csv
import io
import tempfile
import unittest
from pathlib import Path

from spit_bash.gates import Sheet, Verdict, _read
from spit_bash.model import DagError
from spit_bash.review_record import Recorded
from spit_bash.review_sheets import _append, _create

HEADER = ("cohort", "id", "tp", "@artifact", "@evidence", "verdict", "reason")
LEGACY_HEADER = ("cohort", "id", "tp", "@artifact", "@evidence", "@revision", "verdict", "reason")
DIMENSIONS = ["cohort", "id", "tp"]
FIRST_REVISION = "a" * 64
SECOND_REVISION = "b" * 64


def identity(subject: str) -> str:
    return f"basil_fit[cohort=hc,id={subject},tp=none]"


def generated_row(subject: str, revision: str, evidence: str = "") -> dict[str, str]:
    return {
        "cohort": "hc",
        "id": subject,
        "tp": "none",
        "@artifact": identity(subject),
        "@evidence": evidence or f"/derivatives/hc/sub-{subject}/subject_overview.png",
        "@revision": revision,
    }


def csv_text(*rows: tuple[str, ...], line_ending: str = "\r\n") -> str:
    text = io.StringIO(newline="")
    csv.writer(text, lineterminator=line_ending).writerows(rows)
    return text.getvalue()


def legacy(row: dict[str, str], verdict: str = "") -> tuple[str, ...]:
    return tuple({**row, "verdict": verdict}.get(column, "") for column in LEGACY_HEADER)


class SheetFile(unittest.TestCase):
    def setUp(self) -> None:
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = Path(directory.name) / "asl_qc_review.csv"
        self.record: dict[str, Recorded] = {}
        self.pending: dict[str, tuple[str, ...]] = {}

    def filled(self, row: dict[str, str], verdict: str = "", reason: str = "") -> tuple[str, ...]:
        key = row["@artifact"]
        self.pending[key] = (*self.pending.get(key, ()), row["@revision"])
        return tuple({**row, "verdict": verdict, "reason": reason}.get(column, "") for column in HEADER)

    def write(self, text: str, *, encoding: str = "utf-8") -> None:
        self.path.write_bytes(text.encode(encoding))
        self.record = {key: Recorded(revisions) for key, revisions in self.pending.items()}
        self.pending = {}

    def create(self, rows: dict[str, dict[str, str]]) -> bool:
        made = _create(self.path, HEADER, rows)
        if made:
            self.record = {key: Recorded((row["@revision"],)) for key, row in rows.items()}
        return made

    def append(self, rows: dict[str, dict[str, str]]) -> None:
        _append(self.path, rows, self.record)

    def read(self, dimensions: list[str] = DIMENSIONS) -> Sheet:
        return _read(self.path, dimensions, self.record)

    def rows(self) -> list[dict[str, str]]:
        with self.path.open(encoding="utf-8-sig", newline="") as source:
            return list(csv.DictReader(source))

    def verdict_of(self, sheet: Sheet, subject: str, revision: str = FIRST_REVISION) -> Verdict | None:
        row = sheet.verdict_for(identity(subject), (revision,))
        return None if row is None else row.verdict


class ReadingAGeneratedSheet(SheetFile):
    def test_a_missing_file_is_reported_as_not_found(self) -> None:
        self.assertFalse(self.read().found)

    def test_a_verdict_on_the_only_row_applies_with_its_revision(self) -> None:
        self.write(csv_text(HEADER, self.filled(generated_row("0", FIRST_REVISION), "pass", "clean")))
        sheet = self.read()
        row = sheet.verdict_for(identity("0"), (FIRST_REVISION,))
        self.assertEqual((row.verdict, row.revision, row.reason), (Verdict.PASS, FIRST_REVISION, "clean"))
        self.assertIsNone(sheet.verdict_for(identity("0"), (SECOND_REVISION,)))

    def test_a_blank_row_for_a_new_revision_leaves_it_pending(self) -> None:
        self.write(
            csv_text(
                HEADER,
                self.filled(generated_row("3", FIRST_REVISION), "fail"),
                self.filled(generated_row("3", SECOND_REVISION)),
            )
        )
        self.assertIsNone(self.verdict_of(self.read(), "3", SECOND_REVISION))

    def test_each_revision_keeps_its_own_verdict(self) -> None:
        self.write(
            csv_text(
                HEADER,
                self.filled(generated_row("0", FIRST_REVISION), "fail"),
                self.filled(generated_row("1", FIRST_REVISION), "pass"),
                self.filled(generated_row("0", SECOND_REVISION), "pass"),
            )
        )
        sheet = self.read()
        self.assertEqual(self.verdict_of(sheet, "0", FIRST_REVISION), Verdict.FAIL)
        self.assertEqual(self.verdict_of(sheet, "0", SECOND_REVISION), Verdict.PASS)
        self.assertEqual(self.verdict_of(sheet, "1", FIRST_REVISION), Verdict.PASS)
        self.assertIsNone(self.verdict_of(sheet, "1", SECOND_REVISION))
        self.assertEqual([row.line for row in sheet.matching({}, identity("0"))], [2, 4])

    def test_a_returned_revision_keeps_the_verdict_it_was_given(self) -> None:
        self.write(
            csv_text(
                HEADER,
                self.filled(generated_row("0", FIRST_REVISION), "pass"),
                self.filled(generated_row("0", SECOND_REVISION)),
            )
        )
        self.assertEqual(self.verdict_of(self.read(), "0", FIRST_REVISION), Verdict.PASS)

    def test_a_newer_verdict_on_the_same_revision_replaces_the_older_one(self) -> None:
        self.write(
            csv_text(
                HEADER,
                self.filled(generated_row("0", FIRST_REVISION), "pass"),
                self.filled(generated_row("0", FIRST_REVISION), "fail", "second look"),
            )
        )
        row = self.read().verdict_for(identity("0"), (FIRST_REVISION,))
        self.assertEqual((row.verdict, row.reason, row.line), (Verdict.FAIL, "second look", 3))

    def test_a_blank_duplicate_does_not_erase_a_verdict_on_the_same_revision(self) -> None:
        self.write(
            csv_text(
                HEADER,
                self.filled(generated_row("0", FIRST_REVISION), "pass"),
                self.filled(generated_row("0", FIRST_REVISION)),
            )
        )
        self.assertEqual(self.verdict_of(self.read(), "0"), Verdict.PASS)

    def test_dimension_cells_a_spreadsheet_rewrote_do_not_change_which_artifact_a_row_judges(self) -> None:
        row = self.filled(generated_row("001", FIRST_REVISION), "pass")
        self.write(csv_text(HEADER, ("hc", "1", "none", *row[3:])))
        self.assertEqual(self.verdict_of(self.read(), "001"), Verdict.PASS)

    def test_a_byte_order_mark_and_padded_cells_are_accepted(self) -> None:
        header = tuple(f" {column} " for column in HEADER)
        row = self.filled(generated_row("0", FIRST_REVISION), " pass ", "  looked   fine ")
        self.write("﻿" + csv_text(header, row))
        row = self.read().verdict_for(identity("0"), (FIRST_REVISION,))
        self.assertEqual((row.verdict, row.reason), (Verdict.PASS, "looked fine"))

    def test_blank_lines_a_spreadsheet_leaves_are_skipped(self) -> None:
        self.write(
            csv_text(HEADER)
            + "\r\n\r\n"
            + csv_text(self.filled(generated_row("0", FIRST_REVISION), "pass"))
            + ",,,\r\n"
        )
        with self.assertRaisesRegex(DagError, "line 5: expected 7 cells, found 4"):
            self.read()
        self.write(csv_text(HEADER) + "\r\n\r\n" + csv_text(self.filled(generated_row("0", FIRST_REVISION), "pass")))
        self.assertEqual(self.verdict_of(self.read(), "0"), Verdict.PASS)

    def test_a_row_without_its_artifact_is_an_error_naming_its_line(self) -> None:
        self.write(csv_text(HEADER, ("hc", "0", "none", "", "/a.png", "pass", "")))
        with self.assertRaisesRegex(DagError, "line 2: a review row must name an artifact in `@artifact`"):
            self.read()

    def test_a_row_added_by_hand_unbinds_the_artifacts_verdicts(self) -> None:
        self.write(csv_text(HEADER, self.filled(generated_row("0", FIRST_REVISION), "pass")))
        record = self.record
        self.write(
            csv_text(
                HEADER,
                self.filled(generated_row("0", FIRST_REVISION), "pass"),
                self.filled(generated_row("0", FIRST_REVISION), "pass"),
            )
        )
        self.record = record
        self.assertIsNone(self.verdict_of(self.read(), "0"))

    def test_a_sheet_with_a_revision_column_keeps_a_verdict_per_revision(self) -> None:
        self.write(
            csv_text(
                LEGACY_HEADER,
                legacy(generated_row("0", FIRST_REVISION), "pass"),
                legacy(generated_row("0", SECOND_REVISION)),
            )
        )
        self.assertEqual(self.verdict_of(self.read(), "0", FIRST_REVISION), Verdict.PASS)
        self.assertIsNone(self.verdict_of(self.read(), "0", SECOND_REVISION))
        self.append({identity("0"): generated_row("0", FIRST_REVISION)})
        self.assertEqual(len(self.rows()), 2)

    def test_a_verdict_other_than_pass_or_fail_is_an_error_naming_its_line(self) -> None:
        for word in ("Pass", "ok", "failed"):
            with self.subTest(word=word):
                self.write(csv_text(HEADER, self.filled(generated_row("0", FIRST_REVISION), word)))
                with self.assertRaisesRegex(DagError, f"line 2: verdict `{word}` must be `pass` or `fail`"):
                    self.read()

    def test_errors_name_the_first_line_of_a_row_after_a_multi_line_evidence_cell(self) -> None:
        evidence = "/a/overview.png\n/a/fit.png"
        self.write(
            csv_text(
                HEADER,
                self.filled(generated_row("0", FIRST_REVISION, evidence), "pass"),
                self.filled(generated_row("1", FIRST_REVISION), "maybe"),
            )
        )
        with self.assertRaisesRegex(DagError, "line 4: verdict `maybe`"):
            self.read()

    def test_a_column_that_is_not_a_dimension_is_an_error(self) -> None:
        self.write(csv_text((*HEADER, "notes"), (*self.filled(generated_row("0", FIRST_REVISION), "pass"), "")))
        with self.assertRaisesRegex(DagError, "column 'notes' is not a dimension"):
            self.read()

    def test_a_file_that_is_not_utf8_is_an_error_naming_the_file(self) -> None:
        self.write(
            csv_text(HEADER, self.filled(generated_row("0", FIRST_REVISION), "fail", "artefact café")),
            encoding="latin-1",
        )
        with self.assertRaisesRegex(DagError, f"review file {self.path}"):
            self.read()


class ReadingAHandWrittenSheet(SheetFile):
    def test_an_empty_cell_covers_every_value_of_its_dimension(self) -> None:
        self.write(csv_text(("cohort", "id", "tp", "verdict", "reason"), ("hc", "3", "", "fail", "motion")))
        sheet = self.read()
        for tp in ("none", "A", "B"):
            rows = sheet.matching({"cohort": "hc", "id": "3", "tp": tp}, identity("3"))
            self.assertEqual([row.verdict for row in rows], [Verdict.FAIL])
        self.assertEqual(sheet.matching({"cohort": "hc", "id": "0", "tp": "none"}, identity("0")), [])

    def test_rows_without_a_verdict_are_ignored(self) -> None:
        self.write(csv_text(("id", "verdict", "reason"), ("0", "", "still looking")))
        self.assertEqual(self.read().matching({"id": "0"}, identity("0")), [])

    def test_a_pass_and_a_fail_for_the_same_artifact_conflict(self) -> None:
        self.write(csv_text(("id", "verdict", "reason"), ("0", "pass", ""), ("0", "fail", "")))
        with self.assertRaises(DagError):
            self.read()

    def test_a_header_without_a_verdict_column_is_an_error(self) -> None:
        self.write(csv_text(("id", "decision"), ("0", "pass")))
        with self.assertRaisesRegex(DagError, "including `verdict`"):
            self.read()


class AppendingToASheet(SheetFile):
    def setUp(self) -> None:
        super().setUp()
        self.first = {identity(s): generated_row(s, FIRST_REVISION) for s in ("0", "1", "3")}

    def test_create_writes_a_header_and_one_blank_row_per_artifact(self) -> None:
        self.assertTrue(self.create(self.first))
        rows = self.rows()
        self.assertEqual([row["@artifact"] for row in rows], [identity(s) for s in ("0", "1", "3")])
        self.assertTrue(all(row["verdict"] == "" and "@revision" not in row for row in rows))
        self.assertEqual(self.record[identity("0")], Recorded((FIRST_REVISION,)))

    def test_create_does_not_replace_a_file_that_appeared_first(self) -> None:
        self.write("someone else's sheet\n")
        self.assertFalse(self.create(self.first))
        self.assertEqual(self.path.read_bytes(), b"someone else's sheet\n")

    def test_appending_the_same_revisions_again_changes_nothing(self) -> None:
        self.create(self.first)
        before = self.path.read_bytes()
        self.append(self.first)
        self.assertEqual(self.path.read_bytes(), before)

    def test_a_new_revision_is_appended_after_the_verdicts_people_wrote(self) -> None:
        written = csv_text(HEADER, *(self.filled(row, "pass", "ok") for row in self.first.values()))
        self.write(written)
        revised = {identity("3"): generated_row("3", SECOND_REVISION)}
        self.append(revised)
        self.assertTrue(self.path.read_bytes().startswith(written.encode()))
        rows = self.rows()
        self.assertEqual(len(rows), 4)
        self.assertEqual((rows[-1]["@artifact"], rows[-1]["verdict"]), (identity("3"), ""))
        self.assertEqual(self.record[identity("3")], Recorded((FIRST_REVISION, SECOND_REVISION)))
        self.assertIsNone(self.verdict_of(self.read(), "3", SECOND_REVISION))
        self.assertEqual(self.verdict_of(self.read(), "3", FIRST_REVISION), Verdict.PASS)
        self.assertEqual(self.verdict_of(self.read(), "0"), Verdict.PASS)

    def test_rows_land_in_the_columns_a_spreadsheet_reordered(self) -> None:
        header = ("verdict", "reason", "@evidence", "@artifact", "tp", "id", "cohort")
        self.write(csv_text(header))
        self.append({identity("0"): generated_row("0", FIRST_REVISION)})
        (row,) = self.rows()
        expected = {key: value for key, value in generated_row("0", FIRST_REVISION).items() if key != "@revision"}
        self.assertEqual(row, {**{column: "" for column in header}, **expected})

    def test_a_last_line_without_a_line_ending_is_not_joined_to_the_appended_row(self) -> None:
        for ending in ("\n", "\r"):
            with self.subTest(ending=repr(ending)):
                self.write(
                    csv_text(HEADER, self.filled(self.first[identity("0")], "pass"), line_ending=ending).rstrip(ending)
                )
                self.append({identity("1"): generated_row("1", FIRST_REVISION)})
                self.assertEqual([row["@artifact"] for row in self.rows()], [identity("0"), identity("1")])
                self.assertEqual(self.verdict_of(self.read(), "0"), Verdict.PASS)

    def test_a_byte_order_mark_survives_an_append(self) -> None:
        self.write("﻿" + csv_text(HEADER, self.filled(self.first[identity("0")], "pass")))
        self.append({identity("1"): generated_row("1", FIRST_REVISION)})
        self.assertTrue(self.path.read_bytes().startswith(b"\xef\xbb\xbf"))
        self.assertEqual(len(self.rows()), 2)
        self.assertEqual(self.verdict_of(self.read(), "0"), Verdict.PASS)

    def test_a_multi_line_evidence_cell_round_trips(self) -> None:
        evidence = "/a/overview.png\n/a/fit.png"
        self.create({identity("0"): generated_row("0", FIRST_REVISION, evidence)})
        (row,) = self.rows()
        self.assertEqual(row["@evidence"], evidence)
        self.append({identity("0"): generated_row("0", FIRST_REVISION, evidence)})
        self.assertEqual(len(self.rows()), 1)

    def test_a_hand_written_sheet_is_never_appended_to(self) -> None:
        written = csv_text(("cohort", "id", "tp", "verdict", "reason"), ("hc", "0", "", "pass", ""))
        self.write(written)
        self.append(self.first)
        self.assertEqual(self.path.read_bytes(), written.encode())

    def test_an_evidence_change_appends_a_blank_row_even_when_the_fit_is_unchanged(self) -> None:
        old_evidence = generated_row("3", FIRST_REVISION, "/derivatives/hc/sub-3/ses-none/basil_fit")
        self.write(csv_text(HEADER, self.filled(old_evidence, "fail")))
        self.append({identity("3"): generated_row("3", SECOND_REVISION)})
        self.assertEqual([row["verdict"] for row in self.rows()], ["fail", ""])
        self.assertIsNone(self.verdict_of(self.read(), "3", SECOND_REVISION))

    def test_a_revision_returning_to_one_already_judged_is_not_appended_again(self) -> None:
        self.write(
            csv_text(
                HEADER,
                self.filled(generated_row("0", FIRST_REVISION), "pass"),
                self.filled(generated_row("0", SECOND_REVISION)),
            )
        )
        self.append({identity("0"): generated_row("0", FIRST_REVISION)})
        self.append({identity("0"): generated_row("0", SECOND_REVISION)})
        self.assertEqual(len(self.rows()), 2)


if __name__ == "__main__":
    unittest.main()
