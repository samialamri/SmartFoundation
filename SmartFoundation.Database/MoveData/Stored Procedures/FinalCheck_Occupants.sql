CREATE PROCEDURE MoveData.FinalCheck_Occupants
    @IdaraId bigint = 1,
    @ShowDetails bit = 1
AS
BEGIN
    SET NOCOUNT ON;

    IF @IdaraId IS NULL OR @IdaraId <> 1
        THROW 59100, N'التدقيق الحالي مخصص للإدارة رقم 1.', 1;

    CREATE TABLE #Checks
    (
        CheckID int IDENTITY(1,1),
        CheckName nvarchar(300),
        ExpectedValue bigint,
        ActualValue bigint,
        Result nvarchar(30)
    );

    --------------------------------------------------
    -- 1. تحميل الساكنين من النظام القديم
    -- إزالة تكرار ظهور الساكن بسبب الإمهال
    --------------------------------------------------

    SELECT DISTINCT
        TRY_CONVERT(bigint,o.GeneralNo) AS GeneralNo,
        CONVERT(bigint,o.ActionID) AS HousingActionID,
        CONVERT(nvarchar(100),o.BuildingNo)
            COLLATE DATABASE_DEFAULT AS BuildingNo
    INTO #Source
    FROM KFMC.Housing.V_Occupant o
    WHERE TRY_CONVERT(bigint,o.GeneralNo) NOT IN (0,1,18);

    
    /* FC_OCCUPANT_LEGACY_EXIT59_V1: stage 59 still holds the building until stage 57.
       Derive the additional operational occupancy from KFMC actions only. */
    ;WITH ExitCandidates AS
    (
        SELECT e.buildingActionID AS ExitActionID,
               h.buildingActionID AS HousingActionID,
               TRY_CONVERT(bigint,h.generalNo_FK) AS GeneralNo,
               CONVERT(nvarchar(100),h.buildingDetailsNo) COLLATE DATABASE_DEFAULT AS BuildingNo,
               h.buildingActionDate AS OccupentDate,e.buildingActionDate AS ExitDate
        FROM KFMC.Housing.BuildingAction e
        JOIN KFMC.Housing.BuildingAction h ON h.buildingActionID=e.buildingActionParentID
        WHERE e.buildingActionTypeID_FK=3 AND e.buildingActionExtraInt1=1
          AND e.buildingActionActive=1 AND h.buildingActionTypeID_FK=2
          AND h.buildingActionActive=1 AND e.generalNo_FK=h.generalNo_FK
          AND LTRIM(RTRIM(e.buildingDetailsNo))=LTRIM(RTRIM(h.buildingDetailsNo))
          AND TRY_CONVERT(bigint,h.generalNo_FK) NOT IN (0,1,18)
          AND EXISTS (SELECT 1 FROM KFMC.Housing.ResidentInfo r WHERE r.generalNo=h.generalNo_FK AND r.residentInfoActive=1)
    ), Ancestors AS
    (
        SELECT e.ExitActionID,e.HousingActionID,h.buildingActionID AS ActionID,
               h.buildingActionParentID AS ParentID,h.buildingActionTypeID_FK AS TypeID
        FROM ExitCandidates e JOIN KFMC.Housing.BuildingAction h ON h.buildingActionID=e.HousingActionID
        UNION ALL
        SELECT a.ExitActionID,a.HousingActionID,p.buildingActionID,p.buildingActionParentID,p.buildingActionTypeID_FK
        FROM Ancestors a JOIN KFMC.Housing.BuildingAction p ON p.buildingActionID=a.ParentID
        WHERE p.buildingActionActive=1 AND p.buildingActionTypeID_FK<>18
    ), CandidateRoots AS
    (
        SELECT a.ActionID AS RootID,e.ExitActionID,e.HousingActionID,e.GeneralNo,e.BuildingNo,e.OccupentDate,e.ExitDate
        FROM Ancestors a JOIN ExitCandidates e ON e.ExitActionID=a.ExitActionID
        JOIN KFMC.Housing.BuildingAction r ON r.buildingActionID=a.ActionID
        WHERE a.ParentID IS NULL AND a.TypeID IN (1,7,25)
          AND TRY_CONVERT(bigint,r.generalNo_FK)=e.GeneralNo
    ), Roots AS
    (
        SELECT DISTINCT RootID FROM CandidateRoots
    ), Tree AS
    (
        SELECT r.RootID,r.RootID AS ActionID,CONVERT(int,0) AS Depth
        FROM Roots r
        UNION ALL
        SELECT p.RootID,c.buildingActionID,p.Depth+1
        FROM Tree p JOIN KFMC.Housing.BuildingAction c ON c.buildingActionParentID=p.ActionID
        WHERE c.buildingActionActive=1 AND c.buildingActionTypeID_FK<>18
    ), RankedLeaves AS
    (
        SELECT t.RootID,t.ActionID,
               ROW_NUMBER() OVER(PARTITION BY t.RootID
                 ORDER BY CONVERT(date,COALESCE(a.buildingActionDate,a.entryDate)) DESC,
                          a.entryDate DESC,t.Depth DESC,t.ActionID DESC) AS rn
        FROM Tree t JOIN KFMC.Housing.BuildingAction a ON a.buildingActionID=t.ActionID
        WHERE NOT EXISTS (SELECT 1 FROM KFMC.Housing.BuildingAction c
                          WHERE c.buildingActionParentID=t.ActionID AND c.buildingActionActive=1
                            AND c.buildingActionTypeID_FK<>18)
    )
    SELECT r.RootID,r.ExitActionID,r.HousingActionID,r.GeneralNo,r.BuildingNo,r.OccupentDate,r.ExitDate
    INTO #FCExpectedExit59
    FROM CandidateRoots r JOIN RankedLeaves l ON l.RootID=r.RootID AND l.ActionID=r.ExitActionID AND l.rn=1
    OPTION(MAXRECURSION 100);

    INSERT #Source(GeneralNo,HousingActionID,BuildingNo)
    SELECT DISTINCT e.GeneralNo,e.HousingActionID,e.BuildingNo
    FROM #FCExpectedExit59 e
    WHERE NOT EXISTS
    (
        SELECT 1 FROM #Source s WHERE s.GeneralNo=e.GeneralNo
          AND s.HousingActionID=e.HousingActionID AND s.BuildingNo=e.BuildingNo
    );

    /* end FC_OCCUPANT_LEGACY_EXIT59_V1 */
CREATE INDEX IX_Source_Action
        ON #Source(HousingActionID);

    CREATE INDEX IX_Source_Resident
        ON #Source(GeneralNo,BuildingNo);

    --------------------------------------------------
    -- 2. تحميل الساكنين من النظام الجديد
    --------------------------------------------------

    SELECT
        ActionID AS RootActionID,
        GeneralNo,
        residentInfoID AS ResidentInfoID,
        CONVERT(nvarchar(100),buildingDetailsNo)
            COLLATE DATABASE_DEFAULT AS BuildingNo,
        OccupentDate,
        LastActionID,
        LastActionTypeID
    INTO #Target
    FROM Housing.V_Occupant
    WHERE IdaraId = @IdaraId
    OPTION (MAXRECURSION 100);

    CREATE INDEX IX_Target_Resident
        ON #Target(GeneralNo,BuildingNo);

    --------------------------------------------------
    -- 3. تحديد تواريخ التسكين في المصدر
    --------------------------------------------------

    SELECT
        s.GeneralNo,
        s.HousingActionID,
        s.BuildingNo,
        a.buildingActionDate AS OccupentDate,
        a.buildingActionID AS VerifiedActionID
    INTO #SourceDetails
    FROM #Source s
    LEFT JOIN KFMC.Housing.BuildingAction a
        ON a.buildingActionID = s.HousingActionID
       AND a.buildingActionTypeID_FK = 2;

    --------------------------------------------------
    -- 4. مقارنة الساكن والمنزل والتاريخ في الاتجاهين
    --------------------------------------------------

    SELECT
        COALESCE(s.GeneralNo,t.GeneralNo) AS GeneralNo,
        COALESCE(s.BuildingNo,t.BuildingNo) AS BuildingNo,

        s.HousingActionID,
        t.RootActionID,
        t.ResidentInfoID,

        s.OccupentDate AS SourceOccupentDate,
        t.OccupentDate AS TargetOccupentDate,

        CASE
            WHEN s.HousingActionID IS NULL
                THEN N'ساكن زائد في النظام الجديد'

            WHEN t.RootActionID IS NULL
                THEN N'ساكن مفقود من النظام الجديد'

            WHEN s.VerifiedActionID IS NULL
                THEN N'تعذر تحديد إجراء التسكين في المصدر'

            WHEN s.OccupentDate <> t.OccupentDate
              OR (s.OccupentDate IS NULL
                  AND t.OccupentDate IS NOT NULL)
              OR (s.OccupentDate IS NOT NULL
                  AND t.OccupentDate IS NULL)
                THEN N'اختلاف تاريخ التسكين'

            ELSE N'مطابق'
        END AS ComparisonResult

    INTO #Comparison

    FROM #SourceDetails s
    FULL OUTER JOIN #Target t
        ON t.GeneralNo = s.GeneralNo
       AND
       (
           t.BuildingNo = s.BuildingNo
           OR
           (
               t.BuildingNo IS NULL
               AND s.BuildingNo IS NULL
           )
       );

    --------------------------------------------------
    -- 5. مطابقة إجراءات التسكين الأصلية
    --------------------------------------------------

    SELECT
        s.GeneralNo,
        s.HousingActionID,
        s.BuildingNo,
        s.OccupentDate AS SourceOccupentDate,
        t.OccupentDate AS TargetOccupentDate,

        CASE
            WHEN t.buildingActionID IS NULL
                THEN N'إجراء التسكين الأصلي مفقود'

            WHEN t.buildingActionTypeID_FK <> 2
              OR t.buildingActionTypeID_FK IS NULL
                THEN N'اختلاف نوع إجراء التسكين'

            WHEN t.generalNo_FK IS NULL
              OR t.generalNo_FK <> s.GeneralNo
                THEN N'اختلاف مالك إجراء التسكين'

            WHEN EXISTS
            (
                SELECT s.BuildingNo
                EXCEPT
                SELECT t.buildingDetailsNo
                    COLLATE DATABASE_DEFAULT
            )
                THEN N'اختلاف منزل إجراء التسكين'

            WHEN EXISTS
            (
                SELECT s.OccupentDate
                EXCEPT
                SELECT t.OccupentDate
            )
                THEN N'اختلاف تاريخ إجراء التسكين'

            ELSE N'مطابق'
        END AS ActionResult

    INTO #HousingActions

    FROM #SourceDetails s
    LEFT JOIN Housing.BuildingAction t
        ON t.buildingActionID = s.HousingActionID;

    --------------------------------------------------
    -- 6. كشف الإشغال المتعدد
    --------------------------------------------------

    SELECT
        GeneralNo,
        COUNT(DISTINCT BuildingNo) AS BuildingCount
    INTO #SourceMultiple
    FROM #Source
    GROUP BY GeneralNo
    HAVING COUNT(DISTINCT BuildingNo) > 1;

    SELECT
        GeneralNo,
        COUNT(DISTINCT BuildingNo) AS BuildingCount
    INTO #TargetMultiple
    FROM #Target
    GROUP BY GeneralNo
    HAVING COUNT(DISTINCT BuildingNo) > 1;

    SELECT
        t.GeneralNo,
        ISNULL(s.BuildingCount,0) AS SourceBuildings,
        t.BuildingCount AS TargetBuildings,

        CASE
            WHEN s.GeneralNo IS NOT NULL
             AND s.BuildingCount = t.BuildingCount
             AND NOT EXISTS
             (
                 SELECT BuildingNo
                 FROM #Target
                 WHERE GeneralNo = t.GeneralNo

                 EXCEPT

                 SELECT BuildingNo
                 FROM #Source
                 WHERE GeneralNo = t.GeneralNo
             )
             AND NOT EXISTS
             (
                 SELECT BuildingNo
                 FROM #Source
                 WHERE GeneralNo = t.GeneralNo

                 EXCEPT

                 SELECT BuildingNo
                 FROM #Target
                 WHERE GeneralNo = t.GeneralNo
             )
                THEN N'إشغال متعدد موروث من النظام القديم'

            ELSE N'إشغال متعدد غير مطابق للمصدر'
        END AS MultipleResult

    INTO #MultipleOccupancy

    FROM #TargetMultiple t
    LEFT JOIN #SourceMultiple s
        ON s.GeneralNo = t.GeneralNo;

    --------------------------------------------------
    -- 7. كشف إشغال منزل واحد بأكثر من مستفيد
    --------------------------------------------------

    SELECT
        BuildingNo,
        COUNT(DISTINCT GeneralNo) AS ResidentCount
    INTO #SharedBuildings
    FROM #Target
    WHERE BuildingNo IS NOT NULL
    GROUP BY BuildingNo
    HAVING COUNT(DISTINCT GeneralNo) > 1;

    --------------------------------------------------
    -- 8. كشف تكرار الساكن والمنزل في الهدف
    --------------------------------------------------

    SELECT
        GeneralNo,
        BuildingNo,
        COUNT_BIG(*) AS RecordsCount
    INTO #TargetDuplicates
    FROM #Target
    GROUP BY GeneralNo,BuildingNo
    HAVING COUNT_BIG(*) > 1;

    --------------------------------------------------
    -- 9. تسجيل نتائج الفحوص
    --------------------------------------------------

    DECLARE @Expected bigint;
    DECLARE @Actual bigint;

    SELECT @Expected = COUNT_BIG(*) FROM #Source;
    SELECT @Actual = COUNT_BIG(*) FROM #Target;

    INSERT #Checks
    VALUES
    (
        N'تطابق عدد سجلات الإشغال المؤهلة',
        @Expected,@Actual,
        CASE WHEN @Expected = @Actual
             THEN N'ناجح' ELSE N'فشل' END
    );

    SELECT @Expected = COUNT_BIG(DISTINCT GeneralNo)
    FROM #Source;

    SELECT @Actual = COUNT_BIG(DISTINCT GeneralNo)
    FROM #Target;

    INSERT #Checks
    VALUES
    (
        N'تطابق عدد الساكنين',
        @Expected,@Actual,
        CASE WHEN @Expected = @Actual
             THEN N'ناجح' ELSE N'فشل' END
    );

    INSERT #Checks
    SELECT
        N'ساكنون مفقودون من النظام الجديد',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #Comparison
    WHERE ComparisonResult =
        N'ساكن مفقود من النظام الجديد';

    INSERT #Checks
    SELECT
        N'ساكنون زائدون في النظام الجديد',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #Comparison
    WHERE ComparisonResult =
        N'ساكن زائد في النظام الجديد';

    INSERT #Checks
    SELECT
        N'اختلاف تواريخ التسكين',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #Comparison
    WHERE ComparisonResult =
        N'اختلاف تاريخ التسكين';

    INSERT #Checks
    SELECT
        N'عدم تطابق إجراءات التسكين الأصلية',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #HousingActions
    WHERE ActionResult <> N'مطابق';

    INSERT #Checks
    SELECT
        N'تعذر تحديد إجراءات التسكين في المصدر',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #SourceDetails
    WHERE VerifiedActionID IS NULL;

    INSERT #Checks
    SELECT
        N'وجود أرقام مستفيدين وهمية أو غير محددة',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #Target
    WHERE GeneralNo IS NULL
       OR GeneralNo IN (0,1,18);

    INSERT #Checks
    SELECT
        N'سجلات إشغال دون منزل محدد',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #Target
    WHERE NULLIF(LTRIM(RTRIM(BuildingNo)),N'')
          IS NULL;

    INSERT #Checks
    SELECT
        N'تكرار ظهور الساكن في المنزل نفسه',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #TargetDuplicates;

    INSERT #Checks
    SELECT
        N'إشغال متعدد غير مطابق للمصدر',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #MultipleOccupancy
    WHERE MultipleResult =
        N'إشغال متعدد غير مطابق للمصدر';

    INSERT #Checks
    SELECT
        N'إشغال متعدد موروث من النظام القديم',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'تحذير' END
    FROM #MultipleOccupancy
    WHERE MultipleResult =
        N'إشغال متعدد موروث من النظام القديم';

    INSERT #Checks
    SELECT
        N'منازل يشغلها أكثر من مستفيد',
        0,COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'يحتاج مراجعة' END
    FROM #SharedBuildings;

    --------------------------------------------------
    -- 10. النتيجة الإجمالية
    --------------------------------------------------

    
    /* Verify the exact operational hold, not only aggregate occupancy counts. */
    INSERT #Checks(CheckName,ExpectedValue,ActualValue,Result)
    SELECT N'مطابقة حالات الإخلاء قبل 57 المحمية تشغيلياً',0,COUNT_BIG(*),
           CASE WHEN COUNT_BIG(*)=0 THEN N'ناجح' ELSE N'فشل' END
    FROM #FCExpectedExit59 e
    FULL OUTER JOIN (SELECT * FROM #Target WHERE LastActionTypeID=59) t
      ON t.RootActionID=e.RootID AND t.LastActionID=e.ExitActionID
    LEFT JOIN Housing.BuildingAction a ON a.buildingActionID=t.LastActionID
    WHERE e.RootID IS NULL OR t.RootActionID IS NULL
       OR a.buildingActionID IS NULL OR a.buildingActionActive<>1
       OR a.buildingActionTypeID_FK<>59 OR a.IdaraId_FK<>@IdaraId
       OR EXISTS
       (
           SELECT e.GeneralNo,e.BuildingNo,e.HousingActionID,e.OccupentDate,e.ExitDate
           EXCEPT
           SELECT t.GeneralNo,t.BuildingNo,a.buildingActionParentID,t.OccupentDate,a.ExitDate
       );

/* FC_ALL_SUMMARY_V1 */
IF OBJECT_ID(N'tempdb..#FCAllSummary2') IS NOT NULL
BEGIN
    INSERT INTO #FCAllSummary2 SELECT
        N'التدقيق النهائي للساكنين' AS [اسم التدقيق],
        @IdaraId AS [الإدارة],

        (SELECT COUNT_BIG(*) FROM #Source)
            AS [سجلات الإشغال المتوقعة],

        (SELECT COUNT_BIG(*) FROM #Target)
            AS [سجلات الإشغال الفعلية],

        (SELECT COUNT_BIG(DISTINCT GeneralNo)
         FROM #Source) AS [الساكنون في القديم],

        (SELECT COUNT_BIG(DISTINCT GeneralNo)
         FROM #Target) AS [الساكنون في الجديد],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'ناجح') AS [الفحوص الناجحة],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'فشل') AS [الفحوص الفاشلة],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'تحذير') AS [التحذيرات],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'يحتاج مراجعة')
            AS [فحوص تحتاج مراجعة],

        CASE
            WHEN EXISTS
            (
                SELECT 1 FROM #Checks
                WHERE Result = N'فشل'
            ) THEN N'فشل'

            WHEN EXISTS
            (
                SELECT 1 FROM #Checks
                WHERE Result = N'يحتاج مراجعة'
            ) THEN N'يحتاج مراجعة'

            WHEN EXISTS
            (
                SELECT 1 FROM #Checks
                WHERE Result = N'تحذير'
            ) THEN N'ناجح مع تحذيرات'

            ELSE N'ناجح'
        END AS [النتيجة النهائية],

        SYSDATETIME() AS [تاريخ التدقيق];
    SELECT * FROM #FCAllSummary2;
END
ELSE
BEGIN
SELECT
        N'التدقيق النهائي للساكنين' AS [اسم التدقيق],
        @IdaraId AS [الإدارة],

        (SELECT COUNT_BIG(*) FROM #Source)
            AS [سجلات الإشغال المتوقعة],

        (SELECT COUNT_BIG(*) FROM #Target)
            AS [سجلات الإشغال الفعلية],

        (SELECT COUNT_BIG(DISTINCT GeneralNo)
         FROM #Source) AS [الساكنون في القديم],

        (SELECT COUNT_BIG(DISTINCT GeneralNo)
         FROM #Target) AS [الساكنون في الجديد],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'ناجح') AS [الفحوص الناجحة],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'فشل') AS [الفحوص الفاشلة],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'تحذير') AS [التحذيرات],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'يحتاج مراجعة')
            AS [فحوص تحتاج مراجعة],

        CASE
            WHEN EXISTS
            (
                SELECT 1 FROM #Checks
                WHERE Result = N'فشل'
            ) THEN N'فشل'

            WHEN EXISTS
            (
                SELECT 1 FROM #Checks
                WHERE Result = N'يحتاج مراجعة'
            ) THEN N'يحتاج مراجعة'

            WHEN EXISTS
            (
                SELECT 1 FROM #Checks
                WHERE Result = N'تحذير'
            ) THEN N'ناجح مع تحذيرات'

            ELSE N'ناجح'
        END AS [النتيجة النهائية],

        SYSDATETIME() AS [تاريخ التدقيق];
END;


    --------------------------------------------------
    -- 11. نتائج الفحوص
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
    -- 12. تفاصيل الاختلافات فقط
    --------------------------------------------------

    IF @ShowDetails = 1
    BEGIN

        SELECT
            GeneralNo AS [الرقم العام],
            BuildingNo AS [رقم المنزل],
            HousingActionID AS [إجراء التسكين],
            RootActionID AS [جذر الانتظار في الجديد],
            SourceOccupentDate AS [تاريخ التسكين القديم],
            TargetOccupentDate AS [تاريخ التسكين الجديد],
            ComparisonResult AS [النتيجة]
        FROM #Comparison
        WHERE ComparisonResult <> N'مطابق';

        SELECT
            GeneralNo AS [الرقم العام],
            HousingActionID AS [إجراء التسكين],
            BuildingNo AS [رقم المنزل],
            ActionResult AS [النتيجة]
        FROM #HousingActions
        WHERE ActionResult <> N'مطابق';

        SELECT
            m.GeneralNo AS [الرقم العام],
            m.SourceBuildings AS [عدد المنازل في القديم],
            m.TargetBuildings AS [عدد المنازل في الجديد],
            t.BuildingNo AS [رقم المنزل],
            t.OccupentDate AS [تاريخ التسكين],
            m.MultipleResult AS [النتيجة]
        FROM #MultipleOccupancy m
        JOIN #Target t
            ON t.GeneralNo = m.GeneralNo
        ORDER BY m.GeneralNo,t.BuildingNo;

        SELECT
            BuildingNo AS [رقم المنزل],
            ResidentCount AS [عدد الساكنين]
        FROM #SharedBuildings;

        SELECT
            GeneralNo AS [الرقم العام],
            BuildingNo AS [رقم المنزل],
            RecordsCount AS [عدد السجلات]
        FROM #TargetDuplicates;

    END;

END;