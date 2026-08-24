-- =============================================================================
-- PATCH: vwBACoachingClientSummary — Hours Allocation Fix
-- Date:  2026-08-19
-- Bug:   customer_hours CTE rolls up ALL customer hours by CustomerCode only,
--        then both coaching lines (different type/coach) share the same total.
-- Fix:   Aggregate at Customer + CoachingTypeName + Coach grain so each line
--        sees only its own hours.
-- =============================================================================
-- HOW TO APPLY
-- 1. Open vwBACoachingClientSummary in Fabric Data Warehouse / SQL Analytics endpoint
-- 2. Apply each of the three changes below (CHANGE 1, CHANGE 2, CHANGE 3)
-- 3. Run the validation queries at the bottom before deploying
-- =============================================================================


-- ===========================================================================
-- NOTE: "Ellisa Derosa" name normalisation — handled inside coaching_hours
-- ===========================================================================
-- The call log records her as "Ellisa Derosa"; DimBusinessAcademyCoaching
-- stores "Lisa Derosa". The CASE expression in the coaching_hours JOIN (Change 1)
-- normalises the name at query time — no upstream data change required.
--
-- Affected customers (as of 2026-08-19):
--   CV-61419  Emergency Plumbing & Solar   ~10 calls, 8.0 hrs
--   CV-000474 All Pro Property Services   ~14 calls, 7.8 hrs
--   CV-052321 VALOR EQUITY CLAIMS          ~6 calls, 5.5 hrs
--   CV-60952  JJE Trailer Sales & Service  ~6 calls, 5.3 hrs
--   CV-63655  Healthy Families ABQ         ~6 calls, ~3.0 hrs
--   CV-61082  J BELL Services              ~2 calls, 1.8 hrs
--   CV-65769  WIW Roofing                  ~1 call,  1.0 hr


-- ===========================================================================
-- CHANGE 1: Replace the customer_hours CTE with coaching_hours
-- ===========================================================================
-- FIND this CTE (current, broken):
/*
    customer_hours AS (
        SELECT
            CustomerCode,
            SUM(CallHours)    AS TotalHoursUsed,
            COUNT(*)          AS TotalCallsLogged,
            MAX(CallDate)     AS LastSessionDate,
            MAX(CASE WHEN Source = 'Hub'        THEN CallDate END) AS LastHubSessionDate,
            MAX(CASE WHEN Source = 'Historical' THEN CallDate END) AS LastHistoricalSessionDate,
            SUM(CASE WHEN Source = 'Hub'        THEN CallHours ELSE 0 END) AS HubHours,
            SUM(CASE WHEN Source = 'Historical' THEN CallHours ELSE 0 END) AS HistoricalHours
        FROM ba_reporting.vwBACoachingCallLogUnified
        GROUP BY CustomerCode
    )
*/

-- REPLACE WITH (coaching_hours, joins call log to DimBACoaching to get type/coach grain):
/*
    coaching_hours AS (
        SELECT
            u.CustomerCode,
            d.CoachingTypeName,
            d.BusinessAcademyCoachName                              AS CoachName,
            SUM(u.CallHours)                                        AS TotalHoursUsed,
            COUNT(*)                                                AS TotalCallsLogged,
            MAX(u.CallDate)                                         AS LastSessionDate,
            MAX(CASE WHEN u.Source = 'Hub'
                THEN u.CallDate END)                                AS LastHubSessionDate,
            MAX(CASE WHEN u.Source = 'Historical'
                THEN u.CallDate END)                                AS LastHistoricalSessionDate,
            SUM(CASE WHEN u.Source = 'Hub'
                THEN u.CallHours ELSE 0 END)                       AS HubHours,
            SUM(CASE WHEN u.Source = 'Historical'
                THEN u.CallHours ELSE 0 END)                       AS HistoricalHours
        FROM ba_reporting.vwBACoachingCallLogUnified u
        JOIN dbo.DimBusinessAcademyCoaching d
            ON  u.CustomerCode COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
              = d.Customer     COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
            AND CASE u.CoachName
                    WHEN 'Ellisa Derosa' THEN 'Lisa Derosa'
                    ELSE u.CoachName
                END            COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
              = d.BusinessAcademyCoachName COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
        GROUP BY
            u.CustomerCode,
            d.CoachingTypeName,
            d.BusinessAcademyCoachName
    )
*/
-- NOTE: INNER JOIN is intentional — call log rows from coaches no longer assigned
-- to a customer (coach transitions, departed coaches) are correctly excluded.
-- Those historical hours should not count against a new coach's allotment.
-- The CASE on CoachName handles the Ellisa/Lisa Derosa name mismatch inline.


-- ===========================================================================
-- CHANGE 2: Update the hours_allocation JOIN to use all 3 keys
-- ===========================================================================
-- FIND (current, broken JOIN uses only CustomerCode):
/*
    LEFT JOIN customer_hours h
        ON r.Customer = h.CustomerCode COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
*/

-- REPLACE WITH (matches the grain of coaching_hours):
/*
    LEFT JOIN coaching_hours h
        ON  r.Customer          COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
          = h.CustomerCode      COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
        AND r.CoachingTypeName  COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
          = h.CoachingTypeName  COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
        AND r.CoachName         COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
          = h.CoachName         COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
*/
-- NOTE: r.CoachName references BusinessAcademyCoachName aliased in ranked_lines.
-- Verify the alias used in the ranked_lines CTE matches (typically CoachName).


-- ===========================================================================
-- CHANGE 3: No change to ranked_lines partition — already correct
-- ===========================================================================
-- The ranked_lines CTE PARTITION BY (Customer, CoachingTypeName, BusinessAcademyCoachName)
-- is already at the right grain. No edit needed.
-- Verify this is what's in the view:
/*
    ROW_NUMBER() OVER (
        PARTITION BY
            d.Customer,
            d.CoachingTypeName,
            d.BusinessAcademyCoachName
        ORDER BY
            CASE d.CoachingStatusName
                WHEN 'Delivered'        THEN 1
                WHEN 'Active'           THEN 2
                WHEN 'On Hold'          THEN 3
                WHEN 'Pending Kickoff'  THEN 4
                WHEN 'Pending'          THEN 5
                WHEN 'Discontinued'     THEN 6
                WHEN 'Cancelled'        THEN 7
                ELSE 8
            END,
            d.CoachingKickoffDate
    ) AS LineRank
*/


-- =============================================================================
-- VALIDATION QUERIES — Run after deploying the fix
-- =============================================================================

-- 1. Flight Stars (CV-65253)
--    Expected:
--      Felipe Negron  | People  | Delivered → TrueHoursUsed ≈ 10.00, TrueHoursRemaining = 0.00
--      Patrick Ensign | Revenue | Active    → TrueHoursUsed ≈ 1.83,  TrueHoursRemaining ≈ 8.17

SELECT
    CustomerName,
    CoachName,
    CoachingTypeName,
    CoachingStatusName,
    TotalCallsLogged,
    TrueHoursUsed,
    TrueHoursRemaining
FROM ba_reporting.vwBACoachingClientSummary
WHERE CustomerCode = 'CV-65253'
ORDER BY CoachingTypeName, CoachingKickoffDate;


-- 2. Healthy Families ABQ
--    Expected:
--      Nick Vallejo | Finance    | Delivered → TrueHoursUsed = 10.00
--      Lisa Derosa  | Operations | Active    → TrueHoursUsed = her own hours only
--      Nick Vallejo | Finance    | Active    → TrueHoursUsed = 3.50

SELECT
    CustomerName,
    CoachName,
    CoachingTypeName,
    CoachingStatusName,
    TotalCallsLogged,
    TrueHoursUsed,
    TrueHoursRemaining
FROM ba_reporting.vwBACoachingClientSummary
WHERE CustomerName LIKE '%Healthy Families%'
ORDER BY CoachingTypeName, CoachingKickoffDate;


-- 3. Overall sanity: no line should share identical TrueHoursUsed with a DIFFERENT
--    CoachingType/Coach on the same customer (post-fix)

SELECT
    CustomerCode,
    CustomerName,
    COUNT(*) AS line_count,
    COUNT(DISTINCT CoachName + '|' + CoachingTypeName) AS distinct_combos,
    COUNT(DISTINCT CAST(TrueHoursUsed AS VARCHAR(20))) AS distinct_hours_values
FROM ba_reporting.vwBACoachingClientSummary
WHERE TotalCallsLogged > 0
GROUP BY CustomerCode, CustomerName
HAVING COUNT(*) > 1
   AND COUNT(DISTINCT CoachName + '|' + CoachingTypeName) > 1
   AND COUNT(DISTINCT CAST(TrueHoursUsed AS VARCHAR(20))) = 1
ORDER BY CustomerName;
-- Should return 0 rows after fix (0 customers where all multi-coach lines share identical hours)


-- =============================================================================
-- EDGE CASE CHECK — Run BEFORE deploying
-- =============================================================================

-- Edge Case 1: Coach assigned to multiple CoachingTypes for same customer
-- If this returns rows, the JOIN in coaching_hours may fan out for those customers.
-- Review manually before deploying.

SELECT
    Customer,
    CustomerName,
    BusinessAcademyCoachName,
    COUNT(DISTINCT CoachingTypeName) AS distinct_types
FROM dbo.DimBusinessAcademyCoaching
WHERE BusinessAcademyCoachName IS NOT NULL
GROUP BY Customer, CustomerName, BusinessAcademyCoachName
HAVING COUNT(DISTINCT CoachingTypeName) > 1
ORDER BY Customer, BusinessAcademyCoachName;


-- Edge Case 2: Call log rows with no matching coaching line in DimBACoaching
-- These are DROPPED by the INNER JOIN in coaching_hours (intentional for coach
-- transitions, except for the Ellisa/Lisa name mismatch which must be fixed first).
-- Run this AFTER fixing the Ellisa/Lisa mismatch — it should return < 15 rows.
-- (pre-fix baseline: 54 rows; ~40 belong to Ellisa Derosa; ~14 are legitimate
--  coach transitions or data-entry-lag cases that are acceptable to drop)

SELECT
    u.CustomerCode,
    u.CoachName,
    u.Source,
    COUNT(*) AS call_count,
    SUM(u.CallHours) AS total_hours,
    MAX(u.CallDate) AS latest_call
FROM ba_reporting.vwBACoachingCallLogUnified u
WHERE NOT EXISTS (
    SELECT 1
    FROM dbo.DimBusinessAcademyCoaching d
    WHERE u.CustomerCode COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
        = d.Customer     COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
      AND u.CoachName    COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
        = d.BusinessAcademyCoachName COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
)
GROUP BY u.CustomerCode, u.CoachName, u.Source
ORDER BY total_hours DESC;
-- After Ellisa fix: should show only legitimate coach-transition or data-gap rows
-- (no 'Ellisa Derosa' rows remaining).
