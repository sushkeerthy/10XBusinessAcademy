-- verify_post_refresh.sql  (READ-ONLY). Run ONLY after forward.sql AND notebook step 3 AND a successful
-- run of the refresh job (so the served table holds the 4 new columns for the current UTC day).
-- NOT part of the automatic before/after runs: it references columns that do not exist before forward
-- or after rollback. Also rerun verify.sql after the refresh (see README acceptance criteria).
-- Every check is its own GO batch; run one batch at a time so every result is captured.
--
-- PASS criteria: P1 = 4 rows per object; P2 all counts = 0; P3 all = 0; P4 = 0; P5 reviewed
-- (differences vs legacy LifecycleStatus only near month boundaries, see README); verify.sql V0 = 0.

-- P1 new columns exist on the served table and on the logic view (expect 4 + 4)
SELECT 'table' AS obj, name FROM sys.columns WHERE object_id = OBJECT_ID('ba_reporting.BACoachingClientSummary')
  AND name IN ('MonthsLeftInTerm','TermClockStatus','HoursUsageStatus','EnrollmentState')
UNION ALL
SELECT 'logic', name FROM sys.columns WHERE object_id = OBJECT_ID('ba_reporting.vwBACoachingClientSummary_logic')
  AND name IN ('MonthsLeftInTerm','TermClockStatus','HoursUsageStatus','EnrollmentState');
GO

-- P2 served table vs logic view, all 56 columns, BOTH directions, plus key-set checks (expect 0 each).
-- Precondition: verify.sql V0 = 0 (same-day materialization), because the clock columns are date-dependent.
SELECT COUNT(*) AS p2_table_minus_logic FROM (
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
    OnlineCompedSeats,
    MonthsLeftInTerm,
    TermClockStatus,
    HoursUsageStatus,
    EnrollmentState FROM ba_reporting.BACoachingClientSummary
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
    OnlineCompedSeats,
    MonthsLeftInTerm,
    TermClockStatus,
    HoursUsageStatus,
    EnrollmentState FROM ba_reporting.vwBACoachingClientSummary_logic) z;
GO
SELECT COUNT(*) AS p2_logic_minus_table FROM (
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
    OnlineCompedSeats,
    MonthsLeftInTerm,
    TermClockStatus,
    HoursUsageStatus,
    EnrollmentState FROM ba_reporting.vwBACoachingClientSummary_logic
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
    OnlineCompedSeats,
    MonthsLeftInTerm,
    TermClockStatus,
    HoursUsageStatus,
    EnrollmentState FROM ba_reporting.BACoachingClientSummary) z;
GO
SELECT COUNT(*) AS p2_keys_only_in_table FROM ba_reporting.BACoachingClientSummary t
WHERE NOT EXISTS (SELECT 1 FROM ba_reporting.vwBACoachingClientSummary_logic l WHERE l.BusinessAcademyCoachingCode = t.BusinessAcademyCoachingCode);
GO
SELECT COUNT(*) AS p2_keys_only_in_logic FROM ba_reporting.vwBACoachingClientSummary_logic l
WHERE NOT EXISTS (SELECT 1 FROM ba_reporting.BACoachingClientSummary t WHERE t.BusinessAcademyCoachingCode = l.BusinessAcademyCoachingCode);
GO

-- P3 NULL rules on the served table (expect 0 in each row)
SELECT 'clock set on inactive/delivered/no-intro' AS chk, COUNT(*) AS n FROM ba_reporting.BACoachingClientSummary
WHERE TermClockStatus IS NOT NULL AND (CoachingStatusName IN ('Cancelled','Discontinued','Delivered') OR IntroEmailDate IS NULL)
UNION ALL
SELECT 'months-left set without a clock', COUNT(*) FROM ba_reporting.BACoachingClientSummary
WHERE MonthsLeftInTerm IS NOT NULL AND TermClockStatus IS NULL
UNION ALL
SELECT 'hours usage set on cancelled/discontinued', COUNT(*) FROM ba_reporting.BACoachingClientSummary
WHERE HoursUsageStatus IS NOT NULL AND CoachingStatusName IN ('Cancelled','Discontinued')
UNION ALL
SELECT 'enrollment state null', COUNT(*) FROM ba_reporting.BACoachingClientSummary WHERE EnrollmentState IS NULL;
GO

-- P4 no 'Term ended' while the end date has not passed (expect 0; date-based, inclusive end date)
SELECT COUNT(*) AS p4_term_ended_early FROM ba_reporting.BACoachingClientSummary
WHERE TermClockStatus = 'Term ended' AND CAST(GETDATE() AS date) <= CAST(TermEndDate AS date);
GO

-- P5 mapping vs legacy LifecycleStatus (review; legacy DATEDIFF(MONTH) can disagree near month boundaries)
SELECT LifecycleStatus, TermClockStatus, HoursUsageStatus, COUNT(*) AS n
FROM ba_reporting.BACoachingClientSummary GROUP BY LifecycleStatus, TermClockStatus, HoursUsageStatus ORDER BY 1,2,3;
GO
