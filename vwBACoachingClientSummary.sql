CREATE OR ALTER VIEW ba_reporting.vwBACoachingClientSummary AS

WITH coaching_hours AS (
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
            THEN u.CallHours ELSE 0 END)                        AS HubHours,
        SUM(CASE WHEN u.Source = 'Historical'
            THEN u.CallHours ELSE 0 END)                        AS HistoricalHours
    FROM ba_reporting.vwBACoachingCallLogUnified u
    JOIN (
        SELECT DISTINCT
            Customer,
            CoachingTypeName,
            BusinessAcademyCoachName
        FROM dbo.DimBusinessAcademyCoaching
    ) d
        ON  u.CustomerCode COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
          = d.Customer     COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
        AND CASE u.CoachName
                WHEN 'Ellisa Derosa' THEN 'Lisa Derosa'
                ELSE u.CoachName
            END            COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
          = d.BusinessAcademyCoachName COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
    WHERE u.CallType NOT IN ('Coaching Intro Call', 'Coach Intro Call')
    GROUP BY
        u.CustomerCode,
        d.CoachingTypeName,
        d.BusinessAcademyCoachName
),

ranked_lines AS (
    SELECT
        d.BusinessAcademyCoachingCode,
        d.BusinessAcademyCoachingID,
        d.Customer,
        d.CustomerName,
        d.CustomerContact,
        d.CustomerContactName,
        d.CoachingType,
        d.CoachingTypeName,
        d.CoachingStatus,
        d.CoachingStatusName,
        d.CoachingKickoffDate,
        d.CoachingEndDate,
        d.CoachingIntroDate,
        d.ContractStartDate,
        d.CoachingIntakeStatus,
        d.CoachingIntakeStatusName,
        d.DealSourceName,
        d.BusinessAcademyCoach                                  AS CoachEmployeeCode,
        d.BusinessAcademyCoachName                              AS CoachName,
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
        )                                                       AS LineRank,
        COUNT(*) OVER (
            PARTITION BY
                d.Customer,
                d.CoachingTypeName,
                d.BusinessAcademyCoachName
        )                                                       AS TotalLinesForCombo
    FROM dbo.DimBusinessAcademyCoaching d
),

hours_allocation AS (
    SELECT
        r.*,
        COALESCE(h.TotalHoursUsed, 0)                          AS CustomerTotalHoursUsed,
        COALESCE(h.TotalCallsLogged, 0)                         AS TotalCallsLogged,
        COALESCE(h.HubHours, 0)                                 AS HubHours,
        COALESCE(h.HistoricalHours, 0)                          AS HistoricalHours,
        h.LastSessionDate,
        h.LastHubSessionDate,
        h.LastHistoricalSessionDate,

        CASE
            WHEN r.CoachingStatusName IN (
                'Pending', 'Pending Kickoff',
                'Cancelled', 'Discontinued')
                THEN 0.0
            WHEN r.TotalLinesForCombo = 1
                THEN COALESCE(h.TotalHoursUsed, 0)
            WHEN r.CoachingStatusName = 'Delivered'
                THEN 10.0
            ELSE GREATEST(0.0,
                COALESCE(h.TotalHoursUsed, 0)
                - (10.0 * (r.LineRank - 1))
            )
        END                                                     AS AllocatedHoursUsed,

        CASE
            WHEN COALESCE(h.HubHours, 0) > 0
                 AND COALESCE(h.HistoricalHours, 0) > 0         THEN 'Both Systems'
            WHEN COALESCE(h.HubHours, 0) > 0                    THEN 'Hub Only'
            WHEN COALESCE(h.HistoricalHours, 0) > 0             THEN 'Historical Only'
            ELSE                                                      'No Sessions Logged'
        END                                                     AS DataSource,

        CASE
            WHEN r.TotalLinesForCombo > 1 THEN 'TRUE'
            ELSE 'FALSE'
        END                                                     AS HasDuplicateLines

    FROM ranked_lines r
    LEFT JOIN coaching_hours h
        ON  r.Customer         COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
          = h.CustomerCode     COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
        AND r.CoachingTypeName COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
          = h.CoachingTypeName COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
        AND r.CoachName        COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
          = h.CoachName        COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
),

pace_diff AS (
    SELECT
        *,
        CASE
            WHEN CoachingStatusName IN ('Cancelled', 'Discontinued', 'Delivered') THEN NULL
            WHEN AllocatedHoursUsed > 10.0 THEN NULL
            WHEN CoachingIntroDate IS NOT NULL
            THEN AllocatedHoursUsed
                 - LEAST(10.0, ROUND(
                     10.0 * (DATEDIFF(DAY, CoachingIntroDate, GETDATE()) / 182.5),
                   2))
            ELSE NULL
        END                                                     AS HoursDiff
    FROM hours_allocation
),

renewal_counts AS (
    SELECT
        Customer,
        CoachingTypeName,
        BusinessAcademyCoachName,
        COUNT(*) - 1                                            AS RenewalCount
    FROM dbo.DimBusinessAcademyCoaching
    GROUP BY
        Customer,
        CoachingTypeName,
        BusinessAcademyCoachName
),

upsell_flags AS (
    SELECT
        Customer,
        CASE
            WHEN COUNT(DISTINCT CoachingTypeName) > 1 THEN 'TRUE'
            ELSE 'FALSE'
        END                                                     AS IsUpsell
    FROM dbo.DimBusinessAcademyCoaching
    GROUP BY Customer
)

SELECT
    -- Coaching line identifiers
    a.BusinessAcademyCoachingCode,
    a.BusinessAcademyCoachingID,
    a.Customer                                                  AS CustomerCode,
    a.CustomerName,
    a.CustomerContact,
    a.CustomerContactName,
    a.CoachingType,
    a.CoachingTypeName,
    a.CoachingStatus,
    a.CoachingStatusName,
    a.CoachingKickoffDate                                       AS IntroCallDate,
    a.CoachingEndDate,
    a.CoachingIntroDate                                         AS IntroEmailDate,
    a.ContractStartDate,
    a.CoachingIntakeStatusName,
    a.DealSourceName,
    a.CoachEmployeeCode,
    a.CoachName,
    a.LineRank,
    a.TotalLinesForCombo,

    -- Hours tracking
    a.AllocatedHoursUsed                                        AS TrueHoursUsed,

    CASE
        WHEN a.CoachingStatusName = 'Delivered'
        THEN 0.0
        ELSE GREATEST(0.0, 10.0 - a.AllocatedHoursUsed)
    END                                                         AS TrueHoursRemaining,

    CASE
        WHEN a.CoachingStatusName != 'Delivered'
             AND 10.0 - a.AllocatedHoursUsed < 0
        THEN ABS(10.0 - a.AllocatedHoursUsed)
        ELSE 0.0
    END                                                         AS OverageHours,

    CASE
        WHEN a.CoachingStatusName != 'Delivered'
             AND 10.0 - a.AllocatedHoursUsed < 0
        THEN 'TRUE'
        ELSE 'FALSE'
    END                                                         AS IsOverage,

    a.CustomerTotalHoursUsed,
    a.TotalCallsLogged,
    a.HubHours,
    a.HistoricalHours,
    a.LastSessionDate,
    a.LastHubSessionDate,
    a.LastHistoricalSessionDate,
    a.DataSource,
    a.HasDuplicateLines,

    -- Term tracking (anchored to CoachingIntroDate = Intro Email date)
    DATEADD(MONTH, 6, a.CoachingIntroDate)                      AS TermEndDate,
    DATEADD(DAY, 30,
        DATEADD(MONTH, 6, a.CoachingIntroDate))                 AS GracePeriodEndDate,

    CASE
        WHEN GETDATE() > DATEADD(MONTH, 6, a.CoachingIntroDate)
             AND GETDATE() <= DATEADD(DAY, 30,
                DATEADD(MONTH, 6, a.CoachingIntroDate))
        THEN 'TRUE' ELSE 'FALSE'
    END                                                         AS IsInGracePeriod,

    CASE
        WHEN GETDATE() > DATEADD(DAY, 30,
            DATEADD(MONTH, 6, a.CoachingIntroDate))
        THEN 'TRUE' ELSE 'FALSE'
    END                                                         AS IsTermExpired,

    -- Pace tracking (ExpectedHoursAtThisPoint capped at 10)
    CASE
        WHEN a.CoachingIntroDate IS NOT NULL
        THEN LEAST(10.0, ROUND(
            10.0 * (
                DATEDIFF(DAY, a.CoachingIntroDate, GETDATE())
                / 182.5
            ), 2))
        ELSE NULL
    END                                                         AS ExpectedHoursAtThisPoint,

    CASE
        WHEN a.CoachingIntroDate IS NOT NULL
             AND a.AllocatedHoursUsed >= LEAST(10.0, ROUND(
                10.0 * (
                    DATEDIFF(DAY, a.CoachingIntroDate, GETDATE())
                    / 182.5), 2))
        THEN 'TRUE'
        ELSE 'FALSE'
    END                                                         AS IsOnPace,

    CASE
        WHEN a.CoachingStatusName IN ('Cancelled', 'Discontinued')
            THEN 'Inactive'
        WHEN a.CoachingStatusName = 'Delivered'
            OR 10.0 - a.AllocatedHoursUsed = 0
            THEN 'Complete'
        WHEN a.CoachingIntroDate IS NULL
            THEN 'Missing Data'
        WHEN 10.0 - a.AllocatedHoursUsed < 0
            THEN 'Over Hours'
        WHEN DATEDIFF(MONTH, a.CoachingIntroDate, GETDATE()) < 5
            THEN 'Within Term'
        WHEN DATEDIFF(MONTH, a.CoachingIntroDate, GETDATE()) = 5
             AND 10.0 - a.AllocatedHoursUsed > 0
            THEN 'Approaching Term End'
        WHEN DATEDIFF(MONTH, a.CoachingIntroDate, GETDATE()) >= 6
             AND 10.0 - a.AllocatedHoursUsed > 0
            THEN 'Term Overdue'
        ELSE 'Complete'
    END                                                         AS LifecycleStatus,

    -- Term clock (time only): months left in the 6-month term, anchored to Intro Email date.
    -- NULL for Cancelled/Discontinued/Delivered lines and lines with no Intro Email date.
    CASE
        WHEN a.CoachingStatusName IN ('Cancelled', 'Discontinued', 'Delivered')
             OR a.CoachingIntroDate IS NULL
            THEN NULL
        ELSE GREATEST(0, 6 - DATEDIFF(MONTH, a.CoachingIntroDate, GETDATE()))
    END                                                         AS MonthsLeftInTerm,

    CASE
        WHEN a.CoachingStatusName IN ('Cancelled', 'Discontinued', 'Delivered')
             OR a.CoachingIntroDate IS NULL
            THEN NULL
        WHEN DATEDIFF(MONTH, a.CoachingIntroDate, GETDATE()) < 5  THEN '2+ months left'
        WHEN DATEDIFF(MONTH, a.CoachingIntroDate, GETDATE()) = 5  THEN '1 month left'
        ELSE                                                           'Term ended'
    END                                                         AS TermClockStatus,

    -- Hours usage (hours only): how much of the 10-hour allotment is used. NULL for Cancelled/Discontinued.
    CASE
        WHEN a.CoachingStatusName IN ('Cancelled', 'Discontinued')
            THEN NULL
        WHEN a.CoachingStatusName = 'Delivered'
             OR 10.0 - a.AllocatedHoursUsed = 0
            THEN 'Hours used up'
        WHEN 10.0 - a.AllocatedHoursUsed < 0
            THEN 'Over 10 hours'
        ELSE 'Hours remaining'
    END                                                         AS HoursUsageStatus,

    -- Enrollment state (replaces the "Inactive" label)
    CASE
        WHEN a.CoachingStatusName IN ('Cancelled', 'Discontinued')
            THEN 'Cancelled / Discontinued'
        ELSE 'In program'
    END                                                         AS EnrollmentState,

    -- Hours pace status (drives CF color and slicer)
    CASE
        WHEN a.HoursDiff IS NULL THEN NULL
        WHEN a.HoursDiff > 1    THEN 1
        WHEN a.HoursDiff > 0    THEN 2
        WHEN a.HoursDiff >= -1  THEN 3
        WHEN a.HoursDiff >= -2  THEN 4
        ELSE                         5
    END                                                         AS HoursStatusSort,

    CASE
        WHEN a.HoursDiff IS NULL THEN NULL
        WHEN a.HoursDiff > 1    THEN 'Ahead'
        WHEN a.HoursDiff > 0    THEN 'Slightly Ahead'
        WHEN a.HoursDiff >= -1  THEN 'On Pace'
        WHEN a.HoursDiff >= -2  THEN 'Behind'
        ELSE                         'Well Behind'
    END                                                         AS HoursStatusLabel,

    -- Renewal + upsell
    COALESCE(rc.RenewalCount, 0)                                AS RenewalCount,
    COALESCE(u.IsUpsell, 'FALSE')                               AS IsUpsell,

    -- Online BA fields from DimCustomer
    dc.BusinessAcademyStatusName                                AS OnlineBAStatus,
    dc.BusinessAcademyKickOffDate                               AS OnlineKickoffDate,
    dc.BusinessAcademyRenewalDate                               AS OnlineRenewalDate,
    dc.BusinessAcademyLostDate                                  AS OnlineLostDate,
    dc.BusinessAcademyHoldDate                                  AS OnlineHoldDate,
    dc.BusinessAcademyLearnerSuccessManagerName                 AS LSMName,
    dc.BusinessAcademySeats                                     AS OnlineSeats,
    dc.BusinessAcademyCompedSeats                               AS OnlineCompedSeats

FROM pace_diff a

LEFT JOIN renewal_counts rc
    ON a.Customer = rc.Customer
       COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
    AND a.CoachingTypeName = rc.CoachingTypeName
       COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8
    AND a.CoachName = rc.BusinessAcademyCoachName
       COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8

LEFT JOIN upsell_flags u
    ON a.Customer = u.Customer
       COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8

LEFT JOIN dbo.DimCustomer dc
    ON a.Customer = dc.CustomerCode
       COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8

