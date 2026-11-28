import csv
import json
import os
from pathlib import Path
import random
import shutil
import subprocess
import sys
import tempfile

compiler = Path(sys.argv[1]).resolve()
repository = Path(sys.argv[2]).resolve()
runner_name = os.environ.get("SPIT_BASH", str(repository / ".venv/bin/spit-bash"))
runner = Path(shutil.which(runner_name) or runner_name)
checks = 0


def run(*arguments, success=True):
    global checks
    result = subprocess.run([str(compiler), *map(str, arguments)], text=True, capture_output=True)
    assert (result.returncode == 0) == success, (arguments, result.stdout, result.stderr)
    checks += 1
    return result


with tempfile.TemporaryDirectory(prefix="spit-weather-") as temporary:
    weather = Path(temporary) / "weather"
    shutil.copytree(repository / "examples/runnable/weather", weather)
    examples = repository / "ocaml/examples/d15-weather"
    shutil.copyfile(examples / "stats.spit", weather / "shared/stats.spit")
    shutil.copyfile(examples / "network.spitenv", weather / "shared/network.spitenv")
    for name, count in [("v1_means", 16), ("v2_checked", 24), ("v3_scenarios", 56), ("v4_survey", 16)]:
        folder = weather / name
        pipeline = folder / f"{name}.spit"
        pipeline.write_text((examples / f"{name}.spit").read_text().replace('"stats.spit"', '"../shared/stats.spit"'))
        recipe = folder / f"{name}.spitin"
        recipe.write_text(
            (examples / f"{name}.spitin").read_text().replace('"network.spitenv"', '"../shared/network.spitenv"')
        )
        run("check", pipeline)
        original = run("dag", recipe).stdout
        document = json.loads(original)
        assert len(document["jobs"]) == count, name
        assert run("dag", recipe).stdout == original, name
        if name == "v4_survey":
            assert document["reviews"] and document["removed"]
            assert any("grass cuttings" in (row.get("reason") or "") for row in document["removed"])
            continue
        assert runner.exists(), "Set SPIT_BASH to the existing Python runner"
        dag = folder / "jobs.spitdag"
        dag.write_text(original)
        result = subprocess.run([str(runner), "run", str(dag), "-j", "2"], text=True, capture_output=True)
        assert result.returncode == 0, (name, result.stdout, result.stderr)
        result = subprocess.run([str(runner), "run", str(dag), "-j", "2"], text=True, capture_output=True)
        assert result.returncode == 0 and f"{count} current" in result.stdout + result.stderr, (
            name,
            result.stdout,
            result.stderr,
        )
    means = []
    for path in (weather / "network/coast/dune").glob("*.csv"):
        with path.open() as stream:
            rows = list(csv.reader(stream))[1:]
        means.append(float(f"{sum(float(row[1]) for row in rows) / len(rows):.2f}"))
    expected = f"{sum(means) / len(means):.2f}\n"
    assert (weather / "output/v1/climates/coast/dune.txt").read_text() == expected

with tempfile.TemporaryDirectory(prefix="spit-contract-") as temporary:
    folder = Path(temporary)
    pipeline = folder / "pipeline.spit"
    inventory = folder / "inputs.spitout"
    base = """default entities: ENTITY_FORMAT(assignment: "=", separator: "_")
default path: "[{STAGE()}/]{PRODUCT()}[/{ENTITIES()}]"
default ext: ".txt"
source raw: FILE(Mean, ext: ".csv", dims: [site, run])
    path: "{site}/{run}"
operation copy: (x: FILE(Mean, ext: ".csv")) -> FILE(Mean)
    command: cp {x} {output}
product copied: copy(raw)
"""
    records = ["    raw[site=a,run=2]", "    raw[site=a,run=10]"]
    inventory.write_text("sources:\n" + "\n".join(records) + "\n")
    pipeline.write_text(base)
    original = run("dag", pipeline, inventory).stdout
    random.Random(5).shuffle(records)
    inventory.write_text("sources:\n" + "\n".join(records) + "\n")
    assert run("dag", pipeline, inventory).stdout == original
    pipeline.write_text(base.replace("copy(raw)", "copy(x: raw)"))
    named = json.loads(run("dag", pipeline, inventory).stdout)
    assert named["jobs"][0]["inputs"] == json.loads(original)["jobs"][0]["inputs"]
    for text, fragment in [
        (base.replace("copy(raw)", "copy(missing)"), "unknown input"),
        (base.replace("copy(raw)", "copy(copied)"), "cycle"),
        (base.replace('x: FILE(Mean, ext: ".csv")', 'x: FILE(Mean, ext: ".tsv")'), "representation"),
        (base.replace("copy(raw)", "copy(thin(raw))"), "cannot nest"),
        (base.replace('FILE(Mean, ext: ".csv", dims:', "FILE(Mean, dims:"), "extension explicitly"),
        (base.replace("copy(raw)", "copy(raw, x: raw)"), "supplied twice"),
    ]:
        pipeline.write_text(text)
        assert fragment in run("check", pipeline, success=False).stderr
    pipeline.write_text(base.replace("copy(raw)", "copy(missing)"))
    error = run("check", pipeline, success=False).stderr
    assert "line 8, column 22" in error, error
    pipeline.write_text(base + '    path: "field_acq-1.5T/{site}/{run}"\n')
    paths = json.loads(run("dag", pipeline, inventory).stdout)
    assert paths["jobs"][0]["outputs"]["output"]["path"] == "field_acq-1.5T/a/2.txt"
    pipeline.write_text(base.replace('FILE(Mean, ext: ".csv", dims:', 'FILE(Mean, ext: ".csv", dims:'))
    record_text = "sources:\n    raw[site=x_run=y,run=z]\n    raw[site=x,run=y_run=z]\n"
    inventory.write_text(record_text)
    pipeline.write_text(base.replace('separator: "_"', 'separator: "_"'))
    collision = run("dag", pipeline, inventory, success=False).stderr
    assert "collision" in collision and "site=x_run=y,run=z" in collision and "site=x,run=y_run=z" in collision, (
        collision
    )
    inventory.write_text("sources:\n    raw[site=a,run=2]\n    raw[site=a,run=10]\n")
    source = base.replace('x: FILE(Mean, ext: ".csv")', 'x: MANY(FILE(Mean, ext: ".csv"), min: 1)').replace(
        "copy(raw)", 'copy(raw[where: {run: "2"}, vary: [run]])'
    )
    pipeline.write_text(source)
    first = json.loads(run("dag", pipeline, inventory).stdout)
    pipeline.write_text(source.replace('raw[where: {run: "2"}, vary: [run]]', 'raw[vary: [run], where: {run: "2"}]'))
    second = json.loads(run("dag", pipeline, inventory).stdout)
    assert first["jobs"][0]["inputs"] == second["jobs"][0]["inputs"]
    assert first["jobs"][0]["outputs"] == second["jobs"][0]["outputs"]

print(f"Compiler checks passed: {checks} CLI calls, four weather plans, three runner executions and reuse.")
