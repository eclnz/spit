# Pipelines

A pipeline declares available sources and reusable operations, then calls those operations to make products.

```spit
source reading: FILE(Mean, ext: ".txt", dims: [region, site, day])
    path: "{region}/{site}/{day}"
default path: "{PRODUCT()}[/{ENTITIES()}]"
default entities: ENTITY_FORMAT(assignment: "=", separator: "_")
operation average: (items: MANY(FILE(Mean, ext: ".txt"))) -> FILE(Mean, ext: ".txt")
    command: awk '{ s += $1; n += 1 } END { print s / n }' {items} > {output}
product climate: average(reading[vary: [day]])
product regional: average(climate[vary: [site]])
```

There is one `climate` per region and site, and one `regional` per region. This page explains how calls choose and group inputs.

## Syntax

Entries use `keyword name: value`, with four-space indentation for children. Literal text is double-quoted; names refer to declarations. Comments begin with `#` outside strings and shell bodies. Values can continue across lines inside parentheses, brackets or braces. Lists, calls and records allow trailing commas.

User names start with an ASCII letter or `_`, followed by letters, digits or `_`. Built-ins use uppercase names. Types start with a capital letter; type variables start with `$`. Use `library.operation` for an imported name.

## Steps

`product result: operation(input)` declares a call. Arguments follow the operation's signature order. A multi-output call binds names in output order, as `product mean, spread: summarise(reading)`.

Product children can set `path`, `type`, `dims`, `check`, `screen` and `review`. A setting directly under a multi-output call applies to all outputs; an output's own child under `outputs:` takes precedence. See [signatures](operations.md#signatures).

## Matching

Inputs match by their shared dimensions. If one input has `[region, site]` and another `[region]`, each site uses its own region's artifact. An input with no dimensions is shared by every job.

Selections describe how a call uses a product:

| Selection | Effect |
| --- | --- |
| `items[where: {site: "dune"}]` | Keep artifacts with those values |
| `items[same: [region]]` | Match using only those dimensions |
| `items[first: day]` | Select the first day's artifact |
| `items[last: day]` | Select the last day's artifact |
| `items[vary: [day]]` | Gather a collection over days |
| `items[each: [scenario]]` | Broadcast over scenarios |

Text values in a selection are quoted. Filtering precedes collection and matching, regardless of key order. One selection is a set of instructions, not a sequence of transformations. `same` must still identify an unambiguous match. First and last use dimension-value order.

## Collections

A `MANY` input takes a collection. `vary: [day]` gathers all matching days, removes `day` from the output dimensions, and keeps the other dimensions. Varying `[region, site, day]` makes one collection for the entire dataset.

Members have deterministic dimension-value order. `{items}` expands to their paths; `{VALUE(items, dim: day)}` expands to matching day values in the same order. `min: 2` on `MANY` rejects a smaller collection.

When two collection ports vary the same dimensions, their member identities must pair. Reversing the order of the same varied dimensions does not change those pairs. A missing ordinary member is an error; screens and reviews can defer admission to the runner. See [human review](datasets.md#human-review).

## Identities

An `IDENTITIES` input takes a product's identities, with no files: each member is one of the product's dimension values, with its fate. A report can say which subjects made it through and which did not, and why, without reading the dataset itself:

<!-- spit-doc: pipeline
--- data
s1/a.txt
s1/b.txt
s2/a.txt
-->

```spit
root: "data"
flag: motion
source scan: FILE(Text, ext: ".txt", dims: [sub, ses], flag: [motion])
    path: "{sub}/{ses}"
operation pool: (sessions: MANY(FILE(Text, ext: ".txt"))) -> FILE(Text, ext: ".txt")
    command: cat {sessions} > {output}
operation report: (subjects: MANY(FILE(Text, ext: ".txt")), roster: IDENTITIES) -> FILE(Text, ext: ".csv")
    command: cp {LIST(roster)} {output}
product subject: pool(scan[vary: [ses]])
    path: "out/{sub}"
product summary: report(subject[vary: [sub]], IDENTITIES(subject[vary: [sub]]))
    path: "summary"
```

`IDENTITIES(subject[vary: [sub]])` passes every identity of `subject` that the selection matches, as a `MANY` input would. `status: kept` passes only the members that made it through, and `status: dropped` only those that did not. A member is dropped when a [flag](datasets.md#flags), a review or a screen rejects it, when something it needs was dropped, when its collection falls below its `min`, or when a recipe's [counting rule](datasets.md#exclusions) removes its group. A plain recipe `exclude:` removes data that was never part of the analysis, and its identities do not appear.

A command reads an identity port only as text:

- `{JOIN(VALUE(roster, dim: sub))}` joins each member's `sub`;
- `{JOIN(STATUS(roster))}` joins `kept` or `dropped` for each;
- `{JOIN(REASON(roster), separator: ";")}` joins why each was dropped, empty for one that was kept;
- `{JOIN(AT(roster))}` joins the product where each was dropped, or `recipe`;
- `{LIST(roster)}` is a CSV with a column for each dimension, then `status`, `reason` and `at`.

The job runs after the jobs that make the product's members, as it would for a file input, but reads none of their files. A member waiting for review holds it. A changed fate, such as a new flag, changes what the command receives, so the job runs again.

## Broadcasting

A dimension appearing only on a secondary input is introduced explicitly with `each`. Here every site's mean is paired with every scenario:

```spit
dimensions: [region, site, scenario]
source mean: FILE(Mean, ext: ".txt", dims: [region, site])
source shift: FILE(Offset, ext: ".txt", dims: [scenario])
default entities: ENTITY_FORMAT(assignment: "=", separator: "_")
default path: "{PRODUCT()}/{ENTITIES()}"
operation add: (mean: FILE(Mean, ext: ".txt"), shift: FILE(Offset, ext: ".txt")) -> FILE(Mean, ext: ".txt")
    calculate: mean + shift
product outcome: add(mean, shift[each: [scenario]])
```

Four sites and two scenarios make eight jobs. `outcome` has `[region, site, scenario]`.

## Composite operations

A composite declares named outputs and implements them with `steps:`. Its internal products call other operations; the named output is one of those products.

```spit
operation copy: (input: FILE(Text, ext: ".txt")) -> FILE(Text, ext: ".txt")
    command: cp {input} {output}
operation twice: (input: FILE(Text, ext: ".txt")) -> (result: FILE(Text, ext: ".txt"))
    steps:
        product intermediate: copy(input)
        product result: copy(intermediate)
source original: FILE(Text, ext: ".txt")
default path: "{PRODUCT()}"
product final: twice(original)
```

Each call gets its own internal products and jobs. The saved DAG records composite calls and the source location of each job. Declare an intermediate product instead of nesting an operation call inside another call's arguments.

## Stages

A stage groups products and defaults. It may contain nested stages; repeating a stage at the same level continues it. Sources and operations remain at file level. Dependencies determine execution order, not stage order.

```spit
source input: FILE(Text, ext: ".txt")
operation copy: (input: FILE(Text, ext: ".txt")) -> FILE(Text, ext: ".txt")
    command: cp {input} {output}
default path: "[{STAGE()}/]{PRODUCT()}"
stage prepare:
    product cleaned: copy(input)
stage report:
    product report: copy(cleaned)
```

The runner can select work by stage. See [selection](runs.md#selection).

## Defaults

Write `default ext: ".txt"`, or group settings under `default:`. Scalar settings use the nearest scope. Check, screen, review and tool lists accumulate inward; `!name` removes an inherited member. Set a default once per scope.

Artifact defaults include `path`, `ext`, `check`, `screen` and `review`. `entities` sets entity spelling. Operation defaults include `cores`, `memory`, `uses` and `anchored`. Implementations and `verify` belong to their operation.

A generated product gets its path, entity format, omitted output extension and default output gates from its call site. The operation retains explicit extensions, input requirements and tool/resource settings from its definition.

## Imports

Import a library under an alias and optionally choose its names:

<!-- spit-doc: files -->

```spit
# stats.spit
operation copy: (input: FILE(Text, ext: ".txt")) -> FILE(Text, ext: ".txt")
    command: cp {input} {output}
# main.spit
use stats: "stats.spit"
    names: [copy]
source input: FILE(Text, ext: ".txt")
default path: "{PRODUCT()}"
product copied: stats.copy(input)
```

`use: "stats.spit"` imports names without an explicit alias. An aliased import uses `stats.copy`; the `names` child limits what it imports. Libraries supply operations, types, gates and sources. Their products and defaults do not become the caller's declarations. Imported operations keep their own definition settings and `{HERE()}` directory.

Declarations may also be grouped under `source:`, `product:` or `operation:`, omitting the repeated keyword from their child keys. This changes layout, not meaning.

Next: [Datasets](datasets.md).
