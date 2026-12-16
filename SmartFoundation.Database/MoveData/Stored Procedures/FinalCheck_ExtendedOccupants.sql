CREATE PROCEDURE MoveData.FinalCheck_ExtendedOccupants
    @IdaraId bigint = 1,
    @ShowDetails bit = 0
AS
BEGIN
    SET NOCOUNT ON;

    IF @IdaraId IS NULL OR @IdaraId <> 1
        THROW 59330,N'التدقيق الحالي مخصص للإدارة رقم 1.',1;

    CREATE TABLE #Checks
    (
        CheckID int IDENTITY(1,1),
        CheckName nvarchar(300),
        ExpectedValue bigint,
        ActualValue bigint
    );

    --------------------------------------------------
    -- 1. المستفيدون المؤهلون للترحيل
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
          WHERE a.generalNo_FK =
                TRY_CONVERT(bigint,r.generalNo)
          GROUP BY a.generalNo_FK
          HAVING COUNT_BIG(*) > 1
             OR MAX(CASE
                    WHEN a.buildingActionTypeID_FK <> 6
                    THEN 1 ELSE 0 END) = 1
      );

    --------------------------------------------------
    -- 2. سجلات الإمهال القديمة
    --------------------------------------------------

    SELECT DISTINCT
        v.GeneralNo,
        e.ResidentID,
        LTRIM(RTRIM(v.BuildingNo))
            COLLATE DATABASE_DEFAULT AS BuildingNo,
        v.ActionID,
        v.buildingActionParentID AS OccupancyID,
        v.ActionDate,
        v.ActionFromDate AS FromDate,
        v.ActionToDate AS ToDate

    INTO #Source

    FROM KFMC.Housing.V_OccupantExtend v

    JOIN #Eligible e
        ON e.GeneralNo = v.GeneralNo;

    --------------------------------------------------
    -- 3. استبعاد التكرارات المتطابقة
    --------------------------------------------------

    SELECT *,

        ROW_NUMBER() OVER
        (
            PARTITION BY
                GeneralNo,
                BuildingNo,
                OccupancyID,
                ActionDate,
                FromDate,
                ToDate

            ORDER BY ActionID
        ) AS DuplicateRank

    INTO #Ranked

    FROM #Source;

    SELECT *
    INTO #Expected
    FROM #Ranked
    WHERE DuplicateRank = 1;

    --------------------------------------------------
    -- 4. الساكنون الممهلون في النظام الجديد
    --------------------------------------------------

    SELECT
        GeneralNo,
        residentInfoID AS ResidentID,

        LTRIM(RTRIM(buildingDetailsNo))
            COLLATE DATABASE_DEFAULT AS BuildingNo,

        LastActionID AS ActionID,
        LastActionbuildingActionParentID AS OccupancyID,
        LastActionDate AS ActionDate,
        buildingActionFromDate AS FromDate,
        buildingActionToDate AS ToDate,
        buildingActionRoot AS ActionRoot

    INTO #Actual

    FROM Housing.V_Occupant

    WHERE IdaraId = @IdaraId
      AND LastActionTypeID = 24;

    --------------------------------------------------
    -- 5. مقارنة المصدر والهدف
    --------------------------------------------------

    SELECT
        COALESCE(e.GeneralNo,t.GeneralNo) AS GeneralNo,
        COALESCE(e.BuildingNo,t.BuildingNo) AS BuildingNo,

        e.ActionID AS ExpectedActionID,
        t.ActionID AS ActualActionID,

        CASE
            WHEN e.ActionID IS NULL
                THEN N'إمهال زائد'

            WHEN t.ActionID IS NULL
                THEN N'إمهال مفقود'

            WHEN EXISTS
            (
                SELECT
                    e.GeneralNo,
                    e.ResidentID,
                    e.BuildingNo,
                    e.OccupancyID,
                    e.FromDate,
                    e.ToDate

                EXCEPT

                SELECT
                    t.GeneralNo,
                    t.ResidentID,
                    t.BuildingNo,
                    t.OccupancyID,
                    t.FromDate,
                    t.ToDate
            )
                THEN N'اختلاف بيانات الإمهال'

            ELSE N'مطابق'
        END AS AuditResult

    INTO #Comparison

    FROM #Expected e

    FULL OUTER JOIN #Actual t
        ON t.ActionID = e.ActionID;

    --------------------------------------------------
    -- 6. نتائج الفحوص
    --------------------------------------------------

    INSERT #Checks
    SELECT
        N'تطابق عدد سجلات الإمهال',
        (SELECT COUNT_BIG(*) FROM #Expected),
        (SELECT COUNT_BIG(*) FROM #Actual);

    INSERT #Checks
    SELECT
        N'تطابق عدد المستفيدين الممهلين',
        (SELECT COUNT_BIG(DISTINCT GeneralNo)
         FROM #Expected),
        (SELECT COUNT_BIG(DISTINCT GeneralNo)
         FROM #Actual);

    INSERT #Checks
    SELECT N'سجلات إمهال مفقودة',0,COUNT_BIG(*)
    FROM #Comparison
    WHERE AuditResult = N'إمهال مفقود';

    INSERT #Checks
    SELECT N'سجلات إمهال زائدة',0,COUNT_BIG(*)
    FROM #Comparison
    WHERE AuditResult = N'إمهال زائد';

    INSERT #Checks
    SELECT N'اختلاف بيانات الإمهال',0,COUNT_BIG(*)
    FROM #Comparison
    WHERE AuditResult = N'اختلاف بيانات الإمهال';

    INSERT #Checks
    SELECT N'تكرارات قديمة ما زالت نشطة',0,COUNT_BIG(*)
    FROM #Ranked s
    JOIN Housing.BuildingAction a
        ON a.buildingActionID = s.ActionID
       AND a.buildingActionActive = 1
    WHERE s.DuplicateRank > 1;

    INSERT #Checks
    SELECT N'تكرار إجراءات الإمهال الحالية',0,COUNT_BIG(*)
    FROM
    (
        SELECT ActionID
        FROM #Actual
        GROUP BY ActionID
        HAVING COUNT_BIG(*) > 1
    ) x;

    INSERT #Checks
    SELECT N'إمهال دون إجراء تسكين صحيح',0,COUNT_BIG(*)
    FROM #Actual t
    WHERE NOT EXISTS
    (
        SELECT 1
        FROM Housing.BuildingAction a
        WHERE a.buildingActionID = t.OccupancyID
          AND a.buildingActionTypeID_FK = 2
          AND a.buildingActionActive = 1
          AND a.residentInfoID_FK = t.ResidentID
          AND a.generalNo_FK = t.GeneralNo
          AND LTRIM(RTRIM(a.buildingDetailsNo)) =
              t.BuildingNo
    );

    INSERT #Checks
    SELECT N'ممهلون خارج حالة الإشغال',0,COUNT_BIG(*)
    FROM #Actual
    WHERE ISNULL(ActionRoot,-1) <> 2;

    INSERT #Checks
    SELECT N'اختلاف تاريخ إجراء الإمهال الأصلي',0,COUNT_BIG(*)
    FROM #Expected e
    JOIN Housing.BuildingAction a
        ON a.buildingActionID = e.ActionID
    WHERE EXISTS
    (
        SELECT e.ActionDate
        EXCEPT
        SELECT a.buildingActionDate
    );

    INSERT #Checks
    SELECT N'إمهال دون تاريخ بداية أو نهاية',0,COUNT_BIG(*)
    FROM #Actual
    WHERE FromDate IS NULL OR ToDate IS NULL;

    INSERT #Checks
    SELECT N'فترات إمهال غير صحيحة',0,COUNT_BIG(*)
    FROM #Actual
    WHERE FromDate > ToDate;

    INSERT #Checks
    SELECT N'إمهال دون مبنى صحيح',0,COUNT_BIG(*)
    FROM #Actual t
    WHERE NOT EXISTS
    (
        SELECT 1
        FROM Housing.BuildingDetails b
        WHERE LTRIM(RTRIM(b.buildingDetailsNo)) =
              t.BuildingNo
    );

    INSERT #Checks
    SELECT N'إمهال دون مستفيد نشط',0,COUNT_BIG(*)
    FROM #Actual t
    WHERE NOT EXISTS
    (
        SELECT 1
        FROM Housing.ResidentInfo r
        WHERE r.residentInfoID = t.ResidentID
          AND r.residentInfoActive = 1
    );

    --------------------------------------------------
    -- 7. النتيجة الإجمالية
    --------------------------------------------------

    /* FC_ALL_SUMMARY_V1 */
IF OBJECT_ID(N'tempdb..#FCAllSummary6') IS NOT NULL
BEGIN
    INSERT INTO #FCAllSummary6 SELECT
        N'التدقيق النهائي للساكنين الممهلين'
            AS [اسم التدقيق],

        @IdaraId AS [الإدارة],

        (SELECT COUNT_BIG(*) FROM #Source)
            AS [سجلات المصدر],

        (SELECT COUNT_BIG(*) FROM #Ranked
         WHERE DuplicateRank > 1)
            AS [التكرارات المستبعدة],

        (SELECT COUNT_BIG(*) FROM #Expected)
            AS [السجلات المتوقعة],

        (SELECT COUNT_BIG(*) FROM #Actual)
            AS [السجلات الفعلية],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE ExpectedValue = ActualValue)
            AS [الفحوص الناجحة],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE ExpectedValue <> ActualValue)
            AS [الفحوص الفاشلة],

        CASE WHEN EXISTS
        (
            SELECT 1 FROM #Checks
            WHERE ExpectedValue <> ActualValue
        )
        THEN N'فشل' ELSE N'ناجح'
        END AS [النتيجة النهائية],

        SYSDATETIME() AS [تاريخ التدقيق];
    SELECT * FROM #FCAllSummary6;
END
ELSE
BEGIN
SELECT
        N'التدقيق النهائي للساكنين الممهلين'
            AS [اسم التدقيق],

        @IdaraId AS [الإدارة],

        (SELECT COUNT_BIG(*) FROM #Source)
            AS [سجلات المصدر],

        (SELECT COUNT_BIG(*) FROM #Ranked
         WHERE DuplicateRank > 1)
            AS [التكرارات المستبعدة],

        (SELECT COUNT_BIG(*) FROM #Expected)
            AS [السجلات المتوقعة],

        (SELECT COUNT_BIG(*) FROM #Actual)
            AS [السجلات الفعلية],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE ExpectedValue = ActualValue)
            AS [الفحوص الناجحة],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE ExpectedValue <> ActualValue)
            AS [الفحوص الفاشلة],

        CASE WHEN EXISTS
        (
            SELECT 1 FROM #Checks
            WHERE ExpectedValue <> ActualValue
        )
        THEN N'فشل' ELSE N'ناجح'
        END AS [النتيجة النهائية],

        SYSDATETIME() AS [تاريخ التدقيق];
END;


    SELECT
        CheckID AS [رقم الفحص],
        CheckName AS [الفحص],
        ExpectedValue AS [المتوقع],
        ActualValue AS [الفعلي],

        CASE WHEN ExpectedValue = ActualValue
             THEN N'ناجح' ELSE N'فشل'
        END AS [النتيجة]

    FROM #Checks
    ORDER BY CheckID;

    IF @ShowDetails = 1
    BEGIN
        SELECT
            GeneralNo AS [الرقم العام],
            BuildingNo AS [المبنى],
            ExpectedActionID AS [الإجراء المتوقع],
            ActualActionID AS [الإجراء الفعلي],
            AuditResult AS [الاختلاف]
        FROM #Comparison
        WHERE AuditResult <> N'مطابق';

        SELECT
            GeneralNo AS [الرقم العام],
            BuildingNo AS [المبنى],
            ActionID AS [الإجراء المكرر],
            FromDate AS [بداية الإمهال],
            ToDate AS [نهاية الإمهال]
        FROM #Ranked
        WHERE DuplicateRank > 1;
    END;

END;