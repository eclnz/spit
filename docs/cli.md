# Command line reference

SPIT checks a pipeline and resolves a dataset's jobs into a `.spitdag`. The [user guide](guide/pipelines.md) teaches the files it reads, and the runner, [`spit-bash`](https://github.com/eclnz/spit/tree/dev/runner), carries out the plan.

```text
spit check PIPELINE
spit dag RECIPE.spitin [-o FILE]
spit dag PIPELINE.spit [--root DIR] [--output-root DIR] [-o FILE]
spit dag PIPELINE INVENTORY [-o FILE]
spit --version
spit --help
```

| Command | Purpose | Common invocation |
| --- | --- | --- |
| `check` | Validate a pipeline and the libraries it uses, without reading data | `spit check pipeline.spit` |
| `dag` | Discover a dataset's inputs and resolve its jobs | `spit dag dataset.spitin -o dataset.spitdag` |

`spit --version` (`-V`) prints the compiler's release version. `spit --help` (`-h`) lists the commands, and `spit check --help` or `spit dag --help` describes one, each on standard output with exit status 0.

A command line that SPIT can't read names what is wrong, then prints that command's usage, on standard error:

```text
$ spit dag dataset.spitin --root data
spit: a recipe names its own root and output; `--root` and `--output-root` are for a .spit pipeline
usage: spit dag RECIPE.spitin [-o FILE]
       spit dag PIPELINE.spit [--root DIR] [--output-root DIR] [-o FILE]
       spit dag PIPELINE INVENTORY [-o FILE]
Run `spit dag --help` for its options.
```

A misspelled command or option is named with the nearest one, as ``unknown command `chek`; did you mean `check`?``.

### Output and exit status

SPIT and `spit-bash` follow the same rules. What a command was asked for, a DAG, a report or a result, goes to standard output; progress, notes, warnings and errors go to standard error. The exit status says how it went:

| Status | Meaning |
| --- | --- |
| 0 | The command did what it was asked |
| 1 | The command ran and found a problem in the work: a job failed or is blocked, `spit-bash status` needs you, or a site check failed |
| 2 | Nothing was done: the command line was wrong, or a pipeline, recipe, DAG or other file it reads has a problem |

`spit` only reads files, so it exits 0 or 2.

## `check`

`spit check pipeline.spit` reads the pipeline and its imports, and prints `checked pipeline.spit` when they are valid:

<!-- spit-doc: fragment -->

```sh
spit check examples/runnable/weather/v1_means/v1_means.spit
```

```text
checked examples/runnable/weather/v1_means/v1_means.spit
```

`check` reads no data, so it does not see a recipe's `inputs`, exclusions or requirements. It takes a `.spit` file; given a recipe, it says to give it to `spit dag`, which checks the recipe. Each problem is printed on standard error as `FILE:LINE:COLUMN: message`, and the exit status is 2:

```text
pipeline.spit:3:12: nope: unknown operation
```

## `dag`

`spit dag` discovers the dataset's inputs, applies the recipe's rules, resolves every job and prints the DAG as JSON on standard output. `-o FILE` (`--output FILE`) writes the DAG to `FILE` instead and prints nothing; `-o -` is standard output. The DAG's fields are in [the DAG format](spitdag.md).

<!-- spit-doc: fragment -->

```sh
spit dag dataset.spitin -o dataset.spitdag
spit dag pipeline.spit --root data -o pipeline.spitdag
spit dag pipeline.spit --root data --output-root results -o pipeline.spitdag
```

- **A recipe** (`.spitin`) names its pipeline, its dataset root and its output root, and supplies the dataset's `inputs`, exclusions, requirements, preferences, tools and review sheets. It takes no `--root` or `--output-root`.
- **A pipeline** (`.spit`) resolves on its own when it declares its `root`, or with `--root DIR`. `--output-root DIR` sets where outputs go. A root declared both in the pipeline and on the command line is an error.
- `spit dag PIPELINE INVENTORY` resolves a pipeline over a saved inventory of inputs instead of discovering them.

`dag` fails, with exit status 2, when a job's input is missing or a recipe rule fails. It prints the cause on standard error, such as `cal: missing input for calibrate at station=b`. A DAG is all or nothing: fix the data or exclude it in the recipe, then run `spit dag` again.

## A practical sequence

<!-- spit-doc: fragment -->

```sh
spit check pipeline.spit
spit-bash plan dataset.spitin
spit-bash run dataset.spitin
```

Given a recipe, `spit-bash` runs `spit dag` itself, then says which jobs will run, which are current and which are blocked, in words rather than JSON, or runs them. It sees the dataset's inputs as they are each time. A DAG saved with `spit dag dataset.spitin -o dataset.spitdag` keeps the inputs found when it was made, so a file added later is not in it: save one to run the same jobs on another machine or cluster, or to review the jobs before running them, and make it again when inputs arrive.
