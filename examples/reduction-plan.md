# Reference example reduction

Keep substantial reference pipelines; teach individual concepts in the user guide.

The implementation and verification steps below landed in `d283cfca`.

- [x] Keep the four weather versions, analytics and MRtrix ACT; delete overlapping examples and stored inventories. The catalog goes from 32 entry points to six, and 288 tracked example files are removed.
- [x] Convert the retained domain examples to the current language and check their plans against reviewed graph expectations. Analytics keeps 34 jobs and 32 dependencies; MRtrix keeps 93 jobs and 126 dependencies.
- [x] Reduce the example harness to the retained references and current CLI; preserve independent graph validation and negative probes for syntax, requirements, missing sources, command arguments, dependencies and classification.
- [x] Keep focused runner tests for failures and reuse, using weather where compiler integration adds coverage. The five consolidated integration tests cover all four weather runs, reuse, review gating, declared scripts, saved plans on stdin, site selection and malformed review files. Existing runner tests retain checks, verification, scalar bounds, folders, tools and stream failures.
- [x] Replace removed-example links and quick-start commands in the guide and READMEs. Keep first-run, scalar and verification teaching examples inline; their successful runs and failure cases are checked in temporary datasets.
- [x] Run native and bytecode checks (223 plan cases, three known gaps), runner tests (639 tests, two skips), example checks, formatting and the strict documentation build. The later weather v3 provenance checkpoint resolves the reference checker's remaining failure.

The compiler replacement and agreed remaining test port stay under #422. Usability scenario conversion and editor integration are excluded by the user; #423 is not a merge blocker. This change does not merge the replacement branch.

The strict documentation build, native and bytecode compiler suites, formatting and Messie pass. Retained file links resolve. Broader migration of untouched guide snippets from the earlier language remains outside this reduction, under #422.

The weather v3 provenance checkpoint resolves the reduction's last failing reference expectation. All six reference plans pass, including the composite's call record and the jobs' written origins. Graph structure, commands and work identities are unchanged.

The fetched head of PR #424 is `fa943195`; this branch includes it and the preceding continuation checkpoint `0dcb7ae4`.
