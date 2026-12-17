-- DRAFT: not deployable; caller authorization, cutoff and writer locks pending integration.
-- Source eb3932bc71caf71161502186da332d0f32a3a8db, blob 43b36567962601ecad3be4427b540db8072c70fd. Calculation body copied from organization source.
-- Original exit procedure is not changed. No fabricated action 54.
THROW 51000,N'مسودة محرك خدمات التبديل؛ لا تنفذ منفردة.',1;
/*
CREATE PROCEDURE Housing.GenerateHousingSwapServiceBills
 @PrepID BIGINT,@IdaraID BIGINT,@EntryData NVARCHAR(20),@HostName NVARCHAR(200),@ExitDate DATE
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @@TRANCOUNT<>1 OR XACT_STATE()<>1 THROW 50001,N'تتطلب العملية معاملة التحضير.',1;
 -- Internal worker: require caller-owned financial coordination lock.
 IF @IdaraID IS NULL OR @IdaraID<=0 OR APPLOCK_MODE(N'public',CONCAT(N'Housing.BillingWriter:',@IdaraID),N'Transaction')<>N'Exclusive'
 THROW 50001,N'لم يتم حجز المعالجة المالية للتحضير.',1;
 DECLARE @Action NVARCHAR(20)=N'GENERATE',@ExitRequestActionID BIGINT=NULL,
 @ResidentInfoID BIGINT,@GeneralNo BIGINT,@BuildingDetailsID BIGINT,@OccupentDate DATE;
 SELECT @ResidentInfoID=d.residentInfoID_FK,@BuildingDetailsID=d.fromBuildingDetailsID_FK,
 @OccupentDate=p.OccupancyStartDate,@GeneralNo=a.generalNo_FK
 FROM Housing.HousingSwapFinancialPreparation p WITH(UPDLOCK,HOLDLOCK)
 JOIN Housing.HousingSwapDetails d ON d.housingSwapDetailsID=p.housingSwapDetailsID_FK
 JOIN Housing.HousingSwap s ON s.housingSwapID=d.housingSwapID_FK
 JOIN Housing.HousingSwapBuildingReservation r ON r.housingSwapID_FK=s.housingSwapID AND r.buildingDetailsID_FK=d.fromBuildingDetailsID_FK AND r.IsReleased=0
 JOIN Housing.BuildingAction a ON a.buildingActionID=d.oldOccupancyActionID_FK
 WHERE p.housingSwapFinancialPreparationID=@PrepID AND p.IsClosed=0 AND p.PreparationStatus=1 AND p.IdaraID=@IdaraID
 AND d.IsReleased=0 AND s.IsClosed=0 AND s.housingSwapStatusID_FK=1 AND d.IdaraID=p.IdaraID AND s.IdaraID=p.IdaraID AND r.IdaraID=p.IdaraID
 AND a.buildingActionTypeID_FK=2 AND a.buildingActionActive=1 AND a.IdaraId_FK=p.IdaraID
 AND a.residentInfoID_FK=d.residentInfoID_FK AND a.buildingDetailsID_FK=d.fromBuildingDetailsID_FK
 AND EXISTS(SELECT 1 FROM Housing.V_Occupant w WHERE w.ActionID=d.rootActionID_FK AND w.LastActionID=d.oldOccupancyActionID_FK AND w.residentInfoID=d.residentInfoID_FK AND w.buildingDetailsID=d.fromBuildingDetailsID_FK AND w.IdaraId=@IdaraID AND w.LastActionTypeID=2 AND w.ExitDate IS NULL);
 IF @@ROWCOUNT<>1 OR @ResidentInfoID IS NULL OR @GeneralNo IS NULL OR @OccupentDate IS NULL OR @ExitDate IS NULL OR @ExitDate<@OccupentDate
 THROW 50001,N'سياق الطرف المحجوز غير مكتمل.',1;
 -- PREVIEW does not generate bills and deliberately requires no enrolled cycle.
    -- It is NOT an authorization to perform a financial operation.
    DECLARE @MonthStart DATE = DATEFROMPARTS(YEAR(@ExitDate),MONTH(@ExitDate),1);
    IF @OccupentDate IS NOT NULL AND @OccupentDate > @MonthStart SET @MonthStart = @OccupentDate;

    IF @ExitDate IS NULL OR @BuildingDetailsID IS NULL OR @ResidentInfoID IS NULL OR @IdaraID IS NULL
        THROW 50001, N'بيانات الفحص ناقصة', 1;

    IF OBJECT_ID('tempdb..#ExitServiceDayPreview') IS NOT NULL DROP TABLE #ExitServiceDayPreview;

    ;WITH Days AS
    (
        SELECT @MonthStart AS BillDay
        UNION ALL
        SELECT DATEADD(DAY,1,BillDay) FROM Days WHERE BillDay < @ExitDate
    )
    SELECT
          d.BillDay
        , st.meterServiceTypeID AS ServiceID
        , st.meterServiceTypeName_A AS ServiceName
        , CONVERT(INT,CASE WHEN dept.HasLink=1 THEN 1 ELSE 0 END) AS LinkedToIdara
        , CONVERT(INT,CASE WHEN service.HasLink=1 THEN 1 ELSE 0 END) AS LinkedToBuilding
        , ISNULL(reading.CountMeters,0) AS ReadingMeters
        , ISNULL(fixed.CountMeters,0) AS FixedMeters
        , selectedPolicy.EstimatedBillingPolicyID AS SelectedPolicyID
        , ISNULL(spaces.MatchedSpaces,0) AS EligibleSpaces
        , ISNULL(fallback.CountRates,0) AS FixedFallbackRates
        , ISNULL(existingBill.CountBills,0) AS ExistingActiveBillsForDay
        , CONVERT(VARCHAR(25),CASE
            WHEN dept.HasLink IS NULL THEN 'NOT_LINKED_TO_IDARA'
            WHEN reading.CountMeters > 0 THEN 'READING_METER'
            WHEN fixed.CountMeters > 0 THEN 'FIXED_METER'
            WHEN service.HasLink IS NULL THEN 'NOT_LINKED_TO_BUILDING'
            WHEN spaces.MatchedSpaces > 0 THEN 'SPACE_ESTIMATED'
            WHEN fallback.CountRates > 0 THEN 'SERVICE_FIXED_FALLBACK'
            ELSE 'NO_ELIGIBLE_RATE' END) AS ProposedMethod
    INTO #ExitServiceDayPreview
    FROM Days d
    CROSS JOIN Housing.MeterServiceType st
    OUTER APPLY
    (
        SELECT TOP (1) 1 AS HasLink
        FROM Housing.MeterServiceTypeLinkedWithIdara il
        WHERE il.MeterServiceTypeID_FK=st.meterServiceTypeID
          AND (il.Idara_FK=@IdaraID OR il.Idara_FK IS NULL)
          AND (il.MeterServiceTypeLinkedWithIdaraActive=1 OR il.MeterServiceTypeLinkedWithIdaraEndDate IS NOT NULL)
          AND (il.MeterServiceTypeLinkedWithIdaraStartDate IS NULL OR CONVERT(date,il.MeterServiceTypeLinkedWithIdaraStartDate)<=d.BillDay)
          AND (il.MeterServiceTypeLinkedWithIdaraEndDate IS NULL OR CONVERT(date,il.MeterServiceTypeLinkedWithIdaraEndDate)>=d.BillDay)
    ) dept
    OUTER APPLY
    (
        SELECT TOP(1) 1 AS HasLink
        FROM Housing.BuildingDetailsMeterServices s
        WHERE s.BuildingDetailsID_FK=@BuildingDetailsID
          AND s.IdaraId_FK=@IdaraID
          AND s.MeterServicesTypeID_FK=st.meterServiceTypeID
          AND (s.BuildingDetailsMeterServicesActive=1 OR s.BuildingDetailsMeterServicesEndDate IS NOT NULL)
          AND (s.BuildingDetailsMeterServicesStartDate IS NULL OR CONVERT(date,s.BuildingDetailsMeterServicesStartDate)<=d.BillDay)
          AND (s.BuildingDetailsMeterServicesEndDate IS NULL OR CONVERT(date,s.BuildingDetailsMeterServicesEndDate)>=d.BillDay)
    ) service
    OUTER APPLY
    (
        SELECT COUNT(*) AS CountMeters
        FROM Housing.MeterForBuilding link
        JOIN Housing.Meter m ON m.meterID=link.meterID_FK
        JOIN Housing.MeterType mt ON mt.meterTypeID=m.meterTypeID_FK
        WHERE link.buildingDetailsID_FK=@BuildingDetailsID
          AND link.IdaraID_FK=@IdaraID
          AND link.meterForBuildingActive=1 AND m.meterActive=1 AND mt.meterTypeActive=1
          AND mt.IdaraId_FK=@IdaraID
          AND mt.meterServiceTypeID_FK=st.meterServiceTypeID
          AND mt.MeterCalculateTypeID_FK=1
          AND (link.meterForBuildingStartDate IS NULL OR CONVERT(date,link.meterForBuildingStartDate)<=d.BillDay)
          AND (link.meterForBuildingEndDate IS NULL OR CONVERT(date,link.meterForBuildingEndDate)>=d.BillDay)
          AND (m.meterStartDate IS NULL OR CONVERT(date,m.meterStartDate)<=d.BillDay)
          AND (m.meterEndDate IS NULL OR CONVERT(date,m.meterEndDate)>=d.BillDay)
    ) reading
    OUTER APPLY
    (
        SELECT COUNT(*) AS CountMeters
        FROM Housing.MeterForBuilding link
        JOIN Housing.Meter m ON m.meterID=link.meterID_FK
        JOIN Housing.MeterType mt ON mt.meterTypeID=m.meterTypeID_FK
        WHERE link.buildingDetailsID_FK=@BuildingDetailsID
          AND link.IdaraID_FK=@IdaraID
          AND link.meterForBuildingActive=1 AND m.meterActive=1 AND mt.meterTypeActive=1
          AND mt.IdaraId_FK=@IdaraID
          AND mt.meterServiceTypeID_FK=st.meterServiceTypeID
          AND mt.MeterCalculateTypeID_FK=2
          AND (link.meterForBuildingStartDate IS NULL OR CONVERT(date,link.meterForBuildingStartDate)<=d.BillDay)
          AND (link.meterForBuildingEndDate IS NULL OR CONVERT(date,link.meterForBuildingEndDate)>=d.BillDay)
          AND (m.meterStartDate IS NULL OR CONVERT(date,m.meterStartDate)<=d.BillDay)
          AND (m.meterEndDate IS NULL OR CONVERT(date,m.meterEndDate)>=d.BillDay)
    ) fixed
    OUTER APPLY
    (
        SELECT TOP(1) p.EstimatedBillingPolicyID
        FROM Housing.EstimatedBillingPolicy p
        WHERE p.EstimatedBillingPolicyActive=1
          AND (p.IdaraID_FK=@IdaraID OR p.IdaraID_FK IS NULL)
          AND p.EffectiveFrom<=d.BillDay
          AND (p.EffectiveTo IS NULL OR p.EffectiveTo>=d.BillDay)
        ORDER BY CASE WHEN p.IdaraID_FK=@IdaraID THEN 0 ELSE 1 END,
                 p.EffectiveFrom DESC,p.EstimatedBillingPolicyID DESC
    ) selectedPolicy
    OUTER APPLY
    (
        /* An eligible space overlapping ANY part of this period qualifies as an input.
           The future billing engine must preserve the user's whole-period rule. */
        SELECT COUNT(*) AS MatchedSpaces
        FROM Housing.BuildingSpace sp
        JOIN Housing.EstimatedBillingPolicyDetails policyRule
          ON policyRule.BuildingSpaceTypeID_FK=sp.BuildingSpaceTypeID_FK
         AND policyRule.MeterServiceTypeID_FK=st.meterServiceTypeID
         AND policyRule.EstimatedBillingPolicyID_FK=selectedPolicy.EstimatedBillingPolicyID
         AND policyRule.EstimatedBillingPolicyDetailsActive=1
        WHERE sp.BuildingDetailsID_FK=@BuildingDetailsID AND sp.BuildingSpaceActive=1
          AND (sp.BuildingSpaceStartDate IS NULL OR CONVERT(date,sp.BuildingSpaceStartDate)<=@ExitDate)
          AND (sp.BuildingSpaceEndDate IS NULL OR CONVERT(date,sp.BuildingSpaceEndDate)>=@MonthStart)
    ) spaces
    OUTER APPLY
    (
        SELECT COUNT(*) AS CountRates
        FROM Housing.MeterServiceTypeFixedAmount amount
        WHERE amount.MeterServiceTypeID_FK=st.meterServiceTypeID
          AND (amount.idaraID_FK=@IdaraID OR amount.idaraID_FK IS NULL)
          AND amount.FixedAmount>0
          AND (amount.MeterServiceTypeFixedAmountActive=1 OR amount.MeterServiceTypeFixedAmountEndDate IS NOT NULL)
          AND (amount.MeterServiceTypeFixedAmountStartDate IS NULL OR CONVERT(date,amount.MeterServiceTypeFixedAmountStartDate)<=d.BillDay)
          AND (amount.MeterServiceTypeFixedAmountEndDate IS NULL OR CONVERT(date,amount.MeterServiceTypeFixedAmountEndDate)>=d.BillDay)
    ) fallback
    OUTER APPLY
    (
        SELECT COUNT(*) AS CountBills
        FROM Housing.Bills b
        LEFT JOIN Housing.BillChargeType chargeType
          ON chargeType.BillChargeTypeID=b.BillChargeTypeID_FK
        WHERE b.residentInfoID_FK=@ResidentInfoID
          AND b.buildingDetailsID=@BuildingDetailsID
          AND b.idaraID_FK=@IdaraID
          AND (b.meterServiceTypeID=st.meterServiceTypeID
               OR (b.meterServiceTypeID IS NULL AND chargeType.MeterServiceTypeID_FK=st.meterServiceTypeID))
          AND b.BillActive=1
          AND b.BillChargeTypeID_FK IN (2,3,4)
          AND COALESCE(CONVERT(date,b.BillsFromDate),
                CASE WHEN b.PeriodYear BETWEEN 1753 AND 9999 AND b.PeriodMonth BETWEEN 1 AND 12
                THEN DATEFROMPARTS(b.PeriodYear,b.PeriodMonth,1) END) <=d.BillDay
          AND COALESCE(CONVERT(date,b.BillsToDate),
                CASE WHEN b.PeriodYear BETWEEN 1753 AND 9999 AND b.PeriodMonth BETWEEN 1 AND 12
                THEN EOMONTH(DATEFROMPARTS(b.PeriodYear,b.PeriodMonth,1)) END) >=d.BillDay
    ) existingBill
    WHERE st.meterServiceTypeActive=1
      AND (st.meterServiceTypeStartDate IS NULL OR CONVERT(date,st.meterServiceTypeStartDate)<=d.BillDay)
      AND (st.meterServiceTypeEndDate IS NULL OR CONVERT(date,st.meterServiceTypeEndDate)>=d.BillDay)
    OPTION (MAXRECURSION 40);

    IF @Action = N'PREVIEW'
    BEGIN
    -- Result 1: per-service method and date spans (NO prices or invoice changes).
    ;WITH Numbered AS
    (
        SELECT *, DATEDIFF(DAY,CONVERT(date,'20000101',112),BillDay)
            - ROW_NUMBER() OVER(PARTITION BY ServiceID,ProposedMethod,ISNULL(SelectedPolicyID,-1),
                                          CASE WHEN ExistingActiveBillsForDay>0 THEN 1 ELSE 0 END
                                ORDER BY BillDay) AS IslandKey
        FROM #ExitServiceDayPreview
    )
    SELECT ServiceID,MAX(ServiceName) AS ServiceName,
           MIN(BillDay) AS SegmentStart,MAX(BillDay) AS SegmentEnd,
           ProposedMethod,SelectedPolicyID,
           MAX(ReadingMeters) AS MaxReadingMeters,
           MAX(FixedMeters) AS MaxFixedMeters,
           MAX(EligibleSpaces) AS MaxEligibleSpaces,
           MAX(FixedFallbackRates) AS MaxFallbackRates,
           MAX(ExistingActiveBillsForDay) AS MaxExistingBillsPerDay,
           COUNT(*) AS DaysInSegment
    FROM Numbered
    GROUP BY ServiceID,ProposedMethod,SelectedPolicyID,
             CASE WHEN ExistingActiveBillsForDay>0 THEN 1 ELSE 0 END,IslandKey
    ORDER BY ServiceID,SegmentStart;

    -- Result 2: Any unexpected changes in method/policy within the same exit month.
    SELECT ServiceID,MAX(ServiceName) AS ServiceName,
           COUNT(DISTINCT ProposedMethod) AS DistinctMethods,
           COUNT(DISTINCT ISNULL(SelectedPolicyID,-1)) AS DistinctPolicyIDs,
           SUM(CASE WHEN ExistingActiveBillsForDay>0 THEN 1 ELSE 0 END) AS DaysWithExistingBill,
           SUM(CASE WHEN ProposedMethod IN ('NO_ELIGIBLE_RATE','NOT_LINKED_TO_BUILDING')
                    AND LinkedToIdara=1 THEN 1 ELSE 0 END) AS DaysWithMissingBuildingRate
    FROM #ExitServiceDayPreview
    GROUP BY ServiceID
    ORDER BY ServiceID;

    -- Result 3: Existing service bills overlapping the proposed month, if any.
    SELECT b.BillsID,b.BillTypeID_FK,b.BillChargeTypeID_FK,b.meterServiceTypeID,
           b.BillsFromDate,b.BillsToDate,b.PeriodYear,b.PeriodMonth,
           b.ExitRequestActionID_FK,b.TotalPrice,b.BillActive
    FROM Housing.Bills b
    WHERE b.residentInfoID_FK=@ResidentInfoID
      AND b.buildingDetailsID=@BuildingDetailsID
      AND b.idaraID_FK=@IdaraID
      AND b.BillActive=1 AND b.BillChargeTypeID_FK IN (2,3,4)
      AND COALESCE(CONVERT(date,b.BillsFromDate),
            CASE WHEN b.PeriodYear BETWEEN 1753 AND 9999 AND b.PeriodMonth BETWEEN 1 AND 12
            THEN DATEFROMPARTS(b.PeriodYear,b.PeriodMonth,1) END)<=@ExitDate
      AND COALESCE(CONVERT(date,b.BillsToDate),
            CASE WHEN b.PeriodYear BETWEEN 1753 AND 9999 AND b.PeriodMonth BETWEEN 1 AND 12
            THEN EOMONTH(DATEFROMPARTS(b.PeriodYear,b.PeriodMonth,1)) END)>=@MonthStart
    ORDER BY b.BillsToDate DESC,b.BillsID DESC;

    DROP TABLE #ExitServiceDayPreview;
    RETURN;
    END;

    -- EXIT_SERVICE_GENERATE_V1: never produces a reading-meter invoice.
    -- REGENERATE/CANCEL remain disabled until paid-bill and refund safeguards are implemented.
    IF @Action = N'GENERATE'
    BEGIN
        DECLARE @PriorTranCount INT = @@TRANCOUNT;
        BEGIN TRY
            IF @PriorTranCount = 0 BEGIN TRANSACTION;

            DECLARE @AppLockResult INT;
            DECLARE @AppLockResource NVARCHAR(255) =
                CONCAT(N'ExitServiceCycle:',@IdaraID,N':',@ResidentInfoID,N':',@BuildingDetailsID);
            EXEC @AppLockResult = sys.sp_getapplock
                 @Resource = @AppLockResource
               , @LockMode = N'Exclusive', @LockOwner = N'Transaction', @LockTimeout = 15000;
            IF @AppLockResult < 0
                THROW 50001, N'تعذر حجز معالجة خدمات الإخلاء؛ أعد المحاولة.', 1;

            -- Swap context validated above; original exit-cycle guard remains in original procedure.
-- EXIT_SERVICE_DAY_SEGMENTS_V2 (DRAFT): charge only uncovered eligible days.
            -- All authorization, cycle-state and locking guards above remain unchanged.
            -- Fail closed when an existing active bill cannot be assigned a trustworthy period.
            IF EXISTS
            (
                SELECT 1 FROM Housing.Bills b WITH (UPDLOCK,HOLDLOCK)
                LEFT JOIN Housing.BillChargeType ct ON ct.BillChargeTypeID=b.BillChargeTypeID_FK
                WHERE b.residentInfoID_FK=@ResidentInfoID AND b.buildingDetailsID=@BuildingDetailsID
                  AND b.idaraID_FK=@IdaraID AND b.BillActive=1
                  AND b.BillChargeTypeID_FK IN (2,3,4)
                  AND (b.meterServiceTypeID IS NOT NULL OR ct.MeterServiceTypeID_FK IS NOT NULL)
                  AND
                  (
                    (b.BillsFromDate IS NULL AND (b.PeriodYear NOT BETWEEN 1900 AND 9999 OR b.PeriodMonth NOT BETWEEN 1 AND 12))
                    OR (b.BillsToDate IS NULL AND (b.PeriodYear NOT BETWEEN 1900 AND 9999 OR b.PeriodMonth NOT BETWEEN 1 AND 12))
                  )
            )
                THROW 50001, N'توجد فاتورة خدمة نشطة لا يمكن تحديد فترة تغطيتها؛ يلزم مراجعتها قبل إصدار الإخلاء.', 1;

            DECLARE @TaxID INT=NULL, @TaxRatePercent DECIMAL(18,6)=NULL;
            SELECT TOP (1) @TaxID=t.taxID, @TaxRatePercent=t.taxRate
            FROM dbo.Tax t WHERE t.taxActive=1
              AND CONVERT(date,t.taxStartDate)<=@ExitDate
              AND (t.taxEndDate IS NULL OR CONVERT(date,t.taxEndDate)>=@ExitDate)
            ORDER BY t.taxStartDate DESC,t.taxID DESC;

            -- Daily candidates. The reading-meter billing route owns all reading-meter days.
            -- Fixed-meter rows must be generated per meter, not just per service.
            CREATE TABLE #ExitChargeDays
            (
                BillDay DATE NOT NULL,
                ServiceID INT NOT NULL,
                Method VARCHAR(25) NOT NULL,
                PolicyID BIGINT NULL,
                MeterID BIGINT NULL,
                MeterTypeID INT NULL,
                MeterNo NVARCHAR(100) NULL,
                MeterName NVARCHAR(200) NULL,
                FixedAmount DECIMAL(18,2) NULL,
                RateStatus NVARCHAR(30) NULL
            );
            -- For SERVICE_FIXED_FALLBACK / SPACE_ESTIMATED / missing-rate service paths.
            INSERT INTO #ExitChargeDays
                (BillDay,ServiceID,Method,PolicyID,FixedAmount,RateStatus)
            SELECT p.BillDay,p.ServiceID,
                   CASE WHEN p.ProposedMethod='SPACE_ESTIMATED'
                        THEN 'SPACE_ESTIMATED' ELSE 'SERVICE_FIXED_FALLBACK' END,
                   CASE WHEN p.ProposedMethod='SPACE_ESTIMATED' THEN p.SelectedPolicyID ELSE NULL END,
                   CASE WHEN p.ProposedMethod='SPACE_ESTIMATED' THEN NULL
                        ELSE COALESCE(rate.FixedAmount,0) END,
                   CASE WHEN p.ProposedMethod='SPACE_ESTIMATED' THEN NULL
                        WHEN rate.FixedAmount IS NULL THEN N'MISSING_RATE_ZERO'
                        WHEN rate.FixedAmount=0 THEN N'ZERO_CONFIGURED_RATE'
                        ELSE N'POSITIVE_RATE' END
            FROM #ExitServiceDayPreview p
            OUTER APPLY
            (
                SELECT TOP (1) fr.FixedAmount
                FROM Housing.MeterServiceTypeFixedAmount fr
                WHERE fr.MeterServiceTypeID_FK=p.ServiceID
                  AND (fr.idaraID_FK=@IdaraID OR fr.idaraID_FK IS NULL)
                  AND (fr.MeterServiceTypeFixedAmountActive=1 OR fr.MeterServiceTypeFixedAmountEndDate IS NOT NULL)
                  AND (fr.MeterServiceTypeFixedAmountStartDate IS NULL OR CONVERT(date,fr.MeterServiceTypeFixedAmountStartDate)<=p.BillDay)
                  AND (fr.MeterServiceTypeFixedAmountEndDate IS NULL OR CONVERT(date,fr.MeterServiceTypeFixedAmountEndDate)>=p.BillDay)
                ORDER BY CASE WHEN fr.idaraID_FK=@IdaraID THEN 0 ELSE 1 END,
                         fr.MeterServiceTypeFixedAmountStartDate DESC,fr.MeterServiceTypeFixedAmountID DESC
            ) rate
            WHERE p.LinkedToIdara=1 AND p.LinkedToBuilding=1
              AND p.ReadingMeters=0 AND p.FixedMeters=0
              AND p.ProposedMethod IN ('SPACE_ESTIMATED','SERVICE_FIXED_FALLBACK','NO_ELIGIBLE_RATE');

            -- FIXED_METER rows: one day per eligible physical fixed meter.
            INSERT INTO #ExitChargeDays
                (BillDay,ServiceID,Method,MeterID,MeterTypeID,MeterNo,MeterName,FixedAmount,RateStatus)
            SELECT DISTINCT p.BillDay,p.ServiceID,'FIXED_METER',m.meterID,mt.meterTypeID,
                   m.meterNo,m.meterName_A,COALESCE(rate.FixedAmount,0),
                   CASE WHEN rate.FixedAmount IS NULL THEN N'MISSING_RATE_ZERO'
                        WHEN rate.FixedAmount=0 THEN N'ZERO_CONFIGURED_RATE'
                        ELSE N'POSITIVE_RATE' END
            FROM #ExitServiceDayPreview p
            JOIN Housing.MeterForBuilding link
              ON link.buildingDetailsID_FK=@BuildingDetailsID AND link.IdaraID_FK=@IdaraID
            JOIN Housing.Meter m ON m.meterID=link.meterID_FK
            JOIN Housing.MeterType mt ON mt.meterTypeID=m.meterTypeID_FK
            OUTER APPLY
            (
                SELECT TOP (1) fr.FixedAmount
                FROM Housing.MeterTypeFixedAmount fr
                WHERE fr.MeterTypeID_FK=mt.meterTypeID
                  AND (fr.idaraID_FK=@IdaraID OR fr.idaraID_FK IS NULL)
                  AND (fr.MeterTypeFixedAmountActive=1 OR fr.MeterTypeFixedAmountEndDate IS NOT NULL)
                  AND (fr.MeterTypeFixedAmountStartDate IS NULL OR CONVERT(date,fr.MeterTypeFixedAmountStartDate)<=p.BillDay)
                  AND (fr.MeterTypeFixedAmountEndDate IS NULL OR CONVERT(date,fr.MeterTypeFixedAmountEndDate)>=p.BillDay)
                ORDER BY CASE WHEN fr.idaraID_FK=@IdaraID THEN 0 ELSE 1 END,
                         fr.MeterTypeFixedAmountStartDate DESC,fr.MeterTypeFixedAmountID DESC
            ) rate
            WHERE p.LinkedToIdara=1 AND p.ReadingMeters=0 AND p.FixedMeters>0
              AND mt.meterServiceTypeID_FK=p.ServiceID AND mt.MeterCalculateTypeID_FK=2
              AND mt.IdaraId_FK=@IdaraID
              AND link.meterForBuildingActive=1 AND m.meterActive=1 AND mt.meterTypeActive=1
              AND (link.meterForBuildingStartDate IS NULL OR CONVERT(date,link.meterForBuildingStartDate)<=p.BillDay)
              AND (link.meterForBuildingEndDate IS NULL OR CONVERT(date,link.meterForBuildingEndDate)>=p.BillDay)
              AND (m.meterStartDate IS NULL OR CONVERT(date,m.meterStartDate)<=p.BillDay)
              AND (m.meterEndDate IS NULL OR CONVERT(date,m.meterEndDate)>=p.BillDay);

            -- Prevent accidental omission if preview says fixed meters exist, but none is enumerable.
            IF EXISTS
            (
                SELECT 1 FROM #ExitServiceDayPreview p
                WHERE p.ReadingMeters=0 AND p.FixedMeters>0
                  AND (SELECT COUNT(*) FROM #ExitChargeDays d
                       WHERE d.BillDay=p.BillDay AND d.ServiceID=p.ServiceID AND d.Method='FIXED_METER')<>p.FixedMeters
            )
                THROW 50001, N'تعذر مطابقة جميع العدادات الثابتة خلال فترة الإخلاء.', 1;

            -- Coverage is per service for non-meter services; per meter for fixed-meter services.
            -- A reading-meter bill must NOT silently mask a different fixed meter.
            -- Explicit dates win; period fallback is used only for legacy null dates.
            CREATE TABLE #ExitUncoveredDays
            (
                BillDay DATE NOT NULL, ServiceID INT NOT NULL, Method VARCHAR(25) NOT NULL,
                PolicyID BIGINT NULL, MeterID BIGINT NULL, MeterTypeID INT NULL,
                MeterNo NVARCHAR(100) NULL, MeterName NVARCHAR(200) NULL,
                FixedAmount DECIMAL(18,2) NULL, RateStatus NVARCHAR(30) NULL
            );
            INSERT INTO #ExitUncoveredDays
            SELECT d.* FROM #ExitChargeDays d
            WHERE NOT EXISTS
            (
                SELECT 1
                FROM Housing.Bills b WITH (UPDLOCK,HOLDLOCK)
                LEFT JOIN Housing.BillChargeType ct ON ct.BillChargeTypeID=b.BillChargeTypeID_FK
                WHERE b.residentInfoID_FK=@ResidentInfoID AND b.buildingDetailsID=@BuildingDetailsID
                  AND b.idaraID_FK=@IdaraID AND b.BillActive=1
                  AND b.BillChargeTypeID_FK IN (2,3,4)
                  AND (b.meterServiceTypeID=d.ServiceID
                       OR (b.meterServiceTypeID IS NULL AND ct.MeterServiceTypeID_FK=d.ServiceID))
                  AND ( (d.MeterID IS NULL AND b.meterID IS NULL)
                        OR (d.MeterID IS NOT NULL AND b.meterID=d.MeterID) )
                  AND COALESCE(CONVERT(date,b.BillsFromDate),
                        CASE WHEN b.PeriodYear BETWEEN 1900 AND 9999 AND b.PeriodMonth BETWEEN 1 AND 12
                             THEN DATEFROMPARTS(b.PeriodYear,b.PeriodMonth,1) END)<=d.BillDay
                  AND COALESCE(CONVERT(date,b.BillsToDate),
                        CASE WHEN b.PeriodYear BETWEEN 1900 AND 9999 AND b.PeriodMonth BETWEEN 1 AND 12
                             THEN EOMONTH(DATEFROMPARTS(b.PeriodYear,b.PeriodMonth,1)) END)>=d.BillDay
            );

            -- Group consecutive missing dates with matching method, meter, rate and policy.
            CREATE TABLE #BillTargets
            (
                TargetID INT IDENTITY(1,1) PRIMARY KEY,
                ServiceID INT NOT NULL, Method VARCHAR(25) NOT NULL,
                ChargeTypeID INT NULL,
                SegmentFrom DATE NOT NULL, SegmentTo DATE NOT NULL,
                PolicyID BIGINT NULL, MeterID BIGINT NULL, MeterTypeID INT NULL,
                MeterNo NVARCHAR(100) NULL, MeterName NVARCHAR(200) NULL,
                FixedAmount DECIMAL(18,2) NULL, RateStatus NVARCHAR(30) NULL,
                TaxApplicable BIT NOT NULL, TaxInclusive BIT NOT NULL
            );
            ;WITH Islands AS
            (
                SELECT d.*,
                       DATEDIFF(DAY,CONVERT(date,'20000101',112),d.BillDay)
                        - ROW_NUMBER() OVER
                          (PARTITION BY d.ServiceID,d.Method,ISNULL(d.MeterID,-1),
                                        ISNULL(d.PolicyID,-1),ISNULL(d.FixedAmount,-1),ISNULL(d.RateStatus,N'-')
                           ORDER BY d.BillDay) AS IslandKey
                FROM #ExitUncoveredDays d
            ), Segments AS
            (
                SELECT ServiceID,Method,PolicyID,MeterID,MeterTypeID,
                       MAX(MeterNo) MeterNo,MAX(MeterName) MeterName,
                       FixedAmount,RateStatus, MIN(BillDay) SegmentFrom,MAX(BillDay) SegmentTo
                FROM Islands
                GROUP BY ServiceID,Method,PolicyID,MeterID,MeterTypeID,FixedAmount,RateStatus,IslandKey
            )
            INSERT INTO #BillTargets
                (ServiceID,Method,ChargeTypeID,SegmentFrom,SegmentTo,PolicyID,MeterID,MeterTypeID,
                 MeterNo,MeterName,FixedAmount,RateStatus,TaxApplicable,TaxInclusive)
            SELECT s.ServiceID,s.Method,ct.BillChargeTypeID,s.SegmentFrom,s.SegmentTo,
                   s.PolicyID,s.MeterID,s.MeterTypeID,s.MeterNo,s.MeterName,s.FixedAmount,s.RateStatus,
                   COALESCE(p.TaxApplicable,CONVERT(bit,1)),COALESCE(p.TaxInclusive,CONVERT(bit,0))
            FROM Segments s
            OUTER APPLY
            (
                SELECT TOP (1) BillChargeTypeID FROM Housing.BillChargeType ct
                WHERE ct.MeterServiceTypeID_FK=s.ServiceID AND ct.BillChargeTypeActive=1
                  AND ct.BillChargeTypeID IN (2,3,4)
                ORDER BY ct.BillChargeTypeID
            ) ct
            LEFT JOIN Housing.EstimatedBillingPolicy p
              ON s.Method='SPACE_ESTIMATED'
             AND p.EstimatedBillingPolicyID=s.PolicyID AND p.EstimatedBillingPolicyActive=1;

            IF EXISTS (SELECT 1 FROM #BillTargets WHERE ChargeTypeID IS NULL)
                THROW 50001, N'لا يوجد نوع رسم نشط مطابق للخدمة.', 1;
            IF EXISTS (SELECT 1 FROM #BillTargets WHERE Method='SPACE_ESTIMATED' AND PolicyID IS NULL)
                THROW 50001, N'سياسة تقدير الخدمات غير متاحة.', 1;
            IF @TaxRatePercent IS NULL AND EXISTS (SELECT 1 FROM #BillTargets WHERE TaxApplicable=1)
                THROW 50001, N'تعذر تحديد ضريبة الخدمات السارية في تاريخ الإخلاء.', 1;

            DECLARE @BillID BIGINT, @TargetID INT=0, @TotalTargets INT;
            SELECT @TotalTargets=COUNT(*) FROM #BillTargets;
            DECLARE @BuildingNo NVARCHAR(200), @UtilityTypeID INT;
            SELECT @BuildingNo=bd.buildingDetailsNo,@UtilityTypeID=bd.buildingUtilityTypeID_FK
            FROM Housing.BuildingDetails bd
            WHERE bd.buildingDetailsID=@BuildingDetailsID AND bd.IdaraId_FK=@IdaraID;

            WHILE @TargetID < @TotalTargets
            BEGIN
                SET @TargetID=@TargetID+1;
                DECLARE @TargetService INT,@TargetCharge INT,@TargetMethod VARCHAR(25),
                        @TargetPolicy BIGINT,@TargetMeter BIGINT,@TargetMeterType INT,
                        @TargetMeterNo NVARCHAR(100),@TargetMeterName NVARCHAR(200),
                        @TargetFixed DECIMAL(18,2),@TargetRateStatus NVARCHAR(30),
                        @SegmentFrom DATE,@SegmentTo DATE,@TaxApp BIT,@TaxIncl BIT;
                SELECT @TargetService=ServiceID,@TargetCharge=ChargeTypeID,
                       @TargetMethod=Method,@TargetPolicy=PolicyID,
                       @TargetMeter=MeterID,@TargetMeterType=MeterTypeID,
                       @TargetMeterNo=MeterNo,@TargetMeterName=MeterName,
                       @TargetFixed=FixedAmount,@TargetRateStatus=RateStatus,
                       @SegmentFrom=SegmentFrom,@SegmentTo=SegmentTo,
                       @TaxApp=TaxApplicable,@TaxIncl=TaxInclusive
                FROM #BillTargets WHERE TargetID=@TargetID;

                -- 30/360 segment convention, mirroring the existing fixed billing engine.
                DECLARE @SegmentBillingDays INT =
                      (YEAR(@SegmentTo)-YEAR(@SegmentFrom))*360
                    + (MONTH(@SegmentTo)-MONTH(@SegmentFrom))*30
                    + CASE WHEN @SegmentTo=EOMONTH(@SegmentTo) AND DAY(@SegmentTo)<30 THEN 30
                           WHEN DAY(@SegmentTo)>30 THEN 30 ELSE DAY(@SegmentTo) END
                    - CASE WHEN @SegmentFrom=EOMONTH(@SegmentFrom) AND DAY(@SegmentFrom)<30 THEN 30
                           WHEN DAY(@SegmentFrom)>30 THEN 30 ELSE DAY(@SegmentFrom) END+1;
                IF @SegmentBillingDays NOT BETWEEN 1 AND 30
                    THROW 50001, N'مدة شريحة فوترة خدمات الإخلاء غير صحيحة.', 1;

                DECLARE @BeforeTax DECIMAL(18,2)=0,@AmountTax DECIMAL(18,2)=0,
                        @AmountTotal DECIMAL(18,2)=0;
                IF @TargetMethod='SPACE_ESTIMATED'
                BEGIN
                    CREATE TABLE #SpaceAmounts
                    (
                        BuildingSpaceTypeID INT NOT NULL,
                        SpaceCode NVARCHAR(50) NULL,SpaceName NVARCHAR(100) NULL,
                        SpaceCount INT NOT NULL,AverageConsumption DECIMAL(18,6) NOT NULL,
                        UsageFactor DECIMAL(18,6) NOT NULL,UnitPrice DECIMAL(18,6) NOT NULL,
                        UnitCode NVARCHAR(30) NOT NULL,
                        BeforeTax DECIMAL(18,2) NOT NULL,Tax DECIMAL(18,2) NOT NULL,
                        Total DECIMAL(18,2) NOT NULL
                    );
                    ;WITH SpaceCounts AS
                    (
                        SELECT sp.BuildingSpaceTypeID_FK,COUNT(*) AS SpaceCount
                        FROM Housing.BuildingSpace sp
                        WHERE sp.BuildingDetailsID_FK=@BuildingDetailsID AND sp.BuildingSpaceActive=1
                          AND (sp.BuildingSpaceStartDate IS NULL OR sp.BuildingSpaceStartDate<=@SegmentTo)
                          AND (sp.BuildingSpaceEndDate IS NULL OR sp.BuildingSpaceEndDate>=@SegmentFrom)
                        GROUP BY sp.BuildingSpaceTypeID_FK
                    )
                    INSERT #SpaceAmounts
                    SELECT typ.BuildingSpaceTypeID,typ.BuildingSpaceTypeCode,
                           typ.BuildingSpaceTypeName_A,c.SpaceCount,rule_.AverageDailyConsumption,
                           rule_.UsageFactor,rule_.UnitPrice,rule_.UnitCode,
                           CAST(CASE WHEN @TaxApp=1 AND @TaxIncl=1
                                     THEN raw_.RawAmount/(1+ISNULL(@TaxRatePercent,0)/100.0)
                                     ELSE raw_.RawAmount END AS DECIMAL(18,2)),
                           CAST(CASE WHEN @TaxApp=0 THEN 0
                                     WHEN @TaxIncl=1 THEN raw_.RawAmount-
                                          raw_.RawAmount/(1+ISNULL(@TaxRatePercent,0)/100.0)
                                     ELSE raw_.RawAmount*(@TaxRatePercent/100.0) END AS DECIMAL(18,2)),
                           CAST(CASE WHEN @TaxApp=1 AND @TaxIncl=0
                                     THEN raw_.RawAmount*(1+@TaxRatePercent/100.0)
                                     ELSE raw_.RawAmount END AS DECIMAL(18,2))
                    FROM SpaceCounts c
                    JOIN Housing.BuildingSpaceType typ ON typ.BuildingSpaceTypeID=c.BuildingSpaceTypeID_FK
                      AND typ.BuildingSpaceTypeActive=1
                    JOIN Housing.EstimatedBillingPolicyDetails rule_
                      ON rule_.EstimatedBillingPolicyID_FK=@TargetPolicy
                     AND rule_.MeterServiceTypeID_FK=@TargetService
                     AND rule_.BuildingSpaceTypeID_FK=c.BuildingSpaceTypeID_FK
                     AND rule_.EstimatedBillingPolicyDetailsActive=1
                    CROSS APPLY
                    (
                        SELECT CAST(c.SpaceCount*rule_.AverageDailyConsumption*
                          rule_.UsageFactor*rule_.UnitPrice*@SegmentBillingDays AS DECIMAL(18,6)) AS RawAmount
                    ) raw_;
                    IF NOT EXISTS(SELECT 1 FROM #SpaceAmounts)
                        THROW 50001, N'لا توجد فراغات مؤهلة لشريحة فاتورة الإخلاء التقديرية.', 1;
                    SELECT @BeforeTax=SUM(BeforeTax),@AmountTax=SUM(Tax),
                           @AmountTotal=SUM(Total) FROM #SpaceAmounts;
                END
                ELSE
                BEGIN
                    SET @BeforeTax=CAST(@TargetFixed*@SegmentBillingDays/30.0 AS DECIMAL(18,2));
                    SET @AmountTax=CASE WHEN @TaxApp=1
                         THEN CAST(@BeforeTax*@TaxRatePercent/100.0 AS DECIMAL(18,2))
                         ELSE 0 END;
                    SET @AmountTotal=@BeforeTax+@AmountTax;
                END;
                IF @AmountTotal<0 OR @AmountTotal IS NULL
                    THROW 50001, N'المبلغ المحتسب لشريحة فاتورة الإخلاء غير صالح.', 1;

                DECLARE @PeriodID INT=NULL;
                SELECT TOP(1) @PeriodID=period.billPeriodID
                FROM Housing.BillPeriodType periodType
                JOIN Housing.BillPeriod period ON period.billPeriodTypeID_FK=periodType.billPeriodTypeID
                                           AND period.IdaraId_FK=@IdaraID
                WHERE periodType.meterServiceTypeID_FK=@TargetService
                  AND period.billPeriodStartDate<=@SegmentTo
                  AND period.billPeriodEndDate>=@SegmentFrom
                ORDER BY period.billPeriodID DESC;

                INSERT INTO Housing.Bills
                (BillsUID,BillChargeTypeID_FK,BillTypeID_FK,CurrentPeriodID,
                 PeriodMonth,PeriodYear,CurrentPeriodTax,meterNo,meterID,meterName_A,
                 buildingDetailsNo,buildingUtilityTypeID,buildingDetailsID,meterTypeID,meterServiceTypeID,
                 residentInfoID_FK,generalNo_FK,CurrentRead,LastRead,ReadDiff,
                 PRICE,PRICETAX,meterServicePrice,meterServicePriceTAX,TotalPrice,
                 BillsFromDate,BillsToDate,BillActive,idaraID_FK,entryData,hostName,
                 ExitRequestActionID_FK)
                VALUES
                (NEWID(),@TargetCharge,3,@PeriodID,MONTH(@SegmentFrom),YEAR(@SegmentFrom),
                 ISNULL(@TaxRatePercent,0),@TargetMeterNo,@TargetMeter,@TargetMeterName,
                 @BuildingNo,@UtilityTypeID,@BuildingDetailsID,@TargetMeterType,@TargetService,
                 @ResidentInfoID,@GeneralNo,0,0,0,
                 @BeforeTax,@AmountTax,0,0,@AmountTotal,
                 @SegmentFrom,@SegmentTo,1,@IdaraID,@EntryData,@HostName,@ExitRequestActionID);
                SET @BillID=SCOPE_IDENTITY();
                INSERT Housing.HousingSwapBillLink(housingSwapFinancialPreparationID_FK,BillsID_FK,LinkRole,IsActive,IdaraID,entryData,hostName)
                VALUES(@PrepID,@BillID,2,1,@IdaraID,@EntryData,@HostName);

                INSERT INTO Housing.BillCalculation
                (BillsID_FK,CalculationMethod,EstimatedBillingPolicyID_FK,BillingDays,
                 TaxApplicable,TaxInclusive,TaxID_FK,TaxRate,
                 AmountBeforeTax,TaxAmount,TotalAmount,CalculationReason,entryData,hostName)
                VALUES
                (@BillID,CASE WHEN @TargetMethod='FIXED_METER' THEN N'METER_FIXED'
                              ELSE CONVERT(NVARCHAR(40),@TargetMethod) END,
                 @TargetPolicy,@SegmentBillingDays,
                 @TaxApp,@TaxIncl,CASE WHEN @TaxApp=1 THEN @TaxID ELSE NULL END,
                 CASE WHEN @TaxApp=1 THEN @TaxRatePercent/100.0 ELSE 0 END,
                 @BeforeTax,@AmountTax,@AmountTotal,
                 CASE WHEN @TargetRateStatus=N'MISSING_RATE_ZERO'
                      THEN N'MISSING_RATE_ZERO | لم توجد تعرفة مؤهلة؛ رصدت الفترة بقيمة صفرية دون مطالبة.'
                      WHEN @TargetRateStatus=N'ZERO_CONFIGURED_RATE'
                      THEN N'ZERO_CONFIGURED_RATE | التعرفة المعتمدة صفرية لهذه الفترة.'
                      ELSE N'فاتورة خدمات الإخلاء عن أيام غير مغطاة بفواتير سابقة.' END,
                 @EntryData,@HostName);

                IF @TargetMethod='SPACE_ESTIMATED'
                BEGIN
                    DECLARE @CalculationID BIGINT=SCOPE_IDENTITY();
                    INSERT INTO Housing.BillCalculationDetails
                    (BillCalculationID_FK,BuildingSpaceTypeID_FK,SpaceTypeCode,SpaceTypeName_A,
                     SpaceCount,AverageDailyConsumption,UsageFactor,UnitPrice,UnitCode,BillingDays,
                     AmountBeforeTax,TaxAmount,TotalAmount,entryData,hostName)
                    SELECT @CalculationID,BuildingSpaceTypeID,SpaceCode,SpaceName,
                           SpaceCount,AverageConsumption,UsageFactor,UnitPrice,UnitCode,@SegmentBillingDays,
                           BeforeTax,Tax,Total,@EntryData,@HostName FROM #SpaceAmounts;
                    DROP TABLE #SpaceAmounts;
                END;
            END;
            IF @PriorTranCount=0 COMMIT TRANSACTION;
            DROP TABLE #ExitServiceDayPreview;
            RETURN;
        END TRY
        BEGIN CATCH
            IF CURSOR_STATUS('local','ServiceCursor')>=-1
            BEGIN
                IF CURSOR_STATUS('local','ServiceCursor')>=0 CLOSE ServiceCursor;
                DEALLOCATE ServiceCursor;
            END;
            IF @PriorTranCount=0 AND XACT_STATE()<>0 ROLLBACK TRANSACTION;
            THROW;
        END CATCH;
    END;
END;

*/
