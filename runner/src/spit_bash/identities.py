from __future__ import annotations

from collections.abc import Callable, Mapping
from dataclasses import dataclass

from . import schema
from .model import Admission

Cause = tuple[str, str]


@dataclass(frozen=True)
class Member:
    entities: tuple[tuple[str, str], ...]
    dropped: Cause | None

    def field(self, name: schema.DimensionField | str) -> str:
        if isinstance(name, schema.DimensionField):
            return dict(self.entities)[name.dim]
        if name == "status":
            return "kept" if self.dropped is None else "dropped"
        if self.dropped is None:
            return ""
        return self.dropped[0] if name == "reason" else self.dropped[1]


def _fate(
    artifact: schema.Artifact,
    rejected: Callable[[str], bool],
    producer: Callable[[str], int | None],
    excluded: Mapping[int, Admission],
    causes: Mapping[int, Cause],
    reasons: Mapping[str, Cause],
) -> Cause | None:
    if rejected(artifact.path):
        return reasons.get(artifact.path, ("rejected", artifact.product))
    maker = producer(artifact.path)
    if maker is not None and excluded.get(maker) is Admission.REJECTED:
        return causes.get(maker, ("an input was rejected", artifact.product))
    return None


def _removed(document: schema.SpitDag, port: schema.IdentityPort, job: schema.SpitJob) -> list[Member]:
    context = {name: value for artifact in job.outputs.values() for name, value in artifact.entities.items()}
    found = []
    for removal in document.removed:
        if removal.found is None or not set(port.dimensions) <= removal.entities.keys():
            continue
        entities = tuple((name, removal.entities[name]) for name in port.dimensions)
        if any(context.get(name, value) != value for name, value in entities):
            continue
        found.append(Member(entities, (removal.reason or removal.rule, "recipe")))
    return found


def members(
    document: schema.SpitDag,
    job: schema.SpitJob,
    port: schema.IdentityPort,
    fate: Callable[[schema.Artifact], Cause | None],
) -> list[Member]:
    found = [
        Member(tuple((name, artifact.entities[name]) for name in port.dimensions), fate(artifact))
        for artifact in port.members
    ]
    known = {member.entities for member in found}
    found.extend(member for member in _removed(document, port, job) if member.entities not in known)
    wanted = {"kept": False, "dropped": True}.get(port.status or "")
    unique = list(dict.fromkeys(found))
    return [member for member in unique if wanted is None or (member.dropped is not None) == wanted]


def _part(
    part: schema.CommandPart, ports: Mapping[str, tuple[schema.IdentityPort, list[Member]]]
) -> schema.CommandPart:
    if not isinstance(part, schema.IdentityPart):
        return part
    port, found = ports[part.identities]
    if part.list:
        fields: list[schema.DimensionField | str] = [
            *(schema.DimensionField(dim=name) for name in port.dimensions),
            "status",
            "reason",
            "at",
        ]
        header = [*port.dimensions, "status", "reason", "at"]
        return schema.TablePart(table=[header, *([member.field(name) for name in fields] for member in found)])
    assert part.join is not None and part.separator is not None, "a joined identities part has a field and separator"
    return part.separator.join(member.field(part.join) for member in found)


def _command(command: schema.Command, ports: Mapping[str, tuple[schema.IdentityPort, list[Member]]]) -> schema.Command:
    return [[_part(part, ports) for part in argument] for argument in command]


def fill(
    document: schema.SpitDag,
    jobs: list[schema.SpitJob],
    rejected: Callable[[str], bool],
    producer: Callable[[str], int | None],
    excluded: Mapping[int, Admission],
    causes: Mapping[int, Cause],
    reasons: Mapping[str, Cause],
) -> list[schema.SpitJob]:
    def fate(artifact: schema.Artifact) -> Cause | None:
        return _fate(artifact, rejected, producer, excluded, causes, reasons)

    filled = []
    for job in jobs:
        if not job.identities:
            filled.append(job)
            continue
        ports = {name: (port, members(document, job, port, fate)) for name, port in job.identities.items()}
        filled.append(
            job.model_copy(
                update={
                    "commands": [
                        run.model_copy(update={"command": _command(run.command, ports)}) for run in job.commands
                    ],
                    "verify": [_command(command, ports) for command in job.verify],
                }
            )
        )
    return filled
