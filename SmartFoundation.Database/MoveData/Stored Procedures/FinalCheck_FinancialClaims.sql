CREATE PROCEDURE MoveData.FinalCheck_FinancialClaims
    @IdaraId bigint = 1,
    @CutoverDate date,
    @WaterMonthlyAmount decimal(18,2) = 8.25,
    @ShowDetails bit = 1
AS
BEGIN
    SET NOCOUNT ON;

    IF DB_NAME() <> N'DATACORE'
        THROW 59300, N'يجب تنفيذ التدقيق داخل DATACORE.', 1;

    IF @IdaraId IS NULL OR @IdaraId <> 1
        THROW 59301, N'التدقيق الحالي مخصص للإدارة رقم 1.', 1;

    IF @CutoverDate IS NULL
       OR @CutoverDate > CONVERT(date,GETDATE())
       OR @WaterMonthlyAmount IS NULL
       OR @WaterMonthlyAmount < 0
        THROW 59302, N'معاملات التدقيق المالي غير صحيحة.', 1;

    DECLARE @HistoricalEndDate date =
        EOMONTH(DATEADD(month,-1,@CutoverDate));

    DECLARE @RentStart date = '20171001';
    DECLARE @WaterStart date = '20240101';

    CREATE TABLE #Checks
    (
        CheckID int IDENTITY(1,1),
        CheckName nvarchar(300),
        ExpectedValue bigint,
        ActualValue bigint,
        Result nvarchar(30)
    );

    --------------------------------------------------
    -- 1. تحديد المستفيدين المؤهلين من المصدر
    --------------------------------------------------

    SELECT
        TRY_CONVERT(bigint,r.generalNo) AS GeneralNo,
        TRY_CONVERT(bigint,r.residentInfoID) AS ResidentID
    INTO #Eligible
    FROM KFMC.Housing.ResidentInfo r
    WHERE r.residentInfoActive = 1
      AND TRY_CONVERT(bigint,r.generalNo) NOT IN (0,1,18)
      AND EXISTS
      (
          SELECT 1
          FROM KFMC.Housing.BuildingAction a
          WHERE a.generalNo_FK = r.generalNo
          GROUP BY a.generalNo_FK
          HAVING COUNT_BIG(*) > 1
             OR MAX(CASE
                    WHEN a.buildingActionTypeID_FK <> 6
                    THEN 1 ELSE 0 END) = 1
      );

    CREATE INDEX IX_Eligible
        ON #Eligible(GeneralNo);

    --------------------------------------------------
    -- 2. مطالبات الكهرباء المتوقعة
    --------------------------------------------------

    ;WITH Ranked AS
    (
        SELECT
            s.*,
            CASE
                WHEN ISNULL(s.BillActive,1) = 1
                 AND s.PeriodYear = 2024
                 AND s.PeriodMonth = 10
                THEN ROW_NUMBER() OVER
                (
                    PARTITION BY
                        s.generalNo_FK,
                        s.buildingDetailsNo,
                        s.PeriodYear,
                        s.PeriodMonth,
                        CAST(ISNULL(s.TotalPrice,0)
                             AS decimal(18,2)),
                        s.meterID,
                        s.meterNo,
                        s.meterReadID
                    ORDER BY
                        CASE WHEN EXISTS
                        (
                            SELECT 1
                            FROM KFMC.Housing.BillsDeductListDetails d
                            WHERE d.billsID_FK = s.BillsID
                              AND d.billPaid = 1
                              AND d.paidAmount IS NOT NULL
                        )
                        THEN 1 ELSE 0 END DESC,
                        s.BillsID
                )
                ELSE 1
            END AS MigrationRank
        FROM KFMC.Housing.Bills s
    )
    SELECT
        s.*,
        e.ResidentID AS ExpectedResidentID
    INTO #Electric
    FROM Ranked s
    LEFT JOIN #Eligible e
        ON e.GeneralNo = s.generalNo_FK
    WHERE s.MigrationRank = 1
      AND
      (
          s.generalNo_FK IS NULL
          OR e.ResidentID IS NOT NULL
      );

    CREATE INDEX IX_Electric ON #Electric(BillsID);

    SELECT
        s.BillsID,
        CASE
            WHEN t.BillsID IS NULL
                THEN N'مطالبة كهرباء مفقودة'

            WHEN EXISTS
            (
                SELECT
                    s.BillsUID,
                    s.ExpectedResidentID,
                    s.generalNo_FK,
                    s.buildingDetailsID,
                    s.buildingDetailsNo COLLATE DATABASE_DEFAULT,
                    s.PeriodYear,
                    s.PeriodMonth,
                    s.meterID,
                    s.meterNo COLLATE DATABASE_DEFAULT,
                    s.meterReadID,
                    s.CurrentRead,
                    s.LastRead,
                    s.ReadDiff,
                    s.PRICE,
                    s.PRICETAX,
                    s.meterServicePrice,
                    s.meterServicePriceTAX,
                    s.TotalPrice,
                    s.BillTypeID_FK,
                    s.BillActive

                EXCEPT

                SELECT
                    t.BillsUID,
                    t.residentInfoID_FK,
                    t.generalNo_FK,
                    t.buildingDetailsID,
                    t.buildingDetailsNo COLLATE DATABASE_DEFAULT,
                    t.PeriodYear,
                    t.PeriodMonth,
                    t.meterID,
                    t.meterNo COLLATE DATABASE_DEFAULT,
                    t.meterReadID,
                    t.CurrentRead,
                    t.LastRead,
                    t.ReadDiff,
                    t.PRICE,
                    t.PRICETAX,
                    t.meterServicePrice,
                    t.meterServicePriceTAX,
                    t.TotalPrice,
                    t.BillTypeID_FK,
                    t.BillActive
            )
                THEN N'اختلاف بيانات مطالبة الكهرباء'

            ELSE N'مطابق'
        END AS AuditResult

    INTO #ElectricAudit

    FROM #Electric s
    LEFT JOIN Housing.Bills t
        ON t.BillsID = s.BillsID
       AND t.BillChargeTypeID_FK = 2
       AND t.idaraID_FK = @IdaraId;

    SELECT t.BillsID
    INTO #ElectricExtra
    FROM Housing.Bills t
    WHERE t.BillChargeTypeID_FK = 2
      AND t.idaraID_FK = @IdaraId
      AND NOT EXISTS
      (
          SELECT 1 FROM #Electric s
          WHERE s.BillsID = t.BillsID
      );

    --------------------------------------------------
    -- 3. إعادة بناء دورات الإشغال التاريخية
    --------------------------------------------------

    SELECT
        a.buildingActionID AS SourceActionID,
        a.generalNo_FK AS GeneralNo,
        b.buildingDetailsID AS BuildingID,
        CONVERT(date,a.buildingActionDate) AS OccupancyFrom,
        CONVERT(date,x.ExitDate) AS ExitDate,
        CONVERT(date,n.NextOccupancyDate) AS NextOccupancyDate

    INTO #Occupancy

    FROM KFMC.Housing.BuildingAction a

    JOIN KFMC.Housing.BuildingDetails b
        ON LTRIM(RTRIM(b.buildingDetailsNo)) =
           LTRIM(RTRIM(a.buildingDetailsNo))

    OUTER APPLY
    (
        SELECT TOP (1)
            z.buildingActionDate AS ExitDate
        FROM KFMC.Housing.BuildingAction z
        WHERE z.buildingActionTypeID_FK = 3
          AND z.buildingActionActive = 1
          AND z.generalNo_FK = a.generalNo_FK
          AND LTRIM(RTRIM(z.buildingDetailsNo)) =
              LTRIM(RTRIM(a.buildingDetailsNo))
          AND z.buildingActionDate >= a.buildingActionDate
          AND
          (
              z.buildingActionParentID = a.buildingActionID
              OR z.buildingActionParentID IS NULL
          )
        ORDER BY
            CASE WHEN z.buildingActionParentID =
                      a.buildingActionID
                 THEN 0 ELSE 1 END,
            z.buildingActionDate,
            z.buildingActionID
    ) x

    OUTER APPLY
    (
        SELECT TOP (1)
            z.buildingActionDate AS NextOccupancyDate
        FROM KFMC.Housing.BuildingAction z
        WHERE z.buildingActionTypeID_FK = 2
          AND z.buildingActionActive = 1
          AND LTRIM(RTRIM(z.buildingDetailsNo)) =
              LTRIM(RTRIM(a.buildingDetailsNo))
          AND z.buildingActionDate > a.buildingActionDate
        ORDER BY
            z.buildingActionDate,
            z.buildingActionID
    ) n

    WHERE a.buildingActionTypeID_FK = 2
      AND a.buildingActionActive = 1
      AND a.buildingActionDate IS NOT NULL
      AND CONVERT(date,a.buildingActionDate)
          <= @HistoricalEndDate;

    CREATE INDEX IX_Occupancy
        ON #Occupancy(BuildingID,OccupancyFrom);

    --------------------------------------------------
    -- 4. فترات الإشغال المؤهلة للمطالبات
    --------------------------------------------------

    SELECT
        o.*,
        e.ResidentID,

        CASE
            WHEN o.ExitDate IS NOT NULL
             AND o.ExitDate <= @HistoricalEndDate
             AND
             (
                 o.NextOccupancyDate IS NULL
                 OR o.ExitDate < o.NextOccupancyDate
             )
                THEN o.ExitDate

            WHEN o.NextOccupancyDate IS NOT NULL
             AND DATEADD(day,-1,o.NextOccupancyDate)
                 < @HistoricalEndDate
                THEN DATEADD(day,-1,o.NextOccupancyDate)

            ELSE @HistoricalEndDate
        END AS OccupancyTo

    INTO #ResidentPeriods

    FROM #Occupancy o
    JOIN #Eligible e
        ON e.GeneralNo = o.GeneralNo;

    --------------------------------------------------
    -- 5. توليد الأشهر التاريخية
    --------------------------------------------------

    ;WITH Months AS
    (
        SELECT @RentStart AS MonthStart

        UNION ALL

        SELECT DATEADD(month,1,MonthStart)
        FROM Months
        WHERE DATEADD(month,1,MonthStart)
              <= @HistoricalEndDate
    )
    SELECT MonthStart,EOMONTH(MonthStart) AS MonthEnd
    INTO #Months
    FROM Months
    WHERE MonthStart <= @HistoricalEndDate
    OPTION (MAXRECURSION 0);

    SELECT
        p.ResidentID,
        p.GeneralNo,
        p.BuildingID,
        p.OccupancyFrom,
        p.OccupancyTo,
        p.ExitDate,
        m.MonthStart,

        CASE WHEN p.OccupancyFrom > m.MonthStart
             THEN p.OccupancyFrom
             ELSE m.MonthStart END AS FromDate,

        CASE WHEN p.OccupancyTo < m.MonthEnd
             THEN p.OccupancyTo
             ELSE m.MonthEnd END AS ToDate

    INTO #ResidentMonths

    FROM #ResidentPeriods p
    JOIN #Months m
        ON m.MonthStart <= p.OccupancyTo
       AND m.MonthEnd >= p.OccupancyFrom

    WHERE p.OccupancyFrom <= p.OccupancyTo;

    --------------------------------------------------
    -- 6. جدول المطالبات التاريخية المتوقعة
    --------------------------------------------------

    CREATE TABLE #ExpectedHistory
    (
        ChargeType int,
        BillType int,
        ResidentID bigint NULL,
        GeneralNo bigint NULL,
        BuildingID bigint,
        PeriodYear int,
        PeriodMonth int,
        FromDate date,
        ToDate date,
        Amount decimal(18,2)
    );

    --------------------------------------------------
    -- 7. توليد مطالبات الإيجار المتوقعة
    --------------------------------------------------

    SELECT DISTINCT buildingDetailsID_FK AS BuildingID
    INTO #TariffBuildings
    FROM Housing.BuildingRent;

    CREATE UNIQUE CLUSTERED INDEX IX_TariffBuildings
        ON #TariffBuildings(BuildingID);

    INSERT #ExpectedHistory
    SELECT
        1,
        CASE WHEN m.ToDate = m.ExitDate
             THEN 3 ELSE 2 END,
        m.ResidentID,
        m.GeneralNo,
        m.BuildingID,
        YEAR(m.MonthStart),
        MONTH(m.MonthStart),

        CASE WHEN tr.BuildingID IS NOT NULL
                  AND bounds.FirstStart > m.FromDate
             THEN bounds.FirstStart
             ELSE m.FromDate END,

        CASE WHEN tr.BuildingID IS NOT NULL
                  AND bounds.LastEnd < m.ToDate
             THEN bounds.LastEnd
             ELSE m.ToDate END,

        ISNULL(r.RentForMonth,0)

    FROM #ResidentMonths m

    LEFT JOIN #TariffBuildings tr
        ON tr.BuildingID = m.BuildingID

    OUTER APPLY Housing.fn_CalcBuildingRent_ForOneMonth
    (
        CONVERT(int,m.BuildingID),
        m.OccupancyFrom,
        YEAR(m.MonthStart),
        MONTH(m.MonthStart),
        m.OccupancyTo
    ) r

    OUTER APPLY
    (
        SELECT
            MIN(CONVERT(date,t.buildingRentStartDate))
                AS FirstStart,

            MAX(ISNULL(CONVERT(date,t.buildingRentEndDate),
                       CONVERT(date,'99991231')))
                AS LastEnd
        FROM Housing.BuildingRent t
        WHERE t.buildingDetailsID_FK = m.BuildingID
          AND t.buildingRentStartDate IS NOT NULL
          AND CONVERT(date,t.buildingRentStartDate)
              <= m.ToDate
          AND
          (
              t.buildingRentEndDate IS NULL
              OR CONVERT(date,t.buildingRentEndDate)
                 >= m.FromDate
          )
    ) bounds

    WHERE tr.BuildingID IS NULL
       OR ISNULL(r.Days30InMonth,0) > 0;

    --------------------------------------------------
    -- 8. فترات الماء أثناء الإشغال
    --------------------------------------------------

    SELECT
        CASE WHEN ToDate = ExitDate
             THEN 3 ELSE 2 END AS BillType,
        ResidentID,
        GeneralNo,
        BuildingID,
        FromDate,
        ToDate

    INTO #WaterPeriods

    FROM #ResidentMonths
    WHERE FromDate >= @WaterStart;

    --------------------------------------------------
    -- 9. إعادة بناء فترات شغور المباني
    --------------------------------------------------

    ;WITH VacancyBase AS
    (
        SELECT
            BuildingID,
            SourceActionID,
            OccupancyFrom,

            CASE WHEN ExitDate IS NOT NULL
                       AND ExitDate < @HistoricalEndDate
                 THEN ExitDate
                 ELSE @HistoricalEndDate
            END AS OccupancyTo

        FROM #Occupancy
    ),
    Ordered AS
    (
        SELECT *,
            MAX(OccupancyTo) OVER
            (
                PARTITION BY BuildingID
                ORDER BY OccupancyFrom,SourceActionID
                ROWS BETWEEN UNBOUNDED PRECEDING
                         AND 1 PRECEDING
            ) AS PreviousMaximumTo
        FROM VacancyBase
        WHERE OccupancyFrom <= OccupancyTo
    ),
    Tagged AS
    (
        SELECT *,
            SUM(CASE
                WHEN PreviousMaximumTo IS NULL
                  OR OccupancyFrom >
                     DATEADD(day,1,PreviousMaximumTo)
                THEN 1 ELSE 0 END) OVER
            (
                PARTITION BY BuildingID
                ORDER BY OccupancyFrom,SourceActionID
                ROWS UNBOUNDED PRECEDING
            ) AS IslandID
        FROM Ordered
    ),
    Islands AS
    (
        SELECT
            BuildingID,
            MIN(OccupancyFrom) AS OccupancyFrom,
            MAX(OccupancyTo) AS OccupancyTo
        FROM Tagged
        GROUP BY BuildingID,IslandID
    ),
    NextIsland AS
    (
        SELECT *,
            LEAD(OccupancyFrom) OVER
            (
                PARTITION BY BuildingID
                ORDER BY OccupancyFrom,OccupancyTo
            ) AS NextOccupancyFrom
        FROM Islands
    ),
    Vacancies AS
    (
        SELECT
            BuildingID,
            DATEADD(day,1,OccupancyTo) AS VacancyFrom,

            CASE WHEN NextOccupancyFrom IS NOT NULL
                 THEN DATEADD(day,-1,NextOccupancyFrom)
                 ELSE @HistoricalEndDate
            END AS VacancyTo

        FROM NextIsland
        WHERE OccupancyTo < @HistoricalEndDate
    )
    INSERT #WaterPeriods
    SELECT DISTINCT
        2,
        NULL,
        NULL,
        v.BuildingID,

        CASE WHEN v.VacancyFrom > m.MonthStart
             THEN v.VacancyFrom
             ELSE m.MonthStart END,

        CASE WHEN v.VacancyTo < m.MonthEnd
             THEN v.VacancyTo
             ELSE m.MonthEnd END

    FROM Vacancies v
    JOIN #Months m
        ON m.MonthStart <= v.VacancyTo
       AND m.MonthEnd >= v.VacancyFrom

    WHERE m.MonthStart >= @WaterStart
      AND v.VacancyFrom <= v.VacancyTo;

    --------------------------------------------------
    -- 10. احتساب مطالبات الماء
    --------------------------------------------------

    INSERT #ExpectedHistory
    SELECT
        3,
        BillType,
        ResidentID,
        GeneralNo,
        BuildingID,
        YEAR(FromDate),
        MONTH(FromDate),
        FromDate,
        ToDate,

        CAST
        (
            (@WaterMonthlyAmount / 30.0)
            *
            (
                (YEAR(ToDate)-YEAR(FromDate))*360
                +(MONTH(ToDate)-MONTH(FromDate))*30

                + CASE
                    WHEN ToDate = EOMONTH(ToDate)
                      OR DAY(ToDate)>30 THEN 30
                    ELSE DAY(ToDate)
                  END

                - CASE
                    WHEN FromDate = EOMONTH(FromDate)
                      OR DAY(FromDate)>30 THEN 30
                    ELSE DAY(FromDate)
                  END
                +1
            )
            AS decimal(18,2)
        )

    FROM #WaterPeriods
    WHERE FromDate <= ToDate;

    --------------------------------------------------
    -- 11. مقارنة المطالبات التاريخية في الاتجاهين
    -- المحافظة على عدد مرات ظهور كل مفتاح مالي
    --------------------------------------------------

    ;WITH Combined AS
    (
        SELECT
            ChargeType,
            BillType,
            ResidentID,
            GeneralNo,
            BuildingID,
            PeriodYear,
            PeriodMonth,
            FromDate,
            ToDate,
            Amount,
            CONVERT(bigint,1) AS ExpectedCount,
            CONVERT(bigint,0) AS ActualCount
        FROM #ExpectedHistory

        UNION ALL

        SELECT
            BillChargeTypeID_FK,
            BillTypeID_FK,
            residentInfoID_FK,
            generalNo_FK,
            buildingDetailsID,
            PeriodYear,
            PeriodMonth,
            CONVERT(date,BillsFromDate),
            CONVERT(date,BillsToDate),
            CONVERT(decimal(18,2),TotalPrice),
            0,
            1
        FROM Housing.Bills
        WHERE BillChargeTypeID_FK IN (1,3)
          AND idaraID_FK = @IdaraId
          AND BillActive = 1
    )
    SELECT
        ChargeType,
        BillType,
        ResidentID,
        GeneralNo,
        BuildingID,
        PeriodYear,
        PeriodMonth,
        FromDate,
        ToDate,
        Amount,
        SUM(ExpectedCount) AS ExpectedCount,
        SUM(ActualCount) AS ActualCount

    INTO #HistoryDifferences

    FROM Combined

    GROUP BY
        ChargeType,
        BillType,
        ResidentID,
        GeneralNo,
        BuildingID,
        PeriodYear,
        PeriodMonth,
        FromDate,
        ToDate,
        Amount

    HAVING SUM(ExpectedCount) <> SUM(ActualCount);

    --------------------------------------------------
    -- 12. مطالبات الغرامات
    --------------------------------------------------

    SELECT
        c.occupantCustodyActionID AS SourcePenaltyID,

        CONVERT(uniqueidentifier,HASHBYTES
        (
            'MD5',
            CONCAT(N'PENALTY-BILL|',
                   c.occupantCustodyActionID)
        )) AS ExpectedUID,

        c.occupantCustodyActionPenalty AS Amount,
        c.occupantCustodyActionActive AS IsActive,
        a.residentInfoID_FK AS ResidentID,
        a.generalNo_FK AS GeneralNo,
        a.buildingDetailsID_FK AS BuildingID

    INTO #Penalty

    FROM KFMC.Housing.OccupantCustodyAction c
    JOIN Housing.BuildingAction a
        ON a.buildingActionID = c.buildingActionID_FK
    JOIN #Eligible e
        ON e.ResidentID = a.residentInfoID_FK

    WHERE a.IdaraId_FK = @IdaraId;

    SELECT
        p.SourcePenaltyID,

        CASE
            WHEN t.BillsID IS NULL
                THEN N'غرامة مفقودة'

            WHEN EXISTS
            (
                SELECT
                    p.Amount,p.IsActive,
                    p.ResidentID,p.GeneralNo,p.BuildingID

                EXCEPT

                SELECT
                    t.TotalPrice,t.BillActive,
                    t.residentInfoID_FK,
                    t.generalNo_FK,
                    t.buildingDetailsID
            )
                THEN N'اختلاف بيانات الغرامة'

            ELSE N'مطابق'
        END AS AuditResult

    INTO #PenaltyAudit

    FROM #Penalty p
    LEFT JOIN Housing.Bills t
        ON t.BillsUID = p.ExpectedUID
       AND t.BillChargeTypeID_FK = 5
       AND t.idaraID_FK = @IdaraId;

    SELECT t.BillsID
    INTO #PenaltyExtra
    FROM Housing.Bills t
    WHERE t.BillChargeTypeID_FK = 5
      AND t.idaraID_FK = @IdaraId
      AND NOT EXISTS
      (
          SELECT 1 FROM #Penalty p
          WHERE p.ExpectedUID = t.BillsUID
      );

    --------------------------------------------------
    -- 13. مقارنة عدد المطالبات ومبالغها لكل خدمة
    --------------------------------------------------

    SELECT
        2 AS ChargeType,
        COUNT_BIG(*) AS ExpectedRows,
        SUM(CONVERT(decimal(38,2),TotalPrice))
            AS ExpectedAmount
    INTO #ExpectedTotals
    FROM #Electric

    UNION ALL

    SELECT
        ChargeType,
        COUNT_BIG(*),
        SUM(CONVERT(decimal(38,2),Amount))
    FROM #ExpectedHistory
    GROUP BY ChargeType

    UNION ALL

    SELECT
        5,
        COUNT_BIG(*),
        SUM(CONVERT(decimal(38,2),Amount))
    FROM #Penalty;

    SELECT
        BillChargeTypeID_FK AS ChargeType,
        COUNT_BIG(*) AS ActualRows,
        SUM(CONVERT(decimal(38,2),TotalPrice))
            AS ActualAmount
    INTO #ActualTotals
    FROM Housing.Bills
    WHERE idaraID_FK = @IdaraId
    GROUP BY BillChargeTypeID_FK;

    SELECT
        k.ChargeType,

        CASE k.ChargeType
            WHEN 1 THEN N'الإيجار'
            WHEN 2 THEN N'الكهرباء'
            WHEN 3 THEN N'الماء'
            WHEN 5 THEN N'الغرامات'
            ELSE N'نوع غير متوقع'
        END AS ChargeName,

        ISNULL(e.ExpectedRows,0) AS ExpectedRows,
        ISNULL(a.ActualRows,0) AS ActualRows,
        ISNULL(e.ExpectedAmount,0) AS ExpectedAmount,
        ISNULL(a.ActualAmount,0) AS ActualAmount

    INTO #Totals

    FROM
    (
        SELECT ChargeType FROM #ExpectedTotals
        UNION
        SELECT ChargeType FROM #ActualTotals
        UNION SELECT 1
        UNION SELECT 2
        UNION SELECT 3
        UNION SELECT 5
    ) k

    LEFT JOIN #ExpectedTotals e
        ON e.ChargeType = k.ChargeType

    LEFT JOIN #ActualTotals a
        ON a.ChargeType = k.ChargeType;

    --------------------------------------------------
    -- 14. تسجيل نتائج الفحوص
    --------------------------------------------------

    INSERT #Checks
    SELECT
        CONCAT(N'تطابق عدد مطالبات ',ChargeName),
        ExpectedRows,
        ActualRows,
        CASE WHEN ExpectedRows = ActualRows
             THEN N'ناجح' ELSE N'فشل' END
    FROM #Totals;

    INSERT #Checks
    SELECT
        CONCAT(N'تطابق إجمالي مبالغ ',ChargeName),
        0,
        CASE WHEN ExpectedAmount = ActualAmount
             THEN 0 ELSE 1 END,
        CASE WHEN ExpectedAmount = ActualAmount
             THEN N'ناجح' ELSE N'فشل' END
    FROM #Totals;

    INSERT #Checks
    SELECT
        N'مطالبات الكهرباء المفقودة أو المختلفة',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #ElectricAudit
    WHERE AuditResult <> N'مطابق';

    INSERT #Checks
    SELECT
        N'مطالبات كهرباء زائدة',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #ElectricExtra;

    INSERT #Checks
    SELECT
        N'اختلاف المطالبات التاريخية للإيجار',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #HistoryDifferences
    WHERE ChargeType = 1;

    INSERT #Checks
    SELECT
        N'اختلاف مطالبات الماء المرتبطة بالمستفيدين',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #HistoryDifferences
    WHERE ChargeType = 3
      AND ResidentID IS NOT NULL;

    INSERT #Checks
    SELECT
        N'اختلاف مطالبات الماء خلال شغور المباني',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #HistoryDifferences
    WHERE ChargeType = 3
      AND ResidentID IS NULL;

    INSERT #Checks
    SELECT
        N'مطالبات الغرامات المفقودة أو المختلفة',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #PenaltyAudit
    WHERE AuditResult <> N'مطابق';

    INSERT #Checks
    SELECT
        N'مطالبات غرامات زائدة',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #PenaltyExtra;

    INSERT #Checks
    SELECT
        N'مطالبات تاريخية غير نشطة للإيجار أو الماء',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM Housing.Bills
    WHERE idaraID_FK = @IdaraId
      AND BillChargeTypeID_FK IN (1,3)
      AND ISNULL(BillActive,0) <> 1;

    INSERT #Checks
    SELECT
        N'مطالبات مرتبطة بمستفيد غير موجود',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM Housing.Bills b
    WHERE b.idaraID_FK = @IdaraId
      AND b.residentInfoID_FK IS NOT NULL
      AND NOT EXISTS
      (
          SELECT 1
          FROM Housing.ResidentInfo r
          WHERE r.residentInfoID = b.residentInfoID_FK
      );

    INSERT #Checks
    SELECT
        N'مطالبات تاريخية دون مبنى صحيح',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM Housing.Bills b
    WHERE b.idaraID_FK = @IdaraId
      AND b.BillChargeTypeID_FK IN (1,3,5)
      AND NOT EXISTS
      (
          SELECT 1
          FROM Housing.BuildingDetails d
          WHERE d.buildingDetailsID = b.buildingDetailsID
      );

    --------------------------------------------------
    -- 15. النتيجة الإجمالية
    --------------------------------------------------

    /* FC_ALL_SUMMARY_V1 */
IF OBJECT_ID(N'tempdb..#FCAllSummary4') IS NOT NULL
BEGIN
    INSERT INTO #FCAllSummary4 SELECT
        N'التدقيق النهائي للمطالبات المالية'
            AS [اسم التدقيق],

        @IdaraId AS [الإدارة],
        @CutoverDate AS [تاريخ القطع],
        @HistoricalEndDate AS [نهاية الفوترة التاريخية],

        (SELECT SUM(ExpectedRows) FROM #Totals)
            AS [المطالبات المتوقعة],

        (SELECT SUM(ActualRows) FROM #Totals)
            AS [المطالبات الفعلية],

        (SELECT SUM(ExpectedAmount) FROM #Totals)
            AS [المبالغ المتوقعة],

        (SELECT SUM(ActualAmount) FROM #Totals)
            AS [المبالغ الفعلية],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'ناجح')
            AS [الفحوص الناجحة],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'فشل')
            AS [الفحوص الفاشلة],

        CASE WHEN EXISTS
        (
            SELECT 1 FROM #Checks
            WHERE Result = N'فشل'
        )
        THEN N'فشل' ELSE N'ناجح'
        END AS [النتيجة النهائية],

        SYSDATETIME() AS [تاريخ التدقيق];
    SELECT * FROM #FCAllSummary4;
END
ELSE
BEGIN
SELECT
        N'التدقيق النهائي للمطالبات المالية'
            AS [اسم التدقيق],

        @IdaraId AS [الإدارة],
        @CutoverDate AS [تاريخ القطع],
        @HistoricalEndDate AS [نهاية الفوترة التاريخية],

        (SELECT SUM(ExpectedRows) FROM #Totals)
            AS [المطالبات المتوقعة],

        (SELECT SUM(ActualRows) FROM #Totals)
            AS [المطالبات الفعلية],

        (SELECT SUM(ExpectedAmount) FROM #Totals)
            AS [المبالغ المتوقعة],

        (SELECT SUM(ActualAmount) FROM #Totals)
            AS [المبالغ الفعلية],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'ناجح')
            AS [الفحوص الناجحة],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'فشل')
            AS [الفحوص الفاشلة],

        CASE WHEN EXISTS
        (
            SELECT 1 FROM #Checks
            WHERE Result = N'فشل'
        )
        THEN N'فشل' ELSE N'ناجح'
        END AS [النتيجة النهائية],

        SYSDATETIME() AS [تاريخ التدقيق];
END;


    --------------------------------------------------
    -- 16. النتائج التفصيلية للفحوص
    --------------------------------------------------

    SELECT
        CheckID AS [رقم الفحص],
        CheckName AS [الفحص],
        ExpectedValue AS [المتوقع],
        ActualValue AS [الفعلي],
        Result AS [النتيجة]
    FROM #Checks
    ORDER BY CheckID;

    SELECT
        ChargeName AS [نوع المطالبة],
        ExpectedRows AS [العدد المتوقع],
        ActualRows AS [العدد الفعلي],
        ExpectedAmount AS [المبلغ المتوقع],
        ActualAmount AS [المبلغ الفعلي],

        ActualAmount-ExpectedAmount AS [الفرق المالي],

        CASE WHEN ExpectedRows = ActualRows
                   AND ExpectedAmount = ActualAmount
             THEN N'ناجح' ELSE N'فشل' END AS [النتيجة]

    FROM #Totals
    ORDER BY ChargeType;

    --------------------------------------------------
    -- 17. تفاصيل الاختلافات عند الطلب
    --------------------------------------------------

    IF @ShowDetails = 1
    BEGIN

        SELECT
            BillsID AS [معرف مطالبة الكهرباء],
            AuditResult AS [الاختلاف]
        FROM #ElectricAudit
        WHERE AuditResult <> N'مطابق';

        SELECT BillsID AS [مطالبة كهرباء زائدة]
        FROM #ElectricExtra;

        SELECT
            CASE ChargeType
                WHEN 1 THEN N'الإيجار'
                WHEN 3 THEN N'الماء'
            END AS [نوع المطالبة],

            GeneralNo AS [الرقم العام],
            ResidentID AS [معرف المستفيد],
            BuildingID AS [معرف المبنى],
            FromDate AS [بداية الفترة],
            ToDate AS [نهاية الفترة],
            Amount AS [المبلغ],
            ExpectedCount AS [العدد المتوقع],
            ActualCount AS [العدد الفعلي]

        FROM #HistoryDifferences

        ORDER BY
            ChargeType,BuildingID,FromDate;

        SELECT
            SourcePenaltyID AS [معرف الغرامة],
            AuditResult AS [الاختلاف]
        FROM #PenaltyAudit
        WHERE AuditResult <> N'مطابق';

        SELECT BillsID AS [مطالبة غرامة زائدة]
        FROM #PenaltyExtra;

    END;

END;