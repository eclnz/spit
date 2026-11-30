# Language specification

This specifies the OCaml compiler's source language: the contract the parser, the schema pass and every example follow. `language-plan.md` (D13 to D15) records why. Built-ins use uppercase names, data types start with a capital letter, and user operations, artifacts, tools, dimensions and gates use lowercase names, so a built-in never collides with a user's name. Built-ins and their parameters are documented below; user operations declare their own parameters. Each construct has one spelling: a form this replaces is removed, not kept beside it.

## Source structure

Every entry has the form `keyword [name]: [value]`. Indented entries are children. A declaration may have both a value and children. Four spaces is the canonical indentation. Tabs in structural indentation are errors. Blank lines and comments do not change nesting. `#` starts a comment outside a string, except inside shell bodies.

A value continues across physical lines only inside `()`, `[]` or `{}`. Closing delimiters must match. A multiline operation signature keeps `) ->` together. A child starts after the complete header, at a greater indentation. Nesting is limited to 128 levels; malformed input gives a located diagnostic rather than an exception. Later declarations remain available after a malformed declaration.

Names contain ASCII letters, digits and `_`, beginning with a letter or `_`. References can be qualified as `stats.average`. `$Kind` denotes a type variable. `!name` removes an inherited gate or tool and is valid only in those lists. `true` and `false` are Boolean literals. Literal text is double-quoted; strings use JSON escapes, including Unicode escapes and surrogate pairs. Numbers have JSON's decimal syntax; their token spelling is preserved when used as dimension values. Leading zeros in text require strings, as in `run: "01"`. Record keys and declaration names are names, not implicit literal values.

## Expressions

```text
expression = comparison
comparison = sum [ ("==" | "!=" | "<" | "<=" | ">" | ">=") sum ]
sum        = product { ("+" | "-") product }
product    = unary { ("*" | "/") unary }
unary      = ["+" | "-"] unary | primary
primary    = literal | reference | "$" name | "!" reference
           | reference "(" [arguments] ")"
           | "[" [expression {"," expression} [","]] "]"
           | "{" [name ":" expression {"," name ":" expression} [","]] "}"
           | "(" expression ")"
arguments  = argument {"," argument} [","]
argument   = expression | name ":" expression
```

A built-in takes at most one positional argument, its subject, and names every other argument; a user operation's arguments are positional in its signature's order. Binding a parameter twice, even once positionally and once by name, is an error. Unknown arguments, duplicate record keys and repeated singleton children are errors. Arguments retain source order and locations until schema binding. Comparisons do not chain. Arithmetic is left-associative; unary signs bind most tightly. Validation requires numeric results for `calculate` and conditions for `when`. Numeric built-ins are `ROUND(value, digits: n)`, `MIN([a, b, ...])`, `MAX([a, b, ...])`, `ABS(value)`, `SQRT(value)`, `EXP(value)` and `LOG(value)`, each with one positional subject.

The syntax reader builds names, literals, calls, lists, records, unary expressions and binary expressions without consulting declarations. Schema validation checks argument roles. Reference resolution and artifact matching occur later. Unknown references never become text.

## Artifact descriptions

- `FILE(type, ext: ".csv", dims: [...], under: "pipeline", check: [...], screen: [...], review: [...], flag: [...])` describes a file. The data type may be omitted in standard mode, as `FILE(ext: ".csv")`. Extensions are strings including their leading dot, including compound extensions such as `".nii.gz"`. The empty string explicitly describes an extensionless file.
- `FOLDER(type, dims: [...], seed: input, check: [...], screen: [...], review: [...], flag: [...])` describes a directory. `seed` is permitted only on outputs and copies the named input directory before execution. A source cannot use it.
- `VIEW(type)` describes an output directory assembled from other outputs. It can also describe a directory-view input requirement, but cannot declare a source.
- `MANY(description, min: number)` describes an input collection. `min` is an optional positive integer. Collections do not nest.
- `IDENTITIES` describes an input of a product's identities, with no files. A call passes `IDENTITIES(selection, status: kept | dropped)`, matched as a `MANY` input, and only an `IDENTITIES` port takes one. Commands read it with `JOIN(VALUE(port, dim: d))`, `JOIN(REASON(port))`, `JOIN(STATUS(port))`, `JOIN(AT(port))` and `LIST(port)`; it is never read as paths, and it is not paired with other collections.

Every artifact port explicitly declares `FILE`, `FOLDER` or `VIEW`. Input collections wrap that description with `MANY`. Sources and file input ports state their extension explicitly. A file input may accept several extensions as a list, `FILE(Mean, ext: [".txt", ".csv"])`, so a shared operation can read each; there is no extension that accepts anything. A source and an output each name one file, so their `ext` is one string. Outputs may omit it and inherit the call site's `default ext`; an explicit extension wins. An input's representation must match what it reads, its extension must be the one it names or one of its list, and its data type must match.

User type applications use calls: `Readings(Raw)` and `Readings($Kind)`. A type declaration is `type: Readings($Kind)`; an unparameterized declaration is `type: Mean`.

## Declarations

```text
source reading: FILE(Readings, ext: ".csv", dims: [region, site, day])
    path: "{region}/{site}/{day}"

operation average: (
    items: MANY(FILE(Mean, ext: ".txt"), min: 2),
) -> FILE(Mean)
    command: awk '{ s += $1; n += 1 } END { print s / n }' {items} > {output}

product climate: average(day_means[vary: [day]])
    path: "climates/{region}/{site}"
```

- File entries: `types: "standard"` or `"strict"`, `type:`, `use [alias]: "file.spit"`, `root: "path"`, `output: "path"`, `dimensions: [...]`, `tool: name`, gate and operation declarations, sources, products, stages and defaults.
- `use stats: "../shared/stats.spit"` imports a library under the alias, the file's name without its extension when none is given. A `names: [...]` child imports only those definitions. Imported definitions are referenced through the alias, `stats.average` and `stats.nonempty`; a library's operations, types, gates and sources come in, its products and defaults do not. An imported operation keeps its own extensions, tools, resources and `HERE()`.
- Operations are declared at file level. Their value is a signature, `(port: description, ...) -> description`, or named outputs `(port: description, ...) -> (name: description, ...)`. Each operation has exactly one implementation child: `command`, `calculate` or `steps`; a `VIEW` operation has none. Other children are `verify`, `cores`, `memory`, `uses` and `anchored`. `verify` is shell text; `cores` is a positive whole number; `memory` is a string such as `"64M"`; `anchored` takes a Boolean.
- `steps:` contains product declarations for a composite operation. Every composite output is named. Nested operation calls are prohibited; each operation step declares its own products.
- `product a, b: split(input)` binds outputs in signature order. Children are `path`, `type`, `dims`, `check`, `screen`, `review`, `flag`, and `outputs`. A setting directly under the step applies to every output. An `outputs:` block names the bound products, each with the same artifact-setting children except `outputs`, and an output's own setting takes precedence over the step's. A name under `outputs:` that the step does not bind, or a child that is not a setting, is an error.

  ```text
  product written, written_summary: write(board)
      review: true
      outputs:
          written_summary:
              path: "{DIR(written)}/{STEM(written)}_summary"
  ```

- `review: true` on a product requires a human verdict for each artifact it makes; `review: [plots, overview]` supplies evidence products instead. Evidence dimensions are a subset of the candidate's, each candidate needs matching evidence, and review dependencies must be acyclic. A composite body binds its evidence names within that call. A recipe names the reviewed product when assigning its CSV file.
- A source's only child is `path`. Its gates are in its descriptor, as a port's and an output's are: gates go in a descriptor wherever there is one, and a product, whose value is a call, takes them as children.
- `stage name:` contains products, nested stages and defaults. Sources and operations are declared at file level. Repeating a stage at the same level continues it. Stages group work; dependencies determine execution order.
- `check name: (parameter, ...)` and `screen name: (parameter, ...)` have a `command:` child. An unparameterized gate omits the value. `review: name` declares a review with no command or parameters, and `flag: name` a flag, whose sheet lists only what fails: an artifact no row names passes. Gate attachments are lists of names or parameterized gate calls.
- Declaration blocks such as `source:` and `product:` may contain entries with the keyword omitted: their child keys are declaration names. An `operation:` block contains operation declarations at file level. A `default:` block contains default settings.

## Selection

A selection narrows a source or product: `name[key: value, ...]`. A call makes a product or applies a type, so `clean(...)` and `reading[...]` read differently. Keys:

- `vary: [dimension, ...]` gathers over dimensions and removes them from the output's dimensions.
- `each: [dimension, ...]` broadcasts over dimensions.
- `same: [dimension, ...]` matches on only those dimensions.
- `where: {dimension: "value", ...}` filters by dimension values. Numbers may be supplied as numeric values; text is quoted.
- `first: dimension` and `last: dimension` select an endpoint.

```text
product cleaned: clean(reading[vary: [day]], calibration)
product calibrated: apply(signal, calibration[where: {revision: 2}, same: [site]])
```

The keys of one selection describe one selection, not a sequence: filtering precedes collection and matching whatever their order. A repeated key or conflicting matching modes are errors. A composite's caller and body may each select from one input; their keys combine, and a key both give is an error.

## Defaults and paths

```text
default entities: ENTITY_FORMAT(assignment: "=", separator: "_", labels: {site: "place"})
default path: "[{STAGE()}/]{PRODUCT()}[/{ENTITIES()}]"
default ext: ".txt"
default check: [stats.nonempty]
default uses: [awk]
```

- Scalar defaults use the nearest scope. Check, screen, review, flag and tool lists accumulate from outer scopes inward; `!name` removes an inherited member. Lists are required even for one item. Each scope sets a default once.
- Input requirements, explicit output extensions and tool dependencies belong to the operation definition. Imported operations retain them. Importing a library does not import its defaults into the caller's scope.
- Generated products take paths, entity formatting, omitted output extensions and default output gates from their call site. Explicit settings take precedence. Operation defaults are `cores`, `memory`, `uses` and `anchored`; an implementation (`command`, `calculate` or `steps`) and `verify` belong to their operation and have no default; artifact defaults include `path`, `ext`, `check`, `screen`, `review` and `flag`; entity defaults use `entities`.
- `ENTITY_FORMAT(assignment: string, separator: string, labels: record)` describes entity spelling without a template. `labels` is optional. Dimensions retain their declared order. Assignment and separator strings are nonempty and contain no path separators. Replacement labels are strings; duplicate effective labels are errors.
- A path rule, default or specific, is a quoted template (see [Templates](#templates)): dimensions, another artifact's `{DIR(location)}` and `{STEM(location)}`, the contexts `{STAGE()}`, `{PRODUCT()}` and `{ENTITIES()}`, and `[...]` optional groups, kept only where every placeholder in them has a value. An optional group holds at least one placeholder and may contain `/`, adding or dropping a level; optional groups do not nest, so each has one meaning, and a nested group is an error. `{STAGE()}` has no value outside a stage and `{ENTITIES()}` none without dimensions, so a rule that covers such a product puts them in an optional group: `{STAGE()}` outside one, for a product made outside every stage, is an error that says to write `[{STAGE()}/]`. The declared extension is appended; dots in the path text are ordinary text. This holds for every path rule, in a pipeline or in a recipe's `inputs:`; a `prefer` glob matches whole file names, extensions included.
- Paths derived from sources refer only to sources. A source without declared dimensions can inherit them from its referenced source. A group of sidecars gives each its own rule: `path: "{DIR(raw_dwi)}/{STEM(raw_dwi)}"`, completed by its declared extension. Generated outputs remain under the output root. Entity spelling has no automatic escaping or renaming. Distinct generated artifacts resolving to the same path cause a planning error identifying both artifacts and the path.

## Templates

A path rule and a shell body hold `{...}` placeholders. Inside the braces is a bare name or a built-in call, nothing else:

- A bare name is a value's text form: a port gives its artifact's path, a dimension gives the job's value. A port and a dimension of an operation cannot share a name; the operation reports it and says to rename the port.
- Anything else read from an artifact is a call with the artifact as its subject.

| Placeholder | Gives |
| --- | --- |
| `{series}`, `{output}`, `{train}` | the path of an input, of the unnamed output, of the output named `train` |
| `{days}` | a `MANY` port: each artifact's path, one argument each, in collection order |
| `{alert}` | the job's `alert` value |
| `{VALUE(days, dim: day)}` | each artifact's `day`, one argument each; on a single input, that artifact's value |
| `{DIR(report)}`, `{STEM(report)}`, `{PREFIX(seg)}` | an output's folder, `.` at the root; its name without its declared extension, a folder's whole name; its path without its naming suffix and extension |
| `{SCALAR(offset, min: 0, max: 10)}` | the number the input's file holds, read when the job runs, within the optional bounds |
| `{JOIN(days)}`, `{JOIN(VALUE(days, dim: day), separator: ";")}` | one argument: the paths, or the values, joined by `separator`, `","` by default |
| `{LIST(days)}` | the path of a file listing a `MANY` port's paths, one to a line |
| `{CORES()}` | the cores the job was given |
| `{HERE()}` | the folder of the file that declares the operation, relative to the pipeline's folder |
| `{ARTIFACT()}` | in a check's or screen's command, the path of the artifact it judges |

In a path rule, `{DIR(x)}` and `{STEM(x)}` name another artifact with the same dimensions (D13), and `{STAGE()}`, `{PRODUCT()}` and `{ENTITIES()}` are the product's stage path, name and entity spelling. A `MANY` placeholder fills whole arguments and never sits inside a larger word; `JOIN` gives one argument. A placeholder in single quotes is shell text.

A source's or recipe's path rule may narrow what it reads:

- `{DIGITS(n)}` reads digits, `{YEAR(y)}` a year from 1900 to 2099, and `{DATE(day)}` a real `YYYY-MM-DD` date. A file whose value fails its shape is not matched. A dimension has one shape in a rule, a value of fixed length (`YEAR`, `DATE`) may touch another placeholder, and two values of open length need text between them. Shapes narrow source and recipe rules only.
- `{SET(cohort, "patient")}` assigns a value the path does not hold, for a rule that reads one group of files.
- `*` in a recipe's rule or `prefer` glob matches any text within one name.

## Shell bodies

`command:` and `verify:` consume the rest of their line or an indented block as opaque shell text. Block indentation delimits the body. Removing its common enclosing indentation gives the shell payload; relative indentation and line breaks are preserved. Comments, quotes and brackets in it belong to the shell and cannot continue a SPIT value. Its `{...}` placeholders are [templates](#templates); everything else is the shell's.

The syntax reader does not validate shell syntax. Command expansion and the executor may impose additional requirements; those are compiler diagnostics, not expression-parse errors.

## Recipes and tool environments

Recipes use the same entries, expressions and source locations:

```text
pipeline: "v4_survey.spit"
root: "../survey"
tools: "network.spitenv"
inputs:
    reading: "{region}/{site}/{DATE(day)}"
exclude: reading[where: {region: "valley", site: "sedge", day: "2025-01-17"}]
    reason: "the sensor lay in grass cuttings"
exclude: GROUP({region: "highland"})
exclude: GROUPS([region, site], when: COUNT(reading) < 2)
exclude: GROUPS([region, site], when: COUNT(reading[where: {day: "2025-01-21"}]) > 0)
require: GROUPS([region, site], when: COUNT(reading) >= 2)
prefer: "*/*/calibration.txt"
    reason: "dune was recalibrated in 2025"
review cleaned: "../survey/qc/looked_at.csv"
```

Recipe fields are `pipeline`, `root`, `output`, `tools`, `inputs`, repeated `exclude`, `require`, `prefer`, named `review`, and named `flag`, which names a flag's sheet as `flag motion: "qc/motion.csv"`. Input keys are source names, `contexts` or `default`. Reasons are quoted `reason:` children, never comments. `GROUP(record)` selects a group; `GROUPS(dimensions, when: condition)` selects groups satisfying a condition. `COUNT(artifact)` counts a group's artifacts, `COUNT(artifact[where: {dimension: "value", ...}])` those with all the given values, and `COUNT(CONTEXTS([dimension, ...]))` the group's contexts; a condition compares a count with a number, so whether a group has an artifact is `COUNT(...) > 0` and whether it lacks one is `COUNT(...) == 0`. `contexts:` under `inputs:` is a folder rule whose matches are groups even when they hold no files; `default:` is the rule for a source with no rule of its own, ahead of the pipeline's default path. A review the pipeline declares and the recipe gives no file has a `null` file in the plan. A recipe's rules spell `{ENTITIES()}` with the pipeline's `default entities`; a recipe sets no entity spelling of its own. `spit inputs` prints what discovery found and removed, and with `--unmatched` the files no rule reads; nothing reads its output back. Sources are always files or folders on disk: there are no hand-written records (#418). An `exclude` of a selection removes the artifacts it names, and one that names none is an error. A `prefer` value is a glob string, `*` matching within one name, that keeps the one path of an identity it matches; it is not expanded during parsing.

Tool environments contain `tools:` with user-named entries, each `IDENTITY("stable identity")` or `PROBE(["program", "argument", ...])`. Probe arguments are strings and are executed without a shell. Duplicate tool names are errors.

## Canonical layout

The formatter has one style: four spaces and a 100-character target width. Calls, lists, records and signature groups stay on one line when they fit; otherwise they use one item per line, trailing commas and a closing delimiter on its own line. Signature `) ->` remains together. Nested groups follow the same rule. Indivisible tokens may exceed the target width. Declaration and argument order are preserved. A formatter may change a shell block's enclosing indentation but preserves its extracted payload exactly. Formatting is idempotent and does not change meaning.
