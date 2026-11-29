# Plans

Check a pipeline, save a concrete plan, then ask the runner what it would do:

```sh
spit check examples/runnable/weather/v1_means/v1_means.spit
spit dag examples/runnable/weather/v1_means/v1_means.spitin -o /tmp/weather.spitdag
spit-bash plan /tmp/weather.spitdag --verbose
```

`spit` plans work; `spit-bash` inspects and executes it. Neither `spit check` nor `spit dag` runs job commands.

## Pipeline checking

`spit check pipeline.spit` checks the pipeline's declarations, imported definitions, types, dimensions and command templates. A successful check does not establish that a dataset supplies the needed artifacts or that external programs will succeed. Use `spit dag` with the recipe to validate discovery and concrete work.

The compiler's commands are `check` and `dag`. Inspect planned work through the saved JSON and the runner.

## Job resolution

A recipe names its pipeline, source root and dataset rules. A pipeline with its own root can be planned directly. A pipeline without a root can take one on the command line:

<!-- spit-doc: fragment -->

```sh
spit dag study.spitin -o study.spitdag
spit dag study.spit --root data --output-root results -o study.spitdag
```

Without `-o`, `dag` writes JSON to standard output. `--json` explicitly requests the same format. Pipeline and recipe paths are distinct inputs; give a recipe alone rather than repeating its pipeline on the command line.

The weather v1 plan contains twelve daily means and four site means. Each site mean depends on its site's daily jobs. To examine the count and commands without additional tools:

```sh
python3 - <<'PYCODE'
import json
from pathlib import Path
plan = json.loads(Path('/tmp/weather.spitdag').read_text())
print(len(plan['jobs']))
for job in plan['jobs']:
    print(job['id'], job['operation'], job['commands'])
PYCODE
```

The count is `16`. Each job includes concrete inputs, outputs, dependencies, commands, checks and resources. The runner's verbose plan reports readiness and reuse decisions; it does not change the saved DAG.

## Missing work

When planning fails, follow the input chain:

1. Check the source rule and its extension. A `.csv` descriptor appends `.csv` to its rule; matching is case-sensitive.
2. Check the captured dimension values and any `where`, `same`, `vary` or `each` selection.
3. Check recipe exclusions and preferences. Use `require` to catch missing groups close to discovery.
4. Check collection minimums and paired member identities.

Fix missing ordinary inputs before saving the plan. The current compiler has no `--partial` planning option. Gates can describe potential work whose admission depends on runtime verdicts; that is different from accepting an incomplete dataset. A runner's `run --partial` operates on an existing plan and concerns blocked execution.

## DAGs

A `.spitdag` captures potential jobs and their concrete paths, with reviews, screens and provenance. It is the input a runner needs for execution. Composite jobs retain source file and line information and the call they came from. See the [DAG format](../spitdag.md) for fields.

Regenerate the plan when pipeline definitions or discovered inputs change. A saved plan can be reused across human-review rounds: the runner reads current verdicts on each invocation.

Keep `spit` and `spit-bash` from the same release when generating plans. If the runner rejects a format version, update the pair and regenerate the plan. For runner options and decisions, continue to [Runs](runs.md).
