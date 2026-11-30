# Usability study

Can someone who has only the `spit` binary and its guide turn a pipeline problem into a correct plan, and how much does it cost them? To find out, we gave AI agents realistic tasks with nothing else: no source, no examples, no tests. We graded their plans against answer keys and logged every `spit` call they made.

The first round's findings are in `rounds/1/README.md` in [`rounds.zip`](rounds.zip), written as a backlog of bugs, features and gaps in the guide. Every item has been resolved. The designs that answered them, and the roadmap they were built in, were plans under `usability/design/`. They were deleted when the work merged, and `git log -- usability/design` finds them. This page describes how the study was run, what came out, and how to run it again.

A second study, [`researcher/`](researcher/README.md), runs SPIT and spit-bash end to end through a researcher's history of changes to a real dataset, and checks each run.

## Rounds

The rounds are archived in [`rounds.zip`](rounds.zip), so their records do not weigh on the repository. Each round is a folder in it, holding its report as `README.md` and its runs under `results/`, one folder per run. Unpack it with `python3 usability/harness/archive.py unpack usability/rounds.zip <folder>`, or any unzip tool. The files it replaced are in the git history too: `git log -- usability/rounds`.

| Round | Report in `rounds.zip` | What it tested |
| --- | --- | --- |
| 1 | `rounds/1/README.md` | The first study: 14 plans, and the findings backlog |
| 2 | `rounds/2/README.md` | The same scenarios with the new guide, plus two variants: 18 plans |
| Pilot | `rounds/2-pilot/README.md` | The repaired guide and walkthroughs before Phase 5, in the earlier language: 12 plans |
| 3 | `rounds/3/README.md` | The settled language after Phase 5: 12 plans |
| 4 | `rounds/4/README.md` | A small check of the paths work: 3 plans |
| 5 | `rounds/5/README.md` | Every scenario twice, with the s2 follow-up: 16 trials; only the participants' difficulties were kept |
| 6 | `rounds/6/README.md` | s7-air end to end: three participants build and run an analysis with spit-bash, with reviews, and with every command of both tools |
| 7 | `rounds/7/README.md` | The D15 syntax with the OCaml compiler on s7-air's review variant; the runner's review revisions through a move, a correction and its withdrawal; and a review of both command lines |

## Scenarios

The scenarios are archived in [`harness/scenarios.zip`](harness/scenarios.zip): each is a folder holding its brief, its dataset and its answer keys. The harness scripts unpack it themselves. Each scenario has a brief written in the user's terms: what to produce and the exact command for each step, but never SPIT syntax. Each has a small dataset with deliberate irregularities, and an answer key: a reference pipeline and the `.spitdag` it resolves to.

| Scenario | Task | Irregularities | Tests | Jobs |
| --- | --- | --- | --- | --- |
| s1-logs | Daily server logs → digests → weekly report per server → fleet report | A server misses a day; rotated, compressed and notes files | `many`/`vary`, path rules, scanning | 24 |
| s2-cohort | BIDS fMRI cohort: motion correction, brain extraction, coregistration, session and subject averages | A subject with one session to exclude; a session with an extra run; JSON sidecars | Recipes, `discover`, `drop` | 41 |
| s2 follow-up | Change request to the s2 agent: a new subject, a QC step, and one corrupted run to exclude | The raw file must stay in place | Cost of change | 60 |
| s3-sweep | Models × configs × per-config seeds → train, evaluate, summarise, leaderboards | Uneven seed sets; a single test set | `each` then `vary`, a source with no dimensions | 41 |
| s4-sensors | Calibrate readings, compare with a baseline, one report per station | Only calibration revision 3 may be used; baselines filed under different dates | `where`, `same`, `many` beside `one` | 19 |
| s5-survey | Survey panel in ingest, model and publish phases | Waves 1, 2 and 10; a backup file | Stages, two outputs, `verify`, numeric order | 20 |
| s6-diagnose | An inherited pipeline whose run fails: find every cause, then plan without the broken stores | One store with one week, one price list named `S07.json`, one missing | `artifacts`, error messages, `drop` | 22 |
| s7-air | An air-quality network: write the pipeline and its scripts, and run them with spit-bash. Variants add three human reviews, or twelve events that call for every command of both tools | A missing day, a backup copy, a station with no calibration, maintenance days; stuck sensors and a corrupt file in the later variants | The whole workflow, spit-bash, reviews | 40, 73, 142 as built |

Commands and output paths are fixed by each brief, so a correct plan is unique up to naming. The [grader](harness/grade.py) compares the multiset of each job's expanded command line, and its verify lines, with the key. Product names, job ids and path rules do not matter.

## Setup

- **What each agent had.** A sandbox holding the dataset, the brief, a guide (the [guide](../docs/guide/first-run.md) followed by the language manual, then `docs/language-reference.md`, built by [`build_guide.py`](harness/build_guide.py)), a report questionnaire, and `bin/spit`.
- **The wrapper.** `bin/spit` is a [wrapper](harness/shim.sh) that logs each call's arguments, output and exit code, with a snapshot of every `.spit`/`.spitin`/`.spitout` file at that moment.
- **Isolation.** Agents were told to stay inside their sandbox. Each transcript was audited afterwards for any access to the repository, the answer keys, another sandbox, or the web. None was found.
- **Models and runs.** Each scenario ran twice, each time in a fresh agent: once on a larger model (runs tagged `a`) and once on a smaller, faster one (runs tagged `b`), the latter standing in for a less capable reader. The s2 follow-up was sent to the same two agents after they finished, so they kept their earlier context, as a real user would.
- **Reports.** Agents answered the questionnaire in [`REPORT.md`](harness/REPORT.md). Where the agent tool would not let them write that file, they returned their answers as text, condensed into `notes.md` in each run's folder.

## Results: round 1

All 14 plans matched their keys exactly. No agent was confident and wrong: every agent rated its confidence 4 or 5, and every one was right.

| Scenario | Run a (larger model): jobs, `spit` calls | Run b (smaller model): jobs, `spit` calls |
| --- | --- | --- |
| s1-logs | 24/24, 9 | 24/24, 8 |
| s2-cohort | 41/41, 8 | 41/41, 6 |
| s2 follow-up | 60/60, +11 | 60/60, +18 |
| s3-sweep | 41/41, 10 | 41/41, 10 |
| s4-sensors | 19/19, 8 | 19/19, 9 |
| s5-survey | 20/20, 8 | 20/20, 5 |
| s6-diagnose | 22/22 and all 3 causes, 11 | 22/22 and all 3 causes, 20 |

Because the plans were all correct, the useful results are in the friction. That means the errors agents hit, the guesses they recorded, and the time the s2 follow-up took: excluding one run took each agent longer than the rest of the change request combined. See the round 1 findings, `rounds/1/README.md` in `rounds.zip`.

Each run's folder under `rounds/1/results/` in `rounds.zip` holds:

- the pipeline and recipe files the agent wrote;
- its report (`REPORT.md`, or `notes.md` condensed from its reply);
- `ANSWER.md` for s6;
- `result.json`, with the grade, every `spit` call's diagnostics and the audit. For s2, the follow-up has its own `followup-notes.md` and `followup-result.json`.

### Limits

- **Every scenario was designed to be solvable,** and the briefs pin commands and output paths. A perfect pass rate therefore overstates ease of use. Scenario 3 was changed to two levels of rollup because one step cannot aggregate over two dimensions (F9 in the round 1 findings).
- **Agents read the whole 470-line guide before starting.** A person skimming it would likely hit more of the guide gaps listed in the round 1 findings.
- **One agent reported a garbled `note: Job 1` line.** The wrapper's logging caused it, not SPIT, and it is left out of the findings.

## Results: round 2

The second-round report, `rounds/2/README.md` in `rounds.zip`, covers 18 trials, including the single-leaderboard and vague-brief variants. All 18 plans matched their keys; it records the participants' reported friction and the limits of comparison with round 1.

## Results: rounds 3 and 4

The third-round report, `rounds/3/README.md` in `rounds.zip`, covers 12 plans after Phase 5. The fourth-round report, `rounds/4/README.md`, is a small, low-cost check of the paths work: three plans, all correct.

## Results: round 5

The fifth-round report, `rounds/5/README.md` in `rounds.zip`, covers 16 trials and the two cohort follow-ups. Only each participant's difficulties were archived, in `rounds/5/difficulties.md`, so it gives no grades. It records what the participants asked for, chiefly notes that name the files and sources a plan leaves out and one guide example that joins and collects, and the changes made for them.

## Results: round 6

The sixth-round report, `rounds/6/README.md` in `rounds.zip`, covers three end-to-end runs of s7-air, one per variant. Every run finished, with outputs that match the data. It keeps each participant's notes, report, files, outputs and logged calls, and lists 38 findings, filed as eclnz/spit#440 to #446. The most serious is that a review with evidence lets `spit dag` plan a job whose input is missing, with no command and no error.

## Results: round 7

The seventh-round report, `rounds/7/README.md` in `rounds.zip`, covers three runs. d15-a ran s7-air's review variant end to end in the D15 syntax with the OCaml compiler; its language findings are eclnz/spit#448. air-rev3 took the runner of #447 through a move, a correction and its withdrawal: every verdict held and nothing was judged twice, and a move that took one run per review stage was fixed before #447 merged; the rest is #449. roast-a reviewed both command lines, filed as #450 to #454. Each run keeps its notes, report, files, outputs and logged calls.

## Run it again

The second round also includes two variants: s3-one-board asks for one leaderboard across model and configuration (39 jobs), and s4-vague gives the station task in less prescriptive terms (19 jobs). The s2 follow-up key now uses a recipe with `exclude` so the corrupted raw run stays in place. The other briefs and datasets stay the same, making their results comparable with round 1.

```sh
cargo build --release
usability/harness/rebuild_keys.sh              # every answer key still resolves to the same jobs
usability/harness/make_run.sh s1-logs a        # prints the sandbox path
```

`make_run.sh` builds a sandbox under `SPIT_TRIALS` (default `/tmp/spit-trials`). It keeps the real binary and the call logs under `SPIT_PRIVATE` (default `/tmp/spit-trials-private`), out of the agent's reach. Give an agent this prompt, with the sandbox path filled in:

> Your working folder is `<sandbox>`. Start by reading `<sandbox>/TASK.md` and follow it exactly, including its rules about staying inside that folder. Use absolute paths in every command, since your shell's working directory may reset between commands.

For the s2 follow-up, unpack `harness/scenarios.zip` and copy `scenarios/s2-cohort/addition/sub-06` into the sandbox's `data/` once the agent has finished, save its `plan.spitdag` elsewhere for grading, and send it `scenarios/s2-cohort/followup.md`.

Then grade every run, summarise its calls, and audit its transcript:

```sh
usability/harness/analyze.py runs.json
```

The format of `runs.json` is described at the top of [`analyze.py`](harness/analyze.py). Results go to `SPIT_PRIVATE/results`.

s7-air has no answer key, because the participant designs the pipeline. Build its sandbox with `make_e2e.sh`, choosing the variant:

```sh
cargo build --release
usability/harness/make_e2e.sh review b         # plain, review or commands; prints the sandbox path
```

It installs spit-bash in an environment of its own under `SPIT_PRIVATE`, and gives the sandbox's `bin/spit-bash` the runner's fake Slurm, from `runner/tests/fakeslurm`, on its own PATH. Give the agent the prompt above. Grade by hand: the exclusions and verdicts the data calls for are in `scenarios/s7-air/make_data.py`, and the call logs are under `SPIT_PRIVATE/logs`.

After a change to the resolver or the language, run `rebuild_keys.sh` first. A key that no longer resolves to the same jobs means its scenario needs updating before the next round. `rebuild_keys.sh --write` replaces the stored keys.
