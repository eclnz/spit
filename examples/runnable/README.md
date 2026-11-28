# Runnable reference

The [weather family](../../docs/guide/weather.md) develops one analysis across four pipelines. The [reference catalog](../../docs/examples.md) describes their contracts and expected job counts. Each recipe carries its own dataset and output paths; generated outputs and runner state are ignored by Git.

From the repository root, build SPIT and install the runner:

```sh
make
export PATH="$PWD/_build:$PATH"
uv tool install ./runner
```

Run the simplest version:

```sh
spit-bash run examples/runnable/weather/v1_means/v1_means.spitin -j 2
cat examples/runnable/weather/output/v1/climates/coast/dune.txt
```

The result is `7.30`. Running again reuses the outputs. The other versions add checked comparisons, scenarios and a survey with exclusions and reviews. Each writes under its own `weather/output/v*/` folder.

The guide teaches individual features with inline examples. `runner/tests/test_examples.py` runs these references; the runner's focused tests cover individual execution and failure contracts.
