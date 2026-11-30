# Runs

`spit-bash` executes a saved DAG locally or through Slurm. Ask it for a plan before running it:

```sh
spit-bash plan /tmp/weather.spitdag --verbose
spit-bash run /tmp/weather.spitdag -j 4
spit-bash explain /tmp/weather.spitdag --job 1
```

These commands use the DAG saved in [The DAG](plans.md). The runner also accepts a recipe or pipeline and asks `spit dag` to compile it, so those inputs need `spit` on `PATH`. Use a saved DAG when handing the work to another machine. The [runner reference](https://github.com/eclnz/spit/blob/dev/runner/README.md) covers the full option set.

## Run inspection

`plan` executes no jobs. `--verbose` lists each job's status and reason. `explain` shows one job's decision, recorded work and differing inputs or outputs: choose it with `--product`, `--entity` and `--stage`, as for the other commands, or by its number with `--job ID`. Job numbers come from the saved DAG.

- `ready`: the job can start.
- `waits`: an upstream job must finish first.
- `may run`: the decision depends on whether an upstream output changes.
- `current`: existing work can be reused.
- `check`: only checks changed, so existing outputs can be checked again.
- `place`: valid existing outputs at old paths can be moved with `spit-bash move`.
- `blocked`: an external prerequisite is unavailable.

Review summaries identify rejected or pending artifacts separately from failed jobs. `plan --json` supplies decisions in a machine-readable report, and `run --json` the outcome of each job.

## Rerun decisions

The runner records successful work under `.spit-bash/` in the output root. It compares the command, inputs, output contents, tool identities and checks with that record.

A changed input, command or tool, or a missing or edited output, can require execution. A change confined to checks can check existing outputs without repeating the command. If a rerun produces unchanged bytes, downstream jobs can stay current.

`--compare` chooses how files are compared:

- `content`, the default, checks size and modification time first, then content where those differ.
- `stat` uses size and time alone.
- `full` reads and hashes contents even when size and time match.

Use `full` when another program may change bytes while preserving timestamps. Regenerate the DAG when definitions or discovered inputs change; an old DAG cannot know about a new source file.

## Selection

Select jobs by output identity, product or stage:

```sh
spit-bash plan /tmp/weather.spitdag --entity region=coast
spit-bash plan /tmp/weather.spitdag --product climate
```

`--entity DIM=VALUE[,DIM=VALUE]` requires those values on an output. `--product NAME` chooses a product; `--stage NAME[/NAME]` chooses a stage and its children. Multi-value options accept comma-separated lists and repeated flags.

Selections include upstream dependencies by default. `--no-upstream` uses existing files from excluded producers and reports missing prerequisites as blocked. Choose a separate recipe with [exclusions](datasets.md#exclusions) when you intend to change the dataset an aggregate represents.

A selection does not force current work to run. Add `--force` to rerun selected command jobs; their prerequisites still follow normal reuse decisions.

## Scheduling

`-j` or `--cores` supplies the run's core budget, and `--memory` its memory budget. Each operation's `cores` and `memory` request determines what fits alongside other running jobs. A job without an explicit request takes one core and no declared memory.

```sh
spit-bash run /tmp/weather.spitdag -j 4 --memory 1G
```

A job asking for more cores than the run's budget runs alone. A memory request larger than the run's budget is refused before work starts. `--no-enforce-memory` disables declared memory enforcement. Use [resource settings](operations.md#resources) to describe the job's actual needs.

For Slurm, use `--executor slurm --profile cluster.toml`. The [cluster instructions](https://github.com/eclnz/spit/blob/dev/runner/README.md#running-on-a-slurm-cluster) describe profiles and site checks. Use the local executor to evaluate automated screens.

## Execution

Commands run from the output root. The runner creates output directories, runs input checks and `verify`, executes commands, then checks that every declared output exists and passes its output checks. Seeded folders start as copies of their specified input.

A missing program, source or required script blocks work. On a saved DAG, `run --partial` runs unblocked work and still reports blocked jobs. SPIT still resolves the whole dataset.

If a command fails, downstream jobs do not start. Failed attempts normally remove their new declared outputs and restore the prior copies. Failure before command execution leaves existing outputs in place. Use `--keep-failed` to inspect files from a failed command, and consult its log before retrying.

A run may hold work for a human verdict without failing a command. Follow the printed review paths, edit the sheets, and resume with the same DAG. To generate potential outputs through review and screen gates, use `--bypass-verdicts`; checks still run. Runs with that flag leave verdict sheets alone. See [human review](datasets.md#human-review).

Exit status `0` means executed work succeeded; review holds can still remain. Status `1` reports failed or blocked work or a declined replacement. Status `2` reports invalid invocation, compilation or resource errors. Interruptions use the corresponding signal status.

## Reuse

The record identifies work by its products and dimension values. Paths can change while work remains reusable:

- `move` moves outputs whose path rules changed to their new paths, running no job; `run` starts nothing until they are moved, or makes them again with `--no-move`. Moves never overwrite a destination. Anchored operations rerun when paths change.
- `adopt` records existing inputs and outputs without executing the command. Use it only for results known to match the work in the DAG.
- `accept-tools` accepts a tool-identity change for otherwise matching recorded work. Use it only when that change should preserve existing results.

These commands take the same recipe, pipeline or saved DAG as `plan` and `run`.

## Maintenance

Each run keeps its plan, logs, summary and replaced outputs under `.spit-bash/runs/`. `log` finds job logs; `explain` identifies the record behind a current output.

- `restore --run RUN` restores that run's replaced outputs and records, keeping the displaced state in a new run.
- `prune` removes older run history, keeping the newest 5 runs or `--keep-runs N`, while retaining logs needed by current outputs.
- `clean DAG` previews paths under the output root, or `--folder DIR`, that the DAG does not explain. It deletes only with `--yes`. A folder that holds a source is refused.
- `run --no-keep-replaced` avoids retaining replaced output copies.
- `run --remove-leftovers` deletes outputs at paths the pipeline no longer writes, when they are as the run that made them left them.

Use one record directory per output root and one active run per record. The runner locks its record to prevent concurrent updates.
