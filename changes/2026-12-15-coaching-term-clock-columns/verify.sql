-- verify.sql  (READ-ONLY). Run the BEFORE block before forward.sql, the AFTER block after the
-- refresh job has repopulated the table. Compare results to the acceptance criteria in README.md.
-- Keep result output out of GitHub (public repo).

-- ===== BEFORE (baseline; run first and save privately) =====
-- B1 grain: rows and distinct coaching codes, live table vs logic view
SELECT 'table' AS src, COUNT(*) AS n, COUNT(DISTINCT BusinessAcademyCoachingCode) AS codes FROM ba_reporting.BACoachingClientSummary
UNION ALL
SELECT 'logic', COUNT(*), COUNT(DISTINCT BusinessAcademyCoachingCode) FROM ba_reporting.vwBACoachingClientSummary_logic;

-- B2 existing outputs that must NOT change: contact-name fallback, pace labels, lifecycle
SELECT 'contact_name_populated' AS metric, COUNT(CustomerContactName) AS v FROM ba_reporting.vwBACoachingClientSummary_logic
UNION ALL SELECT 'hours_status_label_populated', COUNT(HoursStatusLabel) FROM ba_reporting.vwBACoachingClientSummary_logic
UNION ALL SELECT 'total_allocated_hours', CAST(SUM(TrueHoursUsed) AS int) FROM ba_reporting.vwBACoachingClientSummary_logic;
SELECT LifecycleStatus, COUNT(*) AS n FROM ba_reporting.vwBACoachingClientSummary_logic GROUP BY LifecycleStatus ORDER BY 1;
SELECT HoursStatusLabel, COUNT(*) AS n FROM ba_reporting.vwBACoachingClientSummary_logic GROUP BY HoursStatusLabel ORDER BY 1;

-- ===== AFTER =====
-- A1 new columns exist on table and logic view (expect 4 rows each)
SELECT 'table' AS obj, name FROM sys.columns WHERE object_id = OBJECT_ID('ba_reporting.BACoachingClientSummary')
  AND name IN ('MonthsLeftInTerm','TermClockStatus','HoursUsageStatus','EnrollmentState')
UNION ALL
SELECT 'logic', name FROM sys.columns WHERE object_id = OBJECT_ID('ba_reporting.vwBACoachingClientSummary_logic')
  AND name IN ('MonthsLeftInTerm','TermClockStatus','HoursUsageStatus','EnrollmentState');

-- A2 existing outputs identical to the B2 baseline (same counts; contact names not lost)
SELECT 'contact_name_populated' AS metric, COUNT(CustomerContactName) AS v FROM ba_reporting.vwBACoachingClientSummary_logic
UNION ALL SELECT 'hours_status_label_populated', COUNT(HoursStatusLabel) FROM ba_reporting.vwBACoachingClientSummary_logic
UNION ALL SELECT 'total_allocated_hours', CAST(SUM(TrueHoursUsed) AS int) FROM ba_reporting.vwBACoachingClientSummary_logic;
SELECT LifecycleStatus, COUNT(*) AS n FROM ba_reporting.vwBACoachingClientSummary_logic GROUP BY LifecycleStatus ORDER BY 1;

-- A3 invariant: no populated contact name became NULL (expect 0)
SELECT COUNT(*) AS lost_contact_names
FROM ba_reporting.vwBACoachingClientSummary_logic l
JOIN dbo.DimBusinessAcademyCoaching d ON d.BusinessAcademyCoachingCode = l.BusinessAcademyCoachingCode
WHERE d.CustomerContactName IS NOT NULL AND l.CustomerContactName IS NULL;

-- A4 table matches logic view for the new columns after refresh (expect 0 mismatches)
SELECT COUNT(*) AS mismatches
FROM ba_reporting.BACoachingClientSummary t
JOIN ba_reporting.vwBACoachingClientSummary_logic l ON l.BusinessAcademyCoachingCode = t.BusinessAcademyCoachingCode
WHERE ISNULL(t.TermClockStatus,'~') <> ISNULL(l.TermClockStatus,'~')
   OR ISNULL(t.HoursUsageStatus,'~') <> ISNULL(l.HoursUsageStatus,'~')
   OR ISNULL(t.EnrollmentState,'~') <> ISNULL(l.EnrollmentState,'~')
   OR ISNULL(t.MonthsLeftInTerm,-1) <> ISNULL(l.MonthsLeftInTerm,-1);

-- A5 NULL rules (expect 0 rows in each)
SELECT 'clock set on inactive/delivered/no-intro' AS chk, COUNT(*) AS n FROM ba_reporting.vwBACoachingClientSummary_logic
WHERE TermClockStatus IS NOT NULL AND (CoachingStatusName IN ('Cancelled','Discontinued','Delivered') OR IntroEmailDate IS NULL)
UNION ALL
SELECT 'hours usage set on cancelled/discontinued', COUNT(*) FROM ba_reporting.vwBACoachingClientSummary_logic
WHERE HoursUsageStatus IS NOT NULL AND CoachingStatusName IN ('Cancelled','Discontinued')
UNION ALL
SELECT 'term ended while end date not passed', COUNT(*) FROM ba_reporting.vwBACoachingClientSummary_logic
WHERE TermClockStatus = 'Term ended' AND CAST(GETDATE() AS date) <= CAST(TermEndDate AS date);

-- A6 status mapping vs legacy LifecycleStatus (review; differences are expected only where legacy
-- DATEDIFF(MONTH) calendar-boundary counting disagrees with the anniversary rule)
SELECT LifecycleStatus, TermClockStatus, HoursUsageStatus, COUNT(*) AS n
FROM ba_reporting.vwBACoachingClientSummary_logic GROUP BY LifecycleStatus, TermClockStatus, HoursUsageStatus ORDER BY 1,2,3;

-- A7 deterministic boundary cases (synthetic; expected value in the last column must equal result)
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
