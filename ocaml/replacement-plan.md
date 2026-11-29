# OCaml compiler replacement

Draft PR target: `dev`. Replace the executable and build while retaining current dev's saved-DAG contract. Documentation migration is required. Usability scenario conversion and editor integration are excluded by the user's scope decision.

## Current scope

The user excludes usability-scenario conversion and editor integration. Neither is required for PR #424 to merge. The archived scenarios remain records; their old syntax is not a compiler acceptance requirement. Weather v3 must satisfy its reference expectations, and the user guide must describe D15 and the supported commands. Architecture documentation is excluded while the architecture is being refined. The remaining test port must be reconciled with these decisions rather than restoring excluded contracts.

## Checkpoints

- [x] Isolate the OCaml implementation with version-18 output: `d0da9010`.
- [x] Record the bounded black-box verification and its limitations: `bc4ae9e4`.
- [x] Remove the Rust compiler, tests and Cargo configuration; retain contract fixtures and runnable example acceptance tests.
- [x] Build and install a standalone native OCaml executable; retain bytecode builds and test both.
- [x] Move version ownership to VERSION and migrate the release bump tool.
- [x] Switch CI, formatting hooks and build helpers to OCaml.
- [ ] Complete compiler parity: [#422](https://github.com/eclnz/spit/issues/422).
- [ ] Complete the remaining legacy assertion mapping and necessary D15 cases under #422; `ocaml/test-plan.md` records coverage, removed contracts and unresolved mappings separately.
- [x] Migrate the user guide (`3d6ee865`) to D15 and supported commands. Architecture documentation is excluded while its design is being refined.
- [x] Set the shared compiler/runner version to `0.14.0` above dev's `0.13.0` (`a3ef75f5`). Refresh against dev before merge; editor coordination is excluded.

The executable, removal and build-migration checkpoints landed in `ec567af5`. The feature remains in progress: retain this plan until the merge preparation described in AGENTS.md.

## Early verification boundary

Native and bytecode parser suites, 94 compiler cases and CLI output checks pass. A separately built reference executable passes the paired v18 planned-work, ordering, invalid-input, execution and reuse fixture. Provenance differs; that fixture is not replacement certification.

The full runner run with the OCaml executable completed 649 tests: 35 failures, 44 errors and two skips. Compiler-dependent example, incremental and review integrations fail on missing recipe/CLI support. The example harness reports 71 failures including uncovered libraries/probes; all nine usability scenarios fail to compile. Staged installation, execution outside the checkout, coordinated version-file migration, format/lint checks, strict documentation build and Messie pass. The Docker cluster installer has only a shell syntax check; its container build was not run.

The earlier verification below recorded the original acceptance scope. The user subsequently reduced the examples and excluded usability scenario conversion and editor integration; those exclusions are not merge blockers. The later pipeline and dataset regression checks compare OCaml checkpoints. They do not certify cross-compiler performance parity with the removed Rust implementation.

The separate artifact-table experiment on `codex/dag-artifact-table` remains excluded. Current dev uses DAG version 19 for product-review evidence; that contract is included in the dev merge.

## Recipe loading checkpoint

The CLI accepts a recipe for dag with JSON and file output. A recipe names
its pipeline, root, output directory and source patterns under inputs.
Paths are relative to their declaring file. Source discovery matches
literal text and dimension placeholders in source paths, then uses the
existing resolver and DAG writer. Duplicate roots and conflicting source
rules are errors.

Recipe selection rules, tools, authored contexts, optional path groups,
wildcards and shaped placeholders remain under #422, along with the
existing example pipelines' syntax. Recipe loading alone does not satisfy
the full replacement acceptance suite.

The parser accepts ordinary call bindings without a product prefix.
The shipped lines and steps recipes run end to end through the runner.
The streams example reaches the unimplemented gates check; the numbers
example reaches the scalar-template syntax difference. Those remain
compiler parity work under #422.

Artifact checks run on sources, inputs and outputs, including parameters,
defaults and opt-outs. The checks and streams runner examples pass.
Bare scalar calls in command arguments pass the numbers runner example,
including its minimum-bound failure. Editor integration is deferred from
this update at the user's request.

Direct pipeline planning accepts an inline root or a command-line root,
with conflicting declarations rejected. Pipeline root and output lines
accept the space-delimited spelling used by the runnable examples.
The declared-script example passes its change-invalidation checks.

Recipes load tool identities from their environment file and reject a
declared tool with no identity; probes count as executables. `uses`
must name declared tools and known operations. A `here` source is read
from its declared path beside the pipeline, and a missing one is an
error. The runner's example tests now fail 6 of 15: folders, reviews,
job selection and the weather survey and versions remain under #422.

Reviews are planned: `review` declarations, `@review` on outputs, input
ports and defaults with `!` removals, and recipe `review NAME from FILE`,
written as the DAG's `reviews`. The review example's two runner tests
pass, and 13 of 15 example tests do. The two left are v4_survey, which
needs screens, recipe `contexts:`, wildcard paths, recipe defaults,
conditional `exclude`, `prefer` and `require`. The runner's own
`test_reviews` pipelines are written in the old syntax: most use
`@join(first.sub, ",")`, a join of dimension values with a separator
that the OCaml compiler lacks, and two attach `@check` or `@review` to a
call's argument, which the agreed grammar does not accept.

Recipes now give `contexts:`, `default:`, `*` in a rule, `exclude` by
artifact, by group and by condition, `prefer path`, and `require`, and
the DAG lists what was removed. Screens are planned as each job's
`screens` with `screen_records` under `screens/<product>.csv`. All 15
runner example tests pass. v4_survey plans the same 16 jobs over the same
sources as the Rust compiler; its `removed` list keeps the reason of a
conditional exclusion's comment, which the Rust compiler dropped.

## Order after D15

D14 and D15 rewrite the syntax of every pipeline, recipe and tool environment, so work written in the current syntax is rework. The order is:

- [x] Freeze the syntax: `language-spec.md` is the contract, reconciled with D15.
- [x] Settle the specification's open points: templates as names and calls, shapes, imports, recipe inputs, a recipe's entity spelling (the pipeline's), `spit inputs` as a report and sources only on disk (#418), and `--path-rules` deferred to #425.
- [x] Build the parser in `parser-plan.md`: a lexer, an expression reader, the indentation reader shared by every file kind, the schema pass, and lowering into the existing AST and settings (`5dcb2631`).
- [x] Convert the mocks, `examples/runnable`, the plan tests and their generators, `compiler.py`, `cli.py` and the pipelines in the runner's tests; implement a join of dimension values (`5dcb2631`, `fa943195`). The continuation converts the two remaining review tests' call-site gates to input descriptors.
- [x] Re-baseline: all 649 runner tests pass with two skips in the D15 runner continuation checkpoint, including all 15 runnable-example tests.
- [ ] Resume the test port in `test-plan.md` in the new syntax.
- [ ] Then the merge blockers: agreed compiler parity (#422), documentation, the compiler/runner version bump and the conflict with `dev`. Usability scenario conversion and editor replacement are excluded.

## D15 runner continuation

The native parser, compiler and CLI suites pass. The plan suite passes 223 tests with three known gaps. All 24 runner review tests pass: paired collections accept different orders of the same varied dimensions, and a pipeline declaring screens or reviews records missing pairs in the version-18 DAG's `missing` array. The runner decides whether each missing member is required. Ordinary ungated mismatches remain errors. Two review tests use input descriptors for their gates, as the agreed language specifies.

The collection tests also cover reversed source dimension order, gaps on either port, and the distinction between a check and a runtime gate. Native and bytecode verification pass. All 15 runnable-example tests pass after converting the declared-script pipeline, the edited check parameter and the tool identity used by their tests. The full runner suite passes 649 tests with two skips.

Performance regression checks against `fa943195` pass: the 2,000-step pipeline check takes 19.8 ms before and 19.0 ms after; the 1,000-subject dataset's discovery takes 2261.2 / 2297.4 ms, DAG 1383.0 / 1431.0 ms, and check 4.5 / 4.6 ms. The dataset's planned output is unchanged after excluding provenance, as the harness compares it.

The nine usability answer-key runs still reject the archived recipes' earlier syntax. Their failures are identical with `fa943195`; the user has excluded conversion of these scenarios from this work. Formatting and Messie checks pass.

## Reference example reduction

The reference reduction landed in `d283cfca`.

The user approved keeping substantial reference pipelines and teaching individual concepts inline in the guide. The catalog contains six entry points: the four weather versions, analytics and MRtrix ACT. Overlapping examples, their data and stored inventories are removed. The domain references use D15 and retain their reviewed graph counts. Five runner integration tests use weather and an inline declared-script case; focused runner suites retain the individual failure contracts.

Native and bytecode compiler suites and the full runner suite (639 tests, two skips) pass. The strict documentation build and rewritten guide snippets pass. The retained reference checker validates five complete plans and keeps weather v3's existing missing-call-metadata failure under #422; its graph and commands are checked before that assertion. Untouched guide snippets still need the broader language migration, which this reduction does not certify.

## Weather v3 provenance

The provenance fix and scope decisions landed in `219ab8ee`.

The saved plan carries ordered composite calls and each job's source file, line and enclosing call. All six retained reference plans pass, including weather v3's existing expectation. Three provenance tests cover nested repeated calls, root-call source order, primitive origins and separate files with identical contents. Native and bytecode suites pass 226 plan tests with three known gaps. The binding architecture page describes the OCaml types and provenance path; unsupported editor guidance is removed from the public guide. The broader documentation migration remains required.

The full runner suite passes 639 tests with two skips. Both performance regression checks against `4bf369b9` pass with unchanged work output after excluding provenance. Formatting, Messie, retained source links and the strict documentation build pass.

## Merge with current dev

The merge takes `692fa04d` and its product-review behavior: `review: true` attaches a review to a product, and `review: [plots, overview]` names evidence. Composite-local evidence is qualified per call. The compiler validates evidence dimensions and review dependency cycles and emits DAG v19. The runner keeps dev's evidence scheduling, generated verdict sheets and revision checks, and reads DAG v18 and v19. The shared compiler/runner version is `0.14.0`, above dev's `0.13.0`.

The four F# prototype scripts are deleted at the user's request. All retired Rust files remain deleted; the incoming Rust review dependency behavior is implemented in OCaml and checked through both in-process cases and the incoming runner integrations. Native and bytecode suites pass 230 plan cases with three known gaps. All six reference checks, runner type checks, formatting, Messie and the strict documentation build pass.

The full merged runner suite passes 654 tests with two skips. Timing thresholds pass against `2085a4a5`; the normalized dataset plan differs only in its intentional v18-to-v19 version field after excluding provenance.

## User guide

The user-guide pass (`3d6ee865`) replaces repetitive earlier syntax with concise D15 teaching examples, bases the walkthrough on the retained weather references, and describes planning through the supported CLI and runner. Architecture documentation is excluded by the user. All 32 guide language blocks, the starter workflow, weather v1/v3/v4 execution and reuse, six reference plans, rendered local links and the strict site build pass. Installation commands were not reinstalled during this prose-only pass.

## Test-port reconciliation

The reconciliation landed in `fdd80cc6`. The 917-entry ledger records 136 retained-behavior coverage mappings, 136 removed contracts, 18 benchmark entries, two explicitly deferred reports and 625 entries requiring assertion mapping or new tests. Those 625 entries do not represent 625 missing features. The stale recipe entity-format gap is replaced with pipeline-format inheritance and rejection-of-override tests. Two reporting gaps remain: unmatched files (#418) and nearest-file hints (#426). Native and bytecode plan suites pass 231 cases with those two known gaps. The broader parity and verification work stays open in #422; the source policy and automatic guide checker still need coverage.
