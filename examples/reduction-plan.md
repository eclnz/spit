# Reference example reduction

Keep substantial reference pipelines; teach individual concepts in the user guide.

The implementation and verification steps below landed in `d283cfca`.

- [x] Keep the four weather versions, analytics and MRtrix ACT; delete overlapping examples and stored inventories. The catalog goes from 32 entry points to six, and 288 tracked example files are removed.
- [x] Convert the retained domain examples to the current language and check their plans against reviewed graph expectations. Analytics keeps 34 jobs and 32 dependencies; MRtrix keeps 93 jobs and 126 dependencies.
- [x] Reduce the example harness to the retained references and current CLI; preserve independent graph validation and negative probes for syntax, requirements, missing sources, command arguments, dependencies and classification.
- [x] Keep focused runner tests for failures and reuse, using weather where compiler integration adds coverage. The five consolidated integration tests cover all four weather runs, reuse, review gating, declared scripts, saved plans on stdin, site selection and malformed review files. Existing runner tests retain checks, verification, scalar bounds, folders, tools and stream failures.
- [x] Replace removed-example links and quick-start commands in the guide and READMEs. Keep first-run, scalar and verification teaching examples inline; their successful runs and failure cases are checked in temporary datasets.
- [x] Run native and bytecode checks (223 plan cases, three known gaps), runner tests (639 tests, two skips), example checks, formatting and the strict documentation build. The reference checker keeps the existing failure described below.

The compiler replacement, editor integration and remaining test port stay under #422 and #423. This change does not merge the replacement branch.

The strict documentation build, native and bytecode compiler suites, formatting and Messie pass. Retained file links resolve. Broader migration of untouched guide snippets from the earlier language remains outside this reduction, under #422.

The reference checker passes five complete graphs and retains one failing expectation under #422: weather v3 expands its composite into 56 runnable jobs but emits no call metadata (`calls` is empty instead of one entry). Its graph structure, source files, arguments and saved-plan equivalence pass before that assertion. The failure is not waived or re-saved as the expected result.

The fetched head of PR #424 is `fa943195`; this branch includes it and the preceding continuation checkpoint `0dcb7ae4`.
