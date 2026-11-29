#!/usr/bin/env python3
"""Exercise every example through the freshly built CLI, without running jobs."""

import argparse
import copy
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True

from graph import concepts, require, validate

REPO = Path(__file__).resolve().parents[2]
MANIFEST = Path(__file__).with_name("coverage.json")


def coverage(repo, manifest):
    found = {str(p.relative_to(repo)) for p in (repo / "examples").rglob("*") if p.suffix in {".spit", ".spitin"}}
    classified = [p for e in manifest["entries"] for p in [e["pipeline"], e["recipe"]]]
    classified += list(manifest["libraries"]) + list(manifest["invalid"])
    require(len(classified) == len(set(classified)), "a file is classified more than once")
    require(
        found == set(classified),
        f"coverage differs: unclassified={sorted(found - set(classified))}; stale={sorted(set(classified) - found)}",
    )
    entries = {e["pipeline"] for e in manifest["entries"]}
    for library, callers in manifest["libraries"].items():
        require(bool(callers) and set(callers) <= entries, f"library {library} needs classified callers")


class Run:
    def __init__(self, binary, workspace, logs):
        self.binary = binary
        self.workspace = workspace
        self.logs = logs
        self.phase = "setup"

    def cli(self, phase, args, success=True, contains=None):
        self.phase = phase
        output = subprocess.run(
            [str(self.binary), *map(str, args)], cwd=self.workspace, capture_output=True, text=True, timeout=60
        )
        self.logs.mkdir(parents=True, exist_ok=True)
        (self.logs / f"{phase}.log").write_text(
            f"$ spit {' '.join(map(str, args))}\nexit: {output.returncode}\n"
            f"--- stdout\n{output.stdout}\n--- stderr\n{output.stderr}"
        )
        require((output.returncode == 0) == success, f"{phase}: unexpected exit {output.returncode}: {output.stderr}")
        if contains is not None:
            require(contains in output.stdout + output.stderr, f"{phase}: missing diagnostic {contains!r}")
        return output.stdout


def workspace(repo, target):
    # Copy actual example data and imports, excluding every stored inventory.
    # The `checks` folder here holds this script; `runnable/checks` is an example.
    def ignore(directory, names):
        return {
            name
            for name in names
            if name.endswith((".spitout", ".spitdag"))
            or name == "__pycache__"
            or (name == "checks" and Path(directory).name == "examples")
        }

    shutil.copytree(repo / "examples", target / "examples", ignore=ignore)


def snapshot(work):
    """Every file under `work`, with its bytes, to show that read-only checks changed none."""
    return {path: path.read_bytes() for path in sorted(work.rglob("*")) if path.is_file()}


def check_entry(binary, work, entry, logs):
    run = Run(binary, work, logs)
    pipeline, recipe = entry["pipeline"], entry["recipe"]
    run.cli("check-pipeline", ["check", pipeline])
    direct = run.cli("direct-recipe", ["dag", recipe, "--json"])
    saved = logs / "jobs.spitdag"
    run.cli("save-dag", ["dag", recipe, "-o", saved])
    dag = json.loads(saved.read_text())
    require(dag == json.loads(direct), "saved DAG and JSON resolution differ")
    validate(dag, entry["expect"])
    concepts(Path(pipeline).stem, dag)
    return dag


def check_invalid(binary, repo, file, expected, logs):
    run = Run(binary, repo, logs)
    run.cli("check-invalid", ["check", file], success=False, contains=expected["message"])


def caught(action, message):
    try:
        action()
    except AssertionError:
        return
    raise AssertionError(f"negative probe was not detected: {message}")


def probes(binary, repo, manifest, logs):
    reference = next(e for e in manifest["entries"] if Path(e["pipeline"]).stem == "mrtrix3_act")
    with tempfile.TemporaryDirectory(prefix="spit-probes-") as temp:
        work = Path(temp)
        workspace(repo, work)
        run = Run(binary, work, logs)
        pipeline = work / reference["pipeline"]
        original = pipeline.read_text()
        pipeline.write_text(original + "\nstage broken\n")
        run.cli("syntax", ["check", reference["pipeline"]], success=False)
        pipeline.write_text(original)
        recipe = work / reference["recipe"]
        original_recipe = recipe.read_text()
        recipe.write_text(original_recipe + "\nrequire: GROUPS([sub, ses], when: COUNT(raw_dwi) >= 99)\n")
        run.cli("requirement", ["dag", reference["recipe"]], success=False, contains="99")
        recipe.write_text(original_recipe)
        source = work / "examples/commands/mrtrix3_act/mrtrix3_mock_data/sub-01/ses-01/anat/sub-01_ses-01_T1w.nii.gz"
        source.unlink()
        run.cli("missing-source", ["dag", reference["recipe"]], success=False, contains="t1w")
        source.touch()
        dag = json.loads(run.cli("valid-graph", ["dag", reference["recipe"], "--json"]))
        validate(dag, reference["expect"])
        concepts("mrtrix3_act", dag)
        pipeline.write_text(original.replace("-fslgrad {bvec} {bval}", "-fslgrad {bval} {bvec}"))
        changed = json.loads(run.cli("wrong-binding", ["dag", reference["recipe"], "--json"]))
        caught(lambda: concepts("mrtrix3_act", changed), "wrong gradient binding")
        broken = copy.deepcopy(dag)
        job = next(j for j in broken["jobs"] if j["depends_on"])
        dependencies = job["depends_on"]
        job["depends_on"] = []
        other = next(j for j in broken["jobs"] if j["id"] != job["id"])
        other["depends_on"] += dependencies
        caught(lambda: validate(broken, reference["expect"]), "wrong producer edges")
        bad = copy.deepcopy(manifest)
        bad["entries"] = bad["entries"][1:]
        caught(lambda: coverage(repo, bad), "unclassified files")
        bad = copy.deepcopy(manifest)
        bad["libraries"]["examples/stale.spit"] = [reference["pipeline"]]
        caught(lambda: coverage(repo, bad), "stale coverage")
    (logs / "assertion-probes.log").write_text(
        "Detected bad syntax, failed requirements, missing sources, wrong command binding, producer edges, and classification.\n"
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path, default=REPO / "_build/spit")
    parser.add_argument("--logs", type=Path)
    args = parser.parse_args()
    binary = args.binary.resolve()
    parent = REPO / "target/example-checks"
    parent.mkdir(parents=True, exist_ok=True)
    logs = args.logs.resolve() if args.logs else Path(tempfile.mkdtemp(prefix="run-", dir=parent)).resolve()
    require(binary.is_file(), f"build the binary first: make ({binary})")
    require(not logs.exists() or not any(logs.iterdir()), f"use an empty logs directory: {logs}")
    logs.mkdir(parents=True, exist_ok=True)
    manifest = json.loads(MANIFEST.read_text())
    coverage(REPO, manifest)
    failures, seen = [], {}
    with tempfile.TemporaryDirectory(prefix="spit-example-") as temp:
        work = Path(temp)
        workspace(REPO, work)
        before = snapshot(work)
        for entry in manifest["entries"]:
            name = Path(entry["pipeline"]).stem
            try:
                dag = check_entry(binary, work, entry, logs / name)
                print(f"ok {entry['pipeline']}: check, recipe, saved DAG, graph", flush=True)
            except Exception as error:
                failures.append(f"{entry['pipeline']}: {error}")
            saved = logs / name / "jobs.spitdag"
            if saved.exists():
                seen[entry["pipeline"]] = {
                    os.path.normpath(Path(entry["pipeline"]).parent / f["path"])
                    for f in json.loads(saved.read_text())["pipeline_files"]
                }
        require(snapshot(work) == before, "an ordinary check changed the example workspace")
    for file, expected in manifest["invalid"].items():
        try:
            check_invalid(binary, REPO, file, expected, logs / Path(file).stem)
        except Exception as error:
            failures.append(str(error))
    for library, callers in manifest["libraries"].items():
        try:
            require(all(library in seen.get(caller, set()) for caller in callers), f"library {library} is not covered")
        except Exception as error:
            failures.append(str(error))
    try:
        probes(binary, REPO, manifest, logs / "negative-probes")
    except Exception as error:
        failures.append(f"negative probes: {error}")
    (logs / "summary.json").write_text(json.dumps({"failures": failures}, indent=2) + "\n")
    for failure in failures:
        print(f"FAIL {failure}", file=sys.stderr)
    print(f"Logs and plans: {logs}", flush=True)
    return bool(failures)


if __name__ == "__main__":
    sys.exit(main())
