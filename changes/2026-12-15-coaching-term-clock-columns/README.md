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

## Target and objects (to be confirmed by the coordinator at preflight)
DWH warehouse, schema `ba_reporting`. Live serving path (verified read-only 2026-12-15):

- `ba_reporting.vwBACoachingClientSummary` = `SELECT * FROM ba_reporting.BACoachingClientSummary` (wrapper, **unchanged**)
- `ba_reporting.BACoachingClientSummary` = materialized table read by the Direct Lake model (**4 columns added**)
- `ba_reporting.vwBACoachingClientSummary_logic` = computation view (**replaced**: live definition + 4 appended columns)

The canonical definition is `sql/views/ba_reporting.vwBACoachingClientSummary_logic.sql`. It was
rebuilt from the live definition, not from the older root `vwBACoachingClientSummary.sql` (that
file is back to its `main` content in this PR).

## Changes from the first revision (review of commit 915b126)
1. Targets the live path (table + logic view, wrapper kept) instead of the wrapper alone.
2. Keeps `COALESCE(a.CustomerContactName, dc.BusinessOwnerName)`; verify A3 checks no contact name is lost.
3. Term clock now follows the six-month anniversary (`TermEndDate`), not `DATEDIFF(MONTH)` calendar boundaries.
4. Pace labels preserved exactly as live: no Delivered / over-10-hour exclusion is added.
5. This change folder.

## Term-clock rules
- As-of date is `CAST(GETDATE() AS date)`; term end is `CAST(DATEADD(MONTH,6,IntroEmailDate) AS date)`.
- The term runs **through** the end date (inclusive), consistent with `IsInGracePeriod` (`GETDATE() > TermEndDate`).
- Remaining time is whole months **rounded up**: `1 month left` means one month or less (including the end date itself).
- Future intro date: capped at 6 months, `2+ months left`.
- NULL when Cancelled / Discontinued / Delivered, or no intro date. `EnrollmentState` is never NULL.
- `HoursUsageStatus` is NULL only for Cancelled / Discontinued.
- Ten deterministic boundary cases are in `verify.sql` (A7).

Known, intended difference: legacy `LifecycleStatus` can disagree with the new clock near month
boundaries (a read-only run on 2026-12-15 found 4 of 224 lines: 3 legacy "Term Overdue" are still
inside the term, 1 legacy "Approaching Term End" has 2+ months left). Legacy is left as is.

## Dependency / execution order
1. `ALTER TABLE` add the 4 nullable columns (forward.sql step 1).
2. `CREATE OR ALTER VIEW ba_reporting.vwBACoachingClientSummary_logic` (step 2). New columns are last, matching the table order.
3. Run the existing materialization/refresh job so the table is repopulated (not in this script).
4. Refresh the semantic model schema (done by the report owner afterwards in Power BI online; no TMDL edits).

## Open questions for Sai (blocking)
- **Which job/notebook/pipeline materializes `BACoachingClientSummary`, and who owns it?** Its write
  pattern (INSERT ... SELECT *, CTAS/drop-recreate, or column list) decides whether step 1 is required
  and whether it needs changes. If it recreates the table from the logic view, step 1 can be dropped.
- Does the wrapper `SELECT *` view need a re-create to expose the new columns on this warehouse? (Not
  needed by the model, which reads the table.) Not included unless you ask.
- Any other consumers of `_logic`/the table besides `vwIncentiveEligibleHours_logic` (the full
  workspace dependency scan timed out in review).
- Is DROP COLUMN available on this warehouse for rollback?

## Impact and baseline
Baselines are the B-queries in `verify.sql` (grain, contact-name count, pace-label count, total hours,
lifecycle distribution). Keep outputs private; the repository is public.

## Acceptance criteria
- Table and logic view row count and distinct coaching codes unchanged and equal to baseline.
- `CustomerContactName` populated count unchanged; A3 = 0.
- `HoursStatusLabel` populated count and `LifecycleStatus` distribution unchanged.
- Four new columns exist in the table and logic view; A4 mismatches = 0 after refresh.
- A5 checks all return 0; A7 returns PASS for all ten cases.

## Rollback
`rollback.sql` restores the live definition (its length matches the captured live text exactly, apart from CREATE vs CREATE OR ALTER and the trailing semicolon; coordinator should diff it against live at preflight) and drops
the four columns. Risks: derived data in the new columns is discarded; if the model was already
refreshed with the new columns, remove them from the model first. See header of the file.

## Approval
Coordinator preflight and exact target, Sai's explicit write approval for each write, one deployment
at a time, head-SHA-guarded merge after verified live behavior. No Fabric writes were made by the author.
