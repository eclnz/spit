# Notes for agents

## Plan files

Write plans in Markdown while a feature is being built: designs, roadmaps, audits, lists of steps. They help the work, and they help whoever picks it up next. But once a feature is done, a plan is clutter. Plans pile up, they go stale, and nobody knows whether they can be deleted. So a plan lives only as long as the work it plans. Once the work is merged, git keeps the plan, not the tree.

**While the work goes on.** Keep a plan beside the work it plans, and keep it current. Mark steps done as they land, with the commit that did each one.

**Before the feature merges.** On the feature's branch, the last commit before the merge deletes its plan files. The commit does nothing else, and its message records what was deleted:

- the title names the plan, as in "Delete the output paths plan, now that the paths work is built";
- the path of each deleted file;
- what the plan set out to do, and what was built;
- any step left undone, and why. Steps still worth doing go in a GitHub issue, which the message links to. Don't keep the plan file for them;
- how to read the plan again: `git show <this commit>^:<path>`.

**Finding a deleted plan.** Search the log, not the tree:

```sh
git log --diff-filter=D --name-only --format='%h %s' -- '*.md'   # every deleted Markdown file
git log --grep='plan' --format='%h %s'                           # commits that name a plan
git show <commit>^:<path>                                        # the plan as it was before deletion
```

**What is not a plan.** These stay in the tree:

- Documentation: `README.md` and `docs/`. A plan that explains how the code works moves that to the architecture page that owns it, as [Writing documentation](#writing-documentation) says, before it is deleted.
- Tools that are still used, such as `usability/harness` and `profiling/`.
- Records of what happened, such as the usability study's rounds, archived in `usability/rounds.zip`.

**Links.** Permanent files (code, docs, tests and other notes) don't link to a plan, because the link breaks when the plan goes. Name the plan's path as plain text instead, which `git log -- <path>` finds, or cite the commit that deleted it.

## Archives

Records and data that people rarely read, and that only a tool needs as files, are kept as zip archives rather than loose files, so they don't bloat the tree. Examples are a study round's reports and runs, and the harness's scenarios. Pack them with `usability/harness/archive.py pack <folder> <archive.zip>`: it sorts the entries and fixes their timestamps, so the same files always give the same archive. A script that needs the files unpacks them to a temporary folder. The loose files stay in the git history.

## The compiler

SPIT is an OCaml compiler. `Makefile` and `ocaml/build.sh` build a standalone native `_build/spit` and a bytecode `_build/bytecode/spit`. CI uses OCaml 5.3. The compiler uses the standard library and Unix; Python tooling and the runner have their own dependencies.

- `ocaml/src/syntax/` reads source text, validates schemas and lowers declarations. `ocaml/language-spec.md` records D15's grammar and declaration contracts.
- `ocaml/src/compile/` loads imports, expands operations carried out by steps, checks types, dimensions and review dependencies.
- `ocaml/src/data.ml` owns the shared records, tables, symbols and ids. `ocaml/src/problem.ml` owns structured errors and their rendering.
- `ocaml/src/plan/` discovers inputs, applies recipe rules and resolves concrete jobs.
- `ocaml/src/bind/` assigns artifact paths and binds commands, checks and screens.
- `ocaml/src/output/` writes JSON, provenance and review targets. `ocaml/src/driver.ml` composes the stages; `ocaml/bin/` handles the command line.
- `ocaml/tests/` contains in-process plan cases and parser, compiler and CLI checks. Register a new case module in `ocaml/build.sh` and `ocaml/tests/plan_tests.ml`.

## Writing the code

Lay out code around the data passing between stages. A stage is a function over explicit input and output records; temporary mutable worklists and indexes belong to that call. Keep state out of hidden objects and module globals.

**Data and identity**

- Prefer plain records with open fields and variants handled by exhaustive matches. Add abstraction only when it protects an invariant.
- A table owns its records. Other data refers to them through the existing `Product_id`, `Artifact_id`, `Job_id` and `Symbol` wrappers. Convert an id to an index with its module's helper. Job numbers start at one.
- Share immutable strings, arrays and records. Avoid copying collections inside loops over artifacts, jobs or steps. Intern repeated text through the symbol table and group by symbol keys.
- Build an index once and use it. Bind metadata once per step when every job shares it. Avoid scanning source text or rebuilding lookup tables per job.
- Use `Hashtbl` for lookup; sort anything emitted from it. Given the same inputs, root and version, output must be deterministic.
- Use explicit stacks, queues or worklists for user-sized graphs and expansion chains. Cap nesting when recursive parsing is clearer.

**Errors and invariants**

- Errors are `Problem.t` variants carried by `Data.error`, with source spans where available. Return `Result` for bad input and keep error rendering separate from stage decisions.
- Exception-raising lookups and assertions must express an invariant already established by the code. User input must not cause an uncaught exception. State the invariant in any explicit exception message.
- Keep unsafe runtime facilities and representation casts out of compiler code.
- In plan tests, prefer typed `problem` or `parse` expectations. Match diagnostic words only for an explicitly tracked capability gap. Test the public behavior of a contract.

**Source and module boundaries**

- OCaml compiler and test `.ml` files are comment-free. Python files under `runner/src` and `runner/tests` have no comments or docstrings; an executable script may start with a shebang. Names, types, tests and the owning documentation page explain contracts. Commit messages explain history.
- Keep implementation `.ml` files at most 800 lines. Split modules by the data or contract they handle. Split large test catalogs by subject when working on them.
- Syntax and shared data do not depend on drivers or output. Checking does not run discovery or jobs. Resolution does not execute gates. Binding supplies paths, arguments and potential gate targets; the runner decides runtime admission and execution.
- Add a compiler dependency only with measured need, benchmark evidence and a statement of its output/format impact.

**Formatting**

- Use ocamlformat 0.30.0, configured in `ocaml/.ocamlformat`, and the Ruff version pinned in `pyproject.toml` and `uv.lock`.
- Run `make format` to format OCaml and Python, and `make check-format` to check them. `SPIT_OCAMLFORMAT` can select the pinned formatter executable.
- Enable the optional checkout hook with `git config --worktree core.hooksPath .githooks`. It formats after recording a commit, leaves fixes unstaged, and skips when source or formatter configuration is already dirty. Review and commit its fixes before pushing.
- Compiler builds treat the enabled OCaml warnings as errors. Runner tests enforce the Python comment and docstring policy.

## Writing documentation

**Documentation says what SPIT is, as briefly as it can, and not how it got there.** A page doesn't recount what a component replaced, what was tried, or what a refactor changed. Git, pull requests and issues keep that history, and a page may cite a commit when the reason behind a rule matters. The same holds for the runner in `runner/` and the READMEs and documentation of spit-vscode and spit-showcase. Commit messages and pull requests are where a change is told.

- **Why this matters.** A page that tells a story grows with every change and goes stale. A page that describes the present changes only when the present does.
- **For contributors, the diagram is the description.** A page's Mermaid diagram shows the components as they are and the data passing between them. The text around it adds only what a diagram can't show: types, invariants, failure behaviour. When the code changes, change the diagram, and delete any prose the diagram has made redundant.

SPIT's documentation has two audiences, and each page is written for one of them.

| Reader | Pages | What they hold |
|---|---|---|
| People writing pipelines | `README.md`, `docs/guide/`, `docs/cli.md`, `docs/spitdag.md`, `docs/examples.md` | What SPIT does, as its user sees it |
| Contributors and coding agents | `docs/architecture.md`, `docs/architecture/` | How the code works |

This file holds the rules for agents.

**Pages for people writing pipelines** teach the contract they can see: syntax, what a command prints or writes, and what a mistake reports and how to fix it.

- Lead with a short example that runs, then show what it gives.
- Explain no compiler internals: no OCaml types, modules or internal stages.
- Use a diagram only where an example can't show the point, such as how files pass between commands.

**Pages for contributors** each describe one contract between components: the data that crosses a boundary, and what each side may rely on. A page is not one per OCaml module.

- Lead with a small Mermaid diagram of the data flowing through the component, with each box a real type.
- Then give, briefly, in lists rather than tables (the site's theme doesn't wrap table cells, so a wide table scrolls sideways):
  - **Data:** for each type in the diagram, what it holds that the diagram doesn't show, and the function that makes it, named as `Module.function` and linked to its file.
  - **Responsibilities:** what the component decides, and what it leaves to others.
  - **Invariants:** what always holds, one to a bullet, each with a link to the test that checks it. A property no test checks is not listed as an invariant.
  - **Failure:** what bad input gives.
  - **Trade-offs:** only those a contributor could undo by mistake.
- Use prose only for what a list or diagram can't say.

**Where things go.**

- `docs/architecture.md` is a short map: one diagram of the whole data flow, and one line and link for each page.
- Each contract is described once. A page that needs a rule another page owns links to it rather than repeating it. `docs/guide/` owns the syntax, and `docs/spitdag.md` owns the `.spitdag` format.
- The guide teaches every rule a reader needs to write a pipeline, in the section about that topic, and points to no separate reference for them. A rule only a mistake would reveal, such as where a clause may not go, is left to the error SPIT gives, which says what to write instead.
- Add an architecture page only for a contract no page owns. Don't add module-level READMEs.

**When documentation changes.** Update it in the commit that changes what it describes.

- A change to what users see (syntax, a command's output, a diagnostic, a field of the `.spitdag`) updates the user page that owns it, with an example that works.
- A change to a contract (the data crossing a boundary, an invariant, failure behaviour) updates its architecture page and diagram.
- A refactor that keeps both needs no documentation change, unless a page names a type, function or file it renamed or moved.

**Checking documentation.** Before committing Markdown changes:

- Verify claims against the current binary or source. Run complete examples in temporary datasets; supply the context for fragments. Check exact type, function, file and test names, and resolve links and anchors.
- `examples/checks/check.py` validates the retained reference catalog and saved DAGs. It does not execute every fenced block in the guide. A strict site build checks site structure and links; it does not certify language examples.
- Keep a code block's existing `spit-doc` context when it remains useful for supplying its inputs or completing a fragment.
- Read for history: rewrite descriptions of what changed into the present contract. Keep change narratives in commits and pull requests.
- For changes under `docs/` or to `properdocs.yml`, run:

  ```sh
  uv run --locked --only-group docs properdocs build --strict --site-dir /tmp/spit-site
  ```

- State in the pull request what could not be run or checked. Documentation migration to D15 and the OCaml implementation remains required for the compiler replacement.

## The runner and saved DAG

`spit-bash`, in `runner/`, is a separate Python package. The compiler and runner share a release version; `VERSION` and `runner/pyproject.toml` own it.

- The saved DAG is the compiler/runner boundary. The runner imports no compiler implementation, and compiler tests invoke the runner as an executable. `docs/spitdag.md` owns the format.
- A change to a DAG field, argument part, ordering, meaning or format version updates the runner and its tests in the same pull request. Preserve the runner's documented reading of released DAG and state versions; explain any compatibility removal.
- Product reviews and evidence are planned as potential work. The runner handles evidence scheduling, verdict sheets and revisions. A compiler plan does not read the human verdicts or execute evidence jobs.
- CI builds the compiler and exercises the retained weather references with the same revision's runner. Focused runner suites test individual execution and failure contracts.
- Stored runner output is under `runner/tests/fixtures/output/`. Regenerate it only intentionally with `SPIT_BASH_BLESS=1`, then review the diff.
- For a Slurm executor change, run the checks below locally, including the scale and cluster checks when available, and report what was unavailable:

  ```sh
  uv run --no-project --with-editable './runner[test]' runner/tests/slurm-checks.sh
  ```

  Use `--no-cluster` when Docker is unavailable. CI runs the fast fake-Slurm tests and bounded state/fault checks, not the scale test or Docker cluster.

## Checks before committing

Run commands from the repository root and choose checks appropriate to the change. Reuse a completed check when the tested source has not changed; record the checked revision in the pull request.

- **Formatting:** `make check-format`.
- **Compiler code:** native and bytecode parser, plan, compiler and CLI suites, with the runner available:

  ```sh
  uv run --no-project --with-editable './runner[test]' sh -c \
      'SPIT_BASH=$(command -v spit-bash) make test test-bytecode'
  ```

- **Runner code, DAG changes or compiler/runner integration:** build SPIT with `make`, then:

  ```sh
  SPIT=$PWD/_build/spit uv run --no-project --with-editable './runner[test]' \
      python3 -m unittest discover -s runner/tests
  uv run --no-project --with-editable './runner[types]' \
      python3 -m mypy --config-file runner/pyproject.toml
  ```

- **Planning, binding, recipe or reference changes:** keep all six reference entry points and their reviewed graph expectations current:

  ```sh
  python3 examples/checks/check.py --binary _build/spit
  ```

  Reference pipelines belong in `examples/`; small teaching snippets belong inline in the guide. Add a reference only when it contributes a distinct contract or substantial domain example.
- **Documentation:** follow [Writing documentation](#writing-documentation). Prose-only commits need no compiler or runner test rerun.
- **Repository layout:** `uv run --locked --only-group messie messie -af .`. Add to `ignore.messie` only when a tool requires a fixed name and location.
- **Before merge:** run the complete native/bytecode, runner, reference, formatting, type, documentation and applicable Slurm checks on the merge revision.

**Performance checks**

Benchmark changes to code that runs per artifact, job, record or step, or changes data layout, copying, hashing, allocation or writing. Build the previous revision in an isolated checkout or source snapshot with its own build directory, then compare the native executables:

```sh
python3 profiling/bench.py pipeline --old /path/to/previous/spit
python3 profiling/bench.py dataset --old /path/to/previous/spit
```

The default size is a regression check. A timing fails when it is over 1.3 times the baseline and more than 5 ms slower. Repeat a failed timing once; treat two failures as a regression. Fix it before committing, or explain the accepted cost and reason in the commit message. Record the result in the commit; a claimed speed-up includes before/after `dag` and `check` timings.

Compare planned output as well. The harness excludes provenance; other differences must be explained. An intentional format transition requires verifying every remaining field, rather than silently ignoring a general output mismatch.

## Current replacement scope

- Documentation must describe D15, the OCaml implementation and the supported CLI. Check source and commands during the migration rather than copying assumptions from an older page.
- Converting archived usability scenarios is excluded. Their old syntax is not an acceptance gate. Keep the archives as records unless the user requests other work on them.
- Editor integration and companion-extension version coordination are excluded. Do not make a spit-vscode change or pull request a merge requirement for this work.
- Keep the remaining compiler parity and test-port work explicit in the issue tracker. A known gap is recorded as such, not re-saved as a passing expectation.

## Conventions

- **Branches.** Work merges into `dev`, which carries the current development version. `main` holds the latest release, and moves to `dev` only when `dev`'s CI is green. Pull requests target `dev`.
- **Options with several values.** Any option, in SPIT or the runner, that can take several values accepts a comma-separated list and can also be repeated, and both mean the same.
- **Versions.** SPIT and its runner share one version, `0.MINOR.PATCH`.
  - Every pull request merged into `dev` advances the version from the current `dev`, regardless of the version on `main` or earlier bumps since a release. The unit is one pull request, not each intermediate commit. Coordinated pull requests for the same change in companion repositories share one bump.
  - A breaking change raises `MINOR` and sets `PATCH` to 0. That is a change that makes something accepted by the current `dev` stop working or mean something else: syntax a pipeline or recipe uses, the `.spitdag` format, a command's options or output that scripts read, or the runner's state. Each breaking pull request raises `MINOR`, even when an earlier one already did so.
  - The runner reads every state version it has released, and rewrites an earlier file at the current version, so a state format change never makes a user rerun a dataset. A commit that drops a version says why. The version still moves as above.
  - Every compatible change raises `PATCH`, including fixes, additions, refactors, tests and documentation.
  - `release/bump.py patch` (or `minor`, or an exact version) updates `VERSION` and `runner/pyproject.toml`. Refresh the bump against current `dev` before merging; two separate pull requests cannot reuse a version. Companion repositories are coordinated only when included in the user's scope.
- **Releases.** A release publishes the version already tested on `dev`, without another version bump. When `dev`'s CI is green, move `main` to `dev`, tag `main` with an annotated `v<version>` tag for each repository included in the release, and publish a GitHub release for the tag with short notes: what broke, then what was added and fixed. A release-only promotion is not another development change.
- **Language changes need not preserve old syntax during rapid development.** Choose one coherent way to express a concept. When a better design replaces a keyword, rule or file form, remove the old form rather than keeping an alias or deprecation path by default. Update the parser, diagnostics, examples, fixtures, stored outputs, user guide and companion tools in the same work, and explain the change to users. Preserve compatibility only when the change has a specific, documented reason to require it.
- **Issues.** Bugs, feature requests and work left for later go in the GitHub issue tracker, one issue each, not in a report's or a plan's list of next steps. A report or commit that leaves work undone links its issues. A pull request names each issue it fixes with "Fixes #N". GitHub closes an issue only when the pull request merges into the default branch: here that is `dev`, so the issue closes on merge; in spit-vscode it is `main`, so close the issue by hand once the pull request merges into `dev`. A fix in a companion repository names the issue in full, as "Fixes eclnz/spit#N".
- **Themes.** Open issues that change the same code or contracts are grouped under an issue labelled `tracking`, as its sub-issues; `gh issue list --label tracking` lists them, and the pinned one lists the themes. Before starting an issue, read its parent with `gh issue view`: it gives the order within the theme and what clashes with other themes, and a "blocked by" link marks an issue to finish first. Work on one theme at a time where the parent says themes clash. A new issue that belongs to a theme becomes its sub-issue.
- **Commit messages.** The title is a plain sentence, such as "Replace skip with drop, which names the groups it removes". Then prose saying what was wrong and what changed, then the co-author and session trailers.
- **No model names** in files pushed to the repository.
