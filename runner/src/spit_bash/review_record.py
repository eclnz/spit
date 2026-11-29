from __future__ import annotations

import json
import os
from dataclasses import dataclass
from pathlib import Path

from .model import DagError

NAME = "reviews.json"
VERSION = 1


@dataclass(frozen=True)
class Recorded:
    revisions: tuple[str, ...]


Record = dict[str, dict[str, Recorded]]


def path(folder: Path) -> Path:
    return folder / NAME


def read(folder: Path) -> Record:
    try:
        data = json.loads(path(folder).read_text(encoding="utf-8"))
    except FileNotFoundError:
        return {}
    except (OSError, ValueError) as exc:
        raise DagError(f"cannot read {path(folder)}: {exc}; move it aside to review every artifact again") from exc
    if not isinstance(data, dict) or data.get("version") != VERSION or not isinstance(data.get("sheets"), dict):
        raise DagError(f"{path(folder)} is not a review record this spit-bash reads")
    try:
        return {
            sheet: {
                identity: Recorded(tuple(str(revision) for revision in entry["revisions"]))
                for identity, entry in rows.items()
            }
            for sheet, rows in data["sheets"].items()
        }
    except (AttributeError, KeyError, TypeError, ValueError) as exc:
        raise DagError(f"{path(folder)} is not a review record this spit-bash reads: {exc}") from exc


def write(folder: Path, record: Record) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    document = {
        "version": VERSION,
        "sheets": {
            sheet: {identity: {"revisions": list(entry.revisions)} for identity, entry in sorted(rows.items())}
            for sheet, rows in sorted(record.items())
        },
    }
    temporary = path(folder).with_name(f".{NAME}.{os.getpid()}")
    temporary.write_text(json.dumps(document, indent=1) + "\n", encoding="utf-8")
    temporary.replace(path(folder))
