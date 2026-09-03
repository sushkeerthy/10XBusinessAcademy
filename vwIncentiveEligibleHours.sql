CREATE OR ALTER VIEW ba_reporting.vwIncentiveEligibleHours AS

/*
    Pre-aggregates incentive-eligible coaching hours per coach + customer + date.
    Used by the Power BI semantic model to replace a complex DAX calculation
    that was timing out in Power BI.

    Business rules:
      - Coaching Intro Calls (CallType = 'Coaching Intro Call') are excluded.
      - Allotment = 10 hours per active coaching term (non-Cancelled, non-Discontinued).
      - Eligible hours on a given day = MIN(DayHours, remaining allotment headroom).
      - Headroom = Allotment - cumulative hours logged on all prior days.
      - 'Ellisa Derosa' in the call log is normalized to 'Lisa Derosa' to match
        the canonical name in DimBusinessAcademyCoaching (same fix as vwBACoachingClientSummary).
*/

WITH CallAgg AS (
    -- Aggregate to one row per coach + customer + date.
    -- Coaching Intro Calls do not count toward incentive eligibility.
    -- 'Ellisa Derosa' is normalized to 'Lisa Derosa' to match the dimension.
    SELECT
        CustomerCode,
        CASE CoachName
            WHEN 'Ellisa Derosa' THEN 'Lisa Derosa'
            ELSE CoachName
        END             AS CoachName,
        CallDate,
        SUM(CallHours)  AS DayHours
    FROM ba_reporting.vwBACoachingCallLogUnified
    WHERE CallType NOT IN ('Coaching Intro Call', 'Coach Intro Call')
    GROUP BY
        CustomerCode,
        CASE CoachName
            WHEN 'Ellisa Derosa' THEN 'Lisa Derosa'
            ELSE CoachName
        END,
        CallDate
),

Allotments AS (
    -- 10 hours per active (non-Cancelled, non-Discontinued) coaching term
    SELECT
        CustomerCode,
        CoachName,
        COUNT(*) * 10   AS Allotment
    FROM ba_reporting.vwBACoachingClientSummary
    WHERE CoachingStatusName NOT IN ('Cancelled', 'Discontinued')
    GROUP BY
        CustomerCode,
        CoachName
),

RunningTotals AS (
    SELECT
        c.CustomerCode,
        c.CoachName,
        CAST(c.CallDate AS DATE)     AS CallDate,
        c.DayHours,
        -- Cumulative hours on all PRIOR days for this coach + customer (0 on first day)
        COALESCE(
            SUM(c.DayHours) OVER (
                PARTITION BY c.CustomerCode, c.CoachName
                ORDER BY c.CallDate
                ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
            ),
            0.0
        )                            AS PreHours,
        COALESCE(CAST(a.Allotment AS FLOAT), 10.0) AS Allotment
    FROM CallAgg c
    LEFT JOIN Allotments a
        ON  a.CustomerCode = c.CustomerCode
        AND a.CoachName    = c.CoachName
)

SELECT
    CustomerCode,
    CoachName,
    CallDate,
    CAST(DayHours  AS DECIMAL(17,6))  AS DayHours,
    CAST(PreHours  AS DECIMAL(17,6))  AS PreHours,
    CAST(Allotment AS DECIMAL(17,6))  AS Allotment,
    -- EligibleHours = min(day hours, remaining allotment headroom on this day)
    CAST(
        CASE
            WHEN Allotment - PreHours <= 0.0 THEN 0.0
            WHEN DayHours <= Allotment - PreHours THEN DayHours
            ELSE Allotment - PreHours
        END
    AS DECIMAL(17,6))                 AS EligibleHours

FROM RunningTotals;
