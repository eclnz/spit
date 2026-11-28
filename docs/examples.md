# Reference examples

The [user guide](guide/first-run.md) teaches individual concepts with short examples. The pipelines here combine them into complete analyses. From a checkout with `spit` and `spit-bash` on `PATH`, run the first weather analysis:

<!-- spit-doc: fragment -->

```sh
spit dag examples/runnable/weather/v1_means/v1_means.spitin -o weather.spitdag
spit-bash run weather.spitdag -j 2
cat examples/runnable/weather/output/v1/climates/coast/dune.txt
```

The result is `7.30`. A second run reuses the outputs.

## Weather network

The [weather family](guide/weather.md) develops one analysis through four versions. Each has a discovery recipe and data that runs with ordinary command-line tools and Python.

- [Means](https://github.com/eclnz/spit/blob/dev/examples/runnable/weather/v1_means/v1_means.spit): daily means followed by a collection of days for each site; 16 jobs.
- [Checked comparisons](https://github.com/eclnz/spit/blob/dev/examples/runnable/weather/v2_checked/v2_checked.spit): typed inputs, checks, verification, calibration, multiple outputs, stages and resource requirements; 24 jobs.
- [Scenarios](https://github.com/eclnz/spit/blob/dev/examples/runnable/weather/v3_scenarios/v3_scenarios.spit): broadcasting, an imported operation carried out by steps, collection arguments, scripts, folders and directory views; 56 jobs.
- [Survey](https://github.com/eclnz/spit/blob/dev/examples/runnable/weather/v4_survey/v4_survey.spit): shaped discovery, exclusions, requirements, duplicate-path preference, screens and human reviews; 16 potential jobs.

Each version writes to its own folder under `examples/runnable/weather/output/`. The survey runs only the work its current verdicts allow.

## Keyed analytics

[Analytics](https://github.com/eclnz/spit/blob/dev/examples/analytics/analytics.spit) joins customer relations and rolls events into daily, customer and tenant summaries. `Relation(Event, CustomerKey)` records the join key in the type; repeating `$K` across the input signatures requires compatible keys. The [invalid join](https://github.com/eclnz/spit/blob/dev/examples/analytics/analytics_bad_join.spit) pairs customer events with account records and fails type checking.

The recipe discovers extensionless placeholder files. Its 34 jobs can be inspected without installing an analytics tool. Command names illustrate the contracts; they are not supplied executables.

<!-- spit-doc: run -->

```sh
spit check examples/analytics/analytics.spit
spit dag examples/analytics/analytics.spitin -o analytics.spitdag
```

## MRtrix ACT

[MRtrix ACT](https://github.com/eclnz/spit/blob/dev/examples/commands/mrtrix3_act/mrtrix3_act.spit) describes a diffusion MRI analysis from BIDS inputs to a weighted connectome. Its 93 jobs span preprocessing, anatomical parcellation and registration, tissue segmentation, response estimation, tractography and connectome construction. Typed spaces connect transforms to the images they move; sidecar path rules keep gradient and metadata files with their images. Generated images default to `.mif`, and the parcellation stage uses `.nii.gz`.

Empty placeholder files let SPIT inspect the plan without the scientific tools:

<!-- spit-doc: run -->

```sh
sh examples/commands/mrtrix3_act/mock_mrtrix3_inputs.sh
spit check examples/commands/mrtrix3_act/mrtrix3_act.spit
spit dag examples/commands/mrtrix3_act/mrtrix3_act.spitin -o act.spitdag
```

Executing this analysis requires valid MRI data, acquisition metadata, matching label lookup tables, MRtrix3, FSL and FreeSurfer SynthSeg. The placeholder files cannot be processed as images.

## Check the references

<!-- spit-doc: fragment -->

```sh
make
python3 examples/checks/check.py --binary _build/spit
SPIT=$PWD/_build/spit uv run --no-project --with-editable './runner[test]' \
    python3 -m unittest discover -s runner/tests -p test_examples.py
```

The compiler check classifies every pipeline and recipe in `examples/checks/coverage.json`, plans isolated copies of their data, and compares saved and printed DAGs. It checks reviewed graph counts, producer dependencies, terminal outputs, source files and command bindings. Negative probes check invalid syntax, failed requirements, wrong gradient arguments and broken graph or catalog expectations. The runner tests execute the weather references and check results, reuse, job selection and review failures. Focused runner tests cover command failures, changed checks, scalar bounds, folders and tools.

Logs and DAGs go to a fresh directory under `target/example-checks/`. The compiler replacement's remaining acceptance work is tracked in [#422](https://github.com/eclnz/spit/issues/422).
