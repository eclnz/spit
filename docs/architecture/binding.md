# Binding and output

```mermaid
flowchart LR
    resolved["Data.resolved"] --> paths["Paths.bind"]
    paths --> names["string array<br/>paths by artifact id"]
    resolved --> commands["Command.bind<br/>Artifact_check.bind<br/>Artifact_check.screens"]
    names --> commands
    resolved --> review_targets["Product_reviews.bind"]
    names --> review_targets
    review_targets --> writer
    checked["Data.checked"] --> provenance["Provenance.bind"]
    provenance --> origins["Provenance.t"]
    resolved --> writer["Dag.write"]
    names --> writer
    commands --> writer
    origins --> writer
    writer --> document["Json.t"]
```

The [DAG format](../spitdag.md) owns the saved document's fields. Binding supplies paths, executable arguments, gates and provenance for the jobs resolution has selected.

## Data

- `Data.resolved` owns artifact and job tables and the checked pipeline. Artifacts refer to their product and producer by id; jobs refer to their checked step. [`Resolve.resolve`](https://github.com/eclnz/spit/blob/dev/ocaml/src/plan/resolve.ml) makes it.
- The path array contains one path per artifact id. [`Paths.bind`](https://github.com/eclnz/spit/blob/dev/ocaml/src/bind/paths.ml) applies each product's rule and checks bound-path collisions.
- Each checked step carries one `Data.origin`: its written span and optional enclosing composite call. [`Expand.expand`](https://github.com/eclnz/spit/blob/dev/ocaml/src/compile/expand.ml) records primitive-step origins by their first output name; [`Check.check`](https://github.com/eclnz/spit/blob/dev/ocaml/src/compile/check.ml) transfers them to checked steps. Composite contracts retain their parent call, operation declaration, call site and outputs.
- `Provenance.t` contains ordered call records and an origin object per checked step. [`Provenance.bind`](https://github.com/eclnz/spit/blob/dev/ocaml/src/output/provenance.ml) indexes each source's line starts once, orders root calls by source position, then walks their children in source order. A position map translates expansion ids to document indices.
- `Json.t` is the document built by [`Dag.write`](https://github.com/eclnz/spit/blob/dev/ocaml/src/output/dag.ml). The writer binds each job's commands and gates, records external inputs and terminal outputs, and includes pipeline paths and blob ids.

## Responsibilities

- [`Command.bind`](https://github.com/eclnz/spit/blob/dev/ocaml/src/bind/command.ml) expands paths, collection members, scalar reads and artifact properties into argument parts. It records stream redirections separately from arguments. Scalar contents are read by the runner, not by SPIT.
- [`Artifact_check.bind`](https://github.com/eclnz/spit/blob/dev/ocaml/src/bind/artifact_check.ml) writes checks before inputs and after outputs. `Artifact_check.screens` records screen attachments and whether they apply to a product or a single input port.
- `Dag.write` records potential review targets and screen-record paths. The runner reads verdicts and decides admission; the compiler does not execute a check, screen or job.
- Provenance is prepared once per checked step and reused by every job of that step. Call ordering does not reorder jobs or change their dependencies, paths or commands.

## Invariants

- Root calls follow their written order, and each parent precedes its nested calls. Repeated calls retain distinct origins: `nested_repeated_calls_keep_source_order_and_parent_origins` in [provenance tests](https://github.com/eclnz/spit/blob/dev/ocaml/tests/provenance_tests.ml).
- Imported source files remain distinct even when their contents are identical: `identical_library_text_keeps_distinct_file_identities` in [provenance tests](https://github.com/eclnz/spit/blob/dev/ocaml/tests/provenance_tests.ml).
- A primitive step records its own file and line with no enclosing call: `a_primitive_step_keeps_its_written_location` in [provenance tests](https://github.com/eclnz/spit/blob/dev/ocaml/tests/provenance_tests.ml).
- The retained reference plans have consistent producers, consumers, terminal outputs and argument paths: [`validate`](https://github.com/eclnz/spit/blob/dev/examples/checks/graph.py), run by the [reference checker](https://github.com/eclnz/spit/blob/dev/examples/checks/check.py).

## Product reviews

- `Data.checked.reviews` records a reviewed product and its evidence product ids. [`Review_product.check`](https://github.com/eclnz/spit/blob/dev/ocaml/src/compile/review_product.ml) validates evidence dimensions and a dependency graph containing both work and reviews. Evidence prerequisites may bypass their own review; another review still gates them.
- [`Product_reviews.bind`](https://github.com/eclnz/spit/blob/dev/ocaml/src/output/product_reviews.ml) indexes artifacts by product and entity values, then matches evidence for each candidate. It emits product-wide targets using the [DAG review contract](../spitdag.md#reviews).
- Composite-local evidence, missing matches and review cycles are checked by [product review tests](https://github.com/eclnz/spit/blob/dev/ocaml/tests/product_review_tests.ml). Runner-owned verdict sheets and evidence scheduling are checked by [review integrations](https://github.com/eclnz/spit/blob/dev/runner/tests/test_reviews.py).

## Failure

Path collisions, invalid artifact properties and command bindings, missing gate definitions, and conflicting screen-record paths return structured `Data.error` values. Rendering belongs to diagnostics. No binding operation runs a declared executable.

## Trade-offs

- Source identity uses the source text's shared object identity, so identical text in two imported files keeps two file indices. Line lookup uses a precomputed index rather than scanning the source per job.
- Job origins and call records describe provenance. They do not participate in the runner's identity of work; see [Where jobs come from](../spitdag.md#where-jobs-come-from).
