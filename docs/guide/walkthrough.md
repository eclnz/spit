# A weather network

The retained weather reference starts with daily means and develops into a survey with recipes and human review. It uses the small dataset shipped in this repository, so the commands below run from a checkout after [installation](first-run.md#install).

## Plan the daily means

Run these commands from the repository root:

```sh
spit check examples/runnable/weather/v1_means/v1_means.spit
spit dag examples/runnable/weather/v1_means/v1_means.spitin -o /tmp/weather-v1.spitdag
spit-bash plan /tmp/weather-v1.spitdag
spit-bash run /tmp/weather-v1.spitdag -j 4
```

Version 1 reads twelve day files from four sites: dune and kelp on the coast, hazel and sedge in the valley. It makes twelve daily-mean jobs and four site-mean jobs. Results go under `examples/runnable/weather/output/v1/`.

## Read the pipeline

This is the essential structure of v1. The source has a dimension for each part of its identity; each call declares the product it makes:

```spit
source reading: FILE(ext: ".csv", dims: [region, site, day])
    path: "{region}/{site}/{day}"
default entities: ENTITY_FORMAT(assignment: "=", separator: "_")
default path: "{PRODUCT()}[/{ENTITIES()}]"
operation day_mean: (day: FILE(ext: ".csv")) -> FILE(Mean, ext: ".txt")
    command: awk -F, 'NR > 1 { s += $2; n += 1 } END { printf "%.2f\n", s / n }' {day} > {output}
operation site_mean: (means: MANY(FILE(Mean, ext: ".txt"))) -> FILE(Mean, ext: ".txt")
    command: awk '{ s += $1; n += 1 } END { printf "%.2f\n", s / n }' {means} > {output}
product day_means: day_mean(reading)
product climate: site_mean(day_means[vary: [day]])
    path: "climates/{region}/{site}"
```

`day_mean` runs once per day file. `vary: [day]` gathers a site's daily means into one collection, so `climate` keeps only `region` and `site`. Its explicit path gives outputs such as `climates/coast/dune.txt`.

The full v1 pipeline also declares `root: "../network"` and `output: "../output/v1"`. Those paths are relative to the pipeline's directory. Its recipe simply selects the pipeline.

## Add contracts

[Version 2](weather.md#the-versions) calibrates the readings, compares sites with their region and ranks the results. It adds:

- Types such as `Readings(Raw)` and `Readings(Clean)`, preventing a step from receiving the wrong series.
- Checks on input rows and output contents, plus a `verify` precondition.
- Multiple outputs and stages for cleaning, summary and ranking.
- A shared library, numeric calculations and resource requests.

The library's `average` is reused at different groupings. A regional mean has `[region]`; matching pairs it with every site from that region. See [matching and collections](pipelines.md#matching).

## Add scenarios and reports

Version 3 pairs each site with warm and cool scenarios using `shift[each: [scenario]]`. Its composite operation expands each scenario call into steps, and the saved DAG records where those jobs came from.

It also demonstrates sidecars, scripts declared as inputs, folders, seeded folders and a directory view. Read the complete reference when adapting these contracts; the [artifact](artifacts.md#file-kinds) and [operation](operations.md#command-templates) pages explain their syntax.

```sh
spit dag examples/runnable/weather/v3_scenarios/v3_scenarios.spitin -o /tmp/weather-v3.spitdag
spit-bash run /tmp/weather-v3.spitdag -j 4
```

Run it again to reuse current outputs. Editing a declared input script invalidates the jobs that read it.

## Bind an untidy survey

Version 4 moves source rules into its recipe. The survey has missing days, an empty site directory, a duplicate calibration and unwanted observations. The recipe uses:

- `contexts` to identify sites even when they have no readings.
- `exclude` with reasons to remove observations and groups.
- `prefer` to choose the current calibration.
- `require` to reject incomplete remaining groups.
- Review CSV assignments for cleaned series and alert counts.

```sh
spit dag examples/runnable/weather/v4_survey/v4_survey.spitin -o /tmp/weather-v4.spitdag
spit-bash plan /tmp/weather-v4.spitdag
spit-bash run /tmp/weather-v4.spitdag -j 4
```

Human verdicts and automated screens determine what downstream work is admitted. The supplied CSV contains standing site verdicts. See [datasets](datasets.md) to write the rules and [runs](runs.md) to inspect execution and reuse.

The [weather family](weather.md) links each complete reference. The [reference catalog](../examples.md) also contains analytics and MRtrix ACT pipelines.
