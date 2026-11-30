from __future__ import annotations

from collections.abc import Mapping
from dataclasses import asdict, dataclass
from enum import Enum
from pathlib import Path

from ..execute.scheduler import Result
from ..model import Dag, Review, Target
from ..plan import Decision, PlanStatus, Status


class Readiness(Enum):
    READY = "ready"
    TO_MAKE = "to make"
    BLOCKED = "blocked"
    FAILED = "failed"
    MISSING = "missing"


@dataclass(frozen=True)
class Waiting:
    target: Target
    file: Path
    readiness: Readiness
    job: int | None
    evidence_files: tuple[Path, ...] = ()
    evidence_jobs: tuple[int, ...] = ()


@dataclass(frozen=True)
class Rejected:
    target: Target


ReviewTarget = Waiting | Rejected


@dataclass(frozen=True)
class ReviewReport:
    review: Review
    targets: tuple[ReviewTarget, ...]


def file_of(dag: Dag, target: Target) -> Path:
    base = dag.pipeline_folder if target.in_pipeline else dag.root if target.in_dataset else dag.outputs
    assert base is not None
    return base.joinpath(*target.path.split("/"))


def review_reports(
    dag: Dag, decisions: tuple[Decision, ...], results: tuple[Result, ...] | None = None
) -> list[ReviewReport]:
    if not dag.reviews:
        return []
    makers = {path: job.id for job in dag.jobs for path in job.output_paths}
    decided = {decision.job.id: decision.status for decision in decisions}
    outcomes = {result.job.id: result for result in results or ()}
    after_run = results is not None
    gated = {job.id for job in dag.gated}

    def describe(target: Target) -> ReviewTarget:
        if target.rejected:
            return Rejected(target)
        path = file_of(dag, target)
        job = makers.get(target.path)

        def status_of(file: Path, maker: int | None) -> Readiness:
            if maker is not None and maker in target.stale_makers and maker not in decided:
                return Readiness.TO_MAKE
            return _readiness(file, maker, decided, outcomes, after_run)

        if not target.evidence:
            return Waiting(target, path, status_of(path, job), job)
        files = tuple(dag.path(evidence) for evidence in target.evidence)
        evidence_jobs = tuple(sorted({maker for group in target.evidence_makers for maker in group}))
        inspected = [
            (
                file,
                maker,
                Readiness.BLOCKED if maker in gated else status_of(file, maker),
            )
            for file, group in zip(files, target.evidence_makers)
            for maker in (group or (None,))
        ]
        candidate_status = status_of(path, job)
        for status in (Readiness.FAILED, Readiness.BLOCKED, Readiness.TO_MAKE, Readiness.MISSING):
            for file, maker, readiness in inspected:
                if readiness is status:
                    return Waiting(target, file, status, maker, files, evidence_jobs)
            if candidate_status is status:
                return Waiting(target, files[0], status, job, files, evidence_jobs)
        return Waiting(target, files[0], Readiness.READY, inspected[0][1], files, evidence_jobs)

    return [ReviewReport(review, tuple(map(describe, review.targets))) for review in dag.reviews]


def _readiness(
    file: Path, job: int | None, decided: Mapping[int, PlanStatus], outcome: dict[int, Result], after_run: bool
) -> Readiness:
    result = outcome.get(job) if job is not None else None
    if result is not None and result.failure is not None:
        return Readiness.BLOCKED if result.caused_by is not None else Readiness.FAILED
    if result is not None and result.settled in (Status.HELD, Status.REJECTED):
        return Readiness.BLOCKED
    status = decided.get(job) if job is not None else None
    if status is Status.BLOCKED:
        return Readiness.BLOCKED
    if not after_run and status is not None and status is not Status.SKIP:
        return Readiness.TO_MAKE
    return Readiness.READY if file.exists() else Readiness.MISSING


def _plural(count: int, word: str) -> str:
    return f"{count} {word}{'' if count == 1 else 's'}"


def _flag_line(review: Review) -> str:
    if review.file is None:
        return f'  no file lists what it flags; name one in the recipe with `flag {review.name}: "FILE"`'
    if not review.found:
        return f"  nothing is flagged: {review.file} is missing"
    line = f"  flagged in {review.file}, which holds {_plural(review.verdicts, 'row')}"
    if review.unmatched:
        lines = ", ".join(str(number) for number in review.unmatched)
        line += f"; {_plural(len(review.unmatched), 'row')} matched no artifact (line{'s' if len(review.unmatched) > 1 else ''} {lines})"
    return line


def _file_line(review: Review, created: set[Path], added: dict[Path, int]) -> str:
    if review.file is None:
        return f'  no file holds its verdicts; name one in the recipe with `review {review.name}: "FILE"`'
    if review.flag:
        return _flag_line(review)
    if review.file in created:
        return f"  record verdicts in {review.file}, created by this run"
    if review.file in added:
        return f"  record verdicts in {review.file}, on the {_plural(added[review.file], 'row')} this run added"
    if not review.found:
        return f"  record verdicts in {review.file}, which was missing when the runner read it"
    if review.generated:
        held = (
            "where no artifact's last row has a verdict yet"
            if review.verdicts == 0
            else f"where {_plural(review.verdicts, 'artifact')} {'has' if review.verdicts == 1 else 'have'} "
            "a verdict on the last row"
        )
    else:
        held = (
            "which holds no verdicts yet"
            if review.verdicts == 0
            else f"which holds {_plural(review.verdicts, 'verdict')}"
        )
    line = f"  record verdicts in {review.file}, {held}"
    if review.unmatched:
        lines = ", ".join(str(number) for number in review.unmatched)
        line += f"; {_plural(len(review.unmatched), 'row')} matched no artifact (line{'s' if len(review.unmatched) > 1 else ''} {lines})"
    return line


def _waiting_line(item: Waiting, after_run: bool) -> str:
    match item.readiness:
        case Readiness.READY:
            return "\n".join(f"  ready to inspect: {file}" for file in (item.evidence_files or (item.file,)))
        case Readiness.TO_MAKE:
            return f"  to inspect once job {item.job} makes it: {item.file}"
        case Readiness.FAILED:
            return f"  could not be made, as job {item.job} failed: {item.file}"
        case Readiness.BLOCKED:
            return f"  could not be made, as job {item.job} {'did not run' if after_run else 'is blocked'}: {item.file}"
        case Readiness.MISSING:
            maker = f"; job {item.job} makes it" if item.job is not None else ""
            return f"  missing{maker}: {item.file}"


READY_SHOWN = 3


def review_lines(
    reports: list[ReviewReport],
    *,
    after_run: bool = False,
    created: set[Path] | None = None,
    added: dict[Path, int] | None = None,
    verbose: bool = False,
) -> list[str]:
    lines: list[str] = []
    made = created if created is not None else set()
    for report in reports:
        review = report.review
        if not report.targets and not review.unmatched:
            continue
        rejected = [entry.target for entry in report.targets if isinstance(entry, Rejected)]
        held = len(report.targets) - len(rejected)
        if review.flag:
            lines.append(f"flag `{review.name}`: {len(rejected)} dropped")
        else:
            lines.append(f"review `{review.name}`: {len(rejected)} rejected, {held} held")
        lines.append(_file_line(review, made, added or {}))
        for target in rejected:
            word = "dropped" if review.flag else "rejected"
            line = f"  {word} {target.identity}" + (f" (line {target.line})" if target.line else "")
            lines.append(line + (f": {target.reason}" if target.reason else ""))
        waiting = [entry for entry in report.targets if isinstance(entry, Waiting)]
        ready = [entry for entry in waiting if entry.readiness is Readiness.READY]
        shown = ready if verbose or review.file is None or len(ready) <= READY_SHOWN else ready[:READY_SHOWN]
        listed = {id(entry) for entry in shown}
        lines.extend(
            _waiting_line(entry, after_run)
            for entry in waiting
            if entry.readiness is not Readiness.READY or id(entry) in listed
        )
        if len(shown) < len(ready):
            lines.append(
                f"  and {len(ready) - len(shown)} more ready to inspect, each with its evidence in {review.file}; "
                "--verbose lists them"
            )
    return lines


def _target_json(reviewed: ReviewTarget) -> dict[str, object]:
    target = reviewed.target
    item = reviewed if isinstance(reviewed, Waiting) else None
    return {
        "identity": target.identity,
        "path": target.path,
        "port": None if target.port is None else {"operation": target.port[0], "port": target.port[1]},
        "verdict": "fail" if isinstance(reviewed, Rejected) else None,
        "reason": target.reason,
        "line": target.line,
        "file": None if item is None else str(item.file),
        **(
            {"evidence": [str(file) for file in item.evidence_files]}
            if item is not None and len(item.evidence_files) > 1
            else {}
        ),
        "readiness": None if item is None else item.readiness.value,
        "job": None if item is None else item.job,
    }


def _report_json(report: ReviewReport) -> dict[str, object]:
    review = report.review
    return {
        "name": review.name,
        "file": None if review.file is None else str(review.file),
        "found": review.found,
        "verdicts": review.verdicts,
        "unmatched": list(review.unmatched),
        "targets": [_target_json(reviewed) for reviewed in report.targets],
        "applied": [asdict(verdict) for verdict in review.applied],
    }


def review_json(dag: Dag, decisions: tuple[Decision, ...]) -> list[dict[str, object]]:
    return [_report_json(report) for report in review_reports(dag, decisions)]
