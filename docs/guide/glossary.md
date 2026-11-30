# Glossary and cheat sheet

The [first run](first-run.md) is a complete runnable example. Use this page to find a term or its owning guide section.

## Glossary

| Term | Meaning |
| --- | --- |
| Artifact | One file or folder, identified by a product and its dimension values |
| Product | A family of artifacts, declared as a source or made by a call |
| Dimension | A value distinguishing family members, such as site or day |
| Source | An artifact discovered on disk |
| Operation | A reusable input/output signature and implementation |
| Step | A call declaring one or more products |
| Job | A concrete call for particular dimension values |
| Collection | A `MANY` input gathered across selected dimensions |
| Composite | An operation implemented by product steps |
| Stage | A group of products and scoped defaults |
| Recipe | Dataset paths, selection rules and environment assignments |
| DAG | Saved potential jobs, concrete paths and dependencies, in a `.spitdag` |
| Plan | What `spit-bash plan` reports a run would do with a DAG |
| Check | An artifact validity test whose failure fails work |
| Screen | An automated admission verdict for downstream work |
| Review | A human admission verdict, optionally backed by evidence |
| Evidence | Products inspected to decide a candidate's review |
| Context | A discovered group, including a directory with no source files |
| Tool identity | The recorded identity of a program an operation depends on |

## Files

| File | Holds |
| --- | --- |
| `.spit` | Pipeline or reusable library definitions |
| `.spitin` | Recipe selecting a pipeline and dataset |
| `.spitenv` | Tool identities or probes |
| `.spitdag` | The DAG, as JSON a runner reads |
| Review CSV | Verdicts and reasons for reviewed artifacts |

## Pipeline statements

| Form | Read more |
| --- | --- |
| `source reading: FILE(Readings, ext: ".csv", dims: [site, day])` | [Artifacts](artifacts.md) |
| `operation copy: (...) -> FILE(...)` with `command:` | [Operations](operations.md) |
| `product copied: copy(reading)` | [Steps](pipelines.md#steps) |
| `product mean, spread: summarise(reading)` | [Multiple outputs](operations.md#signatures) |
| `stage summary:` | [Stages](pipelines.md#stages) |
| `default ext: ".txt"` | [Defaults](pipelines.md#defaults) |
| `use stats: "stats.spit"` | [Imports](pipelines.md#imports) |
| `review: true` under a product | [Human review](datasets.md#human-review) |

## Recipe statements

| Form | Purpose |
| --- | --- |
| `pipeline: "study.spit"` | Select pipeline |
| `root: "data"`, `output: "results"` | Set input and output roots |
| `inputs:` | Set source and context rules |
| `exclude: GROUP({site: "dune"})` | Remove a group |
| `require: GROUPS([site], when: COUNT(reading) >= 2)` | Enforce coverage |
| `prefer: "*/calibration.txt"` | Resolve duplicate identity paths |
| `tools: "tools.spitenv"` | Assign tool identities |
| `review cleaned: "qc/cleaned.csv"` | Assign a verdict sheet |

See [Datasets](datasets.md) for complete examples and rule semantics.

## Selections and placeholders

Use `where` to filter, `same` to match specified dimensions, `vary` to collect and `each` to broadcast. `first` and `last` select endpoints. See [matching](pipelines.md#matching).

Bare command placeholders supply paths or dimension text. Built-ins such as `VALUE`, `JOIN`, `LIST`, `SCALAR`, `HERE` and `CORES` supply derived values. Path built-ins include `PRODUCT`, `STAGE`, `ENTITIES`, `DIR` and `STEM`. See [command templates](operations.md#command-templates) and [paths](artifacts.md#paths).

## Commands

| Command | Purpose |
| --- | --- |
| `spit check pipeline.spit` | Check pipeline definitions |
| `spit dag recipe.spitin -o dataset.spitdag` | Discover sources and save jobs |
| `spit-bash plan dataset.spitdag --verbose` | Preview execution and reuse |
| `spit-bash run dataset.spitdag -j 4` | Execute admitted work |
| `spit-bash explain dataset.spitdag --job 1` | Explain a job's decision |

See [The DAG](plans.md) and [Runs](runs.md) for the workflow.
