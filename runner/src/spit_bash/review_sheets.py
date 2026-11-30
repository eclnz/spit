from __future__ import annotations

import csv
import fcntl
import io
import os
from dataclasses import dataclass
from pathlib import Path
from tempfile import NamedTemporaryFile

from . import review_evidence, review_record
from .gates import ARTIFACT_COLUMN, EVIDENCE_COLUMN, REVISION_COLUMN
from .model import Dag, DagError
from .plan import Decision
from .report.reviews import Readiness, ReviewReport, Waiting
from .review_record import Recorded

LEGACY_REVISION = "@path-revision"


@dataclass(frozen=True)
class Prepared:
    created: set[Path]
    added: dict[Path, int]


def prepare_sheets(
    dag: Dag, reports: list[ReviewReport], decisions: tuple[Decision, ...], folder: Path | None = None
) -> Prepared:
    selected = {decision.job.id for decision in decisions}
    hashes: dict[str, str | None] = {}
    dimensions: dict[Path, tuple[str, ...]] = {}
    sheets: dict[Path, dict[str, dict[str, str]]] = {}
    for report in reports:
        path = report.review.file
        if path is None or report.review.flag or (report.review.found and not report.review.generated):
            continue
        dimensions[path] = report.review.dimensions
        for target in report.targets:
            if not isinstance(target, Waiting) or target.readiness is not Readiness.READY:
                continue
            makers = target.evidence_jobs or (() if target.job is None else (target.job,))
            if makers and selected.isdisjoint(makers):
                continue
            if target.target.stale_makers - selected:
                continue
            revision = legacy = None
            if target.target.revisioned:
                found = review_evidence.revisions(dag, (target.target.path, *target.target.evidence), hashes)
                if found is None:
                    continue
                revision, legacy = found
            identity = target.target.identity
            sheets.setdefault(path, {})[identity] = {
                **dict(target.target.entities),
                ARTIFACT_COLUMN: identity,
                EVIDENCE_COLUMN: "\n".join(map(str, target.evidence_files or (target.file,))),
                **({REVISION_COLUMN: revision, LEGACY_REVISION: legacy} if revision is not None else {}),
            }

    created = set()
    added: dict[Path, int] = {}
    record = review_record.read(folder or dag.layout.folder) if sheets else {}
    changed = False
    for path, rows in sheets.items():
        header = (*dimensions[path], ARTIFACT_COLUMN, EVIDENCE_COLUMN, "verdict", "reason")
        recorded = record.setdefault(str(path), {})
        try:
            if not path.exists() and _create(path, header, rows):
                created.add(path)
                recorded.clear()
                recorded.update(
                    (key, Recorded((row[REVISION_COLUMN],))) for key, row in rows.items() if REVISION_COLUMN in row
                )
                changed = True
            else:
                count, recorded_more = _append(path, rows, recorded)
                if count:
                    added[path] = count
                changed = recorded_more or changed
        except (OSError, ValueError, csv.Error) as exc:
            raise DagError(f"cannot prepare review file {path}: {exc}") from exc
    if changed:
        review_record.write(folder or dag.layout.folder, record)
    return Prepared(created, added)


def _write(
    header: tuple[str, ...], rows: dict[str, dict[str, str]], *, include_header: bool, ending: str = "\n"
) -> bytes:
    text = io.StringIO(newline="")
    writer = csv.DictWriter(text, header, extrasaction="ignore", lineterminator=ending)
    if include_header:
        writer.writeheader()
    writer.writerows(rows[key] for key in sorted(rows))
    return text.getvalue().encode("utf-8")


def _create(path: Path, header: tuple[str, ...], rows: dict[str, dict[str, str]]) -> bool:
    path.parent.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile(dir=path.parent, prefix=f".{path.name}.") as temporary:
        temporary.write(_write(header, rows, include_header=True))
        temporary.flush()
        try:
            os.link(temporary.name, path)
        except FileExistsError:
            return False
    return True


def _append(path: Path, rows: dict[str, dict[str, str]], recorded: dict[str, Recorded]) -> tuple[int, bool]:
    with os.fdopen(os.open(path, os.O_RDWR | os.O_APPEND), "r+b") as file:
        fcntl.flock(file, fcntl.LOCK_EX)
        original = file.read()
        reader = csv.reader(io.StringIO(original.decode("utf-8-sig"), newline=""), strict=True)
        header = tuple(cell.strip() for cell in next(reader, ()))
        if not {ARTIFACT_COLUMN, EVIDENCE_COLUMN, "verdict"}.issubset(header):
            return 0, False
        column = header.index(ARTIFACT_COLUMN)
        counts: dict[str, int] = {}
        if REVISION_COLUMN not in header:
            for cells in reader:
                if len(cells) == len(header) and cells[column].strip():
                    counts[cells[column].strip()] = counts.get(cells[column].strip(), 0) + 1
            added = {
                key: row
                for key, row in rows.items()
                if REVISION_COLUMN in row and not _judged(recorded.get(key), counts.get(key, 0), _accepted(row))
            }
        else:
            revision = header.index(REVISION_COLUMN)
            seen = {(cells[column].strip(), cells[revision].strip()) for cells in reader if len(cells) == len(header)}
            added = {
                key: row
                for key, row in rows.items()
                if REVISION_COLUMN in row and not any((key, value) in seen for value in _accepted(row))
            }
        if not added:
            return 0, False
        ending = "\r\n" if b"\r\n" in original else "\n"
        separator = b"" if original.endswith((b"\n", b"\r")) else ending.encode("ascii")
        file.write(separator + _write(header, added, include_header=False, ending=ending))
        if REVISION_COLUMN not in header:
            for key, row in added.items():
                entry = recorded.get(key)
                count = counts.get(key, 0)
                known = entry.revisions if entry is not None and len(entry.revisions) == count else ("",) * count
                recorded[key] = Recorded((*known, row[REVISION_COLUMN]))
            return len(added), True
        return len(added), False


def _accepted(row: dict[str, str]) -> tuple[str, ...]:
    return tuple(value for value in (row[REVISION_COLUMN], row.get(LEGACY_REVISION)) if value)


def _judged(entry: Recorded | None, count: int, accepted: tuple[str, ...]) -> bool:
    return entry is not None and len(entry.revisions) == count and any(value in entry.revisions for value in accepted)


def move_evidence(paths: set[Path], moved: dict[str, str]) -> int:
    changed = 0
    for path in sorted(paths):
        try:
            with os.fdopen(os.open(path, os.O_RDWR), "r+b") as file:
                fcntl.flock(file, fcntl.LOCK_EX)
                original = file.read()
                text = original.decode("utf-8-sig")
                rows = list(csv.reader(io.StringIO(text, newline=""), strict=True))
                if not rows or EVIDENCE_COLUMN not in (cell.strip() for cell in rows[0]):
                    continue
                column = [cell.strip() for cell in rows[0]].index(EVIDENCE_COLUMN)
                edited = 0
                for cells in rows[1:]:
                    if len(cells) <= column:
                        continue
                    lines = cells[column].split("\n")
                    renamed = [moved.get(line, line) for line in lines]
                    if renamed != lines:
                        cells[column] = "\n".join(renamed)
                        edited += 1
                if not edited:
                    continue
                ending = "\r\n" if b"\r\n" in original else "\n"
                out = io.StringIO(newline="")
                csv.writer(out, lineterminator=ending).writerows(rows)
                prefix = b"\xef\xbb\xbf" if original.startswith(b"\xef\xbb\xbf") else b""
                file.seek(0)
                file.write(prefix + out.getvalue().encode("utf-8"))
                file.truncate()
                changed += edited
        except FileNotFoundError:
            continue
        except (OSError, UnicodeDecodeError, csv.Error) as exc:
            raise DagError(f"cannot update the evidence paths in review file {path}: {exc}") from exc
    return changed
