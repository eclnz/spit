# Flags and dropped identities

Issue #448 item 3. A job can't learn which identities fell out of the analysis, or why, so report scripts read the dataset behind SPIT's back. This plan adds a way to fail data without a review of every artifact, and a way for a command to receive the identities that fell out, with their reasons.

## Decisions

- The recipe says what the dataset is. A plain `exclude:` removes data that was never part of the analysis, and is not reported as dropped.
- Quality decisions are made during the analysis: a flag sheet, a review, a screen, or a collection that falls below its minimum. A recipe's counting rule, as `GROUPS(..., when: COUNT(reading) < 5)`, also drops identities for a reason, and is reported.
- A failed job is an error, not a drop.

## Steps

1. [x] **Flags.** `flag: name` declares a flag, `flag: [name]` attaches it where `review:` can go, and a recipe names its file with `flag name: "qc.csv"`. The sheet has dimension columns and `reason`; each row fails what it names, and anything unlisted passes. The runner never writes or appends rows to it. The DAG marks each review entry with its `kind`, `review` or `flag`, and its version rises to 20.
2. [ ] **`DROPPED(product)` in the language and the DAG.** A collection that `JOIN`, `VALUE` and `LIST` accept, of the identities of `product` that fell out, with `reason` and `stage` beside their dimensions. The compiler records the identities a counting rule removed, carried to each product whose dimensions they determine.
3. [ ] **The runner fills `DROPPED`.** At job start it adds flag, review and screen rejections and the members lost below a minimum, each with its reason, carried downstream. The filled-in text is part of the job's work, so a change reruns it.
4. [ ] **Guide.** Teach flags as the way to fail data, recipe exclusions for what is not part of the dataset, and `DROPPED` for reports.
