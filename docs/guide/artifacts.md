# Artifacts

An artifact is a file or folder. A product names a family of artifacts; dimension values identify its members.

```spit
source reading: FILE(Readings(Raw), ext: ".csv", dims: [region, site, day])
    path: "{region}/{site}/{DATE(day)}"
source calibration: FILE(Offset, ext: ".txt", dims: [region, site])
    path: "{region}/{site}/calibration"
source title: FILE(Label, ext: ".txt")
    path: "title"
```

`reading[region=coast,site=dune,day=2025-01-05]` identifies one file, `calibration[region=coast,site=dune]` one site's offset, and `title` the single title shared by the dataset. Selection expressions use colons and quoted text, as in `reading[where: {site: "dune"}]`.

## Identity

Declare a source's dimensions with `dims: [...]`. A product made by an operation takes its dimensions from matching its inputs. Collecting with `vary` removes dimensions; broadcasting with `each` adds them. See [matching](pipelines.md#matching).

Dimension order determines entity spelling and collection order. Where sources do not establish a complete order, declare it explicitly:

```spit
dimensions: [region, site, day, alert]
source reading: FILE(ext: ".csv", dims: [region, site, day])
source threshold: FILE(ext: ".json", dims: [alert])
```

Values are case-sensitive text. Quote values such as `"01"` to preserve leading zeros.

## Types

`FILE(Readings(Raw), ext: ".csv")` describes both the representation and the data type. `Readings(Clean)` is a different type. A port expecting cleaned readings rejects raw readings before execution.

Standard mode permits omitted data types, as in `FILE(ext: ".csv")`. Use strict mode when every artifact must carry a type. Declare a type family and use a type variable to preserve its argument:

```spit
types: "strict"
type: Readings($Kind)
operation thin: (series: FILE(Readings($Kind), ext: ".csv")) -> FILE(Readings($Kind), ext: ".csv")
    command: awk 'NR == 1 || NR % 2 == 0' {series} > {output}
```

## Paths

A path template names a file without its declared extension. SPIT appends the extension, including a compound extension such as `".nii.gz"`. An explicit empty extension, `ext: ""`, names an extensionless file. Dots in a path template are ordinary text.

```spit
default entities: ENTITY_FORMAT(assignment: "=", separator: "_", labels: {site: "place"})
default path: "[{STAGE()}/]{PRODUCT()}[/{ENTITIES()}]"
default ext: ".txt"
```

For product `climate` in stage `summary`, with `region=coast` and `site=dune`, this gives `summary/climate/region=coast_place=dune.txt`. The identity still calls the dimension `site`.

### Placeholders

| In a path template | Meaning |
| --- | --- |
| `{site}` | That artifact's dimension value |
| `{PRODUCT()}` | Product name |
| `{STAGE()}` | Stage path; absent outside a stage |
| `{ENTITIES()}` | Dimension values in the declared entity format; absent without dimensions |
| `{DIR(other)}` | Another artifact's containing directory |
| `{STEM(other)}` | Its name without its declared extension |

### Entity spelling

`ENTITY_FORMAT` sets assignment and separator strings; optional `labels` changes dimension labels in paths. Assignment and separator strings must be nonempty and contain no path separator. Effective labels must be distinct. Values have no automatic escaping or renaming.

### Optional parts

A bracketed part such as `[{site}/]` appears only when every placeholder inside it has a value. Optional parts may contain directory separators, must contain a placeholder, and cannot nest. Put `{STAGE()}` and `{ENTITIES()}` inside optional parts when the rule also covers products without stages or dimensions.

### Which rule applies

A product's `path:` child takes precedence over `default path`. Defaults use the nearest enclosing stage. Explicit output extensions take precedence over `default ext`.

A source gets its own pipeline or recipe rule first, then the recipe's `inputs.default`, then the pipeline's default path. Give its explicit rule in one file only. Generated paths stay under the output root. Two generated artifacts resolving to the same path are an error.

### Reading dimensions from files

Source and recipe rules can constrain a value's shape:

| Placeholder | Matches |
| --- | --- |
| `{DIGITS(run)}` | Digits |
| `{YEAR(year)}` | A year from 1900 through 2099 |
| `{DATE(day)}` | A real date written `YYYY-MM-DD` |
| `{SET(cohort, "patient")}` | Assigns a fixed value without consuming path text |

Files failing a shape do not match. Separate two variable-length values with literal text. Fixed-length dates or years can touch another placeholder. Use `*` in recipe rules to skip text within a single path component. See [source paths](datasets.md#source-paths).

## File kinds

Every port explicitly states its representation. File sources and file inputs state their extensions. An input may accept a list, such as `ext: [".txt", ".csv"]`; a source or output names one extension. Output files may inherit `default ext`.

### Folders

`FOLDER(Bundle)` describes a directory, whose contents belong to that artifact. A command writes into `{output}`. To start from a copy of an input directory, use `seed` on the output:

```spit
operation catalogue: (bundle: FOLDER(Bundle)) -> FOLDER(Catalogue, seed: bundle)
    command: touch {output}/index.txt
```

### Directory views

A `VIEW` groups outputs already written inside one directory; it has no command. Consumers wait for the files it groups. The directory layout is part of the contract between those operations. Weather [v3](weather.md) has a complete `pack` example.

```spit
operation pack: (mean: FILE(Text, ext: ".txt"), card: FILE(Text, ext: ".txt")) -> VIEW(Pack)
operation read_pack: (pack: VIEW(Pack)) -> FILE(Text, ext: ".txt")
    command: cat {pack}/mean.txt {pack}/card.txt > {output}
```

### Source sidecars

A sidecar is an ordinary source whose path comes from another source. It can inherit that source's dimensions:

```spit
source location: FILE(Site, ext: ".json", dims: [region, site])
    path: "{region}/{site}/site"
source note: FILE(Text, ext: ".txt")
    path: "{DIR(location)}/{STEM(location)}"
```

This pairs `coast/dune/site.json` with `coast/dune/site.txt`. Source path references refer only to sources.

### Companion outputs

Generated sidecars use a product's `path:` child; [multiple outputs](operations.md#signatures) can each have their own path.

### Scripts

Scripts declared with `under: "pipeline"` are discovered beside the pipeline rather than under the dataset root. Pass them as inputs to track script changes:

```spit
source script: FILE(Script, ext: ".py", under: "pipeline")
    path: "report"
```

Next: [Operations](operations.md).
