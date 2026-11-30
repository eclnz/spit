# SPIT — Simple Pipeline in Text

<img src="logo.png" alt="SPIT logo" width="160">

SPIT is a language and compiler for building data pipelines from command-line tools. It works out which files belong together and which jobs to run when you apply the same analysis across many samples, sites, or days.

In a pipeline, you describe what each step reads and produces, the command it runs, and how the files are organised. Dimensions such as `site` and `day` give SPIT the information it needs to match inputs, repeat steps, and gather results.

Point the pipeline at a dataset and SPIT resolves it into a DAG of jobs, with their dependencies and the exact commands. Inspect the DAG before handing it to `spit-bash` to run.

You work with four things. A **pipeline** (`.spit`) says what to make, for any dataset. A **recipe** (`.spitin`) says where one dataset is and what to leave out of it. The **DAG** (`.spitdag`) lists every job and command that `spit` resolves from the two. SPIT only resolves: the **runner**, `spit-bash`, carries the DAG out on your machine and skips jobs that are already current.

## What it looks like

A weather network has several stations in each region. Each station writes one readings file per day and has its own calibration file. The goal is one temperature series per region. To get there, clean each station’s readings with its calibration, then combine the cleaned series from the stations in that region.

```spit
type: Readings($Kind)

source reading: FILE(Readings(Raw), ext: ".csv", dims: [region, site, day])
    path: "{region}/{site}/{day}"
source calibration: FILE(Calibration, ext: ".json", dims: [region, site])
    path: "{region}/{site}/calibration"
default path: "[{region}/][{site}/]{PRODUCT()}"
default ext: ".csv"

operation clean: (
    days: MANY(FILE(Readings(Raw), ext: ".csv")),
    calibration: FILE(Calibration, ext: ".json"),
) -> FILE(Readings(Clean))
    command: python3 clean.py --calibration {calibration} -o {output} {days}

operation average: (series: MANY(FILE(Readings($S), ext: ".csv"))) -> FILE(Readings($S))
    command: python3 average.py -o {output} {series}

product cleaned: clean(reading[vary: [day]], calibration)
product regional: average(cleaned[vary: [site]])
```

Each `command` is an ordinary command line, and `{days}` and `{output}` become file paths. `vary: [day]` gathers each station's daily files into one job, and SPIT matches its calibration on `region` and `site`. `vary: [site]` then gathers the cleaned station series within each region. The `average` operation computes an hourly median.

[Run the weather example](https://github.com/eclnz/spit-showcase/tree/main/weather)

## What you can do

- **Reuse the same pipeline across datasets.** A recipe supplies data paths, exclusions, and coverage requirements.
- **Inspect the DAG before running it.** See the jobs, inputs, and commands, and trace missing outputs to their causes.
- **Catch wiring mistakes early.** Types are optional. Declare them at the boundaries you want SPIT to check, and a step wired to the wrong input is an error before anything runs.
- **Reuse current outputs.** `spit-bash` skips jobs whose work is still current and reruns jobs when their inputs or commands change.

**Is it for you?** SPIT fits work where command-line tools run over many files, each step reading files and writing files. It isn't a fit when:

- you need the cloud today: spit-bash runs on one machine or through Slurm on a cluster, and other runners don't exist yet;
- steps are Python functions passing data in memory, or read from databases or streams;
- what runs next depends on what a step finds: the DAG is fixed before anything runs.

## Install

Build SPIT with an OCaml compiler, and install the runner from the same checkout with [uv](https://docs.astral.sh/uv/), which puts `spit-bash` on your `PATH` in an environment of its own:

<!-- spit-doc: fragment -->

```sh
git clone https://github.com/eclnz/spit && cd spit
make
export PATH="$PWD/_build:$PATH"
uv tool install ./runner
```

Run `uv tool install --reinstall ./runner` after updating the checkout. Without uv, install the runner with `python3 -m pip install ./runner` in a Python 3.10 or newer environment.

Then resolve and run a small pipeline from this repository, which computes weather means with `awk`:

<!-- spit-doc: fragment -->

```sh
spit dag examples/runnable/weather/v1_means/v1_means.spitin -o weather.spitdag
spit-bash run weather.spitdag -j 2
```

## Documentation

- [First run](docs/guide/first-run.md) installs SPIT and runs a pipeline, and [a weather network](docs/guide/walkthrough.md) reads a real analysis from data to figure.
- The guide goes on with [artifacts](docs/guide/artifacts.md), [operations](docs/guide/operations.md), [pipelines](docs/guide/pipelines.md), [datasets](docs/guide/datasets.md), [plans](docs/guide/plans.md) and [runs](docs/guide/runs.md), and has a page of [troubleshooting](docs/guide/troubleshooting.md).
- [The weather family](docs/guide/weather.md) is four runnable reference versions of one analysis.
- [The command line](docs/cli.md) and [the DAG format](docs/spitdag.md) give each command's flags and the DAG's fields.
- [spit-showcase](https://github.com/eclnz/spit-showcase) has analyses on public data: spoken digits, MRI, SARS-CoV-2 variant calling, elevation tiles and scikit-learn models.

To browse the documentation as a site, install [uv](https://docs.astral.sh/uv/) and run `uv run properdocs serve`.

## Contributing

Issues and pull requests are welcome. Start with [the architecture map](docs/architecture.md) to see how the compiler fits together, and [AGENTS.md](AGENTS.md) for the code rules and the checks to run before you commit.

## Disclaimer

SPIT was built with the help of generative AI. AI wrote most of the code and docs, and I've checked it by testing how it behaves, not by expert review of the OCaml. The tests cover the examples and language features, but the code may still have bugs or unidiomatic OCaml. The commands in a `.spitdag` run on your system, so review them before you run them, especially on data you can't easily replace. The software is provided as is, without warranty of any kind; see the [license](LICENSE).

## License

SPIT is released under the [MIT License](LICENSE).
