# Merge current dev, then update agent instructions

Merge `692fa04d` into PR #424 while keeping the OCaml compiler and the reduced reference catalog. The incoming runner changes implement product reviews, evidence scheduling and runner-owned verdict sheets; they must remain available.

- [x] Resolve retired Rust/compiler and example files as deletions, preserving current reference documentation. The cutover commit `ec567af5` records the specific retired files; incoming review behavior is implemented in OCaml.
- [x] Reconcile review syntax, compiler output and tests with the incoming product-review contract. All 38 review cases and the Slurm evidence integration pass; in-process cases cover composite-local evidence and review cycles.
- [x] Reconcile version ownership and the DAG contract: shared version `0.14.0`, DAG v19 output and runner readers for v18/v19. Native and bytecode suites pass 230 plan tests with three known gaps. All six reference checks, runner types, formatting, Messie and strict docs pass. The full runner suite passes 654 tests with two skips.
- [x] Commit the resolved merge: `a3ef75f5`. The conflict resolutions, review adaptation and verification above landed there.
- [x] Delete the four F# prototype scripts at the user's request (`a3ef75f5`); no live references outside the prototype were found.
- [x] Rewrite `AGENTS.md` (`1be2b564`) for the OCaml tree, actual checks and the agreed exclusion of usability conversion and editor integration. Retain plan/archive rules, documentation audiences, deterministic data flow, versioning and issue conventions.

The wider documentation migration remains required and separate from this merge.

Performance thresholds pass against `2085a4a5`: pipeline check 20.9 / 19.8 ms; dataset discovery 2197.3 / 2240.4 ms, DAG 1558.3 / 1380.8 ms and check 4.6 / 4.9 ms. The dataset harness reports the intentional version change; explicit comparison confirms the remaining normalized work is identical after excluding provenance and the declared v18-to-v19 field transition.
