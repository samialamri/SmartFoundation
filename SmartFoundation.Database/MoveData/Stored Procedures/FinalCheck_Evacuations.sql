CREATE PROCEDURE MoveData.FinalCheck_Evacuations
    @IdaraId bigint = 1,
    @ShowDetails bit = 1
AS
BEGIN
    SET NOCOUNT ON;

    IF DB_NAME() <> N'DATACORE'
        THROW 59200, N'يجب تنفيذ التدقيق داخل DATACORE.', 1;

    IF @IdaraId IS NULL OR @IdaraId <> 1
        THROW 59201, N'التدقيق الحالي مخصص للإدارة رقم 1.', 1;

    CREATE TABLE #Checks
    (
        CheckID int IDENTITY(1,1),
        CheckName nvarchar(300),
        ExpectedValue bigint,
        ActualValue bigint,
        Result nvarchar(30)
    );

    --------------------------------------------------
    -- 1. إجراءات الإخلاء المؤهلة من المصدر
    --------------------------------------------------

    SELECT
        s.buildingActionID AS ActionID,
        s.generalNo_FK AS GeneralNo,
        s.buildingDetailsNo AS BuildingNo,
        s.buildingActionParentID AS ParentID,
        s.buildingActionExtraInt1 AS LegacyStage,
        s.buildingActionDate AS ExitDate,
        s.entryDate AS EntryDate,
        s.buildingActionNote AS ActionNote,
        s.buildingActionActive AS IsActive,

        CASE
            WHEN s.buildingActionExtraInt1 IS NULL
                THEN 3
            WHEN s.buildingActionExtraInt1 = 1
                THEN 59
            WHEN s.buildingActionExtraInt1 IN (2,3,4)
                THEN 57
            WHEN s.buildingActionExtraInt1 = 5
                THEN 3
            ELSE NULL
        END AS ExpectedActionType

    INTO #Source

    FROM KFMC.Housing.BuildingAction s

    WHERE s.buildingActionTypeID_FK = 3
      AND s.buildingActionActive = 1
      AND s.generalNo_FK NOT IN (0,1,18)
      AND EXISTS
      (
          SELECT 1
          FROM KFMC.Housing.ResidentInfo r
          WHERE r.generalNo = s.generalNo_FK
            AND r.residentInfoActive = 1
      );

    CREATE UNIQUE CLUSTERED INDEX IX_Source
        ON #Source(ActionID);

    --------------------------------------------------
    -- 2. إجراءات الإخلاء في النظام الجديد
    --------------------------------------------------

    SELECT
        t.buildingActionID AS ActionID,
        t.buildingActionTypeID_FK AS ActionType,
        t.generalNo_FK AS GeneralNo,
        t.buildingDetailsNo AS BuildingNo,
        t.buildingDetailsID_FK AS BuildingID,
        t.residentInfoID_FK AS ResidentInfoID,
        t.buildingActionParentID AS ParentID,
        t.buildingActionExtraInt1 AS LegacyStage,
        t.OccupentDate,
        t.ExitDate,
        t.entryDate AS EntryDate,
        t.buildingActionNote AS ActionNote,
        t.buildingActionActive AS IsActive

    INTO #Target

    FROM Housing.BuildingAction t
    WHERE t.IdaraId_FK = @IdaraId
      AND
      (
          t.buildingActionTypeID_FK IN
          (3,54,55,56,57,58,59,60)

          OR EXISTS
          (
              SELECT 1
              FROM #Source s
              WHERE s.ActionID = t.buildingActionID
          )
      );

    CREATE UNIQUE CLUSTERED INDEX IX_Target
        ON #Target(ActionID);

    --------------------------------------------------
    -- 3. مقارنة بيانات الإخلاء
    --------------------------------------------------

    SELECT
        s.ActionID,
        s.GeneralNo,
        s.BuildingNo,
        s.LegacyStage,
        s.ExpectedActionType,
        t.ActionType AS ActualActionType,
        s.ExitDate AS SourceExitDate,
        t.ExitDate AS TargetExitDate,
        s.ParentID AS SourceParentID,
        t.ParentID AS TargetParentID,

        CASE WHEN t.ActionID IS NULL
             THEN 1 ELSE 0 END AS MissingAction,

        CASE WHEN EXISTS
        (
            SELECT s.ExpectedActionType
            EXCEPT
            SELECT t.ActionType
        ) THEN 1 ELSE 0 END AS WrongActionType,

        CASE WHEN EXISTS
        (
            SELECT s.GeneralNo
            EXCEPT
            SELECT t.GeneralNo
        ) THEN 1 ELSE 0 END AS WrongGeneralNo,

        CASE WHEN EXISTS
        (
            SELECT s.BuildingNo COLLATE DATABASE_DEFAULT
            EXCEPT
            SELECT t.BuildingNo COLLATE DATABASE_DEFAULT
        ) THEN 1 ELSE 0 END AS WrongBuilding,

        CASE WHEN EXISTS
        (
            SELECT s.ExitDate
            EXCEPT
            SELECT t.ExitDate
        ) THEN 1 ELSE 0 END AS WrongExitDate,

        CASE WHEN EXISTS
        (
            SELECT s.EntryDate
            EXCEPT
            SELECT t.EntryDate
        ) THEN 1 ELSE 0 END AS WrongEntryDate,

        CASE WHEN EXISTS
        (
            SELECT s.ActionNote COLLATE DATABASE_DEFAULT
            EXCEPT
            SELECT t.ActionNote COLLATE DATABASE_DEFAULT
        ) THEN 1 ELSE 0 END AS WrongNote,

        CASE WHEN EXISTS
        (
            SELECT s.ParentID
            EXCEPT
            SELECT t.ParentID
        ) THEN 1 ELSE 0 END AS WrongParent,

        CASE WHEN EXISTS
        (
            SELECT s.LegacyStage
            EXCEPT
            SELECT t.LegacyStage
        ) THEN 1 ELSE 0 END AS WrongLegacyStage,

        CASE WHEN ISNULL(t.IsActive,0) <> 1
             THEN 1 ELSE 0 END AS WrongActivity

    INTO #Comparison

    FROM #Source s
    LEFT JOIN #Target t
        ON t.ActionID = s.ActionID;

    --------------------------------------------------
    -- 4. سلامة الارتباط بإجراءات التسكين
    --------------------------------------------------

    SELECT
        t.ActionID,
        t.GeneralNo,
        t.BuildingNo,
        t.ParentID,
        t.OccupentDate,
        t.ExitDate,

        CASE WHEN p.buildingActionID IS NULL
             THEN 1 ELSE 0 END AS MissingParent,

        CASE WHEN p.buildingActionID IS NOT NULL
              AND ISNULL(p.buildingActionTypeID_FK,0) <> 2
             THEN 1 ELSE 0 END AS WrongParentType,

        CASE WHEN p.buildingActionID IS NOT NULL
              AND ISNULL(p.generalNo_FK,-1)
                  <> ISNULL(t.GeneralNo,-1)
             THEN 1 ELSE 0 END AS WrongResident,

        CASE WHEN p.buildingActionID IS NOT NULL
              AND
              (
                  t.BuildingID IS NULL
                  OR p.buildingDetailsID_FK IS NULL
                  OR p.buildingDetailsID_FK <> t.BuildingID
              )
             THEN 1 ELSE 0 END AS WrongBuilding,

        CASE WHEN t.OccupentDate IS NULL
             THEN 1 ELSE 0 END AS MissingOccupentDate,

        CASE WHEN EXISTS
        (
            SELECT t.OccupentDate
            EXCEPT
            SELECT p.OccupentDate
        ) THEN 1 ELSE 0 END AS WrongOccupentDate,

        CASE WHEN t.ExitDate < t.OccupentDate
             THEN 1 ELSE 0 END AS WrongDateOrder

    INTO #ParentAudit

    FROM #Source s
    JOIN #Target t
        ON t.ActionID = s.ActionID
    LEFT JOIN Housing.BuildingAction p
        ON p.buildingActionID = t.ParentID;

    --------------------------------------------------
    -- 5. الإخلاءات الزائدة
    --------------------------------------------------

    SELECT t.*
    INTO #Unexpected
    FROM #Target t
    WHERE t.IsActive = 1
      AND NOT EXISTS
      (
          SELECT 1
          FROM #Source s
          WHERE s.ActionID = t.ActionID
      );

    --------------------------------------------------
    -- 6. الإخلاءات الملغاة والمنفصلة تاريخياً
    --------------------------------------------------

    SELECT
        s.buildingActionID AS ActionID,
        s.buildingActionNote AS SourceNote,
        t.ActionNote AS TargetNote,

        CASE
            WHEN t.ActionID IS NULL
                THEN N'إجراء تاريخي مفقود'

            WHEN ISNULL(t.IsActive,1) <> 0
                THEN N'إجراء ملغى أصبح نشطاً'

            WHEN t.ParentID IS NOT NULL
              OR t.GeneralNo IS NOT NULL
              OR t.BuildingNo IS NOT NULL
                THEN N'تغيير بيانات إجراء ملغى'

            WHEN EXISTS
            (
                SELECT
                    s.buildingActionNote
                        COLLATE DATABASE_DEFAULT,
                    s.buildingActionDate,
                    s.entryDate,
                    s.buildingActionExtraInt1

                EXCEPT

                SELECT
                    t.ActionNote COLLATE DATABASE_DEFAULT,
                    t.ExitDate,
                    t.EntryDate,
                    t.LegacyStage
            )
                THEN N'اختلاف البيانات التاريخية'

            ELSE N'محفوظ تاريخياً'
        END AS AuditResult

    INTO #Cancelled

    FROM KFMC.Housing.BuildingAction s

    LEFT JOIN #Target t
        ON t.ActionID = s.buildingActionID

    WHERE s.buildingActionTypeID_FK = 3
      AND s.buildingActionActive = 0
      AND s.buildingActionParentID IS NULL
      AND s.generalNo_FK IS NULL
      AND s.buildingDetailsNo IS NULL;

    --------------------------------------------------
    -- 7. إجراءات تحرير المنازل المستقلة
    --------------------------------------------------

    SELECT
        buildingActionID AS ActionID,
        buildingDetailsID_FK AS BuildingID,
        buildingDetailsNo AS BuildingNo,
        buildingActionParentID AS ParentID,
        residentInfoID_FK AS ResidentInfoID,
        generalNo_FK AS GeneralNo,
        buildingActionActive AS IsActive

    INTO #ReleasedBuildings

    FROM Housing.BuildingAction
    WHERE buildingActionTypeID_FK = 62
      AND IdaraId_FK = @IdaraId;

    --------------------------------------------------
    -- 8. تسجيل نتائج الفحوص
    --------------------------------------------------

    DECLARE @Expected bigint;
    DECLARE @Actual bigint;

    SELECT @Expected = COUNT_BIG(*) FROM #Source;

    SELECT @Actual = COUNT_BIG(*)
    FROM #Target
    WHERE IsActive = 1;

    INSERT #Checks
    VALUES
    (
        N'تطابق إجمالي إجراءات الإخلاء التشغيلية',
        @Expected,@Actual,
        CASE WHEN @Expected = @Actual
             THEN N'ناجح' ELSE N'فشل' END
    );

    INSERT #Checks
    SELECT
        N'مراحل إخلاء قديمة غير معروفة',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #Source
    WHERE ExpectedActionType IS NULL;

    INSERT #Checks
    SELECT
        v.CheckName,
        0,
        SUM(CONVERT(bigint,v.IsError)),
        CASE WHEN SUM(CONVERT(bigint,v.IsError)) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #Comparison c
    CROSS APPLY
    (
        VALUES
        (N'إجراءات إخلاء مفقودة',c.MissingAction),
        (N'اختلاف مرحلة الإخلاء',c.WrongActionType),
        (N'اختلاف الرقم العام',c.WrongGeneralNo),
        (N'اختلاف المنزل',c.WrongBuilding),
        (N'اختلاف تاريخ الإخلاء',c.WrongExitDate),
        (N'اختلاف تاريخ الإدخال',c.WrongEntryDate),
        (N'اختلاف الملاحظات',c.WrongNote),
        (N'اختلاف ارتباط الإخلاء بالمصدر',c.WrongParent),
        (N'اختلاف قيمة المرحلة القديمة',c.WrongLegacyStage),
        (N'اختلاف نشاط الإجراء',c.WrongActivity)
    ) v(CheckName,IsError)
    GROUP BY v.CheckName;

    INSERT #Checks
    SELECT
        v.CheckName,
        0,
        SUM(CONVERT(bigint,v.IsError)),
        CASE WHEN SUM(CONVERT(bigint,v.IsError)) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #ParentAudit p
    CROSS APPLY
    (
        VALUES
        (N'إخلاءات دون إجراء أب',p.MissingParent),
        (N'ارتباط بإجراء غير التسكين',p.WrongParentType),
        (N'اختلاف المستفيد عن التسكين',p.WrongResident),
        (N'اختلاف المنزل عن التسكين',p.WrongBuilding),
        (N'إخلاءات دون تاريخ تسكين',p.MissingOccupentDate),
        (N'اختلاف تاريخ التسكين',p.WrongOccupentDate),
        (N'تاريخ إخلاء يسبق التسكين',p.WrongDateOrder)
    ) v(CheckName,IsError)
    GROUP BY v.CheckName;

    INSERT #Checks
    SELECT
        N'إجراءات إخلاء تشغيلية زائدة',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #Unexpected;

    INSERT #Checks
    SELECT
        N'سلامة حفظ الإخلاءات الملغاة تاريخياً',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #Cancelled
    WHERE AuditResult <> N'محفوظ تاريخياً';

    INSERT #Checks
    SELECT
        N'إجراءات تحرير منازل مرتبطة بمستفيد',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #ReleasedBuildings
    WHERE ResidentInfoID IS NOT NULL
       OR GeneralNo IS NOT NULL;

    INSERT #Checks
    SELECT
        N'إجراءات تحرير منازل غير مستقلة',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #ReleasedBuildings
    WHERE ParentID IS NOT NULL;

    INSERT #Checks
    SELECT
        N'إجراءات تحرير دون مبنى محدد',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #ReleasedBuildings
    WHERE BuildingID IS NULL;

    --------------------------------------------------
    -- 9. الملخص النهائي
    --------------------------------------------------

    /* FC_ALL_SUMMARY_V1 */
IF OBJECT_ID(N'tempdb..#FCAllSummary3') IS NOT NULL
BEGIN
    INSERT INTO #FCAllSummary3 SELECT
        N'التدقيق النهائي للإخلاءات' AS [اسم التدقيق],
        @IdaraId AS [الإدارة],

        (SELECT COUNT_BIG(*) FROM #Source)
            AS [الإخلاءات المتوقعة],

        (SELECT COUNT_BIG(*) FROM #Target
         WHERE IsActive = 1)
            AS [الإخلاءات الفعلية],

        (SELECT COUNT_BIG(*) FROM #Target
         WHERE ActionType = 3 AND IsActive = 1)
            AS [الإخلاءات المكتملة],

        (SELECT COUNT_BIG(*) FROM #Target
         WHERE ActionType = 57 AND IsActive = 1)
            AS [الإخلاءات تحت التدقيق المالي],

        (SELECT COUNT_BIG(*) FROM #Cancelled
         WHERE AuditResult = N'محفوظ تاريخياً')
            AS [الإخلاءات الملغاة المحفوظة],

        (SELECT COUNT_BIG(*) FROM #ReleasedBuildings)
            AS [إجراءات تحرير المنازل],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'ناجح')
            AS [الفحوص الناجحة],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'فشل')
            AS [الفحوص الفاشلة],

        CASE
            WHEN EXISTS
            (
                SELECT 1 FROM #Checks
                WHERE Result = N'فشل'
            ) THEN N'فشل'
            ELSE N'ناجح'
        END AS [النتيجة النهائية],

        SYSDATETIME() AS [تاريخ التدقيق];
    SELECT * FROM #FCAllSummary3;
END
ELSE
BEGIN
SELECT
        N'التدقيق النهائي للإخلاءات' AS [اسم التدقيق],
        @IdaraId AS [الإدارة],

        (SELECT COUNT_BIG(*) FROM #Source)
            AS [الإخلاءات المتوقعة],

        (SELECT COUNT_BIG(*) FROM #Target
         WHERE IsActive = 1)
            AS [الإخلاءات الفعلية],

        (SELECT COUNT_BIG(*) FROM #Target
         WHERE ActionType = 3 AND IsActive = 1)
            AS [الإخلاءات المكتملة],

        (SELECT COUNT_BIG(*) FROM #Target
         WHERE ActionType = 57 AND IsActive = 1)
            AS [الإخلاءات تحت التدقيق المالي],

        (SELECT COUNT_BIG(*) FROM #Cancelled
         WHERE AuditResult = N'محفوظ تاريخياً')
            AS [الإخلاءات الملغاة المحفوظة],

        (SELECT COUNT_BIG(*) FROM #ReleasedBuildings)
            AS [إجراءات تحرير المنازل],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'ناجح')
            AS [الفحوص الناجحة],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'فشل')
            AS [الفحوص الفاشلة],

        CASE
            WHEN EXISTS
            (
                SELECT 1 FROM #Checks
                WHERE Result = N'فشل'
            ) THEN N'فشل'
            ELSE N'ناجح'
        END AS [النتيجة النهائية],

        SYSDATETIME() AS [تاريخ التدقيق];
END;


    --------------------------------------------------
    -- 10. نتائج الفحوص
    --------------------------------------------------

    SELECT
        CheckID AS [رقم الفحص],
        CheckName AS [الفحص],
        ExpectedValue AS [المتوقع],
        ActualValue AS [الفعلي],
        Result AS [النتيجة]
    FROM #Checks
    ORDER BY CheckID;

    --------------------------------------------------
    -- 11. ملخص تحويل المراحل
    --------------------------------------------------

    SELECT
        LegacyStage AS [المرحلة القديمة],
        ExpectedActionType AS [الإجراء المتوقع],
        ActualActionType AS [الإجراء الفعلي],
        COUNT_BIG(*) AS [عدد الإجراءات]
    FROM #Comparison
    GROUP BY
        LegacyStage,
        ExpectedActionType,
        ActualActionType
    ORDER BY LegacyStage;

    --------------------------------------------------
    -- 12. تفاصيل الاختلافات فقط
    --------------------------------------------------

    IF @ShowDetails = 1
    BEGIN

        SELECT
            c.ActionID AS [رقم الإجراء],
            c.GeneralNo AS [الرقم العام],
            c.BuildingNo AS [رقم المنزل],
            c.LegacyStage AS [المرحلة القديمة],
            c.ExpectedActionType AS [الإجراء المتوقع],
            c.ActualActionType AS [الإجراء الفعلي],
            c.SourceExitDate AS [تاريخ الإخلاء القديم],
            c.TargetExitDate AS [تاريخ الإخلاء الجديد],
            v.Issue AS [الاختلاف]

        FROM #Comparison c
        CROSS APPLY
        (
            VALUES
            (N'إجراء مفقود',c.MissingAction),
            (N'مرحلة غير مطابقة',c.WrongActionType),
            (N'رقم عام مختلف',c.WrongGeneralNo),
            (N'منزل مختلف',c.WrongBuilding),
            (N'تاريخ إخلاء مختلف',c.WrongExitDate),
            (N'تاريخ إدخال مختلف',c.WrongEntryDate),
            (N'ملاحظات مختلفة',c.WrongNote),
            (N'إجراء أب مختلف',c.WrongParent),
            (N'قيمة مرحلة مختلفة',c.WrongLegacyStage),
            (N'نشاط غير مطابق',c.WrongActivity)
        ) v(Issue,IsError)
        WHERE v.IsError = 1;

        SELECT
            p.ActionID AS [رقم الإجراء],
            p.GeneralNo AS [الرقم العام],
            p.BuildingNo AS [رقم المنزل],
            p.ParentID AS [إجراء التسكين],
            v.Issue AS [الاختلاف]

        FROM #ParentAudit p
        CROSS APPLY
        (
            VALUES
            (N'إجراء أب مفقود',p.MissingParent),
            (N'نوع إجراء أب غير صحيح',p.WrongParentType),
            (N'مستفيد مختلف',p.WrongResident),
            (N'منزل مختلف',p.WrongBuilding),
            (N'تاريخ تسكين مفقود',p.MissingOccupentDate),
            (N'تاريخ تسكين مختلف',p.WrongOccupentDate),
            (N'ترتيب تواريخ غير صحيح',p.WrongDateOrder)
        ) v(Issue,IsError)
        WHERE v.IsError = 1;

        SELECT
            ActionID AS [الإجراء الزائد],
            ActionType AS [نوع الإجراء],
            GeneralNo AS [الرقم العام],
            BuildingNo AS [رقم المنزل]
        FROM #Unexpected;

        SELECT
            ActionID AS [الإجراء التاريخي],
            SourceNote AS [الملاحظات القديمة],
            TargetNote AS [الملاحظات الجديدة],
            AuditResult AS [النتيجة]
        FROM #Cancelled;

        SELECT
            ActionID AS [إجراء تحرير المنزل],
            BuildingID AS [معرف المنزل],
            BuildingNo AS [رقم المنزل],
            GeneralNo AS [الرقم العام],
            ResidentInfoID AS [معرف المستفيد],
            ParentID AS [الإجراء الأب]
        FROM #ReleasedBuildings
        WHERE ResidentInfoID IS NOT NULL
           OR GeneralNo IS NOT NULL
           OR ParentID IS NOT NULL
           OR BuildingID IS NULL;

    END;

END;