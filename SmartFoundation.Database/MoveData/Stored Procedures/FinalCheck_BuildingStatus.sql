CREATE PROCEDURE MoveData.FinalCheck_BuildingStatus
    @IdaraId bigint=1,
    @ShowDetails bit=0
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF @IdaraId IS NULL OR NOT EXISTS(SELECT 1 FROM dbo.Idara WHERE idaraID=@IdaraId)
    THROW 58390,N'الإدارة غير موجودة.',1;
 DECLARE @Now datetime=GETDATE();
 DECLARE @Checks TABLE(ID int IDENTITY(1,1),CheckName nvarchar(200),FailedRows bigint);
 SELECT b.buildingDetailsID AS BuildingID,b.buildingDetailsNo AS BuildingNo,
        b.buildingDetailsActive AS IsActive,
        CONVERT(bit,CASE WHEN b.buildingDetailsActive=1 AND bt.buildingTypeActive=1
          AND bu.buildingUtilityTypeActive=1 AND ml.militaryLocationActive=1
          AND bc.buildingClassActive=1 AND mac.militaryAreaCityActive=1 AND ma.militaryAreaIsActive=1
          AND b.buildingDetailsStartDate IS NOT NULL AND bu.buildingUtilityTypeStartDate IS NOT NULL
          AND (b.buildingDetailsEndDate IS NULL OR b.buildingDetailsEndDate>@Now)
          AND (bu.buildingUtilityTypeEndDate IS NULL OR bu.buildingUtilityTypeEndDate>@Now)
          THEN 1 ELSE 0 END) AS Eligible
 INTO #B
 FROM Housing.BuildingDetails b
 LEFT JOIN Housing.BuildingType bt ON bt.buildingTypeID=b.buildingTypeID_FK
 LEFT JOIN Housing.BuildingUtilityType bu ON bu.buildingUtilityTypeID=b.buildingUtilityTypeID_FK
 LEFT JOIN Housing.MilitaryLocation ml ON ml.militaryLocationID=b.militaryLocationID_FK
 LEFT JOIN Housing.MilitaryAreaCity mac ON mac.militaryAreaCityID=ml.militaryAreaCityID_FK
 LEFT JOIN Housing.MilitaryArea ma ON ma.militaryAreaID=mac.militaryAreaID_FK
 LEFT JOIN Housing.BuildingClass bc ON bc.buildingClassID=b.buildingClassID_FK
 WHERE b.IdaraId_FK=@IdaraId;
 CREATE UNIQUE CLUSTERED INDEX IX_B ON #B(BuildingID);
 SELECT buildingDetailsID AS BuildingID,LastActionID,LastActionTypeID
 INTO #V FROM Housing.V_GetGeneralListForBuilding WHERE BuildingIdaraID=@IdaraId;
 CREATE INDEX IX_V ON #V(BuildingID);
 SELECT ActionID,LastActionID,LastActionTypeID,buildingDetailsID,residentInfoID,AssignPeriodID
 INTO #W FROM Housing.V_WaitingList WHERE IdaraId=@IdaraId;
 CREATE INDEX IX_W ON #W(buildingDetailsID,LastActionTypeID);
 SELECT a.buildingActionID AS ActionID,a.buildingDetailsID_FK AS BuildingID,
        a.residentInfoID_FK AS ResidentID,a.buildingActionParentID AS ParentID,
        a.buildingActionTypeID_FK AS ActionType,a.entryDate AS EntryDate,
        a.ExitDate,a.OccupentDate,a.buildingActionDate,a.buildingActionExtraText4 AS Marker
 INTO #A FROM Housing.BuildingAction a
 JOIN #B b ON b.BuildingID=a.buildingDetailsID_FK
 WHERE a.IdaraId_FK=@IdaraId AND a.buildingActionActive=1;
 CREATE UNIQUE CLUSTERED INDEX IX_A ON #A(ActionID);
 CREATE INDEX IX_A_B ON #A(BuildingID,ActionType,EntryDate,ActionID);
 CREATE INDEX IX_A_P ON #A(ParentID);
 /* Independent operational reconstruction, based on the previous comprehensive audit.
    An offer is closed by a valid outcome, including administrative exclusion. */
 ;WITH OpenOfferGroups AS
 (
 SELECT a.BuildingID,a.ResidentID,a.ParentID,a.ActionType,
        MAX(a.ActionID) AS OfferID,MAX(a.EntryDate) AS OfferDate
 FROM #A a WHERE a.ActionType IN(38,40) AND a.ResidentID IS NOT NULL AND a.ParentID IS NOT NULL
 AND NOT EXISTS
 (SELECT 1 FROM #A s JOIN Housing.BuildingAction o ON o.buildingActionParentID=s.ActionID
  WHERE s.BuildingID=a.BuildingID AND s.ResidentID=a.ResidentID AND s.ParentID=a.ParentID AND s.ActionType=a.ActionType
    AND o.buildingActionActive=1 AND o.IdaraId_FK=@IdaraId AND o.residentInfoID_FK=s.ResidentID
    AND o.buildingDetailsID_FK=s.BuildingID
    AND (o.buildingActionTypeID_FK IN(39,41,42,44,45)
      OR (o.buildingActionTypeID_FK=43 AND EXISTS(SELECT 1 FROM Housing.BuildingAction n
           WHERE n.buildingActionParentID=o.buildingActionID AND n.buildingActionActive=1
           AND n.IdaraId_FK=@IdaraId AND n.residentInfoID_FK=s.ResidentID
           AND n.buildingDetailsID_FK<>s.BuildingID AND n.buildingActionTypeID_FK IN(38,40)))))
 GROUP BY a.BuildingID,a.ResidentID,a.ParentID,a.ActionType
 ), Offers AS
 (SELECT *,COUNT_BIG(*) OVER(PARTITION BY BuildingID) AS Cnt,
 ROW_NUMBER() OVER(PARTITION BY BuildingID ORDER BY OfferDate DESC,OfferID DESC) AS rn FROM OpenOfferGroups),
 Pending AS
 (SELECT a.*,COUNT_BIG(*) OVER(PARTITION BY BuildingID) AS Cnt,
 ROW_NUMBER() OVER(PARTITION BY BuildingID ORDER BY EntryDate DESC,ActionID DESC) AS rn
 FROM #A a WHERE a.ActionType IN(45,46,47) AND a.ResidentID IS NOT NULL
 AND NOT EXISTS(SELECT 1 FROM Housing.BuildingAction c WHERE c.buildingActionParentID=a.ActionID
 AND c.buildingActionActive=1 AND c.IdaraId_FK=@IdaraId AND c.residentInfoID_FK=a.ResidentID)),
 Evidence AS
 (
 SELECT b.BuildingID,oo.OfferID,oo.OfferDate,oo.ResidentID AS OfferResident,oo.Cnt AS OfferCount,
 ph.ActionID AS StageID,ph.ResidentID AS StageResident,ph.Cnt AS StageCount,
 op.ActionID AS OpID,op.ActionType AS OpType,op.EntryDate AS OpDate,
 h.ResidentID AS HResident,h.EntryDate AS HDate,
 re.ActionID AS ResidentAction,re.ActionType AS ResidentType,re.EntryDate AS ResidentDate,
 rel.EntryDate AS ReleaseDate,g.ActionID AS GraceID,g.ResidentID AS GraceResident,g.EntryDate AS GraceDate
 FROM #B b
 LEFT JOIN Offers oo ON oo.BuildingID=b.BuildingID AND oo.rn=1
 LEFT JOIN Pending ph ON ph.BuildingID=b.BuildingID AND ph.rn=1
 OUTER APPLY(SELECT TOP(1) * FROM #A a WHERE a.BuildingID=b.BuildingID AND a.ResidentID IS NULL
 AND a.ActionType IN(4,5,9,10,11,12,13,14,15,16,17,29,30,31,62) ORDER BY EntryDate DESC,ActionID DESC) op
 OUTER APPLY(SELECT TOP(1) * FROM #A a WHERE a.BuildingID=b.BuildingID AND a.ResidentID IS NOT NULL
 AND a.ActionType=2 ORDER BY EntryDate DESC,ActionID DESC) h
 OUTER APPLY(SELECT TOP(1) * FROM #A a WHERE a.BuildingID=b.BuildingID AND a.ResidentID=h.ResidentID
 AND a.ActionType IN(2,3,24,48,49,50,51,52,54,55,56,57,58,59,60,61)
 AND (a.EntryDate>h.EntryDate OR (a.EntryDate=h.EntryDate AND a.ActionID>=h.ActionID)) ORDER BY EntryDate DESC,ActionID DESC) re
 OUTER APPLY(SELECT TOP(1) EntryDate FROM #A a WHERE a.BuildingID=b.BuildingID AND a.ResidentID=h.ResidentID
 AND a.ActionType IN(57,3) AND a.EntryDate>=h.EntryDate ORDER BY CASE WHEN ActionType=57 THEN 0 ELSE 1 END,EntryDate DESC,ActionID DESC) rel
 OUTER APPLY(SELECT TOP(1) * FROM #A a WHERE a.BuildingID=b.BuildingID AND a.ActionType=24 AND a.ResidentID IS NOT NULL
 AND EXISTS(SELECT 1 FROM #A z WHERE z.BuildingID=a.BuildingID AND z.ResidentID=a.ResidentID AND z.ActionType=2 AND z.EntryDate<=a.EntryDate)
 AND NOT EXISTS(SELECT 1 FROM #A z WHERE z.BuildingID=a.BuildingID AND z.ResidentID=a.ResidentID
 AND z.ActionType IN(2,3,24,48,49,50,51,52,54,55,56,57,58,59,60,61)
 AND (z.EntryDate>a.EntryDate OR (z.EntryDate=a.EntryDate AND z.ActionID>a.ActionID))) ORDER BY EntryDate DESC,ActionID DESC) g
 WHERE b.Eligible=1
 )
 SELECT e.*,
 CASE WHEN OfferCount>1 OR StageCount>1 OR (OfferID IS NOT NULL AND StageID IS NOT NULL AND OfferResident<>StageResident) THEN NULL
 WHEN ResidentType IN(2,24,48,49,50,51,52,54,55,56,59,60,61)
 AND ((OfferID IS NOT NULL AND OfferResident<>HResident) OR (StageID IS NOT NULL AND StageResident<>HResident) OR (OpID IS NOT NULL AND OpDate>HDate)) THEN NULL
 WHEN ResidentType IN(2,24,48,49,50,51,52,54,55,56,59,60,61) THEN ResidentAction
 WHEN ResidentType IN(3,57,58) AND GraceID IS NOT NULL AND GraceDate>ResidentDate AND (OpID IS NULL OR GraceDate>OpDate)
 AND ((OfferID IS NOT NULL AND OfferResident<>GraceResident) OR (StageID IS NOT NULL AND StageResident<>GraceResident)) THEN NULL
 WHEN ResidentType IN(3,57,58) AND GraceID IS NOT NULL AND GraceDate>ResidentDate AND (OpID IS NULL OR GraceDate>OpDate) THEN GraceID
 WHEN StageID IS NOT NULL THEN StageID
 WHEN OfferID IS NOT NULL AND OpID IS NOT NULL AND OpDate>OfferDate AND OpType<>5 THEN OpID
 WHEN OfferID IS NOT NULL THEN OfferID
 WHEN ResidentType IN(3,57,58) AND OpID IS NOT NULL AND OpDate>COALESCE(ReleaseDate,ResidentDate) THEN OpID
 WHEN ResidentType IN(3,57,58) THEN ResidentAction
 WHEN ResidentAction IS NULL THEN OpID ELSE NULL END AS ExpectedID
 INTO #Expected FROM Evidence e;
 SELECT b.BuildingID,b.BuildingNo,b.Eligible,e.ExpectedID,v.LastActionID AS ActualID,
        a.ActionType AS ExpectedType,v.LastActionTypeID AS ActualType,
        CASE WHEN v.BuildingID IS NULL THEN 0 ELSE 1 END AS Visible
 INTO #Comparison FROM #B b LEFT JOIN #Expected e ON e.BuildingID=b.BuildingID
 LEFT JOIN #V v ON v.BuildingID=b.BuildingID LEFT JOIN #A a ON a.ActionID=e.ExpectedID;
 INSERT @Checks SELECT N'مبانٍ مفقودة من المصدر أو الهدف',COUNT_BIG(*) FROM (
 SELECT k.buildingDetailsID FROM KFMC.Housing.BuildingDetails k WHERE NOT EXISTS(SELECT 1 FROM #B b WHERE b.BuildingID=k.buildingDetailsID)
 UNION ALL SELECT b.BuildingID FROM #B b WHERE NOT EXISTS(SELECT 1 FROM KFMC.Housing.BuildingDetails k WHERE k.buildingDetailsID=b.BuildingID)) x;
 INSERT @Checks SELECT N'اختلاف رقم المبنى أو نشاطه أو تواريخه عن المصدر',COUNT_BIG(*) FROM #B b
 JOIN Housing.BuildingDetails t ON t.buildingDetailsID=b.BuildingID
 JOIN KFMC.Housing.BuildingDetails k ON k.buildingDetailsID=b.BuildingID
 WHERE EXISTS(SELECT t.buildingDetailsNo COLLATE DATABASE_DEFAULT,t.buildingDetailsActive,t.buildingDetailsStartDate,t.buildingDetailsEndDate
 EXCEPT SELECT k.buildingDetailsNo COLLATE DATABASE_DEFAULT,k.buildingDetailsActive,k.buildingDetailsStartDate,k.buildingDetailsEndDate);
 INSERT @Checks SELECT N'تكرار المباني في الفيو',COUNT_BIG(*) FROM(SELECT BuildingID FROM #V GROUP BY BuildingID HAVING COUNT_BIG(*)>1)x;
 INSERT @Checks SELECT N'مبنى في الفيو خارج نطاق المباني',COUNT_BIG(*) FROM #V v WHERE NOT EXISTS(SELECT 1 FROM #B b WHERE b.BuildingID=v.BuildingID);
 INSERT @Checks SELECT N'اختلاف أهلية الظهور',COUNT_BIG(*) FROM #Comparison WHERE Eligible<>Visible;
 INSERT @Checks SELECT N'اختلاف الحالة التشغيلية المتوقعة',COUNT_BIG(*) FROM #Comparison WHERE Eligible=1 AND Visible=1
 AND EXISTS(SELECT ExpectedID,ExpectedType EXCEPT SELECT ActualID,ActualType);
 INSERT @Checks SELECT N'مبنى دون حالة رغم وجود إجراءات نشطة',COUNT_BIG(*) FROM #Comparison c WHERE c.Visible=1 AND c.ActualID IS NULL
 AND (EXISTS(SELECT 1 FROM #A a WHERE a.BuildingID=c.BuildingID) OR EXISTS(SELECT 1 FROM KFMC.Housing.BuildingAction k WHERE k.buildingActionActive=1 AND LTRIM(RTRIM(k.buildingDetailsNo)) COLLATE DATABASE_DEFAULT=LTRIM(RTRIM(c.BuildingNo)) COLLATE DATABASE_DEFAULT));
 INSERT @Checks SELECT N'تخصيصات جارية لا تطابق حالة المبنى',COUNT_BIG(*) FROM #W w WHERE w.LastActionTypeID IN(38,40,45,46,47)
 AND NOT EXISTS(SELECT 1 FROM #V v WHERE v.BuildingID=w.buildingDetailsID AND v.LastActionID=w.LastActionID AND v.LastActionTypeID=w.LastActionTypeID);
 INSERT @Checks SELECT N'تخصيصات مرحلة بلا ارتباط تشغيلي صحيح',COUNT_BIG(*) FROM #W w JOIN Housing.BuildingAction a ON a.buildingActionID=w.LastActionID
 WHERE w.LastActionTypeID IN(38,40) AND a.buildingActionExtraText5=N'MIGRATION_GENERATED'
 AND 1<>(SELECT COUNT_BIG(*) FROM Housing.AssignPeriodAllocation al JOIN Housing.AssignPeriodMember m ON m.AssignPeriodMemberID=al.AssignPeriodMemberID_FK
 JOIN Housing.AssignPeriod p ON p.AssignPeriodID=m.AssignPeriodID_FK
 WHERE al.AllocationActionID_FK=w.LastActionID AND al.OutcomeActionID_FK IS NULL AND al.AllocationTypeID=w.LastActionTypeID
 AND m.DataOrigin=N'OPERATIONAL' AND m.WaitingRootActionID_FK=w.ActionID AND m.ResidentInfoID_FK=w.residentInfoID
 AND p.AssignPeriodID=w.AssignPeriodID AND p.IdaraId_FK=@IdaraId AND p.AssignPeriodActive=1 AND p.AssignPeriodClose=0 AND p.AssignPeriodEnddate IS NOT NULL AND p.AssignPeriodFinalEND=1 AND p.AssignPeriodFinalEnddate IS NULL AND a.InAssignPeriod=1);
 INSERT @Checks SELECT N'تعدد التخصيصات الجارية على مبنى واحد',COUNT_BIG(*) FROM (SELECT buildingDetailsID FROM #W WHERE LastActionTypeID IN(38,40,45,46,47) GROUP BY buildingDetailsID HAVING COUNT_BIG(*)>1)x;
 INSERT @Checks SELECT N'تخصيصات جارية تتعارض مع الإشغال',COUNT_BIG(*) FROM #W w WHERE w.LastActionTypeID IN(38,40,45,46,47) AND EXISTS(SELECT 1 FROM #W o WHERE o.buildingDetailsID=w.buildingDetailsID AND o.LastActionTypeID IN(2,24,48,49,50,51,52,54,55,56,59,60,61));
 /* Recompute expected 62 candidates as if the generated 62 had not yet been inserted. */
 ;WITH R AS(SELECT *,ROW_NUMBER() OVER(PARTITION BY BuildingID ORDER BY EntryDate DESC,ActionID DESC) rn FROM #A WHERE ActionType IS NOT NULL AND ISNULL(Marker,N'')<>N'MoveData:FinalizeVacant62')
 SELECT r.BuildingID,r.ActionID AS ExitID INTO #Expected62 FROM R r JOIN #B b ON b.BuildingID=r.BuildingID
 WHERE r.rn=1 AND r.ActionType IN(57,58,3) AND r.ResidentID IS NOT NULL AND b.IsActive=1
 AND NOT EXISTS(SELECT 1 FROM #A op WHERE op.BuildingID=r.BuildingID AND op.ParentID IS NULL AND op.ResidentID IS NULL AND op.ActionType IN(4,5,62)
 AND ISNULL(op.Marker,N'')<>N'MoveData:FinalizeVacant62'
 AND EXISTS(SELECT 1 FROM Housing.fn_BuildingAction_ChainToRoot(r.ActionID) f WHERE f.buildingActionTypeID_FK=57 AND f.buildingActionActive=1 AND op.EntryDate>f.entryDate))
 AND NOT EXISTS(SELECT 1 FROM #A o WHERE o.BuildingID=r.BuildingID AND o.ActionType=2 AND o.ResidentID<>r.ResidentID
 AND (o.EntryDate>r.EntryDate OR COALESCE(TRY_CONVERT(datetime2(3),o.OccupentDate),TRY_CONVERT(datetime2(3),o.buildingActionDate))>
 (SELECT MAX(COALESCE(TRY_CONVERT(datetime2(3),x.ExitDate),TRY_CONVERT(datetime2(3),x.buildingActionDate))) FROM #A x WHERE x.BuildingID=r.BuildingID AND x.ResidentID=r.ResidentID AND x.ActionType IN(54,57,58,3) AND x.ActionID<=r.ActionID)));
 INSERT @Checks SELECT N'مبانٍ تحتاج الإجراء 62 ولم ينشأ لها',COUNT_BIG(*) FROM #Expected62 e WHERE NOT EXISTS(SELECT 1 FROM #A a WHERE a.BuildingID=e.BuildingID AND a.ActionType=62 AND a.Marker=N'MoveData:FinalizeVacant62');
 INSERT @Checks SELECT N'إجراءات 62 مولدة غير مؤهلة',COUNT_BIG(*) FROM #A a WHERE a.Marker=N'MoveData:FinalizeVacant62' AND NOT EXISTS(SELECT 1 FROM #Expected62 e WHERE e.BuildingID=a.BuildingID);
 INSERT @Checks SELECT N'إجراءات 62 مولدة غير سليمة',COUNT_BIG(*) FROM Housing.BuildingAction a WHERE a.IdaraId_FK=@IdaraId AND a.buildingActionExtraText4=N'MoveData:FinalizeVacant62'
 AND (ISNULL(a.buildingActionTypeID_FK,-1)<>62 OR ISNULL(a.buildingStatusID_FK,-1)<>2 OR ISNULL(a.buildingActionActive,0)<>1 OR a.residentInfoID_FK IS NOT NULL OR a.generalNo_FK IS NOT NULL OR a.buildingActionParentID IS NOT NULL OR a.buildingDetailsID_FK IS NULL OR ISNULL(a.buildingActionExtraText5,N'')<>N'MIGRATION_GENERATED'
 OR NOT EXISTS(SELECT 1 FROM #B b WHERE b.BuildingID=a.buildingDetailsID_FK AND b.BuildingNo=a.buildingDetailsNo)
 OR NOT EXISTS(SELECT 1 FROM dbo.AuditLog l WHERE l.ActionType=N'MIGRATEHOUSEOPERATIONAL62' AND TRY_CONVERT(bigint,l.RecordID)=a.buildingActionID));
 INSERT @Checks SELECT N'تكرار الإجراء 62 المولد',COUNT_BIG(*) FROM (SELECT BuildingID FROM #A WHERE Marker=N'MoveData:FinalizeVacant62' GROUP BY BuildingID HAVING COUNT_BIG(*)>1)x;
 SELECT CheckName AS [الفحص],FailedRows AS [عدد المخالفات],CASE WHEN FailedRows=0 THEN N'ناجح' ELSE N'فشل' END AS [النتيجة] FROM @Checks ORDER BY ID;
 /* FC_ALL_SUMMARY_V1 */
IF OBJECT_ID(N'tempdb..#FCAllSummary7') IS NOT NULL
BEGIN
    INSERT INTO #FCAllSummary7 SELECT (SELECT COUNT_BIG(*) FROM #B) AS [إجمالي المباني],(SELECT COUNT_BIG(*) FROM #B WHERE Eligible=1) AS [المؤهلة],(SELECT COUNT_BIG(*) FROM #V) AS [الظاهرة],(SELECT COUNT_BIG(*) FROM #V WHERE LastActionID IS NULL) AS [دون حالة],(SELECT COUNT_BIG(*) FROM #Expected62) AS [الإجراء 62 المتوقع],(SELECT COUNT_BIG(*) FROM #A WHERE Marker=N'MoveData:FinalizeVacant62') AS [الإجراء 62 الفعلي],SUM(CASE WHEN FailedRows=0 THEN 1 ELSE 0 END) AS [فحوص ناجحة],SUM(CASE WHEN FailedRows>0 THEN 1 ELSE 0 END) AS [فحوص فاشلة],CASE WHEN SUM(FailedRows)=0 THEN 'PASS' ELSE 'FAIL' END AS [FinalStatus] FROM @Checks;
    SELECT * FROM #FCAllSummary7;
END
ELSE
BEGIN
SELECT (SELECT COUNT_BIG(*) FROM #B) AS [إجمالي المباني],(SELECT COUNT_BIG(*) FROM #B WHERE Eligible=1) AS [المؤهلة],(SELECT COUNT_BIG(*) FROM #V) AS [الظاهرة],(SELECT COUNT_BIG(*) FROM #V WHERE LastActionID IS NULL) AS [دون حالة],(SELECT COUNT_BIG(*) FROM #Expected62) AS [الإجراء 62 المتوقع],(SELECT COUNT_BIG(*) FROM #A WHERE Marker=N'MoveData:FinalizeVacant62') AS [الإجراء 62 الفعلي],SUM(CASE WHEN FailedRows=0 THEN 1 ELSE 0 END) AS [فحوص ناجحة],SUM(CASE WHEN FailedRows>0 THEN 1 ELSE 0 END) AS [فحوص فاشلة],CASE WHEN SUM(FailedRows)=0 THEN 'PASS' ELSE 'FAIL' END AS [FinalStatus] FROM @Checks;
END;

 IF @ShowDetails=1
 BEGIN
 SELECT BuildingID AS [معرف المبنى],BuildingNo AS [المبنى],Eligible AS [مؤهل],Visible AS [ظاهر],ExpectedID AS [الإجراء المتوقع],ActualID AS [الإجراء الفعلي],ExpectedType AS [النوع المتوقع],ActualType AS [النوع الفعلي] FROM #Comparison WHERE Eligible<>Visible OR (Eligible=1 AND EXISTS(SELECT ExpectedID,ExpectedType EXCEPT SELECT ActualID,ActualType)) ORDER BY BuildingID;
 SELECT LastActionTypeID AS [نوع الإجراء],COUNT_BIG(*) AS [عدد المباني] FROM #V GROUP BY LastActionTypeID ORDER BY LastActionTypeID;
 END;
END;