CREATE OR ALTER VIEW ba_reporting.vwBACoachingCallLogUnified AS

WITH hub AS (
    SELECT
        s.customer_cv_id                        AS CustomerCode,
        s.session_date                          AS CallDate,
        s.duration_hours                        AS CallHours,
        s.call_type                             AS CallType,
        s.coach_cv_id                           AS CoachEmployeeCode,
        -- Normalize Hub name to match Profisee source of truth
        CASE
            WHEN s.coach_name = 'Ellisa Derosa' THEN 'Lisa Derosa'
            ELSE s.coach_name
        END                                     AS CoachName,
        s.session_notes                         AS CallSummary,
        s.attendees_raw                         AS Attendees,
        'Hub'                                   AS Source
    FROM ba_reporting.vwBACoachingSessions s
    WHERE s.customer_cv_id IS NOT NULL              -- Fix 2: exclude orphan Hub rows
      AND s.coach_name IS NOT NULL                  -- Fix 5: exclude null coach rows
),

historical_deduped AS (
    SELECT
        CustomerCode,
        CallDate,
        CallHours,
        CallType,
        CoachEmployeeCode,
        CoachName,                              -- Historical already has "Lisa Derosa"
        CallSummary,
        NULL                                    AS Attendees,
        'Historical'                            AS Source,
        ROW_NUMBER() OVER (
            PARTITION BY CustomerCode, CallDate, CallHours, CoachName
            ORDER BY (SELECT NULL)
        )                                       AS rn              -- Fix 3: deduplicate within Historical
    FROM ba_reporting.CoachingInteractionLogHistorical
    WHERE CompanyNeedsReview = 0
      AND CoachName IS NOT NULL                      -- Fix 5: exclude null coach rows
),

historical_clean AS (
    SELECT
        CustomerCode,
        CallDate,
        CallHours,
        CallType,
        CoachEmployeeCode,
        CoachName,
        CallSummary,
        Attendees,
        Source
    FROM historical_deduped
    WHERE rn = 1                                                    -- Fix 3: keep first row only
      AND NOT EXISTS (
            SELECT 1
            FROM ba_reporting.vwBACoachingSessions s
            WHERE s.customer_cv_id  COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
                  = CustomerCode    COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8  -- Fix 4: collate both sides
              AND s.session_date    = CallDate
              AND s.duration_hours  = CallHours
      )
),

unified AS (
    SELECT * FROM hub
    UNION ALL
    SELECT * FROM historical_clean
)

-- JOIN to DimBusinessAcademyCoaching to bring in:
--   CoachingTypeName    → enables per-line grouping in DAX
--   CoachingStatusName  → enables capping Delivered lines at 10hrs
--   CoachingKickoffDate → makes composite key unique for renewal scenarios
--     (same CustomerCode + CoachName + CoachingType can have
--      Delivered + Active lines; KickoffDate disambiguates them)
SELECT
    u.CustomerCode,
    u.CallDate,
    u.CallHours,
    u.CallType,
    u.CoachEmployeeCode,
    u.CoachName,
    u.CallSummary,
    u.Attendees,
    u.Source,
    d.CoachingTypeName,
    d.CoachingStatusName,
    d.CoachingKickoffDate
FROM unified u
LEFT JOIN dbo.DimBusinessAcademyCoaching d
    ON  u.CustomerCode  COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
      = d.Customer      COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
    AND u.CoachName     COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
      = d.BusinessAcademyCoachName COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
