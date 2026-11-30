# Datasets

A recipe binds a pipeline to a dataset. Save it as a `.spitin` file beside the pipeline or elsewhere, with paths relative to the file that declares them.

<!-- spit-doc: recipe
--- weather.spit
source reading: FILE(Readings, ext: ".csv", dims: [region, site, day])
source calibration: FILE(Offset, ext: ".txt", dims: [region, site])
-->

```spit
pipeline: "weather.spit"
root: "data/raw"
output: "data/results"
inputs:
    reading: "{region}/{site}/{DATE(day)}"
    calibration: "{region}/{site}/calibration"
require: GROUPS([region, site], when: COUNT(calibration) == 1)
```

The `reading` rule finds files such as `data/raw/coast/dune/2025-01-05.csv`. The descriptor supplies `.csv`; do not repeat it in the rule. Generated files go under `data/results`.

## Recipes

`pipeline` names the pipeline. `root` names the source dataset, and optional `output` names a separate output directory. A pipeline may declare its own root, output and source paths and be resolved directly. Declare root and output once each, in the pipeline or recipe. Imported libraries do not supply dataset roots.

A recipe owns dataset-specific `inputs`, `exclude`, `require`, `prefer`, `tools` and review-file assignments. Products and operations belong to the pipeline. Run `spit dag dataset.spitin -o dataset.spitdag` to discover data and save its jobs.

### Source paths

A source's explicit rule belongs in its pipeline `path:` child or its recipe `inputs` entry. Defining it in both is an error. If neither supplies one, discovery tries the recipe's `inputs.default`, then the pipeline's `default path`.

Use `contexts` for directories that identify groups even when those directories contain no source files. For example, a survey can include a site that has not reported yet:

<!-- spit-doc: recipe
--- weather.spit
source reading: FILE(Readings, ext: ".csv", dims: [region, site, day])
source alert: FILE(Alert, ext: ".csv", dims: [alert])
dimensions: [region, site, day, alert]
-->

```spit
pipeline: "weather.spit"
root: "survey"
inputs:
    reading: "{region}/{site}/{DATE(day)}"
    contexts: "{region}/{site}"
    default: "alerts/{alert}"
```

Shapes, fixed values and wildcard text in source rules are covered under [paths](artifacts.md#reading-dimensions-from-files). Source data comes from files and folders on disk; a report of discovered inputs is not a hand-written dataset format.

### Output root

Without `output`, generated paths use the dataset root. A separate output directory keeps source data apart from results. The runner creates it, runs commands there and resolves source paths relative to it. Generated paths stay under this root.

For a pipeline resolved directly, `--root DIR` supplies an undeclared dataset root and `--output-root DIR` supplies an undeclared output root. A recipe takes these settings from its files instead.

## Discovery

Discovery combines path matches into artifact identities. A path that does not match a source rule is unused. Multiple paths for the same identity need an explicit preference; arbitrary filesystem order does not choose a winner.

The [survey reference](weather.md) demonstrates shaped dates, empty contexts, ambiguous calibrations and selection rules together. The current compiler CLI saves the discovered and removed records in the DAG; it has no `spit inputs` report command. Use the saved DAG to inspect paths and removals, as shown in [The DAG](plans.md).

## Exclusions

Exclude an artifact selection, a group, or groups satisfying a count condition. Give the reason as a quoted child, rather than a comment:

<!-- spit-doc: recipe
--- weather.spit
source reading: FILE(Readings, ext: ".csv", dims: [region, site, day])
-->

```spit
pipeline: "weather.spit"
root: "survey"
inputs:
    reading: "{region}/{site}/{DATE(day)}"
exclude: reading[where: {region: "valley", site: "sedge", day: "2025-01-17"}]
    reason: "the sensor lay in grass cuttings"
exclude: GROUP({region: "highland"})
    reason: "one day is too few to compare"
exclude: GROUPS([region, site], when: COUNT(reading) < 2)
```

`reading[where: {...}]` removes every `reading` with the values it names. Name fewer dimensions to match more: `reading[where: {day: "2025-01-17"}]` removes that day at every site, and each artifact it removes is recorded in the DAG. `GROUP` removes a group by its values. `GROUPS` evaluates its condition for groups with the listed dimensions. `COUNT(reading)` counts a group's artifacts; add `where` to count only matching values. A selected-artifact exclusion that matches nothing is an error, so a misspelled dimension or value is caught.

### Two paths, one identity

A `prefer` glob chooses among duplicate paths, including their extensions. It does not change artifact identities. `*` matches within one path component:

<!-- spit-doc: recipe
--- weather.spit
source calibration: FILE(Offset, ext: ".txt", dims: [region, site])
-->

```spit
pipeline: "weather.spit"
root: "survey"
inputs:
    calibration: "{region}/{site}/calibration*"
prefer: "*/*/calibration.txt"
    reason: "use the current calibration"
```

## Coverage requirements

`require` stops `spit dag` when a remaining group fails its condition. Use it to distinguish incomplete input data from intentional exclusions:

<!-- spit-doc: recipe
--- weather.spit
source reading: FILE(Readings, ext: ".csv", dims: [region, site, day])
source calibration: FILE(Offset, ext: ".txt", dims: [region, site])
-->

```spit
pipeline: "weather.spit"
root: "survey"
inputs:
    reading: "{region}/{site}/{DATE(day)}"
    calibration: "{region}/{site}/calibration"
    contexts: "{region}/{site}"
require: GROUPS([region, site], when: COUNT(calibration) == 1)
require: GROUPS([region, site], when: COUNT(reading[where: {day: "2025-01-05"}]) > 0)
require: GROUPS([region], when: COUNT(CONTEXTS([region, site])) >= 2)
```

On the shipped survey, these requirements reject the empty `valley/reed` site; the regional requirement also rejects a region with fewer than two site contexts. Use exclusions for groups deliberately outside the study.

Conditions compare a count with a number using `==`, `!=`, `<`, `<=`, `>` or `>=`. Test presence with `> 0` and absence with `== 0`. Directory contexts let requirements detect groups with no files.

## Human review

Attach `review: true` to a product to require a verdict for each artifact it makes. Give evidence products as a list when the reviewer should inspect a derived result:

```spit
source raw: FILE(Text, ext: ".txt", dims: [site])
    path: "{site}"
default path: "{PRODUCT()}/{site}"
operation copy: (input: FILE(Text, ext: ".txt")) -> FILE(Text, ext: ".txt")
    command: cp {input} {output}
product cleaned: copy(raw)
    review: [preview]
product preview: copy(cleaned)
product accepted: copy(cleaned)
```

The runner makes `cleaned` and its inspection evidence `preview` before asking for a verdict. The ordinary consumer `accepted` waits. Each candidate needs matching evidence whose dimensions are a subset of its own. Evidence dependencies cannot form a cycle. Evidence names inside a composite refer to that call's products.

Assign the reviewed product a CSV in its recipe:

<!-- spit-doc: recipe
--- study.spit
source raw: FILE(Text, ext: ".txt", dims: [site])
    path: "{site}"
default path: "{PRODUCT()}/{site}"
operation copy: (input: FILE(Text, ext: ".txt")) -> FILE(Text, ext: ".txt")
    command: cp {input} {output}
product cleaned: copy(raw)
    review: true
-->

```spit
pipeline: "study.spit"
root: "data"
output: "results"
review cleaned: "qc/cleaned.csv"
```

Run the saved plan, edit the sheet named in the runner's summary, and run the same plan again. `plan` does not create or edit sheets. A run creates a missing configured sheet when artifacts are ready to inspect.

### Verdict files

Generated sheets name each case in `@artifact` and the files to inspect in `@evidence`; the runner fills both. Enter `pass` or `fail` in `verdict`; an empty cell stays pending. Use `reason` for a note. A verdict covers the files as the reviewer saw them: the runner records their contents in its own folder, so a verdict holds while they are unchanged, and outputs moved with `spit-bash move` keep their verdicts, with `@evidence` rewritten to their new paths. When candidate or evidence contents change, the runner appends a blank row for the artifact. Keep earlier rows and enter the verdict on the last row for that artifact. If the runner's folder is lost, or a row the runner added is deleted, the runner adds a row and asks once more. A new sheet has plain line endings; rows added to an existing sheet keep its line endings. `spit-bash plan` warns when a run will make again an output that has a verdict.

A hand-written dimension-based sheet gives standing verdicts across revisions:

```csv
region,site,verdict,reason
coast,dune,pass,
coast,alder,fail,spray on the sensor
```

Use dimensions that identify the reviewed candidates. Rejected members are removed from downstream collections; pending members hold work for review. The runner reevaluates aggregates when their admitted members change. Missing verdicts and rejections are reported separately from failed commands.

Named review gates can also be declared with `review: inspected`, attached through descriptor or default lists such as `review: [inspected]`, and assigned with `review inspected: "qc/inspected.csv"`. Product reviews avoid a separate gate name when the product itself is what the person judges.

## Flags

A flag drops data that failed quality control, found while the analysis goes on: a subject who moved during a scan, a sensor that stuck. Unlike a review, it needs no verdict for everything. Its sheet lists only what fails, and everything it does not list goes through, so new data is never held for one. Declare a flag and attach it where `review:` can go, such as to a source:

```spit
flag: motion
source scan: FILE(Image, ext: ".nii.gz", dims: [sub, ses], flag: [motion])
    path: "{sub}/{ses}/scan"
```

The recipe names its sheet:

<!-- spit-doc: recipe
--- study.spit
flag: motion
source scan: FILE(Image, ext: ".nii.gz", dims: [sub, ses], flag: [motion])
    path: "{sub}/{ses}/scan"
-->

```spit
pipeline: "study.spit"
root: "data"
flag motion: "qc/motion.csv"
```

The sheet has a column for each dimension it names and a `reason`, and no `verdict`: each row drops what it names. An empty cell covers every value of its dimension, so the second row drops both of subject 11's sessions:

```csv
sub,ses,reason
06,b,moved during the scan
11,,withdrew
```

A dropped artifact is left out as a rejected one is: work that needs it is not required, and collections leave it out. The run's summary lists each with its line and reason. A missing sheet drops nothing, and the runner never writes to one, so a script that finds problems can write the sheet too. Editing the sheet changes what is dropped on the next run, and work that read the changed data runs again.

Use a flag for data that is part of the dataset but failed, and a recipe's [`exclude:`](#exclusions) for data that was never meant to be part of it.

## Tool environments

A recipe's `tools: "tools.spitenv"` names identities for the pipeline's declared tools. An environment file contains:

<!-- spit-doc: environment -->

```spit
tools:
    awk: IDENTITY("system awk")
    python: PROBE(["python3", "--version"])
```

Use a stable identity you control, or record a program's probe output. Probe arguments are strings executed without a shell. Supply an identity for each tool the pipeline needs. [Tool dependencies](operations.md#tools) determine which jobs a changed identity affects.

Next: [The DAG](plans.md).
