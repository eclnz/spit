#!/usr/bin/env python3
"""Time the `spit` CLI on generated pipelines and datasets, and profile it.

usage:
    bench.py pipeline [--old BIN] [--new BIN] [--steps 2000]
    bench.py dataset  [--old BIN] [--new BIN] [--subjects 1000] [--extra 30]
    bench.py profile  [--new BIN] [--steps 1000] [-- spit-args ...]

`pipeline` times `spit check` on a chain of steps, the size that once made
the path checks quadratic: plain, with `--json`, and with `--json --hovers`.
`dataset` times `spit inputs`, `spit dag` and `spit check` on a BIDS-like
dataset of subjects, sessions and runs, with `extra` more steps after the
first four, and once more with `default ext:` completing the default path.
`profile` runs one `spit check` on a chain under callgrind and prints the
functions that take the most instructions, inclusive.

`--new` defaults to this repository's `_build/spit`; build it with
`make` first. `--old` is another build to compare with,
such as one from a worktree of an earlier commit. A build from before
`default` or `{@product}` is given its own spelling automatically.

With `--old`, `pipeline` and `dataset` are a regression check: each of the
new build's times is compared with the old build's, and the command exits
with status 1 if one is slower by more than `--tolerance` and by more than
5 ms, which small times differ by from run to run. The defaults are one
size of each workload, enough to show a step that has become quadratic in
seconds; give more sizes, such as `--steps 1000,2000,4000`, to see how a
stage scales.

Each time is the quickest of several runs, in milliseconds. Generated files
go in `profiling/work/`, which git ignores; datasets there are reused.
"""

import argparse
import functools
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
WORK = os.path.join(HERE, "work")
DEFAULT_NEW = os.path.join(HERE, "..", "_build", "spit")


# The line that spells `{@entities}` as builds without one did: a default,
# and the top-level line some builds before it took.
ENTITIES = 'default entities: {@key}={@value} separated "__"'
OLD_ENTITIES = 'entities: {key}={value} separated "__" empty "global"'


@functools.cache
def modern(binary):
    with tempfile.TemporaryDirectory() as folder:
        path = os.path.join(folder, "probe.spit")
        with open(path, "w") as stream:
            stream.write('source raw: FILE(ext: ".txt", dims: [id])\n    path: "in/{id}"\n')
        return subprocess.run([binary, "check", path], capture_output=True).returncode == 0


@functools.cache
def spelling(binary):
    """How `binary` writes a default and built-in placeholders: the lines a
    pipeline starts with (the line that spells `{@entities}`, which older
    builds lack), the
    word before a default (`default `, which older builds still lack), and
    `{@product}` and `{@entities}` (`{product}` in builds older still)."""
    for prelude, default, at in [
        ([ENTITIES], "default ", "@"),
        ([OLD_ENTITIES], "default ", "@"),
        ([], "default ", "@"),
        ([], "", "@"),
        ([], "", ""),
    ]:
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "probe.spit")
            with open(path, "w") as file:
                file.write(
                    "".join(line + "\n" for line in prelude) + f"{default}path: out/{{{at}product}}/{{{at}entities}}\n"
                    "source raw: .txt [id]\npath raw: in/{id}.txt\n"
                )
            if subprocess.run([binary, "check", path], capture_output=True).returncode == 0:
                return prelude, default, "{%sproduct}" % at, "{%sentities}" % at
    return [], "", "{product}", "{entities}"


def chain(binary, steps):
    """A pipeline of `steps` steps, each reading the one before."""
    if modern(binary):
        lines = [
            'default entities: ENTITY_FORMAT(assignment: "=", separator: "__")',
            'default path: "out/{PRODUCT()}[/{ENTITIES()}]"',
            'default ext: ".txt"',
            'source raw: FILE(T, ext: ".txt", dims: [sub])',
            '    path: "in/{sub}"',
            'operation step: (x: FILE(T, ext: ".txt")) -> FILE(T)',
            "    command: cp {x} {output}",
        ]
        previous = "raw"
        for index in range(steps):
            lines.append(f"product p{index}: step({previous})")
            previous = f"p{index}"
        return "\n".join(lines) + "\n"
    prelude, default, product, entities = spelling(binary)
    lines = prelude + [
        f"{default}path: out/{product}/{entities}.txt",
        "source raw: T .txt [sub]",
        "path raw: in/{sub}.txt",
        "operation step(x: T) -> T",
        "command step: cp {x} {@output}",
    ]
    previous = "raw"
    for index in range(steps):
        lines.append(f"p{index} = step({previous})")
        previous = f"p{index}"
    return "\n".join(lines) + "\n"


def study(binary, extra, ext):
    """The scaling test's pipeline, with `extra` steps after its four, and
    with `default ext:` completing the default path when `ext` is set."""
    output = os.path.join(WORK, "results")
    if modern(binary):
        clean_ext = ".nii.gz" if ext else ".txt"
        lines = [
            f"output: {json.dumps(output)}",
            'default entities: ENTITY_FORMAT(assignment: "=", separator: "__")',
            'default path: "out/{PRODUCT()}[/{ENTITIES()}]"',
            'default ext: ".txt"',
            'source image: FILE(Image, ext: ".nii", dims: [sub, ses, run])',
            '    path: "sub-{sub}/ses-{ses}/image_run-{run}"',
            'source mask: FILE(Mask, ext: ".nii", dims: [sub])',
            '    path: "sub-{sub}/mask"',
            'source reference: FILE(Reference, ext: ".nii", dims: [sub, ses])',
            '    path: "sub-{sub}/ses-{ses}/reference"',
            f'operation clean: (image: FILE(Image, ext: ".nii"), mask: FILE(Mask, ext: ".nii")) -> FILE(Image, ext: "{clean_ext}")',
            "    command: cp {image} {output}",
            f'operation align: (image: FILE(Image, ext: "{clean_ext}"), reference: FILE(Reference, ext: ".nii")) -> FILE(Image)',
            "    command: cp {image} {output}",
            'operation average: (images: MANY(FILE(Image, ext: ".txt"))) -> FILE(Image)',
            "    command: cat {images} > {output}",
            'operation compare: (image: FILE(Image, ext: ".txt"), reference: FILE(Reference, ext: ".nii")) -> FILE(Score)',
            "    command: cp {image} {output}",
            'operation touch: (image: FILE(Image, ext: ".txt")) -> FILE(Image)',
            "    command: cp {image} {output}",
            "product cleaned: clean(image, mask)",
            "product aligned: align(cleaned, reference)",
            "product averaged: average(aligned[vary: [run]])",
            "product score: compare(averaged, reference)",
        ]
        previous = "averaged"
        for index in range(extra):
            lines.append(f"product t{index}: touch({previous})")
            previous = f"t{index}"
        return "\n".join(lines) + "\n"
    prelude, default, product, entities = spelling(binary)
    if ext:
        lines = prelude + [f"{default}path: out/{product}/{entities}", f"{default}ext: .txt"]
    else:
        lines = prelude + [f"{default}path: out/{product}/{entities}.txt"]
    lines += [
        "source image : Image [sub, ses, run]",
        "path image: sub-{sub}/ses-{ses}/image_run-{run}.nii",
        "source mask : Mask [sub]",
        "path mask: sub-{sub}/mask.nii",
        "source reference : Reference [sub, ses]",
        "path reference: sub-{sub}/ses-{ses}/reference.nii",
        "operation clean(image: Image, mask: Mask) -> Image" + (" .nii.gz" if ext else ""),
        "operation align(image: Image, reference: Reference) -> Image",
        "operation average(images: many Image) -> Image",
        "operation compare(image: Image, reference: Reference) -> Score",
        "operation touch(image: Image) -> Image",
        "cleaned = clean(image, mask)",
        "aligned = align(cleaned, reference)",
        "averaged = average(aligned @vary(run))",
        "score = compare(averaged, reference)",
    ]
    lines += [
        f"output: {output}",
        "command clean: cp {image} {@output}",
        "command align: cp {image} {@output}",
        "command average: cat {images} > {@output}",
        "command compare: cp {image} {@output}",
        "command touch: cp {image} {@output}",
    ]
    previous = "averaged"
    for index in range(extra):
        lines.append(f"t{index} = touch({previous})")
        previous = f"t{index}"
    return "\n".join(lines) + "\n"


RECIPE = """\
pipeline analysis.spit
inputs:
    contexts: sub-{sub}/ses-{ses}
require [sub, ses] where image count>=2
require [sub, ses] where reference count=1
"""


def recipe_for(binary):
    """Use the build's recipe syntax when comparing across the language change."""
    if modern(binary):
        return 'pipeline: "analysis.spit"\ninputs:\n    contexts: "sub-{sub}/ses-{ses}"\nrequire: GROUPS([sub, ses], when: COUNT(image) >= 2)\nrequire: GROUPS([sub, ses], when: COUNT(reference) == 1)\n'
    return RECIPE


def dataset(subjects):
    """A dataset of `subjects` subjects, each with a mask and two sessions of
    a reference and two runs: seven files a subject."""
    root = os.path.join(WORK, f"data-{subjects}")
    if os.path.isdir(root):
        return root
    partial = root + ".partial"
    shutil.rmtree(partial, ignore_errors=True)
    for sub in range(1, subjects + 1):
        subject = os.path.join(partial, f"sub-{sub:04}")
        os.makedirs(subject)
        open(os.path.join(subject, "mask.nii"), "w").close()
        for ses in (1, 2):
            session = os.path.join(subject, f"ses-{ses}")
            os.makedirs(session)
            open(os.path.join(session, "reference.nii"), "w").close()
            for run in (1, 2):
                open(os.path.join(session, f"image_run-{run}.nii"), "w").close()
    os.rename(partial, root)
    return root


def write(folder, name, text):
    os.makedirs(folder, exist_ok=True)
    with open(os.path.join(folder, name), "w") as file:
        file.write(text)


def quickest(command, folder, repeats):
    """The quickest of `repeats` runs of `command` in `folder`, in ms."""
    times = []
    for _ in range(repeats):
        start = time.perf_counter()
        result = subprocess.run(command, cwd=folder, capture_output=True, text=True)
        times.append(time.perf_counter() - start)
        if result.returncode != 0:
            sys.exit(f"failed: {' '.join(command)} in {folder}\n{result.stderr[:2000]}")
    return min(times) * 1000


def builds(args):
    named = [("new", os.path.abspath(args.new))]
    if args.old:
        named.insert(0, ("old", os.path.abspath(args.old)))
    for _, binary in named:
        if not os.access(binary, os.X_OK):
            sys.exit(f"no spit build at {binary}; run `make`")
    return named


def numbers(text):
    return [int(value) for value in text.split(",")]


# A slowdown smaller than this, in ms, is noise whatever its ratio.
NOISE_MS = 5


def compare(timed, columns, tolerance):
    """Compare each new time with the old build's for the same row and
    column, from `timed`, which maps (row, build) to times. Prints the
    regressions and returns whether there were any."""
    if not any(build == "old" for _, build in timed):
        return False
    regressions = []
    for (row, build), new in timed.items():
        old = timed.get((row, "old"))
        if build != "new" or old is None:
            continue
        for column, before, after in zip(columns, old, new):
            if after > before * tolerance and after - before > NOISE_MS:
                regressions.append(f"{row} {column}: {before:.1f} -> {after:.1f} ms ({after / before:.2f}x)")
    if regressions:
        print(f"\nslower than {tolerance:g}x the old build:")
        for line in regressions:
            print(f"  {line}")
    else:
        print(f"\nno time is more than {tolerance:g}x the old build's")
    return bool(regressions)


def run_pipeline(args):
    print(f"{'steps':>6}  {'build':<5} {'check':>10}")
    timed = {}
    for steps in numbers(args.steps):
        for name, binary in builds(args):
            folder = os.path.join(WORK, f"chain-{name}-{steps}")
            write(folder, "chain.spit", chain(binary, steps))
            times = [quickest([binary, "check", "chain.spit"], folder, args.repeats)]
            print(f"{steps:>6}  {name:<5}{times[0]:>10.1f}")
            timed[(f"{steps} steps", name)] = times
    return compare(timed, ["check"], args.tolerance)


def planned(text):
    document = json.loads(text)
    for key in ("generator", "pipeline_files", "pipeline_folder", "calls"):
        document.pop(key, None)
    for job in document["jobs"]:
        job.pop("origin", None)
    return json.dumps(document, separators=(",", ":"), sort_keys=True)


def run_dataset(args):
    print(f"{'subjects':>8} {'extra':>5}  {'build':<9} {'discover':>9} {'dag':>9} {'check':>9}")
    timed = {}
    for subjects in numbers(args.subjects):
        root = dataset(subjects)
        records = []
        for sub in range(1, subjects + 1):
            records.append(f"    mask[sub={sub:04}]")
            for ses in (1, 2):
                records.append(f"    reference[sub={sub:04},ses={ses}]")
                records.extend(f"    image[sub={sub:04},ses={ses},run={run}]" for run in (1, 2))
        inventory = "root " + root + "\nsources:\n" + "\n".join(records) + "\n"
        for extra in numbers(args.extra):
            outputs = {}
            for name, binary in builds(args):
                variants = [(name, False)] + ([("new+ext", True)] if name == "new" else [])
                for label, ext in variants:
                    folder = os.path.join(WORK, f"study-{label}-{subjects}-{extra}")
                    write(folder, "analysis.spit", study(binary, extra, ext))
                    root_line = f"root: {json.dumps(root)}" if modern(binary) else f"root {root}"
                    recipe = recipe_for(binary).replace("\n", f"\n{root_line}\n", 1)
                    write(folder, "dataset.spitin", recipe)
                    write(folder, "d.spitout", inventory)
                    discover = [binary, "dag", "dataset.spitin", "-o", "discovered.spitdag"]
                    dag = [binary, "dag", "analysis.spit", "d.spitout", "-o", "a.spitdag"]
                    times = [
                        quickest(discover, folder, args.repeats),
                        quickest(dag, folder, args.repeats),
                        quickest([binary, "check", "analysis.spit"], folder, args.repeats),
                    ]
                    with open(os.path.join(folder, "a.spitdag")) as stream:
                        outputs[label] = planned(stream.read())
                    print(f"{subjects:>8} {extra:>5}  {label:<9}" + "".join(f"{value:>9.1f}" for value in times))
                    timed[(f"{subjects} subjects, {extra} extra", label)] = times
            if "old" in outputs and outputs["old"] != outputs["new"]:
                sys.exit("planned DAG differs after excluding source provenance")
    return compare(timed, ["discover", "dag", "check"], args.tolerance)


def run_profile(args):
    if not shutil.which("valgrind"):
        sys.exit("profile needs valgrind, for callgrind")
    binary = os.path.abspath(args.new)
    steps = numbers(args.steps)[0]
    folder = os.path.join(WORK, f"profile-{steps}")
    write(folder, "chain.spit", chain(binary, steps))
    output = os.path.join(folder, "callgrind.out")
    command = [binary, "check", "chain.spit", *args.spit]
    subprocess.run(
        ["valgrind", "--tool=callgrind", f"--callgrind-out-file={output}", *command],
        cwd=folder,
        capture_output=True,
    )
    report = subprocess.run(["callgrind_annotate", "--inclusive=yes", output], capture_output=True, text=True).stdout
    shown = 0
    for line in report.splitlines():
        if "caml" in line or "PROGRAM TOTALS" in line:
            print(line[:180])
            shown += 1
            if shown >= args.top:
                break
    print(f"\nfull profile: {output}")
    print(f"open it with: callgrind_annotate --inclusive=yes {output}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("mode", choices=["pipeline", "dataset", "profile"])
    parser.add_argument("--new", default=DEFAULT_NEW, help="the build to time (default: _build/spit)")
    parser.add_argument("--old", help="another build to compare with")
    parser.add_argument("--steps", default="2000", help="chain lengths for pipeline, the first for profile")
    parser.add_argument("--subjects", default="1000", help="dataset sizes for dataset")
    parser.add_argument("--extra", default="30", help="steps added to the dataset's pipeline")
    parser.add_argument("--repeats", type=int, default=3, help="runs per time; the quickest is kept")
    parser.add_argument(
        "--tolerance", type=float, default=1.3, help="with --old, how many times slower a time may be (default: 1.3)"
    )
    parser.add_argument("--top", type=int, default=30, help="functions profile prints")
    parser.add_argument("spit", nargs="*", help="after --, extra arguments to `spit check` for profile")
    args = parser.parse_args()
    regressed = {"pipeline": run_pipeline, "dataset": run_dataset, "profile": run_profile}[args.mode](args)
    sys.exit(1 if regressed else 0)


if __name__ == "__main__":
    main()
