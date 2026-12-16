CREATE PROCEDURE [Housing].[HousingSwapRequestDL]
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
              AND v.permissionTypeName_E IN (N'INSERTHOUSINGSWAPREQUEST', N'UPDATEHOUSINGSWAPREQUEST', N'CANCELHOUSINGSWAPREQUEST', N'SUBMITHOUSINGSWAPREQUEST')
              AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK = @idaraID)
              AND CAST(v.permissionStartDate AS DATE) <= CAST(GETDATE() AS DATE)
              AND (v.permissionEndDate IS NULL OR CAST(v.permissionEndDate AS DATE) > CAST(GETDATE() AS DATE))
        )
            THROW 50001, N'عفوا لاتملك صلاحية لهذه العملية.', 1;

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
END;