# First run

SPIT reads a pipeline and its input files, resolves concrete jobs, and saves them in a DAG for a runner. This example sorts three text files and merges each group's sorted files.

## Install

Build SPIT with an OCaml compiler and install its Python runner from a checkout. The runner needs Python 3.10 or newer; `uv` installs it in an environment of its own.

<!-- spit-doc: fragment -->

```sh
make
export PATH="$PWD/_build:$PATH"
uv tool install ./runner
spit --version
spit-bash --help
```

After updating the checkout, reinstall the runner with `uv tool install --reinstall ./runner`. SPIT resolves the work; `spit-bash` executes it locally or through Slurm.

## Write a pipeline

In an empty working directory, create three inputs:

<!-- spit-doc: fragment -->

```sh
mkdir -p input/alpha input/beta
printf 'pear\napple\n' > input/alpha/01.txt
printf 'banana\napple\n' > input/alpha/02.txt
printf 'zebra\nyak\n' > input/beta/01.txt
```

Save this as `lines.spit`:

```spit
source shard: FILE(Lines, ext: ".txt", dims: [group, part])
    path: "input/{group}/{part}"

default entities: ENTITY_FORMAT(assignment: "=", separator: "_")
default path: "output/{PRODUCT()}/{ENTITIES()}"
default ext: ".txt"

operation sort_lines: (input: FILE(Lines, ext: ".txt")) -> FILE(Lines)
    command: sort -u -o {output} {input}
operation merge: (items: MANY(FILE(Lines, ext: ".txt"))) -> FILE(Lines)
    command: sort -m -u -o {output} {items}

product sorted: sort_lines(shard)
product merged: merge(sorted[vary: [part]])
```

- Each `shard` is identified by its `group` and `part`. The path rule reads those values from the input path and appends the declared `.txt` extension.
- `sort_lines(shard)` creates one sorted file per shard.
- `vary: [part]` gathers each group's sorted parts into one collection, so `merged` has only the `group` dimension.
- The default path and entity format name the outputs, such as `output/sorted/group=alpha_part=01.txt`.

Save a recipe as `lines.spitin` beside it:

<!-- spit-doc: fragment -->

```spit
pipeline: "lines.spit"
root: "."
```

## Plan and run

<!-- spit-doc: fragment -->

```sh
spit check lines.spit
spit-bash plan lines.spitin
spit-bash run lines.spitin -j 3
cat output/merged/group=alpha.txt
cat output/merged/group=beta.txt
```

The DAG has three sort jobs and two merge jobs. The alpha output has `apple`, `banana` and `pear` on separate lines; beta has `yak` and `zebra`. Run again to reuse the outputs, or edit or add an input and run `spit-bash plan` again to see which jobs need to run. Given the recipe, `spit-bash` runs `spit dag` itself each time, so it sees the inputs as they are now.

To keep the DAG, or hand it to another machine, save it with `spit dag lines.spitin -o lines.spitdag` and give `spit-bash` the `.spitdag`. A saved DAG keeps the inputs `spit dag` found: make it again when inputs arrive.

## How the files fit

```mermaid
flowchart LR
    P["pipeline .spit"] --> C["spit dag"]
    R["recipe .spitin"] --> C
    I["input files"] --> C
    C --> D["DAG .spitdag"]
    D --> B["spit-bash run"]
    B --> O["output files"]
```

A pipeline describes the work, a recipe locates its dataset, and the DAG binds each job to concrete inputs, outputs and commands. A runner reads the DAG. A pipeline may give its own `root` and source paths, in which case it needs no recipe.

The [weather walkthrough](walkthrough.md) develops a complete analysis. The [reference catalog](../examples.md) contains larger pipelines to inspect and adapt.
