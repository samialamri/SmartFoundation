-- Superseded filename: actual authorization context is HousingSwapRequest.
THROW 51000,N'مسودة غير معتمدة للتطبيق.',1;
/*
-- DRAFT: source candidate only. Do not run directly; use eventual guarded deployment.
-- Source: eb3932bc71caf71161502186da332d0f32a3a8db / blob 3d64f64d9ffcc209f9a5b792fbe8a23b1d232575
ALTER PROCEDURE [Housing].[HousingSwapPreparationSP]
    @Action NVARCHAR(200), @ActionID BIGINT=NULL,
    @VacantTargetBuildingID BIGINT=NULL, @RowVersionToken NVARCHAR(100)=NULL,
    @SwapRowVersionToken NVARCHAR(100)=NULL, @Notes NVARCHAR(1000)=NULL,
    @idaraID_FK NVARCHAR(10)=NULL, @entryData NVARCHAR(20)=NULL, @hostName NVARCHAR(200)=NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @@TRANCOUNT<>1 OR XACT_STATE()<>1
        THROW 50001,N'تتطلب العملية معاملة بوابة النظام.',1;
    IF @Action IS NULL OR @Action NOT IN(N'RESERVEHOUSINGSWAP',N'CANCELHOUSINGSWAP')
        THROW 50001,N'العملية غير مسجلة.',1;
    DECLARE @GateUser BIGINT=TRY_CONVERT(BIGINT,@entryData),@GateIdara INT=TRY_CONVERT(INT,@idaraID_FK);
    IF @GateUser IS NULL OR @GateUser<=0 OR @GateIdara IS NULL OR @GateIdara<=0
        THROW 50001,N'بيانات المستخدم أو الإدارة غير صحيحة.',1;
    IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UsersDetails ud ON ud.usersID_FK=u.usersID
                  WHERE u.usersID=@GateUser AND u.usersActive=1 AND ud.userActive=1 AND ud.IdaraID=@GateIdara)
        THROW 50001,N'المستخدم لا يتبع للإدارة الحالية.',1;
    IF NOT EXISTS(SELECT 1 FROM dbo.V_GetListUserPermission v
         JOIN dbo.ft_UserPagePermissions(@GateUser,N'HousingSwapRequest') p ON p.permissionTypeName_E=v.permissionTypeName_E
         WHERE v.userID=@GateUser AND v.menuName_E=N'HousingSwapRequest' AND v.permissionTypeName_E=@Action
           AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK=@GateIdara)
           AND CAST(v.permissionStartDate AS DATE)<=CAST(GETDATE() AS DATE)
           AND (v.permissionEndDate IS NULL OR CAST(v.permissionEndDate AS DATE)>CAST(GETDATE() AS DATE)))
        THROW 50001,N'عفوا لاتملك صلاحية لهذه العملية.',1;
    IF @Action=N'RESERVEHOUSINGSWAP'
    BEGIN
    DECLARE @Idara INT=TRY_CONVERT(INT,@idaraID_FK), @UserID BIGINT=TRY_CONVERT(BIGINT,@entryData),
            @Expected BINARY(8)=TRY_CONVERT(BINARY(8),@RowVersionToken,1), @Now DATETIME=GETDATE();
    IF @Idara IS NULL OR @Idara<=0 OR @UserID IS NULL OR @UserID<=0 OR @ActionID IS NULL OR @ActionID<=0
       OR @Expected IS NULL OR LEN(@RowVersionToken)<>18
        THROW 50001,N'بيانات الطلب أو المستخدم أو الإدارة أو نسخة السجل غير صحيحة.',1;
    DECLARE @Type INT,@R1 BIGINT,@R2 BIGINT,@H1 BIGINT,@H2 BIGINT,@Root1 BIGINT,@Root2 BIGINT,@Occ1 BIGINT,@Occ2 BIGINT,
            @SwapID BIGINT,@LockResult INT,@LockName NVARCHAR(255),@ID BIGINT,@Group INT,@Count INT;
    DECLARE @Parties TABLE(PartyNo INT PRIMARY KEY,ResidentID BIGINT NOT NULL UNIQUE,RootID BIGINT NOT NULL,OccID BIGINT NOT NULL,FromHome BIGINT NOT NULL,ToHome BIGINT NOT NULL,StartDate DATE NULL);
    DECLARE @Locks TABLE(GroupNo INT NOT NULL,EntityID BIGINT NOT NULL,PRIMARY KEY(GroupNo,EntityID));
    DECLARE @Details TABLE(DetailID BIGINT PRIMARY KEY,ResidentID BIGINT NOT NULL UNIQUE);
    BEGIN TRY
        -- Gateway owns the transaction.
        IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UsersDetails ud ON ud.usersID_FK=u.usersID
             WHERE u.usersID=@UserID AND u.usersActive=1 AND ud.userActive=1 AND ud.IdaraID=@Idara)
            THROW 50001,N'المستخدم لا يتبع للإدارة الحالية.',1;
        -- Shared authorization gate above.
        EXEC @LockResult=sys.sp_getapplock @Resource=N'Housing.HousingSwapRequest:Participants',@LockMode=N'Exclusive',@LockOwner=N'Transaction',@LockTimeout=10000;
        IF @LockResult<0 THROW 50001,N'تعذر قفل طلبات التبديل.',1;
        SELECT @Type=r.housingSwapTypeID_FK,@R1=r.residentInfoID_FK,@R2=r.secondResidentInfoID_FK,
               @H1=r.sourceBuildingDetailsID_FK,@H2=r.secondBuildingDetailsID_FK,
               @Root1=r.rootActionID_FK,@Root2=r.secondRootActionID_FK,
               @Occ1=r.sourceOccupancyActionID_FK,@Occ2=r.secondOccupancyActionID_FK
        FROM Housing.HousingSwapRequest r
        WHERE r.housingSwapRequestID=@ActionID AND r.IdaraID=@Idara AND r.IsClosed=0
          AND r.housingSwapRequestStatusID_FK=3 AND r.rowVersion=@Expected
          AND r.approvedByUsersID_FK IS NOT NULL AND r.approvedAt IS NOT NULL AND r.decisionDate IS NOT NULL;
        IF @Type IS NULL OR @Type NOT IN(1,2) THROW 50001,N'الطلب غير معتمد أو تغيرت بياناته.',1;
        IF @Type=1 SET @H2=@VacantTargetBuildingID;
        IF @H2 IS NULL OR @H2<=0 OR @H1=@H2 OR (@Type=2 AND @VacantTargetBuildingID IS NOT NULL)
            THROW 50001,N'وجهة التبديل غير صحيحة.',1;
        IF @Type=2 AND (@R2 IS NULL OR @Root2 IS NULL OR @Occ2 IS NULL OR @R1=@R2 OR @Root1=@Root2 OR @Occ1=@Occ2)
            THROW 50001,N'بيانات الطرف الثاني غير صحيحة.',1;
        INSERT @Parties(PartyNo,ResidentID,RootID,OccID,FromHome,ToHome) VALUES(1,@R1,@Root1,@Occ1,@H1,@H2);
        IF @Type=2 INSERT @Parties(PartyNo,ResidentID,RootID,OccID,FromHome,ToHome) VALUES(2,@R2,@Root2,@Occ2,@H2,@H1);
        -- Lock order: global request -> ResidentHousing -> house -> ResidentOccupancy.
        -- All subsequent preparation writers must use this order.
        INSERT @Locks SELECT 1,ResidentID FROM @Parties;
        INSERT @Locks VALUES(2,@H1),(2,@H2);
        INSERT @Locks SELECT 3,ResidentID FROM @Parties;
        WHILE EXISTS(SELECT 1 FROM @Locks)
        BEGIN
            SELECT TOP(1) @Group=GroupNo,@ID=EntityID FROM @Locks ORDER BY GroupNo,EntityID;
            SET @LockName=CASE @Group WHEN 1 THEN CONCAT(N'Housing.ResidentHousing:',@ID)
                WHEN 2 THEN CONCAT(N'Housing.Occupancy:',@Idara,N':',@ID)
                ELSE CONCAT(N'Housing.ResidentOccupancy:',@ID) END;
            EXEC @LockResult=sys.sp_getapplock @Resource=@LockName,@LockMode=N'Exclusive',@LockOwner=N'Transaction',@LockTimeout=10000;
            IF @LockResult<0 THROW 50001,N'تعذر قفل أحد الأطراف أو المنازل؛ أعد المحاولة.',1;
            DELETE @Locks WHERE GroupNo=@Group AND EntityID=@ID;
        END;
        IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapRequest WITH(UPDLOCK,HOLDLOCK)
            WHERE housingSwapRequestID=@ActionID AND IdaraID=@Idara AND rowVersion=@Expected AND IsClosed=0 AND housingSwapRequestStatusID_FK=3)
            THROW 50001,N'تغير الطلب أثناء الحصول على الأقفال.',1;
        -- 07.2D: reject pending or ambiguous transfer roots for either party, across administrations.
        -- Existing MOVEWAITINGLIST and MOVEWAITINGLISTAPPROVE share ResidentHousing / ResidentOccupancy.
        IF EXISTS
        (
            SELECT 1 FROM Housing.BuildingAction b WITH (READCOMMITTEDLOCK)
            JOIN @Parties p ON p.ResidentID=b.residentInfoID_FK
            WHERE b.buildingActionTypeID_FK=32 AND b.buildingActionActive=1
              AND ((SELECT COUNT_BIG(*) FROM Housing.BuildingAction c WITH (READCOMMITTEDLOCK)
                    WHERE c.buildingActionParentID=b.buildingActionID)<>1
                   OR NOT EXISTS(SELECT 1 FROM Housing.BuildingAction c WITH (READCOMMITTEDLOCK)
                      WHERE c.buildingActionParentID=b.buildingActionID AND c.buildingActionActive=1
                        AND c.buildingActionTypeID_FK IN(33,34,35) AND c.residentInfoID_FK=b.residentInfoID_FK))
        ) THROW 50001,N'يوجد طلب نقل معلق أو غير محسوم لأحد أطراف التبديل.',1;
        IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapStatus WHERE housingSwapStatusID=1 AND IsClosed=0 AND housingSwapStatusActive=1 AND (IdaraID IS NULL OR IdaraID=@Idara))
            OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwapRequestStatus WHERE housingSwapRequestStatusID=5 AND IsClosed=0 AND housingSwapRequestStatusActive=1 AND (IdaraID IS NULL OR IdaraID=@Idara))
            THROW 50001,N'حالات الحجز غير متاحة.',1;
        IF (SELECT COUNT_BIG(*) FROM Housing.BuildingDetails WHERE buildingDetailsID IN(@H1,@H2) AND IdaraId_FK=@Idara AND buildingDetailsActive=1)<>2
            THROW 50001,N'أحد المنزلين غير نشط أو خارج الإدارة.',1;
        UPDATE p SET StartDate=q.StartDate
        FROM @Parties p CROSS APPLY(
            SELECT MIN(TRY_CONVERT(DATE,w.OccupentDate)) StartDate,COUNT_BIG(*) Cnt
            FROM Housing.V_Occupant w JOIN Housing.ResidentInfo ri ON ri.residentInfoID=w.residentInfoID AND ri.residentInfoActive=1
            WHERE w.ActionID=p.RootID AND w.residentInfoID=p.ResidentID AND w.LastActionID=p.OccID
              AND w.buildingDetailsID=p.FromHome AND w.LastActionTypeID=2 AND w.IdaraId=@Idara
              AND w.LastActionIdaraID=@Idara AND w.ResidentIdaraID=@Idara AND w.ExitDate IS NULL
        )q WHERE q.Cnt=1;
        IF EXISTS(SELECT 1 FROM @Parties WHERE StartDate IS NULL OR StartDate>CAST(@Now AS DATE))
            THROW 50001,N'الإشغال الفعلي لا يطابق الطلب.',1;
        IF EXISTS(SELECT 1 FROM Housing.V_Occupant w WHERE (w.buildingDetailsID IN(@H1,@H2) OR EXISTS(SELECT 1 FROM @Parties p WHERE p.ResidentID=w.residentInfoID))
            AND NOT EXISTS(SELECT 1 FROM @Parties p WHERE p.RootID=w.ActionID AND p.ResidentID=w.residentInfoID AND p.FromHome=w.buildingDetailsID AND p.OccID=w.LastActionID))
            THROW 50001,N'إشغال إضافي متعارض.',1;
        IF @Type=1 AND NOT EXISTS(SELECT 1 FROM Housing.V_GetGeneralListForBuilding WHERE buildingDetailsID=@H2 AND BuildingIdaraID=@Idara AND buildingDetailsActive=1 AND LastActionTypeID=5)
            THROW 50001,N'المنزل الشاغر غير جاهز.',1;
        IF EXISTS(SELECT 1 FROM Housing.V_WaitingList w WHERE w.LastActionTypeID IN(38,40,45,46,47,57,58)
            AND (w.buildingDetailsID IN(@H1,@H2) OR EXISTS(SELECT 1 FROM @Parties p WHERE p.ResidentID=w.residentInfoID)))
            THROW 50001,N'توجد إجراءات إسكان أو إخلاء متعارضة.',1;
        IF EXISTS(SELECT 1 FROM Housing.HousingSwapRequest r WHERE r.IsClosed=0 AND r.housingSwapRequestID<>@ActionID
            AND EXISTS(SELECT 1 FROM @Parties p WHERE p.ResidentID=r.residentInfoID_FK OR p.ResidentID=r.secondResidentInfoID_FK))
            THROW 50001,N'يوجد طلب تبديل آخر نشط.',1;
        IF EXISTS(SELECT 1 FROM Housing.HousingSwap WITH(UPDLOCK,HOLDLOCK) WHERE housingSwapRequestID_FK=@ActionID AND IsClosed=0)
            OR EXISTS(SELECT 1 FROM Housing.HousingSwapDetails d WITH(UPDLOCK,HOLDLOCK) JOIN @Parties p ON p.ResidentID=d.residentInfoID_FK WHERE d.IsReleased=0)
            OR EXISTS(SELECT 1 FROM Housing.HousingSwapBuildingReservation WITH(UPDLOCK,HOLDLOCK) WHERE buildingDetailsID_FK IN(@H1,@H2) AND IsReleased=0)
            THROW 50001,N'يوجد حجز نشط متعارض.',1;
        INSERT Housing.HousingSwap(housingSwapRequestID_FK,housingSwapTypeID_FK,housingSwapStatusID_FK,IsClosed,startedAt,IdaraID,entryDate,entryData,hostName)
        VALUES(@ActionID,@Type,1,0,@Now,@Idara,@Now,@entryData,@hostName);
        SET @SwapID=CONVERT(BIGINT,SCOPE_IDENTITY());
        -- Joint request consent remains on request; do not fabricate individual consent.
        INSERT Housing.HousingSwapDetails(housingSwapID_FK,housingSwapRequestID_FK,residentInfoID_FK,fromBuildingDetailsID_FK,toBuildingDetailsID_FK,rootActionID_FK,oldOccupancyActionID_FK,IsReleased,IdaraID,entryDate,entryData,hostName)
        OUTPUT inserted.housingSwapDetailsID,inserted.residentInfoID_FK INTO @Details
        SELECT @SwapID,CASE WHEN PartyNo=1 THEN @ActionID ELSE NULL END,ResidentID,FromHome,ToHome,RootID,OccID,0,@Idara,@Now,@entryData,@hostName FROM @Parties;
        INSERT Housing.HousingSwapBuildingReservation(housingSwapID_FK,buildingDetailsID_FK,reservedAt,IsReleased,IdaraID,entryDate,entryData,hostName)
        SELECT @SwapID,h.ID,@Now,0,@Idara,@Now,@entryData,@hostName FROM(VALUES(@H1),(@H2))h(ID);
        INSERT Housing.HousingSwapFinancialPreparation(housingSwapDetailsID_FK,PreparationVersion,OccupancyStartDate,IdaraID,entryData,hostName)
        SELECT d.DetailID,1,p.StartDate,@Idara,@entryData,@hostName FROM @Details d JOIN @Parties p ON p.ResidentID=d.ResidentID;
        UPDATE Housing.HousingSwapRequest SET housingSwapRequestStatusID_FK=5 WHERE housingSwapRequestID=@ActionID AND rowVersion=@Expected AND IsClosed=0 AND housingSwapRequestStatusID_FK=3;
        IF @@ROWCOUNT<>1 THROW 50002,N'فشل تحديث حالة الطلب.',1;
        INSERT Housing.HousingSwapRequestHistory(housingSwapRequestID_FK,previousStatusID_FK,newStatusID_FK,performedByUsersID_FK,reason,relatedActionID_FK,IdaraID,entryDate,entryData,hostName)
        VALUES(@ActionID,3,5,@UserID,N'حجز للتبديل',@Occ1,@Idara,@Now,@entryData,@hostName);
        INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes)
        VALUES(N'[Housing].[HousingSwap]',@Action,@SwapID,@entryData,N'تم حجز الأطراف والمنزلين للتبديل.');
        SET @Count=CASE WHEN @Type=1 THEN 1 ELSE 2 END;
        IF (SELECT COUNT(*) FROM Housing.HousingSwapDetails WHERE housingSwapID_FK=@SwapID AND IsReleased=0)<>@Count
            OR (SELECT COUNT(*) FROM Housing.HousingSwapBuildingReservation WHERE housingSwapID_FK=@SwapID AND IsReleased=0)<>2
            OR (SELECT COUNT(*) FROM Housing.HousingSwapFinancialPreparation f JOIN @Details d ON d.DetailID=f.housingSwapDetailsID_FK WHERE f.IsClosed=0 AND f.PreparationStatus=1 AND f.FinancialCutoffDate IS NULL)<>@Count
            THROW 50002,N'لم تكتمل بنية الحجز.',1;
        SELECT 1 AS IsSuccessful,N'تم حجز التبديل بنجاح' AS Message_;
    END TRY
    BEGIN CATCH
        THROW;
    END CATCH;
    END
    ELSE
    BEGIN
    DECLARE @C_Idara INT=TRY_CONVERT(INT,@idaraID_FK), @C_User BIGINT=TRY_CONVERT(BIGINT,@entryData),
            @C_ReqVersion BINARY(8)=TRY_CONVERT(BINARY(8),@RowVersionToken,1),
            @C_SwapVersion BINARY(8)=TRY_CONVERT(BINARY(8),@SwapRowVersionToken,1),
            @C_Swap BIGINT,@C_Type INT,@C_R1 BIGINT,@C_R2 BIGINT,@C_B1 BIGINT,@C_B2 BIGINT,
            @C_Root1 BIGINT,@C_Root2 BIGINT,@C_Occ1 BIGINT,@C_Occ2 BIGINT,
            @C_LockResult INT,@C_Resource NVARCHAR(255),@C_Key BIGINT,@C_PartyCount INT,
            @C_Now DATETIME=GETDATE(),@C_Audit NVARCHAR(MAX);
    IF @ActionID IS NULL OR @ActionID<=0 OR @C_Idara IS NULL OR @C_Idara<=0 OR @C_User IS NULL OR @C_User<=0
        THROW 50001,N'بيانات الطلب أو الإدارة أو المستخدم غير صحيحة.',1;
    IF @C_ReqVersion IS NULL OR @C_SwapVersion IS NULL OR ISNULL(LEN(@RowVersionToken),0)<>18
       OR ISNULL(LEN(@SwapRowVersionToken),0)<>18
        THROW 50001,N'نسخة بيانات الطلب أو المعاملة غير صحيحة.',1;
    IF NULLIF(LTRIM(RTRIM(@Notes)),N'') IS NULL
        THROW 50001,N'سبب إلغاء التبديل مطلوب.',1;
    IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UsersDetails ud ON ud.usersID_FK=u.usersID
       WHERE u.usersID=@C_User AND u.usersActive=1 AND ud.userActive=1 AND ud.IdaraID=@C_Idara)
        THROW 50001,N'المستخدم لا يتبع للإدارة الحالية.',1;
    -- Shared authorization gate above.
    EXEC @C_LockResult=sys.sp_getapplock @Resource=N'Housing.HousingSwapRequest:Participants',
         @LockMode=N'Exclusive',@LockOwner=N'Transaction',@LockTimeout=10000;
    IF @C_LockResult<0 THROW 50001,N'تجري معالجة طلب تبديل آخر؛ يرجى إعادة المحاولة.',1;
    SELECT @C_Type=r.housingSwapTypeID_FK,@C_R1=r.residentInfoID_FK,@C_R2=r.secondResidentInfoID_FK,
           @C_B1=r.sourceBuildingDetailsID_FK,@C_B2=r.secondBuildingDetailsID_FK,
           @C_Root1=r.rootActionID_FK,@C_Root2=r.secondRootActionID_FK,
           @C_Occ1=r.sourceOccupancyActionID_FK,@C_Occ2=r.secondOccupancyActionID_FK
    FROM Housing.HousingSwapRequest r WITH (READCOMMITTEDLOCK)
    WHERE r.housingSwapRequestID=@ActionID AND r.IdaraID=@C_Idara AND r.IsClosed=0
      AND r.housingSwapRequestStatusID_FK=5 AND r.rowVersion=@C_ReqVersion;
    IF @C_R1 IS NULL OR @C_Type NOT IN (1,2)
        THROW 50001,N'الطلب غير مؤهل للإلغاء أو تغيرت بياناته؛ حدّث الصفحة.',1;
    SELECT @C_Swap=s.housingSwapID FROM Housing.HousingSwap s WITH (READCOMMITTEDLOCK)
    WHERE s.housingSwapRequestID_FK=@ActionID AND s.IdaraID=@C_Idara AND s.IsClosed=0
      AND s.housingSwapStatusID_FK=1 AND s.housingSwapTypeID_FK=@C_Type AND s.rowVersion=@C_SwapVersion;
    IF @C_Swap IS NULL THROW 50001,N'المعاملة ليست في مرحلة الحجز الأولي أو تغيرت بياناتها.',1;
    SET @C_PartyCount=CASE WHEN @C_Type=1 THEN 1 ELSE 2 END;
    IF @C_Type=1
        SELECT @C_B2=d.toBuildingDetailsID_FK FROM Housing.HousingSwapDetails d WITH (READCOMMITTEDLOCK)
        WHERE d.housingSwapID_FK=@C_Swap AND d.residentInfoID_FK=@C_R1 AND d.IsReleased=0;
    IF @C_B1 IS NULL OR @C_B2 IS NULL OR @C_B1=@C_B2 OR (@C_Type=2 AND (@C_R2 IS NULL OR @C_R2=@C_R1))
        THROW 50001,N'بيانات أطراف الحجز غير متسقة.',1;
    DECLARE @C_Residents TABLE(ID BIGINT PRIMARY KEY);
    DECLARE @C_Homes TABLE(ID BIGINT PRIMARY KEY);
    DECLARE @C_Locks TABLE(ID BIGINT PRIMARY KEY);
    INSERT @C_Residents VALUES(@C_R1);
    IF @C_Type=2 INSERT @C_Residents VALUES(@C_R2);
    INSERT @C_Homes VALUES(@C_B1),(@C_B2);
    -- Lock order must be shared by reservation, cancellation and later financial operations.
    INSERT @C_Locks SELECT ID FROM @C_Residents;
    WHILE EXISTS(SELECT 1 FROM @C_Locks)
    BEGIN
        SELECT @C_Key=MIN(ID) FROM @C_Locks;
        SET @C_Resource=CONCAT(N'Housing.ResidentHousing:',@C_Key);
        EXEC @C_LockResult=sys.sp_getapplock @Resource=@C_Resource,@LockMode=N'Exclusive',@LockOwner=N'Transaction',@LockTimeout=10000;
        IF @C_LockResult<0 THROW 50001,N'تجري معالجة أخرى للمستفيد.',1;
        DELETE @C_Locks WHERE ID=@C_Key;
    END;
    INSERT @C_Locks SELECT ID FROM @C_Homes;
    WHILE EXISTS(SELECT 1 FROM @C_Locks)
    BEGIN
        SELECT @C_Key=MIN(ID) FROM @C_Locks;
        SET @C_Resource=CONCAT(N'Housing.Occupancy:',@C_Idara,N':',@C_Key);
        EXEC @C_LockResult=sys.sp_getapplock @Resource=@C_Resource,@LockMode=N'Exclusive',@LockOwner=N'Transaction',@LockTimeout=10000;
        IF @C_LockResult<0 THROW 50001,N'تجري معالجة أخرى للمنزل.',1;
        DELETE @C_Locks WHERE ID=@C_Key;
    END;
    INSERT @C_Locks SELECT ID FROM @C_Residents;
    WHILE EXISTS(SELECT 1 FROM @C_Locks)
    BEGIN
        SELECT @C_Key=MIN(ID) FROM @C_Locks;
        SET @C_Resource=CONCAT(N'Housing.ResidentOccupancy:',@C_Key);
        EXEC @C_LockResult=sys.sp_getapplock @Resource=@C_Resource,@LockMode=N'Exclusive',@LockOwner=N'Transaction',@LockTimeout=10000;
        IF @C_LockResult<0 THROW 50001,N'تجري معالجة إشغال أخرى للمستفيد.',1;
        DELETE @C_Locks WHERE ID=@C_Key;
    END;
    -- Revalidate after locks, then retain row/range locks until the transaction ends.
    IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapRequest r WITH (UPDLOCK,HOLDLOCK)
        WHERE r.housingSwapRequestID=@ActionID AND r.IdaraID=@C_Idara AND r.IsClosed=0
          AND r.housingSwapRequestStatusID_FK=5 AND r.rowVersion=@C_ReqVersion)
       OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwap s WITH (UPDLOCK,HOLDLOCK)
        WHERE s.housingSwapID=@C_Swap AND s.housingSwapRequestID_FK=@ActionID AND s.IdaraID=@C_Idara
          AND s.IsClosed=0 AND s.housingSwapStatusID_FK=1 AND s.rowVersion=@C_SwapVersion)
        THROW 50001,N'تغيرت حالة الطلب أو المعاملة؛ حدّث الصفحة.',1;
    IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapRequestStatus WHERE housingSwapRequestStatusID=8
        AND IsClosed=1 AND housingSwapRequestStatusActive=1 AND (IdaraID IS NULL OR IdaraID=@C_Idara))
       OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwapStatus WHERE housingSwapStatusID=6
        AND IsClosed=1 AND housingSwapStatusActive=1 AND (IdaraID IS NULL OR IdaraID=@C_Idara))
        THROW 50002,N'حالات الإلغاء غير معرفة أو غير نشطة.',1;
    DECLARE @C_Parties TABLE(ID BIGINT PRIMARY KEY);
    DECLARE @C_Reservations TABLE(ID BIGINT PRIMARY KEY);
    DECLARE @C_Prep TABLE(ID BIGINT PRIMARY KEY,PartyID BIGINT);
    INSERT @C_Parties SELECT d.housingSwapDetailsID FROM Housing.HousingSwapDetails d WITH (UPDLOCK,HOLDLOCK)
        WHERE d.housingSwapID_FK=@C_Swap;
    INSERT @C_Reservations SELECT b.housingSwapBuildingReservationID FROM Housing.HousingSwapBuildingReservation b WITH (UPDLOCK,HOLDLOCK)
        WHERE b.housingSwapID_FK=@C_Swap;
    IF (SELECT COUNT(*) FROM @C_Parties)<>@C_PartyCount OR (SELECT COUNT(*) FROM @C_Reservations)<>2
        THROW 50001,N'عدد الأطراف أو الحجوزات غير متسق.',1;
    IF EXISTS(SELECT 1 FROM @C_Parties p JOIN Housing.HousingSwapDetails d ON d.housingSwapDetailsID=p.ID
        WHERE d.IsReleased<>0 OR d.IdaraID IS NULL OR d.IdaraID<>@C_Idara
          OR d.financialApprovalActionID_FK IS NOT NULL OR d.finalExitActionID_FK IS NOT NULL
          OR d.newAllocationActionID_FK IS NOT NULL OR d.newOccupancyActionID_FK IS NOT NULL)
       OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwapDetails d WHERE d.housingSwapID_FK=@C_Swap
          AND d.housingSwapRequestID_FK=@ActionID AND d.residentInfoID_FK=@C_R1 AND d.fromBuildingDetailsID_FK=@C_B1
          AND d.toBuildingDetailsID_FK=@C_B2 AND d.rootActionID_FK=@C_Root1 AND d.oldOccupancyActionID_FK=@C_Occ1)
       OR (@C_Type=2 AND NOT EXISTS(SELECT 1 FROM Housing.HousingSwapDetails d WHERE d.housingSwapID_FK=@C_Swap
          AND d.housingSwapRequestID_FK IS NULL AND d.residentInfoID_FK=@C_R2 AND d.fromBuildingDetailsID_FK=@C_B2
          AND d.toBuildingDetailsID_FK=@C_B1 AND d.rootActionID_FK=@C_Root2 AND d.oldOccupancyActionID_FK=@C_Occ2))
        THROW 50001,N'بيانات الأطراف غير متسقة أو بدأ تنفيذ التبديل.',1;
    IF EXISTS(SELECT 1 FROM @C_Reservations x JOIN Housing.HousingSwapBuildingReservation b ON b.housingSwapBuildingReservationID=x.ID
          WHERE b.IsReleased<>0 OR b.IdaraID IS NULL OR b.IdaraID<>@C_Idara OR b.buildingDetailsID_FK NOT IN (@C_B1,@C_B2))
       OR (SELECT COUNT(DISTINCT b.buildingDetailsID_FK) FROM @C_Reservations x
           JOIN Housing.HousingSwapBuildingReservation b ON b.housingSwapBuildingReservationID=x.ID)<>2
        THROW 50001,N'حجوزات المنزلين غير متسقة.',1;
    INSERT @C_Prep SELECT f.housingSwapFinancialPreparationID,f.housingSwapDetailsID_FK
       FROM Housing.HousingSwapFinancialPreparation f WITH (UPDLOCK,HOLDLOCK) JOIN @C_Parties p ON p.ID=f.housingSwapDetailsID_FK;
    IF (SELECT COUNT(*) FROM @C_Prep)<>@C_PartyCount OR (SELECT COUNT(DISTINCT PartyID) FROM @C_Prep)<>@C_PartyCount
       OR EXISTS(SELECT 1 FROM @C_Prep x JOIN Housing.HousingSwapFinancialPreparation f ON f.housingSwapFinancialPreparationID=x.ID
           WHERE f.PreparationVersion<>1 OR f.PreparationStatus<>1 OR f.IsClosed<>0 OR f.IdaraID<>@C_Idara
             OR f.FinancialCutoffDate IS NOT NULL OR f.preparedAt IS NOT NULL OR f.preparedBy IS NOT NULL OR f.ExitRequestActionID_FK IS NOT NULL)
        THROW 50001,N'لا يسمح بالإلغاء الأولي بعد بدء التحضير المالي.',1;
    -- Fail closed even for inactive/historical effect rows: compensation policy belongs to 08.5.
    IF EXISTS(SELECT 1 FROM Housing.HousingSwapMeterRead m WITH (UPDLOCK,HOLDLOCK) JOIN @C_Reservations r ON r.ID=m.housingSwapBuildingReservationID_FK)
       OR EXISTS(SELECT 1 FROM Housing.HousingSwapBillLink b WITH (UPDLOCK,HOLDLOCK) JOIN @C_Prep p ON p.ID=b.housingSwapFinancialPreparationID_FK)
       OR EXISTS(SELECT 1 FROM Housing.HousingSwapExemptionClosure e WITH (UPDLOCK,HOLDLOCK) JOIN @C_Prep p ON p.ID=e.housingSwapFinancialPreparationID_FK)
        THROW 50001,N'توجد قراءات أو آثار مالية؛ يلزم مسار الإلغاء المالي.',1;
    -- ExemptionPaymentLink and PeriodicReadEffect require a BillLink by trusted FK;
    -- absence of every BillLink above excludes these effects in this scope.
    -- No changes to occupancy, bills, payments, readings, exemptions or original approval.
    UPDATE f SET PreparationStatus=5,IsClosed=1,closedAt=@C_Now,closeReason=@Notes
      FROM Housing.HousingSwapFinancialPreparation f JOIN @C_Prep p ON p.ID=f.housingSwapFinancialPreparationID;
    IF @@ROWCOUNT<>@C_PartyCount THROW 50002,N'تعذر إغلاق مسودات التحضير.',1;
    UPDATE d SET IsReleased=1,releasedAt=@C_Now FROM Housing.HousingSwapDetails d JOIN @C_Parties p ON p.ID=d.housingSwapDetailsID;
    IF @@ROWCOUNT<>@C_PartyCount THROW 50002,N'تعذر تحرير الأطراف.',1;
    UPDATE b SET IsReleased=1,releasedAt=@C_Now,releaseReason=@Notes
      FROM Housing.HousingSwapBuildingReservation b JOIN @C_Reservations r ON r.ID=b.housingSwapBuildingReservationID;
    IF @@ROWCOUNT<>2 THROW 50002,N'تعذر تحرير المنزلين.',1;
    UPDATE Housing.HousingSwap SET housingSwapStatusID_FK=6,IsClosed=1,closedAt=@C_Now,closeReason=@Notes
      WHERE housingSwapID=@C_Swap AND rowVersion=@C_SwapVersion AND IsClosed=0 AND housingSwapStatusID_FK=1;
    IF @@ROWCOUNT<>1 THROW 50002,N'تعذر إغلاق معاملة التبديل.',1;
    UPDATE Housing.HousingSwapRequest SET housingSwapRequestStatusID_FK=8,IsClosed=1,closedAt=@C_Now,closeReason=@Notes
      WHERE housingSwapRequestID=@ActionID AND rowVersion=@C_ReqVersion AND IsClosed=0 AND housingSwapRequestStatusID_FK=5;
    IF @@ROWCOUNT<>1 THROW 50002,N'تعذر إغلاق طلب التبديل.',1;
    INSERT Housing.HousingSwapRequestHistory(housingSwapRequestID_FK,previousStatusID_FK,newStatusID_FK,performedByUsersID_FK,
      reason,relatedActionID_FK,IdaraID,entryDate,entryData,hostName)
      VALUES(@ActionID,5,8,@C_User,@Notes,@C_Occ1,@C_Idara,@C_Now,@entryData,@hostName);
    SET @C_Audit=(SELECT @ActionID AS housingSwapRequestID,@C_Swap AS housingSwapID,@C_Idara AS IdaraID,
        @C_PartyCount AS ReleasedParties,2 AS ReleasedHomes,@Notes AS reason FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
    INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes)
       VALUES(N'[Housing].[HousingSwap]',@Action,@C_Swap,@entryData,@C_Audit);
    SELECT 1 AS IsSuccessful,N'تم إلغاء التبديل وتحرير الحجوزات بنجاح' AS Message_;
    END
END;
*/
