# The weather family

The weather family is four versions of one small analysis of a weather network: sites in regions, with a temperature file for each day. Each version adds to the one before, and together they provide concrete references for the guide. They are in [`examples/runnable/weather/`](https://github.com/eclnz/spit/tree/dev/examples/runnable/weather), they need only `awk`, `sort`, `grep` and Python, and each one runs with `spit-bash`. Each version has a folder of its own, and `shared/` holds the library, script and tools file that more than one uses.

## The versions

- [v1_means.spit](https://github.com/eclnz/spit/blob/dev/examples/runnable/weather/v1_means/v1_means.spit) finds each site's climate, the mean of its daily readings, and it names its own dataset, so it needs no recipe.
- [v2_checked.spit](https://github.com/eclnz/spit/blob/dev/examples/runnable/weather/v2_checked/v2_checked.spit) removes each sensor's calibration offset first, and compares each site with its region. It adds types, stages, checks, a `verify`, resources, and a library of shared definitions.
- [v3_scenarios.spit](https://github.com/eclnz/spit/blob/dev/examples/runnable/weather/v3_scenarios/v3_scenarios.spit) asks what each site's mean would be under each warmer or cooler scenario. It adds broadcasting, an operation carried out by steps, files that travel beside other files, folders, including one that starts as a copy of another and a directory view, standard streams and tools.
- [v4_survey.spit](https://github.com/eclnz/spit/blob/dev/examples/runnable/weather/v4_survey/v4_survey.spit) reads an untidy survey, with its recipe [v4_survey.spitin](https://github.com/eclnz/spit/blob/dev/examples/runnable/weather/v4_survey/v4_survey.spitin). It adds the recipe's rules to exclude and require data, discovery by directory, and a person's review.

The first three read the tidy dataset in `network/`, and the fourth reads `survey/`, which has missing days, a site that has not reported, a stray file and a file of verdicts. Each version writes to its own folder under `output/`.

<!-- spit-doc: fragment -->

```sh
cd examples/runnable/weather
spit dag v3_scenarios/v3_scenarios.spitin -o scenarios.spitdag
spit-bash run scenarios.spitdag -j 4
```


## How the references are checked

`examples/checks/check.py` checks the reference catalog, discovers each recipe's sources and validates its saved DAG against reviewed graph expectations. The runner tests execute all four weather versions, compare their results and check reuse. Individual language rules and failure cases belong to the compiler and runner test suites.
