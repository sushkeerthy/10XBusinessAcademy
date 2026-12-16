# Coaching term-clock and hours-usage columns

## Business intent
The coaching dashboard mixes two ideas under one status: time on the 6-month term and hours used.
Add four columns so the report can show them separately. The existing `LifecycleStatus`,
`HoursStatusSort` and `HoursStatusLabel` outputs are **not changed**.

| New column | Meaning |
| --- | --- |
| `MonthsLeftInTerm` | Months left in the 6-month term, partial month rounds up; 0 once ended; capped at 6 |
| `TermClockStatus` | `2+ months left`, `1 month left`, `Term ended` |
| `HoursUsageStatus` | `Hours remaining`, `Hours used up`, `Over 10 hours` |
| `EnrollmentState` | `In program`, `Cancelled / Discontinued` |

## Target and objects (coordinator confirms exact target at preflight)
DWH warehouse, schema `ba_reporting`. Serving path as found in review (verified read-only 2026-12-15):

- `ba_reporting.vwBACoachingClientSummary` = `SELECT * FROM ba_reporting.BACoachingClientSummary` (wrapper, **unchanged**)
- `ba_reporting.BACoachingClientSummary` = materialized table read by the Direct Lake model (**4 columns added**)
- `ba_reporting.vwBACoachingClientSummary_logic` = computation view (**replaced**: live definition + 4 appended columns)
- **Loader (not owned by this PR):** Information Technology workspace, notebook `BA - Refresh Phase 1 Tables`, run by
  pipeline `DWH - Load BA Phase 1 Tables` (activity `BA - Refresh Delta Tables`). Its `BACoachingClientSummary`
  batch embeds the summary query and does `DELETE` + positional `INSERT INTO ba_reporting.BACoachingClientSummary SELECT ...`
  (52 columns, no column list) inside a transaction with a half-row-count guard. Same-notebook batch
  `IncentiveEligibleHours` reads the summary table by column name (unaffected). We identified a writer, not
  proved it is the only writer.

Canonical definition: `sql/views/ba_reporting.vwBACoachingClientSummary_logic.sql` (built from the live
definition, not the older root `vwBACoachingClientSummary.sql`, which is back to its `main` content).

## Ownership
The notebook/pipeline is an IT-workspace item; the PR author has read-only visibility and no write access.
**Sai to confirm the notebook owner** and who applies the notebook edits. This PR supplies the proposed batch text
only (`notebook/`); it does not change the notebook or pipeline, and nothing here authorizes that.

## Execution order (loader and table schema stay compatible at every step)
1. **Notebook step 1** (`notebook/step1_explicit_column_list.sql`): same batch, but the INSERT lists its 52 target
   columns. Works with the table before and after the new columns exist. Run the job once; run `verify.sql`.
2. **`forward.sql`**: add the 4 nullable columns, `GO`, replace the logic view (alone in its batch), `GO`.
   Run `verify.sql` again (existing outputs unchanged; new columns are NULL in the table so far).
3. **Notebook step 3** (`notebook/step3_load_new_columns.sql`): adds the term-clock CTEs and loads the 4 new columns
   with an explicit 56-column list. Run the job; then `verify.sql` and `verify_post_refresh.sql`.
4. Report owner refreshes the semantic model schema in Power BI online and exposes the 4 fields (no TMDL edits), then re-points the report.

Why step 1 must come first: after step 2 the table has 56 columns, and the existing positional 52-column INSERT
would fail on every scheduled run.

Run `forward.sql` and `rollback.sql` only when no run of `DWH - Load BA Phase 1 Tables` is in progress or scheduled
to start before `apply_change` finishes.

## Rollback order
1. Notebook back to the **step 1** form (explicit 52 columns) so the loader works with either schema.
2. `rollback.sql`: restore the live logic view, `GO`, drop the 4 columns. (Remove the fields from the model first if it was already refreshed.)
3. Only after the columns are dropped may the original positional notebook be restored.
`DROP COLUMN` support and the exact syntax are confirmed against the real target at preflight.

## Term-clock rules
- As-of date is `CAST(GETDATE() AS date)`; term end is `CAST(DATEADD(MONTH,6,IntroEmailDate) AS date)`.
- The term runs **through** the end date (inclusive). Remaining time is whole months rounded **up**; `1 month left` means one month or less, including the end date itself.
- Future intro date: capped at 6 months, `2+ months left`.
- NULL when Cancelled / Discontinued / Delivered, or no intro date. `EnrollmentState` is never NULL.
  `HoursUsageStatus` is NULL only for Cancelled / Discontinued.
- Existing `IsInGracePeriod` compares a timestamp with `TermEndDate` at midnight, so on the end date itself it can read TRUE
  while this date-based clock still says `1 month left`. Legacy outputs are intentionally unchanged.
- Legacy `LifecycleStatus` uses `DATEDIFF(MONTH)` calendar boundaries and can disagree with the new clock near month
  boundaries; it is left as is. Ten deterministic boundary cases are in `verify.sql` (V6).

## Verification (what runs when)
| File | When | Contents |
| --- | --- | --- |
| `verify.sql` | before forward, after forward, around rollback, and again after step 3 | Schema-independent: as-of gate (V0), grain and duplicate keys (V1), served table vs logic view on the 52 existing columns in both directions and key sets (V2), per-key contact-name fallback against the source rule (V3), precision-preserving totals and distributions (V4), dependent views still execute (V5), synthetic boundary cases (V6). |
| `verify_post_refresh.sql` | once, after step 3 and a successful refresh | New columns exist, served table vs logic view on all 56 columns both directions, NULL rules, no early `Term ended`, mapping review (P1-P5). |

Every check is its own `GO` batch, because `apply_change` records only the first result set of each batch.
For manual runs, execute one batch at a time; the read-only query tool sends a single batch and does not split on `GO`.

Clock columns are frozen at materialization time while the logic view recomputes them, so V0 gates the comparisons:
if the table was materialized on an earlier UTC day, rerun the refresh before judging any difference. V0 is a proxy
(it compares the day-based `ExpectedHoursAtThisPoint`): a non-zero V0 right after a same-day refresh points to a
regression or a source reload, not staleness. V0-V3 compare the stored table with sources read at query time, so if
`DimBusinessAcademyCoaching`, `DimCustomer` or the call log reloaded after the refresh, refresh again before judging.

## Acceptance criteria
- V0 = 0; no duplicate keys; row count and distinct keys equal between the table and the logic view.
- V2: all four counts 0 in every phase for the 52 existing columns. V3: 0 mismatches for table and view. V5: both queries run.
- V4 totals (hours with full precision, populated contact names, populated pace labels) and distributions identical
  before and after each script within one `apply_change` run. Across refreshes they can move with new source data or
  a new as-of date; explain any change, with V2 and V3 = 0 as the pass condition.
- After step 3: P1 shows 4 columns on each object; P2 all counts 0 over 56 columns; P3 and P4 all 0; V6 all PASS.
- Baseline values are recorded privately by the coordinator; none are stored in this public repository.

## Impact and approvals
Consumers checked so far: `ba_reporting.vwIncentiveEligibleHours_logic` and the notebook's `IncentiveEligibleHours` batch (column-name references only).
Still open: complete downstream dependency coverage (the workspace-wide scan timed out in review).
Coordinator preflight and exact target, Sai's explicit approval for each Fabric write, one deployment at a time,
head-SHA-guarded merge after verified live behavior. No Fabric writes were made by the author.
