# Troubleshooting

Start by separating compilation from execution:

```sh
spit check examples/runnable/weather/v1_means/v1_means.spit
spit dag examples/runnable/weather/v1_means/v1_means.spitin -o /tmp/weather.spitdag
spit-bash plan /tmp/weather.spitdag --verbose
```

A `check` error concerns definitions. A `dag` error can also concern discovery, recipe rules or concrete matching. A runner error concerns executing or reusing the saved work. Read the first reported cause before changing downstream steps.

## Planning

### No artifact for an input

Check the source path, root and extension. Rules omit the descriptor's extension: `"{site}/{day}"` with `ext: ".csv"` matches `dune/2025-01-05.csv`. Dimension values and literal path text are case-sensitive. Check whether an exclusion removed the required group.

### More than one artifact matches

Check whether the rule captures enough dimensions to distinguish files. Use a recipe `prefer` only when multiple paths intentionally represent the same identity. Use `same` only when its matching dimensions identify one input. Use a `MANY` port and `vary` when the operation is meant to consume a collection.

### Coverage requirement failed

A `require` condition did not hold for a remaining group. Inspect its source files and contexts. Fix missing data, correct the rule, or explicitly exclude the group with a reason. Do not weaken a requirement merely to make an incomplete dataset compile.

### A collection is too small

`MANY(..., min: n)` requires at least that many members. Check the selection, exclusions and available files. Paired collection inputs also require corresponding identities; two equally sized collections are not sufficient when their values differ.

### Fewer jobs than expected

Count the dimensions remaining after `vary`, the dimensions added by `each`, and values retained by `where`. Check recipe rules before changing the operation. Inspect the saved DAG's `jobs` and `removed` fields as described in [Plans](plans.md).

### The order of dimensions is not set

Give a file-level `dimensions: [region, site, day, scenario]` that includes the dimensions in the intended order. Independent sources may not establish how their dimensions should interleave.

### A path rule is wrong

Check quoted templates, the extension appended by the descriptor, and optional groups. A product without a stage needs `[{STAGE()}/]` rather than an unconditional `{STAGE()}/`. Generated artifacts must have distinct paths under the output root. See [paths](artifacts.md#paths).

### The types do not fit

Compare the complete input and output descriptions: representation, extension and data type. `Readings(Raw)` is different from `Readings(Clean)`. Use a declared type variable when an operation preserves a type argument; do not remove a useful type distinction to hide a mismatch.

### A pipeline cycle

Follow product dependencies and break the cycle into a sequence with an external starting input. Review evidence dependencies must also be acyclic. A review cannot wait for evidence that itself waits for that same review through ordinary downstream work.

### An unknown operation

Check spelling, the library path, its `names` filter and the import alias. An aliased operation is called as `stats.average(...)`. Products from a library are not imported as the caller's executable steps.

### A line is in the wrong file

Put operations, sources and products in `.spit`. Put dataset exclusions, coverage requirements, tool-file and review-file assignments in `.spitin`. Put tool identities under `tools:` in `.spitenv`. Use `command:` as an operation child, rather than as a separate declaration.

### The dataset root is not a folder

Paths are relative to the file declaring them. Resolve `root` from the recipe's or pipeline's directory, rather than assuming the current shell directory. Declare it in one place only.

## Runs

### Nothing was run

Read `plan --verbose`: jobs may be current, blocked, held for review or excluded by verdicts. Regenerate the DAG after changing source discovery. A saved plan does not add newly arrived files automatically.

### A job failed

Open its log. Check its input checks and `verify`, then the command's exit status and declared outputs. A successful program that leaves a declared output missing still fails the job. Use `--keep-failed` when inspecting a failed command's files.

### A tool used too much memory

Set the operation's `memory` request to reflect the program's needs and give the run enough memory. `--no-enforce-memory` disables enforcement when you intentionally allow it. See [scheduling](runs.md#scheduling).

### Everything reruns

Use `explain ID` to identify what changed: input bytes, command, tool identity, output contents or work shape. Keep one state directory for each output root. Do not delete the record between invocations if you want reuse.

### Nothing reruns after an edit

Regenerate the DAG if definitions or discovered inputs changed. Pass important scripts as declared source inputs. If a program preserves size and timestamps when changing file contents, use `--compare full`.

### The runner rejects a plan

Install the compiler and runner from the same release and regenerate the DAG. Do not edit a saved plan's version number to bypass its format check.

### Where to look next

[Plans](plans.md) covers compilation and inspection; [Runs](runs.md) covers execution, logs and reuse. The [weather references](weather.md) provide complete working pipelines.
