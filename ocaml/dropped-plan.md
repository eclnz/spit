# Flags and dropped identities

Issue #448 item 3. A job can't learn which identities fell out of the analysis, or why, so report scripts read the dataset behind SPIT's back. This plan adds a way to fail data without a review of every artifact, and a way for a command to receive the identities that fell out, with their reasons.

## Decisions

- The recipe says what the dataset is. A plain `exclude:` removes data that was never part of the analysis, and is not reported as dropped.
- Quality decisions are made during the analysis: a flag sheet, a review, a screen, or a collection that falls below its minimum. A recipe's counting rule, as `GROUPS(..., when: COUNT(reading) < 5)`, also drops identities for a reason, and is reported.
- A failed job is an error, not a drop.

## Steps

1. [x] **Flags.** `flag: name` declares a flag, `flag: [name]` attaches it where `review:` can go, and a recipe names its file with `flag name: "qc.csv"`. The sheet has dimension columns and `reason`; each row fails what it names, and anything unlisted passes. The runner never writes or appends rows to it. The DAG marks each review entry with its `kind`, `review` or `flag`, and its version rises to 20.
2. [x] **The `IDENTITIES` port in the compiler.** A third kind of input, next to files and folders: a collection of a product's identities, with no files behind them. An operation declares `name: IDENTITIES`, optionally `IDENTITIES(dims: [...])`; a call passes `IDENTITIES(product[selection], status: kept | dropped)`, all when `status` is left out, matched as a `MANY` input is. The job depends on the product's jobs but reads none of their files. Commands read it with `VALUE(port, dim: d)`, `REASON(port)`, `STATUS(port)` and `AT(port)`, inside `JOIN`, or `LIST(port)` for a CSV of every field. The DAG gives each job its identity ports, with the members the compiler resolved and the product's dimensions, and records the identities a counting rule removed.
3. [x] **The runner fills identity ports.** When it plans, it gives each member its fate: kept, or dropped with a reason and the product where it was dropped, from flags, reviews, screens, collection minimums and counting rules, carried downstream. It keeps the members the port's `status` asks for and writes them into the command, so a change of fate reruns the job.
4. [x] **Guide.** Teach flags as the way to fail data, recipe exclusions for what is not part of the dataset, and `DROPPED` for reports.
