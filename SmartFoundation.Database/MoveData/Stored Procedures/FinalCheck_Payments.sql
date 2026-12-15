CREATE PROCEDURE MoveData.FinalCheck_Payments
    @IdaraId bigint = 1,
    @ShowDetails bit = 0
AS
BEGIN
    SET NOCOUNT ON;

    IF @IdaraId IS NULL OR @IdaraId <> 1
        THROW 59320,N'التدقيق الحالي مخصص للإدارة رقم 1.',1;

    CREATE TABLE #Checks
    (
        CheckID int IDENTITY(1,1),
        CheckName nvarchar(300),
        ExpectedValue bigint,
        ActualValue bigint
    );

    --------------------------------------------------
    -- 1. المستفيدون المؤهلون
    --------------------------------------------------

    SELECT
        TRY_CONVERT(bigint,r.residentInfoID) ResidentID,
        TRY_CONVERT(bigint,r.generalNo) GeneralNo
    INTO #Eligible
    FROM KFMC.Housing.ResidentInfo r
    WHERE r.residentInfoActive = 1
      AND TRY_CONVERT(bigint,r.generalNo) NOT IN (0,1,18)
      AND EXISTS
      (
          SELECT 1
          FROM KFMC.Housing.BuildingAction a
          WHERE a.generalNo_FK =
                TRY_CONVERT(bigint,r.generalNo)
          GROUP BY a.generalNo_FK
          HAVING COUNT_BIG(*) > 1
              OR MAX(CASE
                    WHEN a.buildingActionTypeID_FK <> 6
                    THEN 1 ELSE 0 END) = 1
      );

    CREATE INDEX IX_Eligible ON #Eligible(GeneralNo);

    --------------------------------------------------
    -- 2. جدول السدادات المتوقعة
    --------------------------------------------------

    CREATE TABLE #Expected
    (
        ChargeType int,
        SourceID bigint,
        PaymentUID uniqueidentifier,
        PaymentType int,
        GeneralNo bigint NULL,
        ResidentID bigint NULL,
        BuildingID bigint NULL,
        Amount decimal(38,4),
        IsActive int,
        ListID bigint NULL,
        ListUID uniqueidentifier NULL,
        IssueYear int NULL,
        IssueMonth int NULL,
        ListActive int NULL,
        PaymentDate datetime2(3) NULL,
        LinkStatus int NULL
    );

    --------------------------------------------------
    -- 3. سدادات الإيجار
    --------------------------------------------------

    INSERT #Expected
    SELECT
        1,
        p.paymentID,
        p.PaymentUID,
        p.buildingPaymentTypeID_FK,
        TRY_CONVERT(bigint,p.userID_FK),
        e.ResidentID,
        NULL,
        p.amount,

        CASE WHEN e.ResidentID IS NOT NULL
               AND r.residentInfoActive = 1
               AND p.buildingPayementActive = 1
               AND d.deductActive = 1
             THEN 1 ELSE 0 END,

        p.deductListID_FK,
        d.deductUID,
        d.issueYear,
        d.issueMonth,
        d.deductActive,
        d.paymentDate,

        CASE WHEN e.ResidentID IS NULL THEN 3
             WHEN p.buildingPayementActive = 0
               OR ISNULL(d.deductActive,0) <> 1
             THEN 2 ELSE NULL END

    FROM KFMC.Housing.BuildingPayment p

    LEFT JOIN KFMC.Housing.DeductList d
        ON d.deductListID = p.deductListID_FK

    LEFT JOIN #Eligible e
        ON e.GeneralNo = TRY_CONVERT(bigint,p.userID_FK)

    LEFT JOIN Housing.ResidentInfo r
        ON r.residentInfoID = e.ResidentID;

    --------------------------------------------------
    -- 4. سدادات الكهرباء
    --------------------------------------------------

    INSERT #Expected
    SELECT
        2,
        d.billsDeductListDetailsID,
        d.billsDeductListDetailsUID,
        COALESCE(d.paymentType,1),
        b.generalNo_FK,
        b.residentInfoID_FK,
        b.buildingDetailsID,
        d.paidAmount,

        CASE WHEN b.residentInfoID_FK IS NOT NULL
               AND l.deductActive = 1
             THEN 1 ELSE 0 END,

        NULL,

        CONVERT(uniqueidentifier,HASHBYTES
        (
            'MD5',
            CONCAT
            (
                N'E|',l.billDeductListID,N'|',
                COALESCE(l.issueYear,YEAR(d.paidDate)),N'|',
                COALESCE(l.issueMonth,MONTH(d.paidDate))
            )
        )),

        COALESCE(l.issueYear,YEAR(d.paidDate)),
        COALESCE(l.issueMonth,MONTH(d.paidDate)),
        l.deductActive,

        COALESCE
        (
            l.paymentDate,
            DATEFROMPARTS
            (
                COALESCE(l.issueYear,YEAR(d.paidDate)),
                COALESCE(l.issueMonth,MONTH(d.paidDate)),
                1
            )
        ),

        CASE WHEN b.residentInfoID_FK IS NULL THEN 3
             WHEN b.buildingDetailsID IS NOT NULL THEN 1
             ELSE 2 END

    FROM KFMC.Housing.BillsDeductListDetails d

    JOIN KFMC.Housing.BillDeductList l
        ON l.billDeductListID = d.billDeductListID_FK

    JOIN Housing.Bills b
        ON b.BillsID = d.billsID_FK
       AND b.BillChargeTypeID_FK = 2
       AND b.idaraID_FK = @IdaraId

    WHERE d.billPaid = 1
      AND d.paidAmount IS NOT NULL;

    --------------------------------------------------
    -- 5. سدادات الغرامات
    --------------------------------------------------

    INSERT #Expected
    SELECT
        5,
        c.occupantCustodyActionID,

        CONVERT(uniqueidentifier,HASHBYTES
        (
            'MD5',
            CONCAT(N'PENALTY-PAYMENT|',
                   c.occupantCustodyActionID)
        )),

        c.PaidPaymentType,
        sa.generalNo_FK,
        e.ResidentID,
        ta.buildingDetailsID_FK,
        c.occupantCustodyActionPenalty,

        CASE WHEN e.ResidentID IS NOT NULL
               AND c.occupantCustodyActionActive = 1
             THEN 1 ELSE 0 END,

        NULL,

        CONVERT(uniqueidentifier,HASHBYTES
        (
            'MD5',
            CONCAT
            (
                N'PENALTY-LIST|',
                YEAR(dt.PaidDate),N'|',
                MONTH(dt.PaidDate),N'|',
                c.PaidPaymentType
            )
        )),

        YEAR(dt.PaidDate),
        MONTH(dt.PaidDate),
        1,
        DATEFROMPARTS
        (
            YEAR(dt.PaidDate),
            MONTH(dt.PaidDate),
            1
        ),

        CASE WHEN e.ResidentID IS NULL THEN 3
             WHEN ta.buildingDetailsID_FK IS NOT NULL THEN 1
             ELSE 2 END

    FROM KFMC.Housing.OccupantCustodyAction c

    LEFT JOIN KFMC.Housing.BuildingAction sa
        ON sa.buildingActionID = c.buildingActionID_FK

    LEFT JOIN Housing.BuildingAction ta
        ON ta.buildingActionID = c.buildingActionID_FK

    LEFT JOIN #Eligible e
        ON e.GeneralNo = sa.generalNo_FK
       AND e.ResidentID = ta.residentInfoID_FK

    CROSS APPLY
    (
        SELECT TRY_CONVERT
        (
            datetime2(3),
            RIGHT(c.PaidBy,23),
            121
        ) AS PaidDate
    ) dt

    WHERE c.Paid = 1;

    CREATE INDEX IX_ExpectedUID
        ON #Expected(ChargeType,PaymentUID);

    --------------------------------------------------
    -- 6. إعادة بناء فترات الإشغال
    --------------------------------------------------

    ;WITH OccupancyTree AS
    (
        SELECT
            a.buildingActionID RootID,
            a.buildingActionID ActionID,
            a.residentInfoID_FK ResidentID,
            a.buildingDetailsID_FK BuildingID,
            CONVERT(date,a.buildingActionDate) OccupancyDate,
            a.buildingActionTypeID_FK ActionType,
            CONVERT(date,a.buildingActionDate) ActionDate,
            0 Depth

        FROM Housing.BuildingAction a
        WHERE a.buildingActionTypeID_FK = 2
          AND a.buildingActionActive = 1
          AND a.residentInfoID_FK IS NOT NULL
          AND a.buildingDetailsID_FK IS NOT NULL
          AND a.buildingActionDate IS NOT NULL

        UNION ALL

        SELECT
            t.RootID,
            a.buildingActionID,
            t.ResidentID,
            t.BuildingID,
            t.OccupancyDate,
            a.buildingActionTypeID_FK,
            CONVERT(date,a.buildingActionDate),
            t.Depth + 1

        FROM OccupancyTree t

        JOIN Housing.BuildingAction a
            ON a.buildingActionParentID = t.ActionID
           AND a.buildingActionActive = 1

        WHERE t.Depth < 100
    )
    SELECT
        ResidentID,
        BuildingID,
        OccupancyDate,
        MIN(CASE WHEN ActionType = 3
                 THEN ActionDate END) ExitDate
    INTO #Occupancy
    FROM OccupancyTree
    GROUP BY RootID,ResidentID,BuildingID,OccupancyDate
    OPTION (MAXRECURSION 0);

    CREATE INDEX IX_Occupancy
        ON #Occupancy(ResidentID,OccupancyDate)
        INCLUDE(BuildingID,ExitDate);

    SELECT
        ResidentID,
        MIN(OccupancyDate) FirstOccupancy
    INTO #FirstOccupancy
    FROM #Occupancy
    GROUP BY ResidentID;

    CREATE UNIQUE CLUSTERED INDEX IX_FirstOccupancy
        ON #FirstOccupancy(ResidentID);

    --------------------------------------------------
    -- 7. الفترات الهجرية والميلادية
    --------------------------------------------------

    SELECT
        yearH,
        monthH,
        MIN(CONVERT(date,gregorianDate)) PeriodFrom,
        MAX(CONVERT(date,gregorianDate)) PeriodTo
    INTO #Hijri
    FROM dbo._GregorianHijriDate
    WHERE yearH BETWEEN 1300 AND 1600
      AND monthH BETWEEN 1 AND 12
    GROUP BY yearH,monthH;

    CREATE UNIQUE CLUSTERED INDEX IX_Hijri
        ON #Hijri(yearH,monthH);

    SELECT
        e.SourceID,
        e.ResidentID,
        f.FirstOccupancy,

        CASE WHEN e.IssueYear BETWEEN 1300 AND 1600
               AND e.IssueMonth BETWEEN 1 AND 12
             THEN 1 ELSE 0 END IsHijri,

        CASE
            WHEN e.IssueYear BETWEEN 1300 AND 1600
             AND e.IssueMonth BETWEEN 1 AND 12
                THEN h.PeriodFrom

            WHEN e.IssueYear BETWEEN 1900 AND 9999
             AND e.IssueMonth BETWEEN 1 AND 12
                THEN DATEFROMPARTS
                     (e.IssueYear,e.IssueMonth,1)

            ELSE CONVERT(date,e.PaymentDate)
        END PeriodFrom,

        CASE
            WHEN e.IssueYear BETWEEN 1300 AND 1600
             AND e.IssueMonth BETWEEN 1 AND 12
                THEN h.PeriodTo

            WHEN e.IssueYear BETWEEN 1900 AND 9999
             AND e.IssueMonth BETWEEN 1 AND 12
                THEN EOMONTH
                     (DATEFROMPARTS
                      (e.IssueYear,e.IssueMonth,1))

            ELSE CONVERT(date,e.PaymentDate)
        END PeriodTo

    INTO #RentPeriods

    FROM #Expected e

    LEFT JOIN #FirstOccupancy f
        ON f.ResidentID = e.ResidentID

    LEFT JOIN #Hijri h
        ON h.yearH = e.IssueYear
       AND h.monthH = e.IssueMonth

    WHERE e.ChargeType = 1
      AND e.IsActive = 1;

    CREATE INDEX IX_RentPeriods
        ON #RentPeriods(ResidentID,PeriodFrom,PeriodTo);

    --------------------------------------------------
    -- 8. المباني المرشحة للسدادات
    --------------------------------------------------

    SELECT
        p.SourceID,
        COUNT(DISTINCT o.BuildingID) CandidateCount,
        MIN(o.BuildingID) BuildingID

    INTO #Candidates

    FROM #RentPeriods p

    JOIN #Occupancy o
        ON o.ResidentID = p.ResidentID
       AND p.IsHijri = 0
       AND p.PeriodTo >= o.OccupancyDate
       AND p.PeriodFrom <=
           ISNULL(o.ExitDate,CONVERT(date,GETDATE()))

    GROUP BY p.SourceID;

    CREATE UNIQUE CLUSTERED INDEX IX_Candidates
        ON #Candidates(SourceID);

    --------------------------------------------------
    -- 9. تصنيف السدادات المتوقع
    --------------------------------------------------

    UPDATE e
    SET
        LinkStatus =
            CASE
                WHEN p.ResidentID IS NULL THEN 3

                WHEN p.PeriodTo < p.FirstOccupancy
                    THEN 4

                WHEN p.IsHijri = 1 THEN 2

                WHEN c.CandidateCount = 1 THEN 1

                ELSE 2
            END,

        BuildingID =
            CASE
                WHEN p.IsHijri = 0
                 AND c.CandidateCount = 1
                 AND NOT
                 (
                     p.PeriodTo < p.FirstOccupancy
                 )
                    THEN c.BuildingID
                ELSE NULL
            END

    FROM #Expected e

    JOIN #RentPeriods p
        ON p.SourceID = e.SourceID

    LEFT JOIN #Candidates c
        ON c.SourceID = e.SourceID

    WHERE e.ChargeType = 1
      AND e.IsActive = 1;

    --------------------------------------------------
    -- 10. مطابقة السدادات الفعلية
    --------------------------------------------------

    SELECT
        e.ChargeType,
        e.SourceID,
        t.paymentID,

        CASE WHEN t.paymentID IS NULL
             THEN 1 ELSE 0 END MissingPayment,

        CASE WHEN t.paymentID IS NOT NULL
              AND EXISTS
              (
                  SELECT
                      e.PaymentUID,
                      e.PaymentType,
                      e.GeneralNo,
                      e.ResidentID,
                      e.BuildingID,
                      e.Amount,
                      e.IsActive,
                      e.LinkStatus

                  EXCEPT

                  SELECT
                      t.PaymentUID,
                      t.buildingPaymentTypeID_FK,
                      t.generalNo_FK,
                      t.residentInfoID_FK,
                      TRY_CONVERT(bigint,t.buildingDetailsID_FK),
                      t.amount,
                      t.buildingPayementActive,
                      t.buildingPaymentLinkStatusID_FK
              )
             THEN 1 ELSE 0 END PaymentDifference,

        CASE
            WHEN d.deductListID IS NULL THEN 1

            WHEN e.ChargeType = 1
             AND ISNULL(e.ListID,-1) <>
                 ISNULL(t.deductListID_FK,-1)
                THEN 1

            WHEN EXISTS
            (
                SELECT
                    e.ListUID,
                    e.IssueYear,
                    e.IssueMonth,
                    e.ListActive,
                    e.PaymentDate,
                    e.ChargeType,
                    @IdaraId

                EXCEPT

                SELECT
                    d.deductUID,
                    d.issueYear,
                    d.issueMonth,
                    d.deductActive,
                    CONVERT(datetime2(3),d.paymentDate),
                    d.BillChargeTypeID_FK,
                    d.IdaraId_FK
            )
                THEN 1

            ELSE 0
        END ListDifference

    INTO #Comparison

    FROM #Expected e

    LEFT JOIN Housing.BuildingPayment t
        ON t.PaymentUID = e.PaymentUID
       AND t.BillChargeTypeID_FK = e.ChargeType
       AND t.IdaraId_FK = @IdaraId
       AND (e.ChargeType <> 1 OR t.paymentID = e.SourceID)

    LEFT JOIN Housing.DeductList d
        ON d.deductListID = t.deductListID_FK;

    --------------------------------------------------
    -- 11. السدادات الزائدة
    --------------------------------------------------

    SELECT
        t.paymentID,
        t.BillChargeTypeID_FK ChargeType

    INTO #Extra

    FROM Housing.BuildingPayment t
    WHERE t.IdaraId_FK = @IdaraId
      AND NOT EXISTS
      (
          SELECT 1
          FROM #Expected e
          WHERE e.PaymentUID = t.PaymentUID
            AND e.ChargeType = t.BillChargeTypeID_FK
            AND
            (
                e.ChargeType <> 1
                OR e.SourceID = t.paymentID
            )
      );

    --------------------------------------------------
    -- 12. الإجماليات المالية
    --------------------------------------------------

    SELECT
        ChargeType,
        COUNT_BIG(*) TotalRows,
        SUM(Amount) TotalAmount,

        SUM(CASE WHEN IsActive = 1
                 THEN Amount ELSE 0 END) ActiveAmount,

        SUM(CASE WHEN IsActive = 1
                   AND ListActive = 1
                   AND LinkStatus IN (1,2)
                   AND ResidentID IS NOT NULL
                 THEN Amount ELSE 0 END) EligibleAmount

    INTO #ExpectedTotals
    FROM #Expected
    GROUP BY ChargeType;

    SELECT
        p.BillChargeTypeID_FK ChargeType,
        COUNT_BIG(*) TotalRows,
        SUM(CONVERT(decimal(38,4),p.amount)) TotalAmount,

        SUM(CASE WHEN p.buildingPayementActive = 1
                 THEN CONVERT(decimal(38,4),p.amount)
                 ELSE 0 END) ActiveAmount,

        SUM(CASE WHEN p.buildingPayementActive = 1
                   AND d.deductActive = 1
                   AND p.buildingPaymentLinkStatusID_FK IN (1,2)
                   AND p.residentInfoID_FK IS NOT NULL
                 THEN CONVERT(decimal(38,4),p.amount)
                 ELSE 0 END) EligibleAmount

    INTO #ActualTotals

    FROM Housing.BuildingPayment p

    LEFT JOIN Housing.DeductList d
        ON d.deductListID = p.deductListID_FK

    WHERE p.IdaraId_FK = @IdaraId
    GROUP BY p.BillChargeTypeID_FK;

    SELECT
        v.ChargeType,
        v.ChargeName,
        ISNULL(e.TotalRows,0) ExpectedRows,
        ISNULL(a.TotalRows,0) ActualRows,
        ISNULL(e.TotalAmount,0) ExpectedAmount,
        ISNULL(a.TotalAmount,0) ActualAmount,
        ISNULL(e.ActiveAmount,0) ExpectedActiveAmount,
        ISNULL(a.ActiveAmount,0) ActualActiveAmount,
        ISNULL(e.EligibleAmount,0) ExpectedEligibleAmount,
        ISNULL(a.EligibleAmount,0) ActualEligibleAmount

    INTO #Totals

    FROM
    (
        VALUES
            (1,N'الإيجار'),
            (2,N'الكهرباء'),
            (3,N'الماء'),
            (5,N'الغرامات')
    ) v(ChargeType,ChargeName)

    LEFT JOIN #ExpectedTotals e
        ON e.ChargeType = v.ChargeType

    LEFT JOIN #ActualTotals a
        ON a.ChargeType = v.ChargeType;

    --------------------------------------------------
    -- 13. نتائج الفحوص
    --------------------------------------------------

    INSERT #Checks
    SELECT
        CONCAT(N'تطابق عدد سدادات ',ChargeName),
        ExpectedRows,
        ActualRows
    FROM #Totals;

    INSERT #Checks
    SELECT
        CONCAT(N'تطابق إجمالي مبالغ ',ChargeName),
        0,
        CASE WHEN ExpectedAmount = ActualAmount
             THEN 0 ELSE 1 END
    FROM #Totals;

    INSERT #Checks
    SELECT
        CONCAT(N'تطابق المبالغ النشطة لخدمة ',ChargeName),
        0,
        CASE WHEN ExpectedActiveAmount = ActualActiveAmount
             THEN 0 ELSE 1 END
    FROM #Totals;

    INSERT #Checks
    SELECT
        CONCAT(N'تطابق الرصيد المؤهل لخدمة ',ChargeName),
        0,
        CASE WHEN ExpectedEligibleAmount = ActualEligibleAmount
             THEN 0 ELSE 1 END
    FROM #Totals;

    INSERT #Checks
    SELECT N'سدادات مفقودة',0,COUNT_BIG(*)
    FROM #Comparison
    WHERE MissingPayment = 1;

    INSERT #Checks
    SELECT N'اختلاف بيانات السدادات أو تصنيفها',0,COUNT_BIG(*)
    FROM #Comparison
    WHERE PaymentDifference = 1;

    INSERT #Checks
    SELECT N'اختلاف مسيرات السداد',0,COUNT_BIG(*)
    FROM #Comparison
    WHERE ListDifference = 1;

    INSERT #Checks
    SELECT N'سدادات زائدة',0,COUNT_BIG(*)
    FROM #Extra;

    INSERT #Checks
    SELECT N'سدادات دون تاريخ موثوق',0,COUNT_BIG(*)
    FROM #RentPeriods
    WHERE PeriodFrom IS NULL OR PeriodTo IS NULL;

    INSERT #Checks
    SELECT N'سدادات معطلة دون سبب',0,COUNT_BIG(*)
    FROM Housing.BuildingPayment
    WHERE IdaraId_FK = @IdaraId
      AND buildingPayementActive = 0
      AND NULLIF(LTRIM(RTRIM(disactiveReason)),N'') IS NULL;

    INSERT #Checks
    SELECT N'سدادات معطلة دون توثيق في سجل التدقيق',
           0,COUNT_BIG(*)
    FROM Housing.BuildingPayment p
    WHERE p.IdaraId_FK = @IdaraId
      AND p.buildingPayementActive = 0
      AND NOT EXISTS
      (
          SELECT 1
          FROM dbo.AuditLog a
          WHERE a.TableName = N'[Housing].[BuildingPayment]'
            AND a.ActionType = N'MIGRATION_PAYMENT_PROTECTED'
            AND a.RecordID = p.paymentID
      );

    INSERT #Checks
    SELECT N'سدادات نشطة دون مستفيد',0,COUNT_BIG(*)
    FROM Housing.BuildingPayment p
    WHERE p.IdaraId_FK = @IdaraId
      AND p.buildingPayementActive = 1
      AND NOT EXISTS
      (
          SELECT 1
          FROM Housing.ResidentInfo r
          WHERE r.residentInfoID = p.residentInfoID_FK
            AND r.residentInfoActive = 1
      );

    INSERT #Checks
    SELECT N'تكرار المعرف الفريد للسداد',0,COUNT_BIG(*)
    FROM
    (
        SELECT PaymentUID
        FROM Housing.BuildingPayment
        WHERE IdaraId_FK = @IdaraId
        GROUP BY PaymentUID
        HAVING COUNT_BIG(*) > 1
    ) x;

    --------------------------------------------------
    -- 14. النتيجة الإجمالية
    --------------------------------------------------

    /* FC_ALL_SUMMARY_V1 */
IF OBJECT_ID(N'tempdb..#FCAllSummary5') IS NOT NULL
BEGIN
    INSERT INTO #FCAllSummary5 SELECT
        N'التدقيق النهائي للسدادات المالية' AS [اسم التدقيق],
        @IdaraId AS [الإدارة],

        (SELECT COUNT_BIG(*) FROM #Expected)
            AS [السدادات المتوقعة],

        (SELECT COUNT_BIG(*)
         FROM Housing.BuildingPayment
         WHERE IdaraId_FK = @IdaraId)
            AS [السدادات الفعلية],

        (SELECT SUM(ExpectedAmount) FROM #Totals)
            AS [المبالغ المتوقعة],

        (SELECT SUM(ActualAmount) FROM #Totals)
            AS [المبالغ الفعلية],

        (SELECT SUM(ExpectedEligibleAmount) FROM #Totals)
            AS [السدادات المؤهلة المتوقعة],

        (SELECT SUM(ActualEligibleAmount) FROM #Totals)
            AS [السدادات المؤهلة الفعلية],

        (SELECT COUNT(*) FROM #Checks
         WHERE ExpectedValue = ActualValue)
            AS [الفحوص الناجحة],

        (SELECT COUNT(*) FROM #Checks
         WHERE ExpectedValue <> ActualValue)
            AS [الفحوص الفاشلة],

        CASE WHEN EXISTS
        (
            SELECT 1 FROM #Checks
            WHERE ExpectedValue <> ActualValue
        )
        THEN N'فشل' ELSE N'ناجح' END
            AS [النتيجة النهائية],

        SYSDATETIME() AS [تاريخ التدقيق];
    SELECT * FROM #FCAllSummary5;
END
ELSE
BEGIN
SELECT
        N'التدقيق النهائي للسدادات المالية' AS [اسم التدقيق],
        @IdaraId AS [الإدارة],

        (SELECT COUNT_BIG(*) FROM #Expected)
            AS [السدادات المتوقعة],

        (SELECT COUNT_BIG(*)
         FROM Housing.BuildingPayment
         WHERE IdaraId_FK = @IdaraId)
            AS [السدادات الفعلية],

        (SELECT SUM(ExpectedAmount) FROM #Totals)
            AS [المبالغ المتوقعة],

        (SELECT SUM(ActualAmount) FROM #Totals)
            AS [المبالغ الفعلية],

        (SELECT SUM(ExpectedEligibleAmount) FROM #Totals)
            AS [السدادات المؤهلة المتوقعة],

        (SELECT SUM(ActualEligibleAmount) FROM #Totals)
            AS [السدادات المؤهلة الفعلية],

        (SELECT COUNT(*) FROM #Checks
         WHERE ExpectedValue = ActualValue)
            AS [الفحوص الناجحة],

        (SELECT COUNT(*) FROM #Checks
         WHERE ExpectedValue <> ActualValue)
            AS [الفحوص الفاشلة],

        CASE WHEN EXISTS
        (
            SELECT 1 FROM #Checks
            WHERE ExpectedValue <> ActualValue
        )
        THEN N'فشل' ELSE N'ناجح' END
            AS [النتيجة النهائية],

        SYSDATETIME() AS [تاريخ التدقيق];
END;


    SELECT
        CheckID AS [رقم الفحص],
        CheckName AS [الفحص],
        ExpectedValue AS [المتوقع],
        ActualValue AS [الفعلي],

        CASE WHEN ExpectedValue = ActualValue
             THEN N'ناجح' ELSE N'فشل' END AS [النتيجة]

    FROM #Checks
    ORDER BY CheckID;

    SELECT
        ChargeName AS [الخدمة],
        ExpectedRows AS [العدد المتوقع],
        ActualRows AS [العدد الفعلي],
        ExpectedAmount AS [المبلغ المتوقع],
        ActualAmount AS [المبلغ الفعلي],
        ExpectedEligibleAmount AS [المبلغ المؤهل المتوقع],
        ActualEligibleAmount AS [المبلغ المؤهل الفعلي]
    FROM #Totals
    ORDER BY ChargeType;

    IF @ShowDetails = 1
    BEGIN
        SELECT TOP (100)
            ChargeType AS [نوع الخدمة],
            SourceID AS [معرف المصدر],
            paymentID AS [معرف السداد],
            MissingPayment AS [سداد مفقود],
            PaymentDifference AS [اختلاف السداد],
            ListDifference AS [اختلاف المسير]
        FROM #Comparison
        WHERE MissingPayment = 1
           OR PaymentDifference = 1
           OR ListDifference = 1;

        SELECT TOP (100)
            paymentID AS [معرف السداد الزائد],
            ChargeType AS [نوع الخدمة]
        FROM #Extra;
    END;

END;