# Operations

An operation declares its inputs, outputs and implementation. Calling it makes products; matching those products to a dataset makes jobs.

```spit
operation sort_lines: (input: FILE(Lines, ext: ".txt")) -> FILE(Lines, ext: ".txt")
    command: sort -u -o {output} {input}
```

## Signatures

Each port has a representation (`FILE`, `FOLDER` or `VIEW`) and may carry a data type. Wrap a port in `MANY` to accept a collection. `min` requires a positive minimum number of members:

```spit
operation merge: (items: MANY(FILE(Lines, ext: ".txt"), min: 2)) -> FILE(Lines, ext: ".txt")
    command: sort -m -u -o {output} {items}
```

One unnamed output uses `{output}`. Multiple outputs are named in the signature and bound in that order at the call. Per-output settings go under `outputs:`:

```spit
source board: FILE(Table, ext: ".tsv")
default path: "{PRODUCT()}"
operation write: (board: FILE(Table, ext: ".tsv")) -> (report: FILE(Text, ext: ".txt"), summary: FILE(Text, ext: ".txt"))
    command:
        cp {board} {report}
        wc -l < {board} > {summary}
product written, written_summary: write(board)
    outputs:
        written_summary:
            path: "{DIR(written)}/{STEM(written)}_summary"
```

Declare operations at file level. Choose one implementation: a shell `command`, a numeric `calculate`, or a composite's `steps`. A directory-view operation has no implementation.

## Command templates

`command:` holds shell text on the same line or in an indented block. A block preserves line breaks and relative indentation. Shell quotes and comments belong to the shell. Commands run from the output root; use placeholders for input and output paths.

### Placeholders

| Placeholder | Supplies |
| --- | --- |
| `{input}`, `{output}`, `{report}` | An input, unnamed output or named output path |
| `{items}` | A collection's paths as separate arguments |
| `{site}` | The job's dimension value |
| `{VALUE(items, dim: day)}` | Members' dimension values, in the same order as their paths |
| `{JOIN(items)}` | One comma-separated argument of paths |
| `{JOIN(VALUE(items, dim: day), separator: ";")}` | One argument of joined dimension values |
| `{LIST(items)}` | A generated file containing one path per line |
| `{JOIN(REASON(roster))}`, `{JOIN(STATUS(roster))}`, `{JOIN(AT(roster))}` | For an [identity input](pipelines.md#identities), each member's reason, fate or where it was dropped |
| `{LIST(roster)}` | For an identity input, a generated CSV of every member's dimensions, status, reason and place |
| `{SCALAR(offset, min: 0, max: 10)}` | The number read from an input file at execution, with optional bounds |
| `{DIR(report)}`, `{STEM(report)}`, `{PREFIX(report)}` | Directory, stem, or path without its declared extension |
| `{HERE()}` | Directory of the file declaring the operation |
| `{CORES()}` | Cores granted to the job |
| `{ARTIFACT()}` | File being judged by a check or screen |

Placeholders contain a name or a built-in call. Built-ins have uppercase names, one optional positional subject, and named remaining arguments. A placeholder in single quotes stays literal shell text. Collection placeholders occupy whole arguments; use `JOIN` when one argument is needed. Give a port and a job dimension different names.

### Several commands in one job

Standard input and output use shell redirection, as in `wc -l < {input} > {output}`. A command block can contain several commands; every declared output must exist when the job finishes.

## Calculating numbers

`calculate:` reads numeric input files and writes its result. Use arithmetic, parentheses and `ROUND`, `MIN`, `MAX`, `ABS`, `SQRT`, `EXP` or `LOG`. `MIN` and `MAX` take a list; other built-ins take one subject, with optional named settings.

```spit
operation difference: (value: FILE(Mean, ext: ".txt"), baseline: FILE(Mean, ext: ".txt")) -> FILE(Gap, ext: ".txt")
    calculate: ROUND(value - baseline, digits: 2)
```

## Tools

Declare a tool and attach it to the operations that depend on it. The recipe supplies identities in a [tool environment](datasets.md#tool-environments). A changed identity invalidates affected jobs even when their command text is unchanged.

```spit
tool: python
operation report: (input: FILE(Table, ext: ".csv")) -> FILE(Text, ext: ".txt")
    uses: [python]
    anchored: true
    command: python3 {HERE()}/report.py {input} > {output}
```

`default uses: [python]` supplies inherited tools; `uses: [!python]` removes one.

### Tools that store their paths

A tool that embeds output paths in its results needs `anchored: true`, so moving an output cannot reuse path-dependent contents.

### Scripts and settings as inputs

Pass scripts and configuration files as declared inputs when their contents affect results. A `source` with `under: "pipeline"` locates a script beside the pipeline; an operation takes it through a `FILE` port. See [script sources](artifacts.md#scripts). `{HERE()}` locates a file but does not itself declare a data dependency.

## Resources

Set `cores` and `memory` as operation children, or as defaults:

```spit
operation rank: (items: MANY(FILE(Mean, ext: ".txt"))) -> FILE(Ranking, ext: ".txt")
    cores: 2
    memory: "64M"
    command: sort -g -r -o {output} {items}
```

Cores are a positive whole number; memory is a quoted quantity. The runner uses these requests to schedule jobs. `{CORES()}` can pass the granted count to a program. See [scheduling](runs.md#scheduling).

## Checks and verification

A check tests whether an artifact satisfies its contract. Failure fails the job. A screen judges whether an otherwise valid artifact should be admitted downstream. Human [reviews](datasets.md#human-review) supply verdicts instead of a command.

### Artifact checks

Declare a check with a `command:` child and attach it in an artifact descriptor, or as a product child:

```spit
check nonempty:
    command: test -s {ARTIFACT()}
check rows: (n)
    command: sh -c 'test "$(wc -l < "$1")" -eq "$2"' sh {ARTIFACT()} {n}
source reading: FILE(Readings, ext: ".csv", dims: [site, day], check: [rows(5)])
operation copy: (input: FILE(Readings, ext: ".csv", check: [nonempty])) -> FILE(Readings, ext: ".csv")
    command: cp {input} {output}
default path: "{PRODUCT()}/{site}/{day}"
product copied: copy(reading)
    check: [nonempty]
```

Source and input checks run before the job command; output checks run after its outputs exist. An operation's `verify:` is a shell precondition that also runs before its command.

### Default checks

`default check: [nonempty]` applies a check to generated outputs. Lists accumulate through nested scopes. Remove an inherited check with `check: [!nonempty]`, such as for an output that may legitimately be empty. Gate lists are lists even with one member.

### Artifact screens

```spit
screen positive:
    command: grep -Eq '^[1-9][0-9]*$' {ARTIFACT()}
operation count: (input: FILE(Text, ext: ".txt")) -> FILE(Count, ext: ".txt", screen: [positive])
    command: wc -l < {input} > {output}
```

The local runner evaluates screens after checks. Failed screens exclude candidates downstream; they do not mean the producing command failed. Use the local executor to obtain screen verdicts; Slurm supports human review and bypassing verdicts. See [runs](runs.md).

Next: [Pipelines](pipelines.md).
