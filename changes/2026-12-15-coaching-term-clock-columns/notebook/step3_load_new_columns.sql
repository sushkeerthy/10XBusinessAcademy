-- Notebook step 3 (OWNER: IT / Sai's team; not applied by this PR).
-- Proposed replacement for the BACoachingClientSummary batch AFTER forward.sql has added the 4 columns.
-- vs step 1: adds the term_clock_dates / term_clock CTEs, selects from term_clock, and loads the 4 new
-- columns (MonthsLeftInTerm, TermClockStatus, HoursUsageStatus, EnrollmentState) via an explicit 56-column list.
-- The delete / insert / half-row-count guard / transaction logic is unchanged. Same expressions as
-- sql/views/ba_reporting.vwBACoachingClientSummary_logic.sql.
SET NOCOUNT ON;
DECLARE @old bigint, @new bigint;
SELECT @old = COUNT(*) FROM ba_reporting.BACoachingClientSummary;
BEGIN TRANSACTION;
DELETE FROM ba_reporting.BACoachingClientSummary;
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
    FROM ba_reporting.BACoachingCallLogUnified u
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
            WHEN CoachingStatusName IN ('Cancelled', 'Discontinued') THEN NULL
            WHEN CoachingIntroDate IS NOT NULL
            THEN AllocatedHoursUsed
                 - LEAST(10.0, ROUND(
                     10.0 * (DATEDIFF(DAY, CoachingIntroDate, GETDATE()) / 182.5),
                   2))
            ELSE NULL
        END                                                     AS HoursDiff
    FROM hours_allocation
),
-- NEW: term-clock helper, step 1 (dates + whole-month difference by calendar boundaries)
term_clock_dates AS (
    SELECT
        *,
        CAST(GETDATE() AS date)                                 AS AsOfDay,
        CAST(DATEADD(MONTH, 6, CoachingIntroDate) AS date)      AS TermEndDay,
        DATEDIFF(MONTH, CAST(GETDATE() AS date),
                 CAST(DATEADD(MONTH, 6, CoachingIntroDate) AS date)) AS MonthBoundaryDiff
    FROM pace_diff
),

-- NEW: step 2 = smallest k >= 0 with DATEADD(MONTH, k, AsOfDay) >= TermEndDay (partial month rounds up)
term_clock AS (
    SELECT
        *,
        CASE
            WHEN CoachingIntroDate IS NULL THEN NULL
            WHEN DATEADD(MONTH, MonthBoundaryDiff - 1, AsOfDay) >= TermEndDay THEN MonthBoundaryDiff - 1
            WHEN DATEADD(MONTH, MonthBoundaryDiff,     AsOfDay) >= TermEndDay THEN MonthBoundaryDiff
            ELSE MonthBoundaryDiff + 1
        END                                                     AS MonthsRemainingCeil
    FROM term_clock_dates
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
INSERT INTO ba_reporting.BACoachingClientSummary (
    BusinessAcademyCoachingCode,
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
    OnlineCompedSeats,
    MonthsLeftInTerm,
    TermClockStatus,
    HoursUsageStatus,
    EnrollmentState
)
SELECT
    -- Coaching line identifiers
    a.BusinessAcademyCoachingCode,
    a.BusinessAcademyCoachingID,
    a.Customer                                                  AS CustomerCode,
    a.CustomerName,
    a.CustomerContact,
    -- Fall back to the MDM Owner contact when the coaching record has no CustomerContact (2026-10-07)
    COALESCE(a.CustomerContactName, dc.BusinessOwnerName)       AS CustomerContactName,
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
    dc.BusinessAcademyCompedSeats                               AS OnlineCompedSeats,

    -- ===== NEW COLUMNS (appended last; see header for rules) =====
    CAST(CASE
        WHEN a.CoachingStatusName IN ('Cancelled', 'Discontinued', 'Delivered')
             OR a.CoachingIntroDate IS NULL                     THEN NULL
        WHEN a.AsOfDay > a.TermEndDay                           THEN 0
        ELSE LEAST(6, GREATEST(1, a.MonthsRemainingCeil))
    END AS int)                                                 AS MonthsLeftInTerm,

    CAST(CASE
        WHEN a.CoachingStatusName IN ('Cancelled', 'Discontinued', 'Delivered')
             OR a.CoachingIntroDate IS NULL                     THEN NULL
        WHEN a.AsOfDay > a.TermEndDay                           THEN 'Term ended'
        WHEN a.MonthsRemainingCeil >= 2                         THEN '2+ months left'
        ELSE                                                         '1 month left'
    END AS varchar(20))                                         AS TermClockStatus,

    CAST(CASE
        WHEN a.CoachingStatusName IN ('Cancelled', 'Discontinued') THEN NULL
        WHEN a.CoachingStatusName = 'Delivered'
             OR 10.0 - a.AllocatedHoursUsed = 0                 THEN 'Hours used up'
        WHEN 10.0 - a.AllocatedHoursUsed < 0                    THEN 'Over 10 hours'
        ELSE                                                         'Hours remaining'
    END AS varchar(20))                                         AS HoursUsageStatus,

    CAST(CASE
        WHEN a.CoachingStatusName IN ('Cancelled', 'Discontinued')
            THEN 'Cancelled / Discontinued'
        ELSE 'In program'
    END AS varchar(30))                                         AS EnrollmentState

FROM term_clock a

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
       COLLATE Latin1_General_100_CI_AS_KS_WS_SC_UTF8;
SELECT @new = COUNT(*) FROM ba_reporting.BACoachingClientSummary;
IF @new = 0 OR @new * 2 < @old
BEGIN
    ROLLBACK TRANSACTION;
    THROW 50001, 'ba_reporting.BACoachingClientSummary refresh fell below half of the previous row count', 1;
END
COMMIT TRANSACTION;
SELECT 'summary' AS tbl, @old AS old_rows, @new AS new_rows;
