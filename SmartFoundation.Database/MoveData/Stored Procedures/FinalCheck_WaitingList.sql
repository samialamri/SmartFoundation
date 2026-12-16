CREATE PROCEDURE [MoveData].[FinalCheck_WaitingList] @IdaraId bigint = 1,
    @ShowDetails bit = 1
AS
BEGIN
    SET NOCOUNT ON;

    IF @IdaraId IS NULL OR @IdaraId <> 1
        THROW 59001, N'التدقيق الحالي مخصص للإدارة رقم 1.', 1;

    CREATE TABLE #Checks
    (
        CheckID int IDENTITY(1,1),
        CheckName nvarchar(300),
        ExpectedValue bigint,
        ActualValue bigint,
        Result nvarchar(30)
    );

    /* تحميل سجلات النظام الجديد مرة واحدة */

    SELECT
        ActionID,
        GeneralNo,
        residentInfoID,
        WaitingClassID,
        ActionDecisionNo,
        ActionDecisionDate,
        ActionDate,
        MainActionEntryDate,
        LastActionID,
        LastActionTypeID,
        LastActionTypeName,
        InAssignPeriod
    INTO #Target
    FROM Housing.V_WaitingList
    WHERE IdaraId = @IdaraId
      AND ActionTypeID = 1
    OPTION (MAXRECURSION 100);

    CREATE INDEX IX_Target_ActionID
        ON #Target(ActionID);

    /* تحديد سجلات الانتظار والتخصيص الجاري */

    SELECT *
    INTO #Current
    FROM #Target
    WHERE LastActionID IS NULL
       OR LastActionTypeID IN (27,38,39,40,41,42,45,46,47)
          AND LastActionTypeID <> 42;

    CREATE INDEX IX_Current_ActionID
        ON #Current(ActionID);

    /* مطابقة كل سجل حالي بأصله في النظام القديم */

    SELECT
        t.ActionID,
        t.GeneralNo,
        t.WaitingClassID,
        t.LastActionTypeID,
        s.buildingActionID AS SourceActionID,

        CASE WHEN s.buildingActionID IS NULL
             THEN 1 ELSE 0 END AS MissingSource,

        CASE WHEN EXISTS
        (
            SELECT t.GeneralNo
            EXCEPT
            SELECT TRY_CONVERT(bigint,s.generalNo_FK)
        ) THEN 1 ELSE 0 END AS GeneralNoMismatch,

        CASE WHEN EXISTS
        (
            SELECT t.WaitingClassID
            EXCEPT
            SELECT CASE
                WHEN s.buildingActionTypeID_FK = 7 THEN 17
                WHEN s.buildingActionTypeID_FK = 25 THEN 18
                WHEN s.buildingActionExtraType1 = 99 THEN 5
                ELSE s.buildingActionExtraType1
            END
        ) THEN 1 ELSE 0 END AS ClassMismatch,

        CASE WHEN EXISTS
        (
            SELECT CONVERT(varbinary(max),
                CONVERT(nvarchar(max),t.ActionDecisionNo))
            EXCEPT
            SELECT CONVERT(varbinary(max),
                CONVERT(nvarchar(max),s.buildingActionDecisionNo))
        ) THEN 1 ELSE 0 END AS RequestNoMismatch,

        CASE WHEN EXISTS
        (
            SELECT TRY_CONVERT(date,t.ActionDecisionDate)
            EXCEPT
            SELECT CONVERT(date,s.buildingActionDecisionDate)
        ) THEN 1 ELSE 0 END AS RequestDateMismatch,

        CASE WHEN EXISTS
        (
            SELECT t.ActionDate
            EXCEPT
            SELECT s.buildingActionDate
        ) THEN 1 ELSE 0 END AS ActionDateMismatch,

        CASE WHEN EXISTS
        (
            SELECT t.MainActionEntryDate
            EXCEPT
            SELECT s.entryDate
        ) THEN 1 ELSE 0 END AS EntryDateMismatch

    INTO #Comparison
    FROM #Current t
    LEFT JOIN KFMC.Housing.BuildingAction s
        ON s.buildingActionID = t.ActionID
       AND s.buildingActionTypeID_FK IN (1,7,25)
       AND s.buildingActionParentID IS NULL;

    /* تسجيل نتائج المطابقة */

    INSERT INTO #Checks
    (
        CheckName, ExpectedValue, ActualValue, Result
    )
    SELECT
        v.CheckName,
        0,
        v.ActualValue,
        CASE WHEN v.ActualValue = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM
    (
        SELECT
            ISNULL(SUM(CONVERT(bigint,MissingSource)),0) A,
            ISNULL(SUM(CONVERT(bigint,GeneralNoMismatch)),0) B,
            ISNULL(SUM(CONVERT(bigint,ClassMismatch)),0) C,
            ISNULL(SUM(CONVERT(bigint,RequestNoMismatch)),0) D,
            ISNULL(SUM(CONVERT(bigint,RequestDateMismatch)),0) E,
            ISNULL(SUM(CONVERT(bigint,ActionDateMismatch)),0) F,
            ISNULL(SUM(CONVERT(bigint,EntryDateMismatch)),0) G
        FROM #Comparison
    ) x
    CROSS APPLY
    (
        VALUES
        (N'سجلات دون أصل في النظام القديم',x.A),
        (N'اختلاف الرقم العام للمستفيد',x.B),
        (N'اختلاف فئة الانتظار',x.C),
        (N'اختلاف رقم طلب الانتظار',x.D),
        (N'اختلاف تاريخ طلب الانتظار',x.E),
        (N'اختلاف تاريخ الإجراء',x.F),
        (N'اختلاف تاريخ إدخال السجل',x.G)
    ) v(CheckName,ActualValue);

    /* التكرار داخل الفئة نفسها فقط */

    SELECT
        GeneralNo,
        WaitingClassID,
        COUNT_BIG(*) AS DuplicateCount
    INTO #Duplicates
    FROM #Current
    GROUP BY GeneralNo,WaitingClassID
    HAVING COUNT_BIG(*) > 1;

    INSERT INTO #Checks
    SELECT
        N'تكرار سجلات الانتظار والتخصيص داخل الفئة نفسها',
        0,
        COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #Duplicates;

    /* منع تخصيص القوائم الجانبية */

    INSERT INTO #Checks
    SELECT
        N'سجلات جانبية دخلت مرحلة التخصيص',
        0,
        COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM #Current
    WHERE WaitingClassID NOT IN (1,2,3,4)
      AND LastActionTypeID IN (27,38,39,40,41);

    /* منع استخدام منزل وهمي */

    INSERT INTO #Checks
    SELECT
        N'إجراءات تخصيص تستخدم منزلاً وهمياً',
        0,
        COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'فشل' END
    FROM Housing.BuildingAction
    WHERE IdaraId_FK = @IdaraId
      AND buildingActionExtraText5 = N'MIGRATION_GENERATED'
      AND UPPER(LTRIM(RTRIM(buildingDetailsNo))) = N'NO_HOUSE';

    /* كشف السجلات الملغاة صراحة التي ما زالت ظاهرة */

    INSERT INTO #Checks
    SELECT
        N'سجلات انتظار مرتبطة بإلغاء صريح',
        0,
        COUNT_BIG(*),
        CASE WHEN COUNT_BIG(*) = 0
             THEN N'ناجح' ELSE N'يحتاج مراجعة' END
    FROM #Current c
    WHERE EXISTS
    (
        SELECT 1
        FROM KFMC.Housing.BuildingAction a
        WHERE a.buildingActionParentID = c.ActionID
          AND a.buildingActionActive = 1
          AND a.buildingActionTypeID_FK IN
              (19,20,21,22,23,28)
    );

        /* Independent source-to-target population check. */
    SELECT r.buildingActionID AS RootID,
           TRY_CONVERT(bigint,r.generalNo_FK) AS GeneralNo,
           CASE WHEN r.buildingActionTypeID_FK=7 THEN 17
                WHEN r.buildingActionTypeID_FK=25 THEN 18
                WHEN r.buildingActionExtraType1=99 THEN 5
                ELSE r.buildingActionExtraType1 END AS ClassID,
           COALESCE(r.buildingActionDecisionDate,r.entryDate) AS RequestDate,
           r.entryDate AS RootEntryDate
    INTO #FCSourceRoots
    FROM KFMC.Housing.BuildingAction r
    WHERE r.buildingActionParentID IS NULL
      AND r.buildingActionTypeID_FK IN (1,7,25)
      AND r.buildingActionActive=1
      AND TRY_CONVERT(bigint,r.generalNo_FK) NOT IN (0,1,18)
      AND EXISTS (SELECT 1 FROM KFMC.Housing.ResidentInfo ri
                  WHERE ri.generalNo=r.generalNo_FK AND ri.residentInfoActive=1);
    CREATE UNIQUE CLUSTERED INDEX IX_FCSourceRoots ON #FCSourceRoots(RootID);

    ;WITH Tree AS
    (
        SELECT r.RootID,r.RootID AS ActionID,CONVERT(int,0) AS Depth
        FROM #FCSourceRoots r
        UNION ALL
        SELECT p.RootID,c.buildingActionID,p.Depth+1
        FROM Tree p JOIN KFMC.Housing.BuildingAction c
          ON c.buildingActionParentID=p.ActionID AND c.buildingActionActive=1
    )
    SELECT t.RootID,t.ActionID,t.Depth,a.buildingActionTypeID_FK AS ActionTypeID,
           ROW_NUMBER() OVER(PARTITION BY t.RootID ORDER BY t.Depth DESC,t.ActionID DESC) AS rn
    INTO #FCTree
    
FROM Tree t
JOIN KFMC.Housing.BuildingAction a
    ON a.buildingActionID=t.ActionID

 OPTION(MAXRECURSION 100);
    CREATE INDEX IX_FCTree ON #FCTree(RootID,ActionTypeID);

    SELECT r.*,t.ActionID AS TerminalID,t.ActionTypeID AS TerminalType,
           CASE WHEN t.ActionTypeID=2 THEN N'ساكن'
                WHEN t.ActionTypeID IN (1,7,18,25,27) THEN N'مرشح'
                WHEN t.ActionTypeID=26 AND NOT EXISTS
                    (SELECT 1 FROM KFMC.Housing.BuildingAction c WHERE c.buildingActionParentID=t.ActionID)
                  AND NOT EXISTS
                    (SELECT 1 FROM KFMC.Housing.BuildingAssign b WHERE b.BuildingActionID_FK=t.ActionID)
                    THEN N'مرشح'
                ELSE N'أخرى' END AS SourceState,
           CASE WHEN EXISTS
           (SELECT 1 FROM KFMC.Housing.BuildingAction a
            JOIN KFMC.Housing.BuildingAssign b ON b.BuildingActionID_FK=a.buildingActionID
            WHERE a.buildingActionParentID=r.RootID AND a.buildingActionTypeID_FK=27)
            THEN 1 ELSE 0 END AS HasAssign
    INTO #FCSourceState
    FROM #FCSourceRoots r JOIN #FCTree t ON t.RootID=r.RootID AND t.rn=1;
    
    /* FC_WAITING_TRANSFER20_AFTER26_V3: independently derive source exclusions. */
    SELECT t.RootID,t.ActionID
    INTO #FCExcludedLeaf26
    FROM #FCTree t
    JOIN KFMC.Housing.BuildingAction a ON a.buildingActionID=t.ActionID
    JOIN KFMC.Housing.BuildingAction p ON p.buildingActionID=a.buildingActionParentID
    WHERE t.ActionTypeID=26 AND a.buildingActionActive=1
      AND p.buildingActionTypeID_FK=27
      AND NOT EXISTS (SELECT 1 FROM KFMC.Housing.BuildingAction ch WHERE ch.buildingActionParentID=a.buildingActionID)
      AND NOT EXISTS (SELECT 1 FROM KFMC.Housing.BuildingAssign ba WHERE ba.BuildingActionID_FK=a.buildingActionID);

    SELECT s.RootID,s.GeneralNo,s.ClassID,k.ActionID AS TransferID
    INTO #FCTransfer20
    FROM #FCSourceState s
    JOIN #FCExcludedLeaf26 z ON z.RootID=s.RootID AND z.ActionID=s.TerminalID
    CROSS APPLY
    (
        SELECT TOP(1) t.ActionID,t.ActionTypeID
        FROM #FCTree t
        WHERE t.RootID=s.RootID
          AND NOT EXISTS (SELECT 1 FROM #FCExcludedLeaf26 x WHERE x.RootID=t.RootID AND x.ActionID=t.ActionID)
        ORDER BY t.Depth DESC,t.ActionID DESC
    ) k
    JOIN KFMC.Housing.BuildingAction src ON src.buildingActionID=k.ActionID
    WHERE s.TerminalType=26 AND k.ActionTypeID=20
      AND src.buildingActionParentID=s.RootID
      AND src.buildingActionActive=1
      AND TRY_CONVERT(bigint,src.generalNo_FK)=s.GeneralNo
      AND NOT EXISTS (SELECT 1 FROM #FCTree h WHERE h.RootID=s.RootID AND h.ActionTypeID=2);

    CREATE UNIQUE CLUSTERED INDEX IX_FCTransfer20 ON #FCTransfer20(RootID);

    /* Independent source derivation above; target evidence is only a validation. */
    SELECT x.RootID
    INTO #FCVerifiedTransfer20
    FROM #FCTransfer20 x
    JOIN KFMC.Housing.BuildingAction sr ON sr.buildingActionID=x.RootID
    JOIN KFMC.Housing.BuildingAction st ON st.buildingActionID=x.TransferID
    JOIN Housing.BuildingAction tr ON tr.buildingActionID=x.RootID
    JOIN Housing.BuildingAction tt ON tt.buildingActionID=x.TransferID
    WHERE tr.buildingActionParentID IS NULL
      AND tr.buildingActionTypeID_FK=1 AND tr.buildingActionActive=0
      AND tr.IdaraId_FK=@IdaraId AND tr.generalNo_FK=x.GeneralNo
      AND tr.buildingActionExtraType1=x.ClassID
      AND tr.buildingActionUDID=sr.buildingActionUDID
      AND tt.buildingActionTypeID_FK=20 AND tt.buildingActionActive=1
      AND tt.buildingActionParentID=x.RootID AND tt.IdaraId_FK=@IdaraId
      AND tt.generalNo_FK=x.GeneralNo AND tt.residentInfoID_FK=tr.residentInfoID_FK
      AND tt.buildingActionUDID=st.buildingActionUDID
      AND NOT EXISTS (SELECT st.entryDate,st.buildingActionDate EXCEPT SELECT tt.entryDate,tt.buildingActionDate)
      AND NOT EXISTS
      (
          SELECT 1 FROM #FCExcludedLeaf26 z
          JOIN Housing.BuildingAction a ON a.buildingActionID=z.ActionID
          WHERE z.RootID=x.RootID
      )
      AND NOT EXISTS (SELECT 1 FROM #Target t WHERE t.ActionID=x.RootID);

    /* end FC_WAITING_TRANSFER20_AFTER26_V3 */
CREATE INDEX IX_FCSourceState ON #FCSourceState(GeneralNo,ClassID);

    SELECT GeneralNo,ClassID,
        SUM(CASE WHEN SourceState=N'مرشح' THEN 1 ELSE 0 END) AS PendingCount,
        SUM(CASE WHEN SourceState=N'ساكن' THEN 1 ELSE 0 END) AS OccupiedCount,
        SUM(CASE WHEN SourceState=N'مرشح' AND HasAssign=1 THEN 1 ELSE 0 END) AS AssignedCount,
        SUM(CASE WHEN SourceState=N'مرشح' AND TerminalType IN (1,7,25) THEN 1 ELSE 0 END) AS PureCount,
        SUM(CASE WHEN SourceState=N'مرشح' AND TerminalType=27 THEN 1 ELSE 0 END) AS Count27,
        SUM(CASE WHEN SourceState=N'مرشح' AND TerminalType=26 THEN 1 ELSE 0 END) AS Count26
    INTO #FCGroups
    FROM #FCSourceState WHERE ClassID IS NOT NULL GROUP BY GeneralNo,ClassID;

    ;WITH Ranked AS
    (
        SELECT s.*,ROW_NUMBER() OVER(PARTITION BY GeneralNo,ClassID ORDER BY
          CASE WHEN TerminalType=27 AND HasAssign=1 THEN 0 WHEN TerminalType=27 THEN 1
               WHEN TerminalType=26 THEN 2 WHEN TerminalType IN (1,7,25) THEN 3 ELSE 4 END,
          RequestDate,RootEntryDate,RootID) AS PriorityRank
        FROM #FCSourceState s WHERE SourceState=N'مرشح'
    )
    SELECT s.RootID,s.GeneralNo,s.ClassID,s.TerminalType,
           CASE WHEN g.OccupiedCount>0 OR
                  (s.PriorityRank>1 AND g.PendingCount>1 AND
                   (g.AssignedCount=1 OR (g.AssignedCount=0 AND g.PureCount=g.PendingCount)
                    OR (g.Count27=1 AND g.Count26=g.PendingCount-1)))
                THEN 1 ELSE 0 END AS ApprovedDuplicate,
           CASE WHEN g.PendingCount>1 AND g.OccupiedCount=0 AND NOT
                  (g.AssignedCount=1 OR (g.AssignedCount=0 AND g.PureCount=g.PendingCount)
                   OR (g.Count27=1 AND g.Count26=g.PendingCount-1)) THEN 1 ELSE 0 END AS AmbiguousDuplicate
    INTO #FCExpected
    FROM Ranked s LEFT JOIN #FCGroups g ON g.GeneralNo=s.GeneralNo AND g.ClassID=s.ClassID;
    CREATE UNIQUE CLUSTERED INDEX IX_FCExpected ON #FCExpected(RootID);

    /* A cancellation at 42 is not a missing waiting record if two distinct
       retained offers have actual source refusals. Use remapped target parent
       links, but require both offers and responses to exist in KFMC. */
    SELECT e.RootID,COUNT_BIG(DISTINCT b.BuildingAssignID) AS RejectedOffers
    INTO #FCRejected
    FROM #FCExpected e
    JOIN #Target t ON t.ActionID=e.RootID AND t.LastActionTypeID=42
    JOIN KFMC.Housing.BuildingAction a ON a.buildingActionParentID=e.RootID
         AND a.buildingActionTypeID_FK=27 AND a.generalNo_FK=e.GeneralNo
    JOIN Housing.BuildingAssign b ON b.BuildingActionID_FK=a.buildingActionID
         AND b.GeneralNo=e.GeneralNo AND b.BuildingAssignTypeID_FK=1
    JOIN KFMC.Housing.BuildingAssign sb ON sb.BuildingAssignID=b.BuildingAssignID
         AND sb.GeneralNo=b.GeneralNo AND sb.BuildingActionID_FK=a.buildingActionID
         AND sb.BuildingAssignTypeID_FK=1
    CROSS APPLY (SELECT TOP(1) c.BuildingAssignID,c.BuildingAssignStatusID_FK
          FROM Housing.BuildingAssign c WHERE c.ParentBuildingAssignID=b.BuildingAssignID
          AND c.BuildingAssignTypeID_FK=2 AND c.GeneralNo=b.GeneralNo
          AND c.BuildingActionID_FK=b.BuildingActionID_FK
          ORDER BY c.entryDate DESC,c.BuildingAssignID DESC) rr
    JOIN KFMC.Housing.BuildingAssign sr ON sr.BuildingAssignID=rr.BuildingAssignID
         AND sr.BuildingAssignTypeID_FK=2 AND sr.GeneralNo=b.GeneralNo
         AND sr.BuildingAssignStatusID_FK IN (5,6)
    WHERE rr.BuildingAssignStatusID_FK IN (5,6)
    GROUP BY e.RootID;

    SELECT e.*,t.LastActionTypeID,
           CASE WHEN EXISTS (SELECT 1 FROM #FCTransfer20 z WHERE z.RootID=e.RootID)
                 THEN CASE WHEN EXISTS (SELECT 1 FROM #FCVerifiedTransfer20 v WHERE v.RootID=e.RootID)
                                AND c.ActionID IS NULL
                           THEN N'نقل مثبت بعد استبعاد الإجراء 26'
                           ELSE N'نقل غير مطابق بعد استبعاد الإجراء 26' END
                 WHEN e.ApprovedDuplicate=1 AND c.ActionID IS NULL THEN N'استبعاد وفق قاعدة التكرار'
                WHEN e.ApprovedDuplicate=1 THEN N'تكرار مستبعد ما زال ظاهرا'
                WHEN e.AmbiguousDuplicate=1 OR e.ClassID IS NULL THEN N'أهلية تحتاج مراجعة'
                WHEN c.ActionID IS NOT NULL THEN N'موجود'
                WHEN t.LastActionTypeID=42 AND ISNULL(x.RejectedOffers,0)>=2 THEN N'إلغاء أحقية مثبت بمحاولتين'
                

    /* FC_WAITING_TERMINAL26_V2 */

    WHEN e.TerminalType=26
         AND c.ActionID IS NULL
         AND t.LastActionTypeID IN (19,20,21,22,23,28)

         AND EXISTS
         (
             SELECT 1
             FROM #FCSourceState ss

             JOIN KFMC.Housing.BuildingAction a26
                 ON a26.buildingActionID=ss.TerminalID

             JOIN KFMC.Housing.BuildingAction p27
                 ON p27.buildingActionID=
                    a26.buildingActionParentID

             WHERE ss.RootID=e.RootID

               AND a26.buildingActionTypeID_FK=26
               AND a26.buildingActionActive=1

               AND p27.buildingActionTypeID_FK=27

               AND NOT EXISTS
               (
                   SELECT 1
                   FROM KFMC.Housing.BuildingAction child
                   WHERE child.buildingActionParentID=
                         a26.buildingActionID
               )

               AND NOT EXISTS
               (
                   SELECT 1
                   FROM KFMC.Housing.BuildingAssign ba
                   WHERE ba.BuildingActionID_FK=
                         a26.buildingActionID
               )
         )

         AND EXISTS
         (
             SELECT 1
             FROM KFMC.Housing.BuildingAction src

             JOIN Housing.BuildingAction dst
                 ON dst.buildingActionID=
                    src.buildingActionID

             WHERE src.buildingActionParentID=e.RootID
               AND dst.buildingActionParentID=e.RootID

               AND src.buildingActionID=t.LastActionID

               AND src.buildingActionTypeID_FK=
                   t.LastActionTypeID

               AND dst.buildingActionTypeID_FK=
                   src.buildingActionTypeID_FK

               AND src.buildingActionActive=1
               AND dst.buildingActionActive=1

               AND TRY_CONVERT(bigint,src.generalNo_FK)=
                   e.GeneralNo

               AND dst.generalNo_FK=e.GeneralNo
               AND dst.IdaraId_FK=@IdaraId

               AND dst.entryDate=src.entryDate
         )

    THEN N'إلغاء صريح مثبت بعد استبعاد الإجراء 26'

    WHEN t.ActionID IS NOT NULL
    THEN N'حالة هدف مختلفة تحتاج مراجعة'

                ELSE N'سجل مؤهل مفقود' END AS Finding
    INTO #FCFindings
    FROM #FCExpected e
    LEFT JOIN #Target t ON t.ActionID=e.RootID
    LEFT JOIN #Current c ON c.ActionID=e.RootID
    LEFT JOIN #FCRejected x ON x.RootID=e.RootID;

    INSERT #Checks(CheckName,ExpectedValue,ActualValue,Result)
    SELECT N'سجلات الانتظار المؤهلة المفقودة من المصدر إلى الهدف',0,COUNT_BIG(*),
           CASE WHEN COUNT_BIG(*)=0 THEN N'ناجح' ELSE N'فشل' END
    FROM #FCFindings WHERE Finding IN (N'سجل مؤهل مفقود',N'تكرار مستبعد ما زال ظاهرا',N'نقل غير مطابق بعد استبعاد الإجراء 26');
    INSERT #Checks(CheckName,ExpectedValue,ActualValue,Result)
    SELECT N'حالات المصدر غير المحسومة أو اختلاف المرحلة',0,COUNT_BIG(*),
           CASE WHEN COUNT_BIG(*)=0 THEN N'ناجح' ELSE N'يحتاج مراجعة' END
    FROM #FCFindings WHERE Finding IN (N'أهلية تحتاج مراجعة',N'حالة هدف مختلفة تحتاج مراجعة');
    INSERT #Checks(CheckName,ExpectedValue,ActualValue,Result)
    SELECT N'سجلات الهدف خارج قائمة المرشحين المستقلة من المصدر',0,COUNT_BIG(*),
           CASE WHEN COUNT_BIG(*)=0 THEN N'ناجح' ELSE N'يحتاج مراجعة' END
    FROM #Current c WHERE NOT EXISTS (SELECT 1 FROM #FCExpected e WHERE e.RootID=c.ActionID);

    IF @ShowDetails=1
    BEGIN
        SELECT Finding AS [تصنيف المطابقة],COUNT_BIG(*) AS [عدد السجلات]
        FROM #FCFindings GROUP BY Finding ORDER BY Finding;
        SELECT RootID AS [رقم سجل الانتظار],GeneralNo AS [الرقم العام],ClassID AS [الفئة],
               TerminalType AS [آخر إجراء في المصدر],LastActionTypeID AS [آخر إجراء في الهدف],Finding AS [النتيجة]
        FROM #FCFindings WHERE Finding IN (N'سجل مؤهل مفقود',N'تكرار مستبعد ما زال ظاهرا',N'نقل غير مطابق بعد استبعاد الإجراء 26',N'أهلية تحتاج مراجعة',N'حالة هدف مختلفة تحتاج مراجعة');
        SELECT c.ActionID AS [رقم سجل الانتظار],c.GeneralNo AS [الرقم العام],c.WaitingClassID AS [الفئة],
               s.TerminalType AS [آخر إجراء في المصدر],c.LastActionTypeID AS [آخر إجراء في الهدف]
        FROM #Current c LEFT JOIN #FCSourceState s ON s.RootID=c.ActionID
        WHERE NOT EXISTS (SELECT 1 FROM #FCExpected e WHERE e.RootID=c.ActionID);
    END;

/* النتيجة الإجمالية */

    /* FC_ALL_SUMMARY_V1 */
IF OBJECT_ID(N'tempdb..#FCAllSummary1') IS NOT NULL
BEGIN
    INSERT INTO #FCAllSummary1 SELECT
        N'التدقيق النهائي لقوائم الانتظار' AS [اسم التدقيق],
        @IdaraId AS [الإدارة],

        (SELECT COUNT_BIG(*) FROM #Current
         WHERE LastActionID IS NULL) AS [عدد سجلات الانتظار],

        (SELECT COUNT_BIG(DISTINCT GeneralNo)
         FROM #Current
         WHERE LastActionID IS NULL) AS [عدد المنتظرين],

        (SELECT COUNT_BIG(*) FROM #Current
         WHERE LastActionID IS NOT NULL) AS [عدد سجلات التخصيص],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'ناجح') AS [الفحوص الناجحة],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'فشل') AS [الفحوص الفاشلة],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'يحتاج مراجعة') AS [فحوص تحتاج مراجعة],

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

            ELSE N'ناجح'
        END AS [النتيجة النهائية],

        SYSDATETIME() AS [تاريخ التدقيق];
    SELECT * FROM #FCAllSummary1;
END
ELSE
BEGIN
SELECT
        N'التدقيق النهائي لقوائم الانتظار' AS [اسم التدقيق],
        @IdaraId AS [الإدارة],

        (SELECT COUNT_BIG(*) FROM #Current
         WHERE LastActionID IS NULL) AS [عدد سجلات الانتظار],

        (SELECT COUNT_BIG(DISTINCT GeneralNo)
         FROM #Current
         WHERE LastActionID IS NULL) AS [عدد المنتظرين],

        (SELECT COUNT_BIG(*) FROM #Current
         WHERE LastActionID IS NOT NULL) AS [عدد سجلات التخصيص],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'ناجح') AS [الفحوص الناجحة],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'فشل') AS [الفحوص الفاشلة],

        (SELECT COUNT_BIG(*) FROM #Checks
         WHERE Result = N'يحتاج مراجعة') AS [فحوص تحتاج مراجعة],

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

            ELSE N'ناجح'
        END AS [النتيجة النهائية],

        SYSDATETIME() AS [تاريخ التدقيق];
END;


    /* نتائج الفحوص */

    SELECT
        CheckID AS [رقم الفحص],
        CheckName AS [الفحص],
        ExpectedValue AS [المتوقع],
        ActualValue AS [الفعلي],
        Result AS [النتيجة]
    FROM #Checks
    ORDER BY CheckID;

    /* إحصائية الفئات */

    SELECT
        c.WaitingClassID AS [رقم الفئة],
        wc.waitingClassName_A AS [اسم الفئة],

        SUM(CONVERT(bigint,CASE WHEN c.LastActionID IS NULL
            THEN 1 ELSE 0 END)) AS [سجلات الانتظار],

        SUM(CONVERT(bigint,CASE WHEN c.LastActionID IS NOT NULL
            THEN 1 ELSE 0 END)) AS [سجلات التخصيص],

        COUNT_BIG(*) AS [إجمالي السجلات],

        COUNT_BIG(DISTINCT c.GeneralNo) AS [عدد المستفيدين]

    FROM #Current c
    LEFT JOIN Housing.WaitingClass wc
        ON wc.waitingClassID = c.WaitingClassID
    GROUP BY
        c.WaitingClassID,
        wc.waitingClassName_A
    ORDER BY c.WaitingClassID;

    IF @ShowDetails = 1
    BEGIN

        SELECT
            ActionID AS [رقم سجل الانتظار],
            GeneralNo AS [الرقم العام],
            WaitingClassID AS [الفئة],
            MissingSource AS [السجل غير موجود في المصدر],
            GeneralNoMismatch AS [اختلاف الرقم العام],
            ClassMismatch AS [اختلاف الفئة],
            RequestNoMismatch AS [اختلاف رقم الطلب],
            RequestDateMismatch AS [اختلاف تاريخ الطلب],
            ActionDateMismatch AS [اختلاف تاريخ الإجراء],
            EntryDateMismatch AS [اختلاف تاريخ الإدخال]
        FROM #Comparison
        WHERE MissingSource = 1
           OR GeneralNoMismatch = 1
           OR ClassMismatch = 1
           OR RequestNoMismatch = 1
           OR RequestDateMismatch = 1
           OR ActionDateMismatch = 1
           OR EntryDateMismatch = 1;

        SELECT
            GeneralNo AS [الرقم العام],
            WaitingClassID AS [الفئة],
            DuplicateCount AS [عدد السجلات المكررة]
        FROM #Duplicates;

    END;

END;