-- DRAFT ONLY. Original source blob dae29322fde799ead6bad3c07e51fb25453fce14
-- Original sets 1-3 retained. New sets 4-9 require MVC binding and performance QA.
THROW 51000,N'مسودة مصدر بيانات التبديل؛ لا تنفذ منفردة.',1;
/*
ALTER PROCEDURE [Housing].[HousingSwapRequestDL]
      @pageName_ NVARCHAR(400)
    , @idaraID   INT
    , @entrydata INT
    , @hostname  NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    IF @pageName_ IS NULL OR @pageName_ <> N'HousingSwapRequest'
        THROW 50001, N'الصفحة غير صحيحة.', 1;
        IF @idaraID IS NULL OR @idaraID <= 0 OR @entrydata IS NULL
            THROW 50001, N'بيانات المستخدم أو الإدارة غير صحيحة.', 1;

        IF NOT EXISTS
        (
            SELECT 1 FROM dbo.Users u
            INNER JOIN dbo.UsersDetails ud ON ud.usersID_FK = u.usersID
            WHERE u.usersID = @entrydata AND u.usersActive = 1
              AND ud.userActive = 1 AND ud.IdaraID = @idaraID
        )
            THROW 50001, N'المستخدم لا يتبع للإدارة الحالية.', 1;

        IF NOT EXISTS
        (
            SELECT 1 FROM dbo.V_GetListUserPermission v
            INNER JOIN dbo.ft_UserPagePermissions(@entrydata, N'HousingSwapRequest') p
                ON p.permissionTypeName_E = v.permissionTypeName_E
            WHERE v.userID = @entrydata AND v.menuName_E = N'HousingSwapRequest'
              AND v.permissionTypeName_E IN (N'INSERTHOUSINGSWAPREQUEST', N'UPDATEHOUSINGSWAPREQUEST', N'CANCELHOUSINGSWAPREQUEST', N'SUBMITHOUSINGSWAPREQUEST',N'RESERVEHOUSINGSWAP',N'PREPAREHOUSINGSWAP',N'EXECUTEHOUSINGSWAP',N'CANCELHOUSINGSWAP',N'INSERTHOUSINGSWAPMETERREAD',N'UPDATEHOUSINGSWAPMETERREAD',N'APPROVEHOUSINGSWAPMETERREAD')
              AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK = @idaraID)
              AND CAST(v.permissionStartDate AS DATE) <= CAST(GETDATE() AS DATE)
              AND (v.permissionEndDate IS NULL OR CAST(v.permissionEndDate AS DATE) > CAST(GETDATE() AS DATE))
        )
            THROW 50001, N'عفوا لاتملك صلاحية لهذه العملية.', 1;

    DECLARE @SwapPermissions TABLE(ActionName NVARCHAR(200) PRIMARY KEY);
    INSERT @SwapPermissions
    SELECT DISTINCT v.permissionTypeName_E
    FROM dbo.V_GetListUserPermission v
    JOIN dbo.ft_UserPagePermissions(@entrydata,N'HousingSwapRequest') p ON p.permissionTypeName_E=v.permissionTypeName_E
    WHERE v.userID=@entrydata AND v.menuName_E=N'HousingSwapRequest'
      AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK=@idaraID)
      AND CAST(v.permissionStartDate AS DATE)<=CAST(GETDATE() AS DATE)
      AND (v.permissionEndDate IS NULL OR CAST(v.permissionEndDate AS DATE)>CAST(GETDATE() AS DATE))
      AND v.permissionTypeName_E IN(N'RESERVEHOUSINGSWAP',N'PREPAREHOUSINGSWAP',N'EXECUTEHOUSINGSWAP',N'CANCELHOUSINGSWAP',N'INSERTHOUSINGSWAPMETERREAD',N'UPDATEHOUSINGSWAPMETERREAD',N'APPROVEHOUSINGSWAPMETERREAD');

    -- Keep original result sets 1-3 and append operational data only.
    -- DataSet 1: requests (DataSet 0 is returned by Masters_DataLoad).
    SELECT r.housingSwapRequestID AS ActionID,
           r.residentInfoID_FK AS residentInfoID,
           CONCAT_WS(N' ', rd.firstName_A, rd.secondName_A, rd.thirdName_A, rd.lastName_A) AS fullname,
           ri1.NationalID AS NationalID,
           rd.generalNo_FK AS GeneralNo,
           r.rootActionID_FK AS RootActionID,
           r.sourceOccupancyActionID_FK AS LastActionID,
           r.sourceBuildingDetailsID_FK AS buildingDetailsID,
           b.buildingDetailsNo,
           r.housingSwapTypeID_FK, t.housingSwapTypeName_A,
           r.housingSwapRequestStatusID_FK, st.housingSwapRequestStatusName_A,
           r.IsClosed, r.requestedBedrooms, r.requestedPreferences, r.requestReason,
           r.decisionNumber, CONVERT(NVARCHAR(10), r.decisionDate, 23) AS decisionDate,
           r.approvedByUsersID_FK, r.approvedAt, r.closedAt, r.closeReason,
           CONVERT(VARCHAR(18), CONVERT(BINARY(8), r.rowVersion), 1) AS RowVersionToken,
           r.IdaraID, r.entryDate, r.entryData, r.hostName,
           r.secondResidentInfoID_FK, r.secondRootActionID_FK,
           r.secondOccupancyActionID_FK, r.secondBuildingDetailsID_FK,
           CASE WHEN r.secondResidentInfoID_FK IS NOT NULL THEN
               CONCAT_WS(N' ', rd2.firstName_A, rd2.secondName_A, rd2.thirdName_A, rd2.lastName_A)
           END AS secondFullname,
           ri2.NationalID AS secondNationalID,
           rd2.generalNo_FK AS secondGeneralNo,
           b2.buildingDetailsNo AS secondBuildingDetailsNo,
           CONVERT(NVARCHAR(10), r.consentDate, 23) AS consentDate,
           r.consentReference
    FROM Housing.HousingSwapRequest r
    LEFT JOIN Housing.ResidentInfo ri1 ON ri1.residentInfoID = r.residentInfoID_FK
    LEFT JOIN Housing.ResidentInfo ri2 ON ri2.residentInfoID = r.secondResidentInfoID_FK
    INNER JOIN Housing.HousingSwapType t ON t.housingSwapTypeID = r.housingSwapTypeID_FK
    INNER JOIN Housing.HousingSwapRequestStatus st ON st.housingSwapRequestStatusID = r.housingSwapRequestStatusID_FK
    INNER JOIN Housing.BuildingDetails b ON b.buildingDetailsID = r.sourceBuildingDetailsID_FK
    OUTER APPLY
    (
        SELECT TOP (1) d.firstName_A, d.secondName_A, d.thirdName_A, d.lastName_A, d.generalNo_FK
        FROM Housing.ResidentDetails d
        WHERE d.residentInfoID_FK = r.residentInfoID_FK AND d.IdaraId_FK = r.IdaraID
        ORDER BY d.residentDetailsActive DESC, d.residentDetailsID DESC
    ) rd
    LEFT JOIN Housing.BuildingDetails b2 ON b2.buildingDetailsID = r.secondBuildingDetailsID_FK
       AND b2.IdaraId_FK = r.IdaraID
    OUTER APPLY
    (
        SELECT TOP (1) d.firstName_A, d.secondName_A, d.thirdName_A, d.lastName_A, d.generalNo_FK
        FROM Housing.ResidentDetails d
        WHERE d.residentInfoID_FK = r.secondResidentInfoID_FK AND d.IdaraId_FK = r.IdaraID
        ORDER BY d.residentDetailsActive DESC, d.residentDetailsID DESC
    ) rd2
    WHERE r.IdaraID = @idaraID
    ORDER BY r.housingSwapRequestID DESC;

    -- DataSet 2: eligible occupants (selection only; SP revalidates).
    SELECT w.ActionID, w.residentInfoID, w.fullname, w.GeneralNo,
           w.buildingDetailsID, w.buildingDetailsNo, w.LastActionID,
           w.LastActionTypeID, w.OccupentDate, ri.NationalID
    FROM Housing.V_Occupant w
    INNER JOIN Housing.ResidentInfo ri ON ri.residentInfoID = w.residentInfoID AND ri.residentInfoActive = 1
    INNER JOIN Housing.BuildingDetails b ON b.buildingDetailsID = w.buildingDetailsID
    WHERE w.IdaraId = @idaraID AND w.LastActionIdaraID = @idaraID
      AND w.ResidentIdaraID = @idaraID AND w.LastActionTypeID = 2
      AND b.IdaraId_FK = @idaraID AND b.buildingDetailsActive = 1
      AND w.OccupentDate IS NOT NULL AND w.ExitDate IS NULL
      AND NOT EXISTS (SELECT 1 FROM Housing.HousingSwapRequest r WHERE (r.residentInfoID_FK = w.residentInfoID OR r.secondResidentInfoID_FK = w.residentInfoID) AND r.IsClosed = 0)
      AND NOT EXISTS (SELECT 1 FROM Housing.HousingSwapDetails d WHERE d.residentInfoID_FK = w.residentInfoID AND d.IsReleased = 0)
    ORDER BY w.fullname, w.ActionID;

    -- DataSet 3: swap types.
    SELECT housingSwapTypeID, housingSwapTypeName_A
    FROM Housing.HousingSwapType WHERE housingSwapTypeActive = 1
      AND (IdaraID IS NULL OR IdaraID = @idaraID)
    ORDER BY housingSwapTypeSequence, housingSwapTypeID;

    -- DataSet 4: swap state, one row per request with a swap.
    -- Readiness is informational, never authority to execute.
    SELECT q.housingSwapRequestID AS ActionID,s.housingSwapID,s.housingSwapStatusID_FK,
           st.housingSwapStatusName_A,s.IsClosed,s.startedAt,s.closedAt,s.closeReason,
           CONVERT(VARCHAR(18),CONVERT(BINARY(8),s.rowVersion),1) AS SwapRowVersionToken,
           pc.PartyCount,pc.PreparedCount,rc.ReservedCount,
           CONVERT(BIT,CASE WHEN pc.PartyCount=CASE q.housingSwapTypeID_FK WHEN 1 THEN 1 WHEN 2 THEN 2 ELSE -1 END
                AND pc.PreparedCount=pc.PartyCount AND rc.ReservedCount=2 THEN 1 ELSE 0 END) AS PreparationComplete,
           CONVERT(BIT,CASE WHEN q.IsClosed=0 AND q.housingSwapRequestStatusID_FK=5 AND s.IsClosed=0 AND s.housingSwapStatusID_FK IN(1,2)
                AND EXISTS(SELECT 1 FROM @SwapPermissions WHERE ActionName=N'CANCELHOUSINGSWAP') THEN 1 ELSE 0 END) AS CanRequestCancel,
           CONVERT(BIT,0) AS CanExecute, -- fail closed until execution contract is approved and tested
           CONVERT(BIT,0) AS CanPrepare -- fail closed until meter/cutoff contract is approved and tested
    FROM Housing.HousingSwapRequest q
    CROSS APPLY(SELECT TOP(1) x.* FROM Housing.HousingSwap x WHERE x.housingSwapRequestID_FK=q.housingSwapRequestID AND x.IdaraID=@idaraID ORDER BY x.IsClosed,x.housingSwapID DESC)s
    JOIN Housing.HousingSwapStatus st ON st.housingSwapStatusID=s.housingSwapStatusID_FK
    CROSS APPLY(SELECT COUNT_BIG(*) PartyCount,COUNT_BIG(CASE WHEN p.PreparationStatus=2 AND p.IsClosed=0 AND p.preparedAt IS NOT NULL AND p.FinancialCutoffDate IS NOT NULL THEN 1 END) PreparedCount
       FROM Housing.HousingSwapDetails d OUTER APPLY(SELECT TOP(1) f.* FROM Housing.HousingSwapFinancialPreparation f WHERE f.housingSwapDetailsID_FK=d.housingSwapDetailsID AND f.IdaraID=@idaraID ORDER BY f.IsClosed,f.PreparationVersion DESC)p
       WHERE d.housingSwapID_FK=s.housingSwapID AND d.IdaraID=@idaraID AND d.IsReleased=0)pc
    CROSS APPLY(SELECT COUNT_BIG(*) ReservedCount FROM Housing.HousingSwapBuildingReservation r WHERE r.housingSwapID_FK=s.housingSwapID AND r.IdaraID=@idaraID AND r.IsReleased=0)rc
    WHERE q.IdaraID=@idaraID;

    -- DataSet 5: eligible vacant homes, only for users with reservation permission.
    SELECT b.buildingDetailsID,b.buildingDetailsNo
    FROM Housing.V_GetGeneralListForBuilding b
    WHERE b.BuildingIdaraID=@idaraID AND b.buildingDetailsActive=1 AND b.LastActionTypeID=5
      AND EXISTS(SELECT 1 FROM @SwapPermissions WHERE ActionName=N'RESERVEHOUSINGSWAP')
      AND NOT EXISTS(SELECT 1 FROM Housing.HousingSwapBuildingReservation r WHERE r.buildingDetailsID_FK=b.buildingDetailsID AND r.IsReleased=0)
      AND NOT EXISTS(SELECT 1 FROM Housing.V_Occupant w WHERE w.buildingDetailsID=b.buildingDetailsID)
      AND NOT EXISTS(SELECT 1 FROM Housing.V_WaitingList w WHERE w.buildingDetailsID=b.buildingDetailsID AND w.LastActionTypeID IN(38,40,45,46,47,57,58))
    ORDER BY b.buildingDetailsNo,b.buildingDetailsID;

    -- DataSet 6: per-party preparation and waiting-list classification.
    SELECT s.housingSwapRequestID_FK AS ActionID,s.housingSwapID,d.housingSwapDetailsID,d.residentInfoID_FK,
           d.fromBuildingDetailsID_FK,d.toBuildingDetailsID_FK,d.rootActionID_FK,d.oldOccupancyActionID_FK,
           wc.waitingClassID,wc.waitingClassName_A,
           CONVERT(BIT,CASE WHEN wc.waitingClassID IS NULL THEN NULL WHEN wc.idara_FK IS NULL THEN 0 ELSE 1 END) AS IsSideWaitingList,
           p.housingSwapFinancialPreparationID,p.PreparationStatus,p.OccupancyStartDate,p.FinancialCutoffDate,p.preparedAt,
           d.finalExitActionID_FK,d.newOccupancyActionID_FK,
           src.buildingDetailsNo AS FromBuildingNo,dst.buildingDetailsNo AS ToBuildingNo,
           NULLIF(LTRIM(RTRIM(CONCAT_WS(N' ',rd.firstName_A,rd.secondName_A,rd.thirdName_A,rd.lastName_A))),N'') AS PartyFullName,
           ap.EligiblePeriodCount,CASE WHEN ap.EligiblePeriodCount=1 THEN ap.CandidatePeriodID END AS CandidateAssignPeriodID,
           CASE WHEN wc.waitingClassID IS NULL THEN N'فئة غير محددة'
                WHEN wc.idara_FK IS NOT NULL THEN N'قائمة جانبية'
                WHEN NOT EXISTS(SELECT 1 FROM @SwapPermissions WHERE ActionName=N'EXECUTEHOUSINGSWAP') THEN N'غير متاح'
                WHEN ap.EligiblePeriodCount=1 THEN N'فترة تخصيص مرشحة'
                WHEN ap.EligiblePeriodCount=0 THEN N'لا توجد فترة مفتوحة'
                ELSE N'توجد عدة فترات؛ يلزم التحقق' END AS AllocationContextStatus
    FROM Housing.HousingSwap s JOIN Housing.HousingSwapDetails d ON d.housingSwapID_FK=s.housingSwapID
    JOIN Housing.HousingSwapRequest q ON q.housingSwapRequestID=s.housingSwapRequestID_FK AND q.IdaraID=@idaraID
    JOIN Housing.BuildingAction a ON a.buildingActionID=d.rootActionID_FK AND a.IdaraId_FK=@idaraID AND a.residentInfoID_FK=d.residentInfoID_FK
    LEFT JOIN Housing.WaitingClass wc ON wc.waitingClassID=a.buildingActionExtraType1 AND (wc.idara_FK IS NULL OR wc.idara_FK=@idaraID)
    OUTER APPLY(SELECT TOP(1) f.* FROM Housing.HousingSwapFinancialPreparation f WHERE f.housingSwapDetailsID_FK=d.housingSwapDetailsID AND f.IdaraID=@idaraID ORDER BY f.IsClosed,f.PreparationVersion DESC)p
    LEFT JOIN Housing.BuildingDetails src ON src.buildingDetailsID=d.fromBuildingDetailsID_FK AND src.IdaraId_FK=@idaraID
    LEFT JOIN Housing.BuildingDetails dst ON dst.buildingDetailsID=d.toBuildingDetailsID_FK AND dst.IdaraId_FK=@idaraID
    OUTER APPLY(SELECT TOP(1) x.firstName_A,x.secondName_A,x.thirdName_A,x.lastName_A
        FROM Housing.ResidentDetails x
        WHERE x.residentInfoID_FK=d.residentInfoID_FK AND x.IdaraId_FK=@idaraID AND x.residentDetailsActive=1
        ORDER BY x.residentDetailsID DESC) rd
    OUTER APPLY(SELECT COUNT_BIG(*) EligiblePeriodCount,MIN(x.AssignPeriodID) CandidatePeriodID
        FROM Housing.AssignPeriod x
        WHERE wc.idara_FK IS NULL AND x.WaitingClassID_FK=wc.waitingClassID AND x.IdaraId_FK=@idaraID
        AND x.AssignPeriodActive=1 AND x.AssignPeriodClose=1 AND x.AssignPeriodEnddate IS NULL
        AND x.IsHistoricalOccupancy=0
        AND EXISTS(SELECT 1 FROM @SwapPermissions WHERE ActionName=N'EXECUTEHOUSINGSWAP')) ap
    WHERE s.IdaraID=@idaraID AND d.IdaraID=@idaraID AND s.IsClosed=0 AND d.IsReleased=0;

    -- DataSet 7: preliminary meter progress per reserved home.
    -- Eligibility follows the existing MeterReadForOccubentAndExitSP approval gate:
    -- consumption meters only (MeterCalculateTypeID_FK=1), inclusive date ranges.
    -- Today is for preview only, not an approved financial cutoff or execution gate.
    DECLARE @MeterPreviewDate DATE=CONVERT(DATE,GETDATE());
    SELECT s.housingSwapRequestID_FK AS ActionID,s.housingSwapID,r.housingSwapBuildingReservationID,r.buildingDetailsID_FK,
           COUNT_BIG(DISTINCT eligible.meterID) AS RequiredMeterCount,
           COUNT_BIG(DISTINCT CASE WHEN sr.IsActive=1 AND sr.approvedAt IS NOT NULL AND sr.approvedBy IS NOT NULL
                AND sr.meterReadValue BETWEEN 0 AND eligible.meterMaxRead THEN eligible.meterID END) AS ApprovedMeterCount
    FROM Housing.HousingSwap s
    JOIN Housing.HousingSwapRequest q ON q.housingSwapRequestID=s.housingSwapRequestID_FK AND q.IdaraID=@idaraID
    JOIN Housing.HousingSwapBuildingReservation r ON r.housingSwapID_FK=s.housingSwapID AND r.IdaraID=@idaraID AND r.IsReleased=0
    OUTER APPLY
    (
        SELECT DISTINCT m.meterID,mt.meterMaxRead
        FROM Housing.MeterForBuilding l
        JOIN Housing.Meter m ON m.meterID=l.meterID_FK
        JOIN Housing.MeterType mt ON mt.meterTypeID=m.meterTypeID_FK
        WHERE l.buildingDetailsID_FK=r.buildingDetailsID_FK AND l.IdaraID_FK=@idaraID
          AND l.meterForBuildingActive=1
          AND (l.meterForBuildingStartDate IS NULL OR CONVERT(DATE,l.meterForBuildingStartDate)<=@MeterPreviewDate)
          AND (l.meterForBuildingEndDate IS NULL OR CONVERT(DATE,l.meterForBuildingEndDate)>=@MeterPreviewDate)
          AND m.meterActive=1 AND m.IdaraId_FK=@idaraID
          AND (m.meterStartDate IS NULL OR CONVERT(DATE,m.meterStartDate)<=@MeterPreviewDate)
          AND (m.meterEndDate IS NULL OR CONVERT(DATE,m.meterEndDate)>=@MeterPreviewDate)
          AND mt.meterTypeActive=1 AND mt.IdaraId_FK=@idaraID AND mt.MeterCalculateTypeID_FK=1
          AND (mt.meterTypeStartDate IS NULL OR CONVERT(DATE,mt.meterTypeStartDate)<=@MeterPreviewDate)
          AND (mt.meterTypeEndDate IS NULL OR CONVERT(DATE,mt.meterTypeEndDate)>=@MeterPreviewDate)
    ) eligible
    LEFT JOIN Housing.HousingSwapMeterRead sr ON sr.housingSwapBuildingReservationID_FK=r.housingSwapBuildingReservationID
       AND sr.meterID_FK=eligible.meterID AND sr.IdaraID=@idaraID AND sr.IsActive=1
    WHERE s.IdaraID=@idaraID AND s.IsClosed=0
    GROUP BY s.housingSwapRequestID_FK,s.housingSwapID,r.housingSwapBuildingReservationID,r.buildingDetailsID_FK;

    -- DataSet 8: current balance groups, no amounts exposed beyond existing
    -- page authorization scope. This is live status, not historical clearance.
    SELECT s.housingSwapRequestID_FK AS ActionID,s.housingSwapID,d.housingSwapDetailsID,
           COUNT_BIG(CASE WHEN v.Remaining>0 THEN 1 END) AS DebtGroups,
           COUNT_BIG(CASE WHEN v.Remaining<0 THEN 1 END) AS SurplusGroups,
           COUNT_BIG(CASE WHEN v.Remaining IS NOT NULL AND v.BillChargeTypeID IS NULL THEN 1 END) AS InvalidGroups
    FROM Housing.HousingSwap s JOIN Housing.HousingSwapRequest q ON q.housingSwapRequestID=s.housingSwapRequestID_FK AND q.IdaraID=@idaraID
    JOIN Housing.HousingSwapDetails d ON d.housingSwapID_FK=s.housingSwapID AND d.IdaraID=@idaraID AND d.IsReleased=0
    OUTER APPLY(
       SELECT q.BillChargeTypeID,q.buildingDetailsID,SUM(q.Net) AS Remaining
       FROM (
         SELECT c.BillChargeTypeID,c.buildingDetailsID,CONVERT(DECIMAL(38,2),ISNULL(c.SumBillsTotalPrice,0)) AS Net
         FROM Housing.V_SumBillsTotalPriceForResident c
         WHERE c.residentInfoID=d.residentInfoID_FK AND c.idaraID=@idaraID AND (c.buildingDetailsID=d.fromBuildingDetailsID_FK OR c.buildingDetailsID IS NULL)
         UNION ALL
         SELECT c.BillChargeTypeID,c.buildingDetailsID,-CONVERT(DECIMAL(38,2),ISNULL(c.SumTotalPaidBills,0))
         FROM Housing.V_SumBillsTotalPaidByResident c
         WHERE c.residentInfoID=d.residentInfoID_FK AND c.idaraID=@idaraID AND (c.buildingDetailsID=d.fromBuildingDetailsID_FK OR c.buildingDetailsID IS NULL)
       ) q GROUP BY q.BillChargeTypeID,q.buildingDetailsID
    ) v
    WHERE s.IdaraID=@idaraID AND s.IsClosed=0
    GROUP BY s.housingSwapRequestID_FK,s.housingSwapID,d.housingSwapDetailsID;
    -- Empty groups return zero counts; execution still checks invoice lineage and snapshot.

    -- DataSet 9: per-meter detail for native SmartTable forms. Preview date only.
    -- No mutations enabled here. Worker must revalidate every identifier and token.
    SELECT CONCAT(CONVERT(VARCHAR(20),r.housingSwapBuildingReservationID),':',CONVERT(VARCHAR(20),m.meterID)) AS MeterRowID,
           q.housingSwapRequestID AS ActionID,r.housingSwapBuildingReservationID,m.meterID,
           b.buildingDetailsNo,m.meterNo,mt.meterTypeName_A,mt.meterMaxRead,
           lastRead.meterReadValue AS BaselineReadValue,sr.meterReadValue,sr.dateOfRead,sr.approvedAt,
           CONVERT(VARCHAR(18),CONVERT(BINARY(8),q.rowVersion),1) AS RowVersionToken,
           CONVERT(VARCHAR(18),CONVERT(BINARY(8),s.rowVersion),1) AS SwapRowVersionToken,
           CONVERT(VARCHAR(18),CONVERT(BINARY(8),sr.rowVersion),1) AS MeterReadRowVersionToken,
           CASE WHEN sr.housingSwapMeterReadID IS NULL THEN N'بانتظار التسجيل'
                WHEN sr.approvedAt IS NULL THEN N'بانتظار الاعتماد' ELSE N'معتمدة' END AS ReadStatus,
           CONVERT(BIT,0) AS CanInsertRead,CONVERT(BIT,0) AS CanUpdateRead,CONVERT(BIT,0) AS CanApproveRead
    FROM Housing.HousingSwapRequest q
    JOIN Housing.HousingSwap s ON s.housingSwapRequestID_FK=q.housingSwapRequestID AND s.IdaraID=@idaraID
    JOIN Housing.HousingSwapBuildingReservation r ON r.housingSwapID_FK=s.housingSwapID AND r.IdaraID=@idaraID AND r.IsReleased=0
    JOIN Housing.BuildingDetails b ON b.buildingDetailsID=r.buildingDetailsID_FK AND b.IdaraId_FK=@idaraID
    CROSS APPLY(SELECT DISTINCT l.meterID_FK FROM Housing.MeterForBuilding l
        WHERE l.buildingDetailsID_FK=r.buildingDetailsID_FK AND l.IdaraID_FK=@idaraID AND l.meterForBuildingActive=1
        AND (l.meterForBuildingStartDate IS NULL OR CONVERT(DATE,l.meterForBuildingStartDate)<=@MeterPreviewDate)
        AND (l.meterForBuildingEndDate IS NULL OR CONVERT(DATE,l.meterForBuildingEndDate)>=@MeterPreviewDate)) linked
    JOIN Housing.Meter m ON m.meterID=linked.meterID_FK AND m.IdaraId_FK=@idaraID AND m.meterActive=1
    JOIN Housing.MeterType mt ON mt.meterTypeID=m.meterTypeID_FK AND mt.IdaraId_FK=@idaraID AND mt.meterTypeActive=1 AND mt.MeterCalculateTypeID_FK=1
    OUTER APPLY(SELECT TOP(1) mr.meterReadID,mr.meterReadValue,mr.IdaraID_FK,mr.buildingDetailsID
        FROM Housing.MeterRead mr WHERE mr.meterID_FK=m.meterID AND mr.meterReadActive=1
        ORDER BY COALESCE(mr.dateOfRead,mr.entryDate) DESC,mr.meterReadID DESC) lastRead
    LEFT JOIN Housing.HousingSwapMeterRead sr ON sr.housingSwapBuildingReservationID_FK=r.housingSwapBuildingReservationID
        AND sr.meterID_FK=m.meterID AND sr.IdaraID=@idaraID AND sr.IsActive=1
    WHERE q.IdaraID=@idaraID AND q.IsClosed=0 AND q.housingSwapRequestStatusID_FK=5 AND s.IsClosed=0 AND s.housingSwapStatusID_FK=1
      AND EXISTS(SELECT 1 FROM @SwapPermissions WHERE ActionName IN(N'INSERTHOUSINGSWAPMETERREAD',N'UPDATEHOUSINGSWAPMETERREAD',N'APPROVEHOUSINGSWAPMETERREAD'))
      AND (m.meterStartDate IS NULL OR CONVERT(DATE,m.meterStartDate)<=@MeterPreviewDate)
      AND (m.meterEndDate IS NULL OR CONVERT(DATE,m.meterEndDate)>=@MeterPreviewDate)
      AND (mt.meterTypeStartDate IS NULL OR CONVERT(DATE,mt.meterTypeStartDate)<=@MeterPreviewDate)
      AND (mt.meterTypeEndDate IS NULL OR CONVERT(DATE,mt.meterTypeEndDate)>=@MeterPreviewDate)
      AND EXISTS(SELECT 1 FROM Housing.MeterForBuilding l WHERE l.meterID_FK=m.meterID AND l.buildingDetailsID_FK=r.buildingDetailsID_FK
          AND l.IdaraID_FK=@idaraID AND l.meterForBuildingActive=1
          AND (l.meterForBuildingStartDate IS NULL OR CONVERT(DATE,l.meterForBuildingStartDate)<=@MeterPreviewDate)
          AND (l.meterForBuildingEndDate IS NULL OR CONVERT(DATE,l.meterForBuildingEndDate)>=@MeterPreviewDate))
      AND (lastRead.meterReadID IS NULL OR (lastRead.IdaraID_FK=@idaraID AND lastRead.buildingDetailsID=b.buildingDetailsID AND lastRead.meterReadValue IS NOT NULL))
    ORDER BY q.housingSwapRequestID,b.buildingDetailsNo,m.meterNo,m.meterID;

END;
*/
