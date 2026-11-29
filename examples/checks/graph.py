"""Independent checks of the saved compiler plan; never execute commands."""

from collections import Counter
from pathlib import Path


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def identity(artifact):
    return artifact["product"], tuple(sorted(artifact["entities"].items()))


def summary(dag):
    return {
        "sources": dict(sorted(Counter(a["product"] for a in dag["external_inputs"]).items())),
        "operations": dict(sorted(Counter(j["operation"] for j in dag["jobs"]).items())),
        "targets": dict(sorted(Counter(a["product"] for a in dag["targets"]).items())),
        "dependencies": sum(len(j["depends_on"]) for j in dag["jobs"]),
        "removals": len(dag["removed"]),
        "calls": len(dag["calls"]),
    }


def commands(job):
    return (
        [command["command"] for command in job["commands"]]
        + job["verify"]
        + [check["command"] for check in [*job["checks"], *job.get("screens", ())]]
    )


def collection_inputs(job, part):
    ports = tuple(job["inputs"].values())
    port = part.get("port")
    require(
        type(port) is int and 0 <= port < len(ports) and port in job.get("collection", {}).get("ports", ()),
        f"invalid collection port in job {job['id']}",
    )
    return ports[port]


def validate(dag, expected):
    require(not dag["left_out"], "complete examples must leave no output out")
    require(
        {k: v for k, v in summary(dag).items() if k != "calls"} == {k: v for k, v in expected.items() if k != "calls"},
        f"graph counts differ: {summary(dag)} != {expected}",
    )
    jobs = dag["jobs"]
    by_id = {j["id"]: j for j in jobs}
    require(list(by_id) == list(range(1, len(jobs) + 1)), "job ids must be unique and sequential")
    produced, paths = {}, set()
    for job in jobs:
        for artifact in job["outputs"].values():
            key = identity(artifact)
            require(key not in produced, f"two producers of {key}")
            require(artifact["path"] not in paths, f"two outputs at {artifact['path']}")
            produced[key] = (job["id"], artifact)
            paths.add(artifact["path"])
    by_id = {artifact["id"]: key for key, (_, artifact) in produced.items() if "id" in artifact}

    def view_files(view):
        """The identity of each file a directory view lists, checked to lie inside it."""
        keys = []
        for member in view["members"]:
            key = by_id.get(member["id"])
            require(key is not None, f"view {view['path']} lists artifact {member['id']}, which no job writes")
            require(
                produced[key][1]["path"] == f"{view['path']}/{member['path']}",
                f"view {view['path']} lists {member['path']} at another path",
            )
            keys.append(key)
        return keys

    read, external = set(), {}
    for job in jobs:
        dependencies = set()
        bound = {a["path"] for a in job["outputs"].values()}
        input_files = {a["path"] for artifacts in job["inputs"].values() for a in artifacts if a["kind"] == "file"}
        for artifacts in job["inputs"].values():
            for artifact in artifacts:
                key = identity(artifact)
                read.add(key)
                bound.add(artifact["path"])
                if artifact["kind"] == "directory_view":
                    # A view is no job's output: the job reads, and waits for, the files it lists.
                    for member in view_files(artifact):
                        read.add(member)
                        producer = produced[member][0]
                        require(producer < job["id"], f"non-topological dependency: {member}")
                        dependencies.add(producer)
                elif key in produced:
                    producer, output = produced[key]
                    require(output == artifact, f"input differs from its producer: {key}")
                    require(producer < job["id"], f"non-topological dependency: {key}")
                    dependencies.add(producer)
                else:
                    require(key not in external or external[key] == artifact, f"source differs: {key}")
                    external[key] = artifact
                    source = Path(dag[artifact["under"]]) / artifact["path"]
                    require(
                        source.is_dir() if artifact["kind"] == "folder" else source.is_file(),
                        f"discovered source does not exist: {source}",
                    )
        require(job["depends_on"] == sorted(dependencies), f"wrong producers for job {job['id']}")
        dependents = [j["id"] for j in jobs if job["id"] in j["depends_on"]]
        require(job["dependents"] == dependents, f"wrong dependents for job {job['id']}")
        for command in commands(job):
            require(bool(command), f"empty command in job {job['id']}")
            for argument in command:
                require(bool(argument), f"empty argument in job {job['id']}")
                for part in argument:
                    if isinstance(part, dict) and "member" in part:
                        require(len(argument) == 1, "a member part must own its whole argument")
                        members = collection_inputs(job, part)
                        offset = part["offset"]
                        require(
                            type(offset) is int and 0 <= offset < len(members),
                            f"invalid member offset in job {job['id']}",
                        )
                        value = part["member"]
                        artifact = members[offset]
                        require(
                            value == {"path": artifact["path"]}
                            or isinstance(value, str)
                            and value in artifact["entities"].values(),
                            f"member argument disagrees with its input in job {job['id']}",
                        )
                    elif isinstance(part, dict) and "join_values" in part:
                        members = collection_inputs(job, part)
                        values = part["join_values"]
                        require(
                            len(values) == len(members)
                            and all(value in artifact["entities"].values() for value, artifact in zip(values, members)),
                            f"joined values disagree with their inputs in job {job['id']}",
                        )
                    elif isinstance(part, dict) and "here" in part:
                        require(
                            dag["pipeline_folder"] is not None,
                            f"here part without a pipeline folder in job {job['id']}",
                        )
                        require(
                            not part["here"].startswith("/") and ".." not in part["here"].split("/"),
                            "here part leaves the pipeline folder",
                        )
                    elif isinstance(part, dict) and ("join" in part or "list" in part):
                        members = part.get("join", part.get("list"))
                        inputs = collection_inputs(job, part)
                        require(
                            members == [artifact["path"] for artifact in inputs],
                            f"collection paths disagree with their input in job {job['id']}",
                        )
                    elif isinstance(part, dict) and "calculate" in part:
                        require(
                            len(job["commands"]) == 1 and job["commands"][0]["command"] == [[part]],
                            f"calculation is not the only command in job {job['id']}",
                        )
                        run = job["commands"][0]
                        outputs = list(job["outputs"].values())
                        require(
                            len(outputs) == 1
                            and outputs[0]["kind"] == "file"
                            and run["stdout"] == outputs[0]["path"]
                            and run["stdin"] is None,
                            f"calculation has the wrong streams in job {job['id']}",
                        )
                        pending = [part["calculate"]]
                        while pending:
                            node = pending.pop()
                            if isinstance(node, str):
                                artifacts = job["inputs"].get(node, [])
                                require(
                                    len(artifacts) == 1 and artifacts[0]["kind"] == "file",
                                    f"calculation input {node} is unbound in job {job['id']}",
                                )
                            elif isinstance(node, list):
                                pending.extend(node[1:])
                    elif isinstance(part, dict) and "scalar" in part:
                        require(
                            part["scalar"] in input_files,
                            f"scalar part reads no input file of job {job['id']}: {part['scalar']}",
                        )
                    elif isinstance(part, dict):
                        path = part.get("path", part.get("of"))
                        require(path in bound, f"command path is unbound in job {job['id']}: {path}")
                        if "dir" in part:
                            require(part["dir"] == str(Path(path).parent), "wrong directory argument")
        origin = job["origin"]
        if origin is not None:
            # A step written in the pipeline has no call.
            require(origin["call"] is None or 0 <= origin["call"] < len(dag["calls"]), "unknown call origin")
            require(origin["file"] is None or 0 <= origin["file"] < len(dag["pipeline_files"]), "unknown origin file")
            require(origin["line"] > 0, "invalid step line")

    require(len(dag["external_inputs"]) == len(external), "duplicate or missing external inputs")
    require({identity(a): a for a in dag["external_inputs"]} == external, "wrong external inputs")
    # A view no job reads is a target after the outputs, and its files count as read by it.
    views = [a for a in dag["targets"] if a["kind"] == "directory_view"]
    for view in views:
        read.update(view_files(view))
    targets = {key: artifact for key, (_, artifact) in produced.items() if key not in read}
    files = [a for a in dag["targets"] if a["kind"] != "directory_view"]
    require(len(files) == len(targets), "duplicate or missing targets")
    require({identity(a): a for a in files} == targets, "targets are not terminal outputs")

    require(
        len(dag["calls"]) == expected["calls"], f"call metadata differs: {len(dag['calls'])} != {expected['calls']}"
    )


def concepts(name, dag):
    jobs = dag["jobs"]
    if name == "mrtrix3_act":
        for job in jobs:
            if job["operation"] == "import_dwi":
                inputs = job["inputs"]
                expected = [["-fslgrad"], [{"path": inputs["bvec"][0]["path"]}], [{"path": inputs["bval"][0]["path"]}]]
                require(job["commands"][0]["command"][3:6] == expected, "wrong gradient binding")
            if job["operation"] == "concatenate_runs":
                runs = [a["entities"]["run"] for a in job["inputs"]["runs"]]
                require(runs in (["01", "02"], ["01", "02", "03"]), "wrong run collection")
    elif name == "analytics":
        for job in jobs:
            if job["operation"].startswith("join_"):
                records = [artifacts[0] for artifacts in job["inputs"].values()]
                require(
                    len({(a["entities"]["tenant"], a["entities"]["customer"]) for a in records}) == 1,
                    "a join crossed customer identities",
                )
