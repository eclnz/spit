# Weather v3 provenance

Bring weather v3's saved plan up to the existing version-18 provenance contract. Usability scenario conversion and editor integration are excluded by the user's scope decision. Documentation remains required work.

The implementation and verification steps below landed in `219ab8ee`.

- [x] Preserve composite call identity, parent calls and written locations through expansion and checking.
- [x] Write ordered `calls` and each job's source origin once per step, retaining the current work graph and commands.
- [x] Check imported and nested composite origins, repeated calls and source ordering; keep weather v3's existing reference expectation.
- [x] Update the owning architecture documentation and scope plans; remove unsupported editor guidance from the public guide.
- [x] Run native and bytecode tests (226 plan tests, three known gaps), all six retained references, the full runner suite (639 tests, two skips), formatting, Messie and the strict documentation build.

Both performance regression checks against `4bf369b9` pass. The 2,000-step pipeline check takes 20.0 / 19.4 ms before / after. For 1,000 subjects, discovery takes 2256.5 / 2307.4 ms, DAG 1383.0 / 1394.0 ms and check 4.4 / 4.4 ms. Planned dataset output matches after excluding provenance. The baseline was built from this worktree before compiler edits.

The broader guide migration remains required before PR #424 merges. This checkpoint updates the documentation of the provenance contract it implements.
