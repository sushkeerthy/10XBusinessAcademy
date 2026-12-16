-- verify.sql  (READ-ONLY, schema-independent: references only the 52 existing columns)
-- Run by apply_change BEFORE forward, AFTER forward (before the table is repopulated), and around
-- rollback; run it manually after the step 3 refresh. Post-refresh checks of the new columns are in
-- verify_post_refresh.sql. Keep result output private (public repo).
-- Every check is its own GO batch: apply_change records only the first result set of a batch.
-- For manual runs, execute one batch at a time (the read-only query tool does not split on GO).
--
-- PASS criteria: V0 = 0; V1 duplicate-key query returns no rows; V2 all four counts = 0;
-- V3 both counts = 0; V4 recorded privately (see README acceptance criteria); V5 both queries run;
-- V6 all rows PASS.

-- V0 as-of gate: the table must have been materialized on the same (UTC) day as this check.
-- If > 0, rerun the refresh job first; date-dependent comparisons below are not meaningful otherwise.
SELECT COUNT(*) AS v0_stale_asof_rows
FROM ba_reporting.BACoachingClientSummary t
JOIN ba_reporting.vwBACoachingClientSummary_logic l ON l.BusinessAcademyCoachingCode = t.BusinessAcademyCoachingCode
WHERE ISNULL(t.ExpectedHoursAtThisPoint,-1) <> ISNULL(l.ExpectedHoursAtThisPoint,-1);
GO

-- V1 grain: row count / distinct coaching codes on both objects, and duplicate keys (expect no rows)
SELECT 'table' AS src, COUNT(*) AS n, COUNT(DISTINCT BusinessAcademyCoachingCode) AS codes FROM ba_reporting.BACoachingClientSummary
UNION ALL SELECT 'logic', COUNT(*), COUNT(DISTINCT BusinessAcademyCoachingCode) FROM ba_reporting.vwBACoachingClientSummary_logic;
GO
SELECT BusinessAcademyCoachingCode, COUNT(*) AS n FROM ba_reporting.BACoachingClientSummary GROUP BY BusinessAcademyCoachingCode HAVING COUNT(*) > 1;
GO

-- V2 served table vs logic view, existing 52 columns, BOTH directions (EXCEPT treats NULLs as equal and
-- also catches keys present on only one side). Expect 0 and 0, plus the key-set checks 0 and 0.
SELECT COUNT(*) AS v2_table_minus_logic FROM (
  SELECT BusinessAcademyCoachingCode,
    BusinessAcademyCoachingID,
    CustomerCode,
    CustomerName,
    CustomerContact,
    CustomerContactName,
    CoachingType,
    CoachingTypeName,
    CoachingStatus,
    CoachingStatusName,
    IntroCallDate,
    CoachingEndDate,
    IntroEmailDate,
    ContractStartDate,
    CoachingIntakeStatusName,
    DealSourceName,
    CoachEmployeeCode,
    CoachName,
    LineRank,
    TotalLinesForCombo,
    TrueHoursUsed,
    TrueHoursRemaining,
    OverageHours,
    IsOverage,
    CustomerTotalHoursUsed,
    TotalCallsLogged,
    HubHours,
    HistoricalHours,
    LastSessionDate,
    LastHubSessionDate,
    LastHistoricalSessionDate,
    DataSource,
    HasDuplicateLines,
    TermEndDate,
    GracePeriodEndDate,
    IsInGracePeriod,
    IsTermExpired,
    ExpectedHoursAtThisPoint,
    IsOnPace,
    LifecycleStatus,
    HoursStatusSort,
    HoursStatusLabel,
    RenewalCount,
    IsUpsell,
    OnlineBAStatus,
    OnlineKickoffDate,
    OnlineRenewalDate,
    OnlineLostDate,
    OnlineHoldDate,
    LSMName,
    OnlineSeats,
    OnlineCompedSeats FROM ba_reporting.BACoachingClientSummary
  EXCEPT
  SELECT BusinessAcademyCoachingCode,
    BusinessAcademyCoachingID,
    CustomerCode,
    CustomerName,
    CustomerContact,
    CustomerContactName,
    CoachingType,
    CoachingTypeName,
    CoachingStatus,
    CoachingStatusName,
    IntroCallDate,
    CoachingEndDate,
    IntroEmailDate,
    ContractStartDate,
    CoachingIntakeStatusName,
    DealSourceName,
    CoachEmployeeCode,
    CoachName,
    LineRank,
    TotalLinesForCombo,
    TrueHoursUsed,
    TrueHoursRemaining,
    OverageHours,
    IsOverage,
    CustomerTotalHoursUsed,
    TotalCallsLogged,
    HubHours,
    HistoricalHours,
    LastSessionDate,
    LastHubSessionDate,
    LastHistoricalSessionDate,
    DataSource,
    HasDuplicateLines,
    TermEndDate,
    GracePeriodEndDate,
    IsInGracePeriod,
    IsTermExpired,
    ExpectedHoursAtThisPoint,
    IsOnPace,
    LifecycleStatus,
    HoursStatusSort,
    HoursStatusLabel,
    RenewalCount,
    IsUpsell,
    OnlineBAStatus,
    OnlineKickoffDate,
    OnlineRenewalDate,
    OnlineLostDate,
    OnlineHoldDate,
    LSMName,
    OnlineSeats,
    OnlineCompedSeats FROM ba_reporting.vwBACoachingClientSummary_logic) z;
GO
SELECT COUNT(*) AS v2_logic_minus_table FROM (
  SELECT BusinessAcademyCoachingCode,
    BusinessAcademyCoachingID,
    CustomerCode,
    CustomerName,
    CustomerContact,
    CustomerContactName,
    CoachingType,
    CoachingTypeName,
    CoachingStatus,
    CoachingStatusName,
    IntroCallDate,
    CoachingEndDate,
    IntroEmailDate,
    ContractStartDate,
    CoachingIntakeStatusName,
    DealSourceName,
    CoachEmployeeCode,
    CoachName,
    LineRank,
    TotalLinesForCombo,
    TrueHoursUsed,
    TrueHoursRemaining,
    OverageHours,
    IsOverage,
    CustomerTotalHoursUsed,
    TotalCallsLogged,
    HubHours,
    HistoricalHours,
    LastSessionDate,
    LastHubSessionDate,
    LastHistoricalSessionDate,
    DataSource,
    HasDuplicateLines,
    TermEndDate,
    GracePeriodEndDate,
    IsInGracePeriod,
    IsTermExpired,
    ExpectedHoursAtThisPoint,
    IsOnPace,
    LifecycleStatus,
    HoursStatusSort,
    HoursStatusLabel,
    RenewalCount,
    IsUpsell,
    OnlineBAStatus,
    OnlineKickoffDate,
    OnlineRenewalDate,
    OnlineLostDate,
    OnlineHoldDate,
    LSMName,
    OnlineSeats,
    OnlineCompedSeats FROM ba_reporting.vwBACoachingClientSummary_logic
  EXCEPT
  SELECT BusinessAcademyCoachingCode,
    BusinessAcademyCoachingID,
    CustomerCode,
    CustomerName,
    CustomerContact,
    CustomerContactName,
    CoachingType,
    CoachingTypeName,
    CoachingStatus,
    CoachingStatusName,
    IntroCallDate,
    CoachingEndDate,
    IntroEmailDate,
    ContractStartDate,
    CoachingIntakeStatusName,
    DealSourceName,
    CoachEmployeeCode,
    CoachName,
    LineRank,
    TotalLinesForCombo,
    TrueHoursUsed,
    TrueHoursRemaining,
    OverageHours,
    IsOverage,
    CustomerTotalHoursUsed,
    TotalCallsLogged,
    HubHours,
    HistoricalHours,
    LastSessionDate,
    LastHubSessionDate,
    LastHistoricalSessionDate,
    DataSource,
    HasDuplicateLines,
    TermEndDate,
    GracePeriodEndDate,
    IsInGracePeriod,
    IsTermExpired,
    ExpectedHoursAtThisPoint,
    IsOnPace,
    LifecycleStatus,
    HoursStatusSort,
    HoursStatusLabel,
    RenewalCount,
    IsUpsell,
    OnlineBAStatus,
    OnlineKickoffDate,
    OnlineRenewalDate,
    OnlineLostDate,
    OnlineHoldDate,
    LSMName,
    OnlineSeats,
    OnlineCompedSeats FROM ba_reporting.BACoachingClientSummary) z;
GO
SELECT COUNT(*) AS v2_keys_only_in_table FROM ba_reporting.BACoachingClientSummary t
WHERE NOT EXISTS (SELECT 1 FROM ba_reporting.vwBACoachingClientSummary_logic l WHERE l.BusinessAcademyCoachingCode = t.BusinessAcademyCoachingCode);
GO
SELECT COUNT(*) AS v2_keys_only_in_logic FROM ba_reporting.vwBACoachingClientSummary_logic l
WHERE NOT EXISTS (SELECT 1 FROM ba_reporting.BACoachingClientSummary t WHERE t.BusinessAcademyCoachingCode = l.BusinessAcademyCoachingCode);
GO

-- V3 contact-name fallback, per key, against the SOURCE rule COALESCE(coaching contact, MDM owner).
-- Expect 0 for the served table and 0 for the logic view (catches loss of the owner fallback).
WITH src AS (
  SELECT d.BusinessAcademyCoachingCode,
         COALESCE(d.CustomerContactName, dc.BusinessOwnerName) AS expected_name
  FROM dbo.DimBusinessAcademyCoaching d
  LEFT JOIN dbo.DimCustomer dc
    ON d.Customer COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8 = dc.CustomerCode COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8)
SELECT 'table' AS obj, COUNT(*) AS v3_name_mismatches
FROM ba_reporting.BACoachingClientSummary t JOIN src s ON s.BusinessAcademyCoachingCode = t.BusinessAcademyCoachingCode
WHERE ISNULL(t.CustomerContactName,'~') <> ISNULL(s.expected_name,'~')
UNION ALL
SELECT 'logic', COUNT(*)
FROM ba_reporting.vwBACoachingClientSummary_logic l JOIN src s ON s.BusinessAcademyCoachingCode = l.BusinessAcademyCoachingCode
WHERE ISNULL(l.CustomerContactName,'~') <> ISNULL(s.expected_name,'~');
GO

-- V4 precision-preserving baselines for the served table (compare across phases; do not cast to int)
SELECT COUNT(*) AS n_rows,
       SUM(TrueHoursUsed) AS sum_true_hours_used,
       SUM(TrueHoursRemaining) AS sum_true_hours_remaining,
       SUM(OverageHours) AS sum_overage_hours,
       COUNT(CustomerContactName) AS contact_name_populated,
       COUNT(HoursStatusLabel) AS hours_status_label_populated
FROM ba_reporting.BACoachingClientSummary;
GO
SELECT LifecycleStatus, COUNT(*) AS n FROM ba_reporting.BACoachingClientSummary GROUP BY LifecycleStatus ORDER BY 1;
GO
SELECT HoursStatusLabel, COUNT(*) AS n FROM ba_reporting.BACoachingClientSummary GROUP BY HoursStatusLabel ORDER BY 1;
GO

-- V5 dependents of the served table still execute (the wrapper is SELECT * FROM the table, and
-- vwIncentiveEligibleHours_logic reads the wrapper). Pass = both queries return a row without error.
SELECT COUNT(*) AS v5_wrapper_rows FROM ba_reporting.vwBACoachingClientSummary;
GO
SELECT COUNT(*) AS v5_incentive_logic_rows FROM ba_reporting.vwIncentiveEligibleHours_logic;
GO

-- V6 deterministic boundary cases (synthetic; expected value in the last column must equal result)
WITH t AS (
  SELECT * FROM (VALUES
    ('B1 end date minus 20d',  '2026-06-30','2026-12-10','1 month left',  1),
    ('B2 on end date',         '2026-06-30','2026-12-30','1 month left',  1),
    ('B3 day after end',       '2026-06-30','2026-12-31','Term ended',    0),
    ('B4 future intro date',   '2027-01-01','2026-12-31','2+ months left',6),
    ('B5 exactly 2 months',    '2026-06-15','2026-10-15','2+ months left',2),
    ('B6 2 months minus 1d',   '2026-06-15','2026-10-16','2+ months left',2),
    ('B7 exactly 1 month',     '2026-06-15','2026-11-15','1 month left',  1),
    ('B8 1 month minus 1d',    '2026-06-15','2026-11-16','1 month left',  1),
    ('B9 intro today',         '2026-12-10','2026-12-10','2+ months left',6),
    ('B10 Jan 31 -> Feb 28',   '2026-08-31','2027-01-15','2+ months left',2)
  ) v(label,intro,asof,expected_clock,expected_months)
), d AS (SELECT *, CAST(asof AS date) AsOfDay, CAST(DATEADD(MONTH,6,CAST(intro AS date)) AS date) TermEndDay FROM t),
k AS (SELECT *, DATEDIFF(MONTH,AsOfDay,TermEndDay) b FROM d),
c AS (SELECT *, CASE WHEN DATEADD(MONTH,b-1,AsOfDay)>=TermEndDay THEN b-1 WHEN DATEADD(MONTH,b,AsOfDay)>=TermEndDay THEN b ELSE b+1 END m FROM k),
r AS (SELECT *, CASE WHEN AsOfDay>TermEndDay THEN 'Term ended' WHEN m>=2 THEN '2+ months left' ELSE '1 month left' END got_clock,
        CASE WHEN AsOfDay>TermEndDay THEN 0 ELSE LEAST(6,GREATEST(1,m)) END got_months FROM c)
SELECT label, expected_clock, got_clock, expected_months, got_months,
       CASE WHEN expected_clock=got_clock AND expected_months=got_months THEN 'PASS' ELSE 'FAIL' END AS result
FROM r ORDER BY label;
GO
