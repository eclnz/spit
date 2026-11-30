from __future__ import annotations

import json

from ..execute.scheduling import Result
from ..model import Dag
from ..plan import Decision, Status
from .run_text import failure_words
from .summary import Summary

OUTCOMES = {
    Status.RUN: "done",
    Status.CHECK: "checked",
    Status.SKIP: "current",
    Status.PLACE: "moved",
    Status.BLOCKED: "blocked",
    Status.HELD: "held",
    Status.REJECTED: "not_required",
    Status.MAYBE: "not_run",
}


def _job(decision: Decision, result: Result | None) -> dict[str, object]:
    item: dict[str, object] = {"id": decision.job.id, "operation": decision.job.operation}
    if result is not None and result.failure is not None:
        caused_by = result.caused_by
        item["outcome"] = "failed" if caused_by is None else "not_run"
        item["error"] = failure_words(result.job, result.failure)
        item["caused_by"] = caused_by
    else:
        status = (result.settled if result is not None else None) or decision.status
        kept = decision.status is Status.MAYBE and status is Status.SKIP
        item["outcome"] = "kept" if kept else OUTCOMES[status]
    item["log"] = None if result is None or result.log is None else str(result.log)
    return item


def document(
    decisions: tuple[Decision, ...],
    results: tuple[Result, ...],
    summary: Summary,
    after: Dag,
    held: int,
    rejected: int,
) -> str:
    by_id = {result.job.id: result for result in results}
    jobs = [_job(decision, by_id.get(decision.job.id)) for decision in decisions]
    jobs.extend(
        {
            "id": job.id,
            "operation": None,
            "outcome": "held" if job.status.name == "HELD" else "not_required",
            "log": None,
        }
        for job in after.gated
    )
    counts = {
        "done": summary.done,
        "moved": summary.placed,
        "checked": summary.checked,
        "failed": len(summary.failed),
        "not_run": len(summary.not_run),
        "held": held,
        "not_required": rejected,
        "current": summary.current,
        "kept": summary.kept,
        "blocked": summary.blocked,
    }
    return json.dumps({"summary": counts, "jobs": sorted(jobs, key=lambda job: int(str(job["id"])))}, indent=2)
