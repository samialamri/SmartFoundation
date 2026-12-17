-- HousingSwap SQL compile-only rehearsal. Generated from 8 scoped procedures + page-only CRUD patch.
-- No procedures are executed; DDL is rolled back. Do not run on production.
-- Organization baseline: eb3932bc71caf71161502186da332d0f32a3a8db; CRUD blob: e2e147cc5bf507c7309dce6c0d589533501eba01.
-- EDIT the explicit expected name ONLY to match an isolated restored TEST database.
SET NOCOUNT ON;
IF @@TRANCOUNT<>0 THROW 51000,N'توجد معاملة مفتوحة؛ استخدم جلسة اختبار مستقلة.',1;
DECLARE @ExpectedTestDatabase sysname=N'DATACORE_HousingSwap_TEST';
IF DB_NAME()<>@ExpectedTestDatabase OR DB_NAME() NOT LIKE N'DATACORE%TEST%' OR DB_NAME()=N'DATACORE'
 THROW 51000,N'الفحص مخصص لقاعدة اختبار معزولة فقط.',1;
SET XACT_ABORT ON;
DECLARE @CurrentObject sysname=N'PRECHECK';
BEGIN TRY
 BEGIN TRANSACTION;
 SET @CurrentObject=N'Housing.HousingSwapFinancialPreparation';
 IF COL_LENGTH(N'Housing.HousingSwapFinancialPreparation',N'ClaimSnapshotHash') IS NOT NULL OR COL_LENGTH(N'Housing.HousingSwapFinancialPreparation',N'ClaimSnapshotVersion') IS NOT NULL
  THROW 51000,N'أعمدة البصمة موجودة مسبقاً؛ تحقق من نسخة الاختبار.',1;
 EXEC sys.sp_executesql N'ALTER TABLE Housing.HousingSwapFinancialPreparation ADD
 ClaimSnapshotHash BINARY(32) NULL,
 ClaimSnapshotVersion TINYINT NULL;
ALTER TABLE Housing.HousingSwapFinancialPreparation ADD CONSTRAINT CK_HSFP_ClaimSnapshot
 CHECK ((ClaimSnapshotHash IS NULL AND ClaimSnapshotVersion IS NULL)
 OR (ClaimSnapshotHash IS NOT NULL AND ClaimSnapshotVersion IS NOT NULL AND ClaimSnapshotVersion=1));';
 -- 01_SQL/HousingSwapPreparationSP_ApprovalContext.sql | blob c6a08f021c278e33dab3fc126fcf376a114fe9a2
 SET @CurrentObject=N'Housing.HousingSwapPreparationSP';
 EXEC sys.sp_executesql N'-- DRAFT: source candidate only. Do not run directly; use eventual guarded deployment.
-- Source: eb3932bc71caf71161502186da332d0f32a3a8db / blob 3d64f64d9ffcc209f9a5b792fbe8a23b1d232575
CREATE OR ALTER PROCEDURE [Housing].[HousingSwapPreparationSP]
    @Action NVARCHAR(200), @ActionID BIGINT=NULL,
    @VacantTargetBuildingID BIGINT=NULL, @RowVersionToken NVARCHAR(100)=NULL,
    @SwapRowVersionToken NVARCHAR(100)=NULL, @Notes NVARCHAR(1000)=NULL,
    @idaraID_FK NVARCHAR(10)=NULL, @entryData NVARCHAR(20)=NULL, @hostName NVARCHAR(200)=NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @@TRANCOUNT<>1 OR XACT_STATE()<>1
        THROW 50001,N''تتطلب العملية معاملة بوابة النظام.'',1;
    IF @Action IS NULL OR @Action NOT IN(N''RESERVEHOUSINGSWAP'',N''CANCELHOUSINGSWAP'')
        THROW 50001,N''العملية غير مسجلة.'',1;
    DECLARE @GateUser BIGINT=TRY_CONVERT(BIGINT,@entryData),@GateIdara INT=TRY_CONVERT(INT,@idaraID_FK);
    IF @GateUser IS NULL OR @GateUser<=0 OR @GateIdara IS NULL OR @GateIdara<=0
        THROW 50001,N''بيانات المستخدم أو الإدارة غير صحيحة.'',1;
    IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UsersDetails ud ON ud.usersID_FK=u.usersID
                  WHERE u.usersID=@GateUser AND u.usersActive=1 AND ud.userActive=1 AND ud.IdaraID=@GateIdara)
        THROW 50001,N''المستخدم لا يتبع للإدارة الحالية.'',1;
    IF NOT EXISTS(SELECT 1 FROM dbo.V_GetListUserPermission v
         JOIN dbo.ft_UserPagePermissions(@GateUser,N''HousingSwapRequest'') p ON p.permissionTypeName_E=v.permissionTypeName_E
         WHERE v.userID=@GateUser AND v.menuName_E=N''HousingSwapRequest'' AND v.permissionTypeName_E=@Action
           AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK=@GateIdara)
           AND CAST(v.permissionStartDate AS DATE)<=CAST(GETDATE() AS DATE)
           AND (v.permissionEndDate IS NULL OR CAST(v.permissionEndDate AS DATE)>CAST(GETDATE() AS DATE)))
        THROW 50001,N''عفوا لاتملك صلاحية لهذه العملية.'',1;
    IF @Action=N''RESERVEHOUSINGSWAP''
    BEGIN
    DECLARE @Idara INT=TRY_CONVERT(INT,@idaraID_FK), @UserID BIGINT=TRY_CONVERT(BIGINT,@entryData),
            @Expected BINARY(8)=TRY_CONVERT(BINARY(8),@RowVersionToken,1), @Now DATETIME=GETDATE();
    IF @Idara IS NULL OR @Idara<=0 OR @UserID IS NULL OR @UserID<=0 OR @ActionID IS NULL OR @ActionID<=0
       OR @Expected IS NULL OR LEN(@RowVersionToken)<>18
        THROW 50001,N''بيانات الطلب أو المستخدم أو الإدارة أو نسخة السجل غير صحيحة.'',1;
    DECLARE @Type INT,@R1 BIGINT,@R2 BIGINT,@H1 BIGINT,@H2 BIGINT,@Root1 BIGINT,@Root2 BIGINT,@Occ1 BIGINT,@Occ2 BIGINT,
            @SwapID BIGINT,@LockResult INT,@LockName NVARCHAR(255),@ID BIGINT,@Group INT,@Count INT;
    DECLARE @Parties TABLE(PartyNo INT PRIMARY KEY,ResidentID BIGINT NOT NULL UNIQUE,RootID BIGINT NOT NULL,OccID BIGINT NOT NULL,FromHome BIGINT NOT NULL,ToHome BIGINT NOT NULL,StartDate DATE NULL);
    DECLARE @Locks TABLE(GroupNo INT NOT NULL,EntityID BIGINT NOT NULL,PRIMARY KEY(GroupNo,EntityID));
    DECLARE @Details TABLE(DetailID BIGINT PRIMARY KEY,ResidentID BIGINT NOT NULL UNIQUE);
    BEGIN TRY
        -- Gateway owns the transaction.
        IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UsersDetails ud ON ud.usersID_FK=u.usersID
             WHERE u.usersID=@UserID AND u.usersActive=1 AND ud.userActive=1 AND ud.IdaraID=@Idara)
            THROW 50001,N''المستخدم لا يتبع للإدارة الحالية.'',1;
        -- Shared authorization gate above.
        EXEC @LockResult=sys.sp_getapplock @Resource=N''Housing.HousingSwapRequest:Participants'',@LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=10000;
        IF @LockResult<0 THROW 50001,N''تعذر قفل طلبات التبديل.'',1;
        SELECT @Type=r.housingSwapTypeID_FK,@R1=r.residentInfoID_FK,@R2=r.secondResidentInfoID_FK,
               @H1=r.sourceBuildingDetailsID_FK,@H2=r.secondBuildingDetailsID_FK,
               @Root1=r.rootActionID_FK,@Root2=r.secondRootActionID_FK,
               @Occ1=r.sourceOccupancyActionID_FK,@Occ2=r.secondOccupancyActionID_FK
        FROM Housing.HousingSwapRequest r
        WHERE r.housingSwapRequestID=@ActionID AND r.IdaraID=@Idara AND r.IsClosed=0
          AND r.housingSwapRequestStatusID_FK=3 AND r.rowVersion=@Expected
          AND r.approvedByUsersID_FK IS NOT NULL AND r.approvedAt IS NOT NULL AND r.decisionDate IS NOT NULL;
        IF @Type IS NULL OR @Type NOT IN(1,2) THROW 50001,N''الطلب غير معتمد أو تغيرت بياناته.'',1;
        IF @Type=1 SET @H2=@VacantTargetBuildingID;
        IF @H2 IS NULL OR @H2<=0 OR @H1=@H2 OR (@Type=2 AND @VacantTargetBuildingID IS NOT NULL)
            THROW 50001,N''وجهة التبديل غير صحيحة.'',1;
        IF @Type=2 AND (@R2 IS NULL OR @Root2 IS NULL OR @Occ2 IS NULL OR @R1=@R2 OR @Root1=@Root2 OR @Occ1=@Occ2)
            THROW 50001,N''بيانات الطرف الثاني غير صحيحة.'',1;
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
            SET @LockName=CASE @Group WHEN 1 THEN CONCAT(N''Housing.ResidentHousing:'',@ID)
                WHEN 2 THEN CONCAT(N''Housing.Occupancy:'',@Idara,N'':'',@ID)
                ELSE CONCAT(N''Housing.ResidentOccupancy:'',@ID) END;
            EXEC @LockResult=sys.sp_getapplock @Resource=@LockName,@LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=10000;
            IF @LockResult<0 THROW 50001,N''تعذر قفل أحد الأطراف أو المنازل؛ أعد المحاولة.'',1;
            DELETE @Locks WHERE GroupNo=@Group AND EntityID=@ID;
        END;
        IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapRequest WITH(UPDLOCK,HOLDLOCK)
            WHERE housingSwapRequestID=@ActionID AND IdaraID=@Idara AND rowVersion=@Expected AND IsClosed=0 AND housingSwapRequestStatusID_FK=3)
            THROW 50001,N''تغير الطلب أثناء الحصول على الأقفال.'',1;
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
        ) THROW 50001,N''يوجد طلب نقل معلق أو غير محسوم لأحد أطراف التبديل.'',1;
        IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapStatus WHERE housingSwapStatusID=1 AND IsClosed=0 AND housingSwapStatusActive=1 AND (IdaraID IS NULL OR IdaraID=@Idara))
            OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwapRequestStatus WHERE housingSwapRequestStatusID=5 AND IsClosed=0 AND housingSwapRequestStatusActive=1 AND (IdaraID IS NULL OR IdaraID=@Idara))
            THROW 50001,N''حالات الحجز غير متاحة.'',1;
        IF (SELECT COUNT_BIG(*) FROM Housing.BuildingDetails WHERE buildingDetailsID IN(@H1,@H2) AND IdaraId_FK=@Idara AND buildingDetailsActive=1)<>2
            THROW 50001,N''أحد المنزلين غير نشط أو خارج الإدارة.'',1;
        UPDATE p SET StartDate=q.StartDate
        FROM @Parties p CROSS APPLY(
            SELECT MIN(TRY_CONVERT(DATE,w.OccupentDate)) StartDate,COUNT_BIG(*) Cnt
            FROM Housing.V_Occupant w JOIN Housing.ResidentInfo ri ON ri.residentInfoID=w.residentInfoID AND ri.residentInfoActive=1
            WHERE w.ActionID=p.RootID AND w.residentInfoID=p.ResidentID AND w.LastActionID=p.OccID
              AND w.buildingDetailsID=p.FromHome AND w.LastActionTypeID=2 AND w.IdaraId=@Idara
              AND w.LastActionIdaraID=@Idara AND w.ResidentIdaraID=@Idara AND w.ExitDate IS NULL
        )q WHERE q.Cnt=1;
        IF EXISTS(SELECT 1 FROM @Parties WHERE StartDate IS NULL OR StartDate>CAST(@Now AS DATE))
            THROW 50001,N''الإشغال الفعلي لا يطابق الطلب.'',1;
        IF EXISTS(SELECT 1 FROM Housing.V_Occupant w WHERE (w.buildingDetailsID IN(@H1,@H2) OR EXISTS(SELECT 1 FROM @Parties p WHERE p.ResidentID=w.residentInfoID))
            AND NOT EXISTS(SELECT 1 FROM @Parties p WHERE p.RootID=w.ActionID AND p.ResidentID=w.residentInfoID AND p.FromHome=w.buildingDetailsID AND p.OccID=w.LastActionID))
            THROW 50001,N''إشغال إضافي متعارض.'',1;
        IF @Type=1 AND NOT EXISTS(SELECT 1 FROM Housing.V_GetGeneralListForBuilding WHERE buildingDetailsID=@H2 AND BuildingIdaraID=@Idara AND buildingDetailsActive=1 AND LastActionTypeID=5)
            THROW 50001,N''المنزل الشاغر غير جاهز.'',1;
        IF EXISTS(SELECT 1 FROM Housing.V_WaitingList w WHERE w.LastActionTypeID IN(38,40,45,46,47,57,58)
            AND (w.buildingDetailsID IN(@H1,@H2) OR EXISTS(SELECT 1 FROM @Parties p WHERE p.ResidentID=w.residentInfoID)))
            THROW 50001,N''توجد إجراءات إسكان أو إخلاء متعارضة.'',1;
        IF EXISTS(SELECT 1 FROM Housing.HousingSwapRequest r WHERE r.IsClosed=0 AND r.housingSwapRequestID<>@ActionID
            AND EXISTS(SELECT 1 FROM @Parties p WHERE p.ResidentID=r.residentInfoID_FK OR p.ResidentID=r.secondResidentInfoID_FK))
            THROW 50001,N''يوجد طلب تبديل آخر نشط.'',1;
        IF EXISTS(SELECT 1 FROM Housing.HousingSwap WITH(UPDLOCK,HOLDLOCK) WHERE housingSwapRequestID_FK=@ActionID AND IsClosed=0)
            OR EXISTS(SELECT 1 FROM Housing.HousingSwapDetails d WITH(UPDLOCK,HOLDLOCK) JOIN @Parties p ON p.ResidentID=d.residentInfoID_FK WHERE d.IsReleased=0)
            OR EXISTS(SELECT 1 FROM Housing.HousingSwapBuildingReservation WITH(UPDLOCK,HOLDLOCK) WHERE buildingDetailsID_FK IN(@H1,@H2) AND IsReleased=0)
            THROW 50001,N''يوجد حجز نشط متعارض.'',1;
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
        IF @@ROWCOUNT<>1 THROW 50002,N''فشل تحديث حالة الطلب.'',1;
        INSERT Housing.HousingSwapRequestHistory(housingSwapRequestID_FK,previousStatusID_FK,newStatusID_FK,performedByUsersID_FK,reason,relatedActionID_FK,IdaraID,entryDate,entryData,hostName)
        VALUES(@ActionID,3,5,@UserID,N''حجز للتبديل'',@Occ1,@Idara,@Now,@entryData,@hostName);
        INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes)
        VALUES(N''[Housing].[HousingSwap]'',@Action,@SwapID,@entryData,N''تم حجز الأطراف والمنزلين للتبديل.'');
        SET @Count=CASE WHEN @Type=1 THEN 1 ELSE 2 END;
        IF (SELECT COUNT(*) FROM Housing.HousingSwapDetails WHERE housingSwapID_FK=@SwapID AND IsReleased=0)<>@Count
            OR (SELECT COUNT(*) FROM Housing.HousingSwapBuildingReservation WHERE housingSwapID_FK=@SwapID AND IsReleased=0)<>2
            OR (SELECT COUNT(*) FROM Housing.HousingSwapFinancialPreparation f JOIN @Details d ON d.DetailID=f.housingSwapDetailsID_FK WHERE f.IsClosed=0 AND f.PreparationStatus=1 AND f.FinancialCutoffDate IS NULL)<>@Count
            THROW 50002,N''لم تكتمل بنية الحجز.'',1;
        SELECT 1 AS IsSuccessful,N''تم حجز التبديل بنجاح'' AS Message_;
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
        THROW 50001,N''بيانات الطلب أو الإدارة أو المستخدم غير صحيحة.'',1;
    IF @C_ReqVersion IS NULL OR @C_SwapVersion IS NULL OR ISNULL(LEN(@RowVersionToken),0)<>18
       OR ISNULL(LEN(@SwapRowVersionToken),0)<>18
        THROW 50001,N''نسخة بيانات الطلب أو المعاملة غير صحيحة.'',1;
    IF NULLIF(LTRIM(RTRIM(@Notes)),N'''') IS NULL
        THROW 50001,N''سبب إلغاء التبديل مطلوب.'',1;
    IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UsersDetails ud ON ud.usersID_FK=u.usersID
       WHERE u.usersID=@C_User AND u.usersActive=1 AND ud.userActive=1 AND ud.IdaraID=@C_Idara)
        THROW 50001,N''المستخدم لا يتبع للإدارة الحالية.'',1;
    -- Shared authorization gate above.
    EXEC @C_LockResult=sys.sp_getapplock @Resource=N''Housing.HousingSwapRequest:Participants'',
         @LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=10000;
    IF @C_LockResult<0 THROW 50001,N''تجري معالجة طلب تبديل آخر؛ يرجى إعادة المحاولة.'',1;
    SELECT @C_Type=r.housingSwapTypeID_FK,@C_R1=r.residentInfoID_FK,@C_R2=r.secondResidentInfoID_FK,
           @C_B1=r.sourceBuildingDetailsID_FK,@C_B2=r.secondBuildingDetailsID_FK,
           @C_Root1=r.rootActionID_FK,@C_Root2=r.secondRootActionID_FK,
           @C_Occ1=r.sourceOccupancyActionID_FK,@C_Occ2=r.secondOccupancyActionID_FK
    FROM Housing.HousingSwapRequest r WITH (READCOMMITTEDLOCK)
    WHERE r.housingSwapRequestID=@ActionID AND r.IdaraID=@C_Idara AND r.IsClosed=0
      AND r.housingSwapRequestStatusID_FK=5 AND r.rowVersion=@C_ReqVersion;
    IF @C_R1 IS NULL OR @C_Type NOT IN (1,2)
        THROW 50001,N''الطلب غير مؤهل للإلغاء أو تغيرت بياناته؛ حدّث الصفحة.'',1;
    SELECT @C_Swap=s.housingSwapID FROM Housing.HousingSwap s WITH (READCOMMITTEDLOCK)
    WHERE s.housingSwapRequestID_FK=@ActionID AND s.IdaraID=@C_Idara AND s.IsClosed=0
      AND s.housingSwapStatusID_FK=1 AND s.housingSwapTypeID_FK=@C_Type AND s.rowVersion=@C_SwapVersion;
    IF @C_Swap IS NULL THROW 50001,N''المعاملة ليست في مرحلة الحجز الأولي أو تغيرت بياناتها.'',1;
    SET @C_PartyCount=CASE WHEN @C_Type=1 THEN 1 ELSE 2 END;
    IF @C_Type=1
        SELECT @C_B2=d.toBuildingDetailsID_FK FROM Housing.HousingSwapDetails d WITH (READCOMMITTEDLOCK)
        WHERE d.housingSwapID_FK=@C_Swap AND d.residentInfoID_FK=@C_R1 AND d.IsReleased=0;
    IF @C_B1 IS NULL OR @C_B2 IS NULL OR @C_B1=@C_B2 OR (@C_Type=2 AND (@C_R2 IS NULL OR @C_R2=@C_R1))
        THROW 50001,N''بيانات أطراف الحجز غير متسقة.'',1;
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
        SET @C_Resource=CONCAT(N''Housing.ResidentHousing:'',@C_Key);
        EXEC @C_LockResult=sys.sp_getapplock @Resource=@C_Resource,@LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=10000;
        IF @C_LockResult<0 THROW 50001,N''تجري معالجة أخرى للمستفيد.'',1;
        DELETE @C_Locks WHERE ID=@C_Key;
    END;
    INSERT @C_Locks SELECT ID FROM @C_Homes;
    WHILE EXISTS(SELECT 1 FROM @C_Locks)
    BEGIN
        SELECT @C_Key=MIN(ID) FROM @C_Locks;
        SET @C_Resource=CONCAT(N''Housing.Occupancy:'',@C_Idara,N'':'',@C_Key);
        EXEC @C_LockResult=sys.sp_getapplock @Resource=@C_Resource,@LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=10000;
        IF @C_LockResult<0 THROW 50001,N''تجري معالجة أخرى للمنزل.'',1;
        DELETE @C_Locks WHERE ID=@C_Key;
    END;
    INSERT @C_Locks SELECT ID FROM @C_Residents;
    WHILE EXISTS(SELECT 1 FROM @C_Locks)
    BEGIN
        SELECT @C_Key=MIN(ID) FROM @C_Locks;
        SET @C_Resource=CONCAT(N''Housing.ResidentOccupancy:'',@C_Key);
        EXEC @C_LockResult=sys.sp_getapplock @Resource=@C_Resource,@LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=10000;
        IF @C_LockResult<0 THROW 50001,N''تجري معالجة إشغال أخرى للمستفيد.'',1;
        DELETE @C_Locks WHERE ID=@C_Key;
    END;
    -- Revalidate after locks, then retain row/range locks until the transaction ends.
    IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapRequest r WITH (UPDLOCK,HOLDLOCK)
        WHERE r.housingSwapRequestID=@ActionID AND r.IdaraID=@C_Idara AND r.IsClosed=0
          AND r.housingSwapRequestStatusID_FK=5 AND r.rowVersion=@C_ReqVersion)
       OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwap s WITH (UPDLOCK,HOLDLOCK)
        WHERE s.housingSwapID=@C_Swap AND s.housingSwapRequestID_FK=@ActionID AND s.IdaraID=@C_Idara
          AND s.IsClosed=0 AND s.housingSwapStatusID_FK=1 AND s.rowVersion=@C_SwapVersion)
        THROW 50001,N''تغيرت حالة الطلب أو المعاملة؛ حدّث الصفحة.'',1;
    IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapRequestStatus WHERE housingSwapRequestStatusID=8
        AND IsClosed=1 AND housingSwapRequestStatusActive=1 AND (IdaraID IS NULL OR IdaraID=@C_Idara))
       OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwapStatus WHERE housingSwapStatusID=6
        AND IsClosed=1 AND housingSwapStatusActive=1 AND (IdaraID IS NULL OR IdaraID=@C_Idara))
        THROW 50002,N''حالات الإلغاء غير معرفة أو غير نشطة.'',1;
    DECLARE @C_Parties TABLE(ID BIGINT PRIMARY KEY);
    DECLARE @C_Reservations TABLE(ID BIGINT PRIMARY KEY);
    DECLARE @C_Prep TABLE(ID BIGINT PRIMARY KEY,PartyID BIGINT);
    INSERT @C_Parties SELECT d.housingSwapDetailsID FROM Housing.HousingSwapDetails d WITH (UPDLOCK,HOLDLOCK)
        WHERE d.housingSwapID_FK=@C_Swap;
    INSERT @C_Reservations SELECT b.housingSwapBuildingReservationID FROM Housing.HousingSwapBuildingReservation b WITH (UPDLOCK,HOLDLOCK)
        WHERE b.housingSwapID_FK=@C_Swap;
    IF (SELECT COUNT(*) FROM @C_Parties)<>@C_PartyCount OR (SELECT COUNT(*) FROM @C_Reservations)<>2
        THROW 50001,N''عدد الأطراف أو الحجوزات غير متسق.'',1;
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
        THROW 50001,N''بيانات الأطراف غير متسقة أو بدأ تنفيذ التبديل.'',1;
    IF EXISTS(SELECT 1 FROM @C_Reservations x JOIN Housing.HousingSwapBuildingReservation b ON b.housingSwapBuildingReservationID=x.ID
          WHERE b.IsReleased<>0 OR b.IdaraID IS NULL OR b.IdaraID<>@C_Idara OR b.buildingDetailsID_FK NOT IN (@C_B1,@C_B2))
       OR (SELECT COUNT(DISTINCT b.buildingDetailsID_FK) FROM @C_Reservations x
           JOIN Housing.HousingSwapBuildingReservation b ON b.housingSwapBuildingReservationID=x.ID)<>2
        THROW 50001,N''حجوزات المنزلين غير متسقة.'',1;
    INSERT @C_Prep SELECT f.housingSwapFinancialPreparationID,f.housingSwapDetailsID_FK
       FROM Housing.HousingSwapFinancialPreparation f WITH (UPDLOCK,HOLDLOCK) JOIN @C_Parties p ON p.ID=f.housingSwapDetailsID_FK;
    IF (SELECT COUNT(*) FROM @C_Prep)<>@C_PartyCount OR (SELECT COUNT(DISTINCT PartyID) FROM @C_Prep)<>@C_PartyCount
       OR EXISTS(SELECT 1 FROM @C_Prep x JOIN Housing.HousingSwapFinancialPreparation f ON f.housingSwapFinancialPreparationID=x.ID
           WHERE f.PreparationVersion<>1 OR f.PreparationStatus<>1 OR f.IsClosed<>0 OR f.IdaraID<>@C_Idara
             OR f.FinancialCutoffDate IS NOT NULL OR f.preparedAt IS NOT NULL OR f.preparedBy IS NOT NULL OR f.ExitRequestActionID_FK IS NOT NULL)
        THROW 50001,N''لا يسمح بالإلغاء الأولي بعد بدء التحضير المالي.'',1;
    -- Fail closed even for inactive/historical effect rows: compensation policy belongs to 08.5.
    IF EXISTS(SELECT 1 FROM Housing.HousingSwapMeterRead m WITH (UPDLOCK,HOLDLOCK) JOIN @C_Reservations r ON r.ID=m.housingSwapBuildingReservationID_FK)
       OR EXISTS(SELECT 1 FROM Housing.HousingSwapBillLink b WITH (UPDLOCK,HOLDLOCK) JOIN @C_Prep p ON p.ID=b.housingSwapFinancialPreparationID_FK)
       OR EXISTS(SELECT 1 FROM Housing.HousingSwapExemptionClosure e WITH (UPDLOCK,HOLDLOCK) JOIN @C_Prep p ON p.ID=e.housingSwapFinancialPreparationID_FK)
        THROW 50001,N''توجد قراءات أو آثار مالية؛ يلزم مسار الإلغاء المالي.'',1;
    -- ExemptionPaymentLink and PeriodicReadEffect require a BillLink by trusted FK;
    -- absence of every BillLink above excludes these effects in this scope.
    -- No changes to occupancy, bills, payments, readings, exemptions or original approval.
    UPDATE f SET PreparationStatus=5,IsClosed=1,closedAt=@C_Now,closeReason=@Notes
      FROM Housing.HousingSwapFinancialPreparation f JOIN @C_Prep p ON p.ID=f.housingSwapFinancialPreparationID;
    IF @@ROWCOUNT<>@C_PartyCount THROW 50002,N''تعذر إغلاق مسودات التحضير.'',1;
    UPDATE d SET IsReleased=1,releasedAt=@C_Now FROM Housing.HousingSwapDetails d JOIN @C_Parties p ON p.ID=d.housingSwapDetailsID;
    IF @@ROWCOUNT<>@C_PartyCount THROW 50002,N''تعذر تحرير الأطراف.'',1;
    UPDATE b SET IsReleased=1,releasedAt=@C_Now,releaseReason=@Notes
      FROM Housing.HousingSwapBuildingReservation b JOIN @C_Reservations r ON r.ID=b.housingSwapBuildingReservationID;
    IF @@ROWCOUNT<>2 THROW 50002,N''تعذر تحرير المنزلين.'',1;
    UPDATE Housing.HousingSwap SET housingSwapStatusID_FK=6,IsClosed=1,closedAt=@C_Now,closeReason=@Notes
      WHERE housingSwapID=@C_Swap AND rowVersion=@C_SwapVersion AND IsClosed=0 AND housingSwapStatusID_FK=1;
    IF @@ROWCOUNT<>1 THROW 50002,N''تعذر إغلاق معاملة التبديل.'',1;
    UPDATE Housing.HousingSwapRequest SET housingSwapRequestStatusID_FK=8,IsClosed=1,closedAt=@C_Now,closeReason=@Notes
      WHERE housingSwapRequestID=@ActionID AND rowVersion=@C_ReqVersion AND IsClosed=0 AND housingSwapRequestStatusID_FK=5;
    IF @@ROWCOUNT<>1 THROW 50002,N''تعذر إغلاق طلب التبديل.'',1;
    INSERT Housing.HousingSwapRequestHistory(housingSwapRequestID_FK,previousStatusID_FK,newStatusID_FK,performedByUsersID_FK,
      reason,relatedActionID_FK,IdaraID,entryDate,entryData,hostName)
      VALUES(@ActionID,5,8,@C_User,@Notes,@C_Occ1,@C_Idara,@C_Now,@entryData,@hostName);
    SET @C_Audit=(SELECT @ActionID AS housingSwapRequestID,@C_Swap AS housingSwapID,@C_Idara AS IdaraID,
        @C_PartyCount AS ReleasedParties,2 AS ReleasedHomes,@Notes AS reason FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
    INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes)
       VALUES(N''[Housing].[HousingSwap]'',@Action,@C_Swap,@entryData,@C_Audit);
    SELECT 1 AS IsSuccessful,N''تم إلغاء التبديل وتحرير الحجوزات بنجاح'' AS Message_;
    END
END;';
 PRINT N'DEFINITION_ACCEPTED: Housing.HousingSwapPreparationSP';
 -- 01_SQL/HousingSwapMeterReadSP.draft.sql | blob 7ba6086d5bb64e9fa52249fc5f935169c5775f20
 SET @CurrentObject=N'Housing.HousingSwapMeterReadSP';
 EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE [Housing].[HousingSwapMeterReadSP]
(
      @Action NVARCHAR(200)
    , @ActionID BIGINT = NULL
    , @ReservationID BIGINT = NULL
    , @meterID BIGINT = NULL
    , @NewMeterReadValue NVARCHAR(1000) = NULL
    , @RowVersionToken NVARCHAR(100) = NULL
    , @SwapRowVersionToken NVARCHAR(100) = NULL
    , @MeterReadRowVersionToken NVARCHAR(100) = NULL
    , @Notes NVARCHAR(1000) = NULL
    , @idaraID_FK NVARCHAR(10) = NULL
    , @entryData NVARCHAR(20) = NULL
    , @hostName NVARCHAR(200) = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @@TRANCOUNT<>1 OR XACT_STATE()<>1
        THROW 50001,N''تتطلب العملية معاملة بوابة النظام.'',1;

    DECLARE @IdaraID INT=TRY_CONVERT(INT,@idaraID_FK),
            @ActorID BIGINT=TRY_CONVERT(BIGINT,@entryData),
            @ReadValue BIGINT=TRY_CONVERT(BIGINT,@NewMeterReadValue),
            @RequestRV BINARY(8)=TRY_CONVERT(BINARY(8),@RowVersionToken,1),
            @SwapRV BINARY(8)=TRY_CONVERT(BINARY(8),@SwapRowVersionToken,1),
            @ReadRV BINARY(8)=TRY_CONVERT(BINARY(8),@MeterReadRowVersionToken,1),
            @SwapID BIGINT,@BuildingID BIGINT,@ReservedAt DATETIME,
            @ReadID BIGINT,@BaselineID INT,@PriorBaselineID INT,@BaselineDate DATETIME,
            @PriorValue BIGINT,@PriorDate DATETIME2(3),@ApprovedAt DATETIME2(3),
            @ExitReadID INT,@OccupancyReadID INT,@CurrentRV BINARY(8),
            @MaxRead BIGINT,@NextVersion INT,@LockResult INT,
            @Now DATETIME2(3),@EffectiveDate DATE;
    IF @Action IS NULL OR @Action NOT IN(N''INSERTHOUSINGSWAPMETERREAD'',N''UPDATEHOUSINGSWAPMETERREAD'',N''APPROVEHOUSINGSWAPMETERREAD'')
        THROW 50001,N''نوع العملية المطلوبة غير معروف.'',1;
    IF @IdaraID IS NULL OR @IdaraID<=0 OR @ActorID IS NULL OR @ActorID<=0
        OR @ActionID IS NULL OR @ActionID<=0 OR @ReservationID IS NULL OR @ReservationID<=0 OR @meterID IS NULL OR @meterID<=0
        OR @RequestRV IS NULL OR @SwapRV IS NULL
        OR ISNULL(DATALENGTH(@RowVersionToken),0)<>36 OR ISNULL(DATALENGTH(@SwapRowVersionToken),0)<>36
        THROW 50001,N''بيانات طلب التبديل غير صحيحة.'',1;

    IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UsersDetails ud ON ud.usersID_FK=u.usersID
        WHERE u.usersID=@ActorID AND u.usersActive=1 AND ud.userActive=1 AND ud.IdaraID=@IdaraID)
        THROW 50001,N''المستخدم لا يتبع للإدارة الحالية.'',1;
    -- Candidate permissions, no grants or gateway registration in this file.
    IF NOT EXISTS(SELECT 1 FROM dbo.V_GetListUserPermission v
        JOIN dbo.ft_UserPagePermissions(@ActorID,N''HousingSwapRequest'') p ON p.permissionTypeName_E=v.permissionTypeName_E
        WHERE v.userID=@ActorID AND v.menuName_E=N''HousingSwapRequest'' AND v.permissionTypeName_E=@Action
        AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK=@IdaraID)
        AND CAST(v.permissionStartDate AS DATE)<=CAST(GETDATE() AS DATE)
        AND (v.permissionEndDate IS NULL OR CAST(v.permissionEndDate AS DATE)>CAST(GETDATE() AS DATE)))
        THROW 50001,N''عفوا لاتملك صلاحية لهذه العملية.'',1;

    EXEC @LockResult=sys.sp_getapplock @Resource=N''Housing.HousingSwapRequest:Participants'',
        @LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=10000;
    IF @LockResult<0 THROW 50001,N''تعذر قفل طلب التبديل.'',1;
    SELECT @SwapID=s.housingSwapID,@BuildingID=r.buildingDetailsID_FK,@ReservedAt=r.reservedAt
    FROM Housing.HousingSwapRequest q WITH(UPDLOCK,HOLDLOCK)
    JOIN Housing.HousingSwap s WITH(UPDLOCK,HOLDLOCK) ON s.housingSwapRequestID_FK=q.housingSwapRequestID
    JOIN Housing.HousingSwapBuildingReservation r WITH(UPDLOCK,HOLDLOCK) ON r.housingSwapID_FK=s.housingSwapID
    WHERE q.housingSwapRequestID=@ActionID AND q.IdaraID=@IdaraID AND q.IsClosed=0
      AND q.housingSwapRequestStatusID_FK=5 AND q.rowVersion=@RequestRV
      AND s.IdaraID=@IdaraID AND s.IsClosed=0 AND s.housingSwapStatusID_FK=1 AND s.rowVersion=@SwapRV
      AND r.housingSwapBuildingReservationID=@ReservationID AND r.IdaraID=@IdaraID AND r.IsReleased=0;
    IF @SwapID IS NULL THROW 50001,N''الحجز غير صالح أو تغيرت بياناته.'',1;
    SET @Now=SYSDATETIME();
    SET @EffectiveDate=CONVERT(DATE,@Now);
    IF @ReservedAt>@Now THROW 50001,N''تاريخ الحجز غير صحيح.'',1;

    -- Same consumption-meter eligibility as existing custody approval gate.
    SELECT @MaxRead=mt.meterMaxRead
    FROM Housing.Meter m WITH(UPDLOCK,HOLDLOCK)
    JOIN Housing.MeterType mt WITH(UPDLOCK,HOLDLOCK) ON mt.meterTypeID=m.meterTypeID_FK
    WHERE m.meterID=@meterID AND m.IdaraId_FK=@IdaraID AND m.meterActive=1
      AND (m.meterStartDate IS NULL OR CONVERT(DATE,m.meterStartDate)<=@EffectiveDate)
      AND (m.meterEndDate IS NULL OR CONVERT(DATE,m.meterEndDate)>=@EffectiveDate)
      AND mt.IdaraId_FK=@IdaraID AND mt.meterTypeActive=1 AND mt.MeterCalculateTypeID_FK=1
      AND (mt.meterTypeStartDate IS NULL OR CONVERT(DATE,mt.meterTypeStartDate)<=@EffectiveDate)
      AND (mt.meterTypeEndDate IS NULL OR CONVERT(DATE,mt.meterTypeEndDate)>=@EffectiveDate)
      AND EXISTS(SELECT 1 FROM Housing.MeterForBuilding l WITH(UPDLOCK,HOLDLOCK)
          WHERE l.meterID_FK=m.meterID AND l.buildingDetailsID_FK=@BuildingID AND l.IdaraID_FK=@IdaraID
          AND l.meterForBuildingActive=1
          AND (l.meterForBuildingStartDate IS NULL OR CONVERT(DATE,l.meterForBuildingStartDate)<=@EffectiveDate)
          AND (l.meterForBuildingEndDate IS NULL OR CONVERT(DATE,l.meterForBuildingEndDate)>=@EffectiveDate));
    IF @MaxRead IS NULL OR @MaxRead<=0 THROW 50001,N''العداد غير مؤهل أو حده الأعلى غير معرف.'',1;
    -- Reject ambiguous active attachments, rather than choose one.
    IF (SELECT COUNT(*) FROM Housing.MeterForBuilding l WITH(UPDLOCK,HOLDLOCK)
        WHERE l.meterID_FK=@meterID AND l.meterForBuildingActive=1
        AND (l.meterForBuildingStartDate IS NULL OR CONVERT(DATE,l.meterForBuildingStartDate)<=@EffectiveDate)
        AND (l.meterForBuildingEndDate IS NULL OR CONVERT(DATE,l.meterForBuildingEndDate)>=@EffectiveDate))<>1
        THROW 50001,N''ارتباط العداد غير فريد.'',1;

    SELECT TOP(1) @BaselineID=meterReadID,@BaselineDate=dateOfRead
    FROM Housing.MeterRead WITH(UPDLOCK,HOLDLOCK)
    WHERE meterID_FK=@meterID AND meterReadActive=1
    ORDER BY COALESCE(dateOfRead,entryDate) DESC,meterReadID DESC;
    IF @BaselineID IS NOT NULL AND NOT EXISTS(SELECT 1 FROM Housing.MeterRead
        WHERE meterReadID=@BaselineID AND IdaraID_FK=@IdaraID AND buildingDetailsID=@BuildingID
          AND dateOfRead IS NOT NULL AND dateOfRead<=@Now AND meterReadValue BETWEEN 0 AND @MaxRead)
        THROW 50001,N''القراءة المرجعية غير صالحة؛ يلزم مراجعتها.'',1;
    SELECT @ReadID=housingSwapMeterReadID,@CurrentRV=rowVersion,@PriorBaselineID=baselineMeterReadID_FK,
           @PriorValue=meterReadValue,@PriorDate=dateOfRead,@ApprovedAt=approvedAt,
           @ExitReadID=exitMeterReadID_FK,@OccupancyReadID=occupancyMeterReadID_FK
    FROM Housing.HousingSwapMeterRead WITH(UPDLOCK,HOLDLOCK)
    WHERE housingSwapBuildingReservationID_FK=@ReservationID AND meterID_FK=@meterID AND IsActive=1;
    IF @ReadID IS NOT NULL AND NOT EXISTS(SELECT 1 FROM Housing.HousingSwapMeterRead WHERE housingSwapMeterReadID=@ReadID AND IdaraID=@IdaraID)
        THROW 50001,N''نطاق القراءة غير صحيح.'',1;

    IF @Action=N''INSERTHOUSINGSWAPMETERREAD''
    BEGIN
        IF @ReadID IS NOT NULL OR NULLIF(@MeterReadRowVersionToken,N'''') IS NOT NULL
            THROW 50001,N''توجد قراءة مسجلة مسبقا.'',1;
    END
    ELSE
    BEGIN
        IF @ReadID IS NULL OR @ReadRV IS NULL OR ISNULL(DATALENGTH(@MeterReadRowVersionToken),0)<>36 OR @CurrentRV<>@ReadRV
            THROW 50001,N''تغيرت القراءة؛ حدث الصفحة.'',1;
        IF @ApprovedAt IS NOT NULL OR @ExitReadID IS NOT NULL OR @OccupancyReadID IS NOT NULL
            THROW 50001,N''لا يمكن تعديل قراءة معتمدة أو مرتبطة.'',1;
        IF ISNULL(@PriorBaselineID,-1)<>ISNULL(@BaselineID,-1)
            THROW 50001,N''تغيرت القراءة المرجعية؛ يلزم مراجعة مالية.'',1;
    END;

    IF @Action IN(N''INSERTHOUSINGSWAPMETERREAD'',N''UPDATEHOUSINGSWAPMETERREAD'')
    BEGIN
        IF NULLIF(LTRIM(RTRIM(@NewMeterReadValue)),N'''') IS NULL OR @ReadValue IS NULL OR @ReadValue<0 OR @ReadValue>@MaxRead
            THROW 50001,N''يجب إدخال قراءة صحيحة ضمن الحد الأعلى للعداد.'',1;
        IF @Action=N''UPDATEHOUSINGSWAPMETERREAD''
        BEGIN
            IF NULLIF(LTRIM(RTRIM(@Notes)),N'''') IS NULL THROW 50001,N''سبب تعديل القراءة مطلوب.'',1;
            UPDATE Housing.HousingSwapMeterRead
            SET IsActive=0,canceledAt=@Now,canceledBy=@entryData,cancelReason=@Notes
            WHERE housingSwapMeterReadID=@ReadID AND rowVersion=@ReadRV AND IsActive=1 AND approvedAt IS NULL;
            IF @@ROWCOUNT<>1 THROW 50002,N''تعذر حفظ نسخة القراءة السابقة.'',1;
        END;
        SELECT @NextVersion=ISNULL(MAX(ReadVersion),0)+1 FROM Housing.HousingSwapMeterRead WITH(UPDLOCK,HOLDLOCK)
        WHERE housingSwapBuildingReservationID_FK=@ReservationID AND meterID_FK=@meterID;
        INSERT Housing.HousingSwapMeterRead(housingSwapBuildingReservationID_FK,meterID_FK,ReadVersion,baselineMeterReadID_FK,meterReadValue,dateOfRead,IdaraID,entryDate,entryData,hostName)
        VALUES(@ReservationID,@meterID,@NextVersion,@BaselineID,@ReadValue,@Now,@IdaraID,@Now,@entryData,@hostName);
        IF @@ROWCOUNT<>1 THROW 50002,N''تعذر تسجيل القراءة.'',1;
    END
    ELSE
    BEGIN
        IF @PriorValue IS NULL OR @PriorValue<0 OR @PriorValue>@MaxRead OR @PriorDate<@ReservedAt OR @PriorDate>@Now
            OR (@BaselineDate IS NOT NULL AND @BaselineDate>@PriorDate)
            THROW 50001,N''القراءة المسجلة غير مؤهلة للاعتماد.'',1;
        UPDATE Housing.HousingSwapMeterRead SET approvedAt=@Now,approvedBy=@entryData
        WHERE housingSwapMeterReadID=@ReadID AND rowVersion=@ReadRV AND IsActive=1 AND approvedAt IS NULL;
        IF @@ROWCOUNT<>1 THROW 50002,N''تعذر اعتماد القراءة.'',1;
    END;
    -- Pending: standard AuditLog integration, capture timestamp policy,
    -- baseline required for outgoing homes, rollover, and shared billing writer locks.
    -- No invoice or resident action is written in this candidate.
    SELECT 1 AS IsSuccessful,N''تم حفظ إجراء قراءة عداد التبديل بنجاح'' AS Message_;
END;';
 PRINT N'DEFINITION_ACCEPTED: Housing.HousingSwapMeterReadSP';
 -- 01_SQL/GenerateHousingSwapHistoricalServiceBills.draft.sql | blob b96e0aed92afb269bace48cccb71d7392f3bc3c9
 SET @CurrentObject=N'Housing.GenerateHousingSwapHistoricalServiceBills';
 EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE Housing.GenerateHousingSwapHistoricalServiceBills
 @PrepID BIGINT,@IdaraID BIGINT,@EntryData NVARCHAR(20),@HostName NVARCHAR(200),@ExitDate DATE
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @@TRANCOUNT<>1 OR XACT_STATE()<>1 THROW 50001,N''تتطلب العملية معاملة التحضير.'',1;
 -- Internal worker: require caller-owned financial coordination lock.
 IF @IdaraID IS NULL OR @IdaraID<=0 OR APPLOCK_MODE(N''public'',CONCAT(N''Housing.BillingWriter:'',@IdaraID),N''Transaction'')<>N''Exclusive''
 THROW 50001,N''لم يتم حجز المعالجة المالية للتحضير.'',1;
 DECLARE @Action NVARCHAR(12)=N''GENERATE'',@ExitRequestActionID BIGINT=NULL,@PreviewFrom DATE=NULL,@PreviewTo DATE=NULL,@ReturnResult BIT=0,
 @ResidentInfoID BIGINT,@GeneralNo BIGINT,@BuildingDetailsID BIGINT,@OccupentDate DATE,@HistoryFrom DATE,@HistoryTo DATE,
 @InitialTransactionCount INT=@@TRANCOUNT,@AppLockResult INT;
 BEGIN TRY
 SELECT @ResidentInfoID=d.residentInfoID_FK,@BuildingDetailsID=d.fromBuildingDetailsID_FK,@OccupentDate=p.OccupancyStartDate,@GeneralNo=a.generalNo_FK
 FROM Housing.HousingSwapFinancialPreparation p WITH(UPDLOCK,HOLDLOCK)
 JOIN Housing.HousingSwapDetails d ON d.housingSwapDetailsID=p.housingSwapDetailsID_FK
 JOIN Housing.HousingSwap s ON s.housingSwapID=d.housingSwapID_FK
 JOIN Housing.HousingSwapBuildingReservation r ON r.housingSwapID_FK=s.housingSwapID AND r.buildingDetailsID_FK=d.fromBuildingDetailsID_FK AND r.IsReleased=0
 JOIN Housing.BuildingAction a ON a.buildingActionID=d.oldOccupancyActionID_FK
 WHERE p.housingSwapFinancialPreparationID=@PrepID AND p.IsClosed=0 AND p.PreparationStatus=1 AND p.IdaraID=@IdaraID
 AND d.IsReleased=0 AND s.IsClosed=0 AND s.housingSwapStatusID_FK=1 AND d.IdaraID=p.IdaraID AND s.IdaraID=p.IdaraID AND r.IdaraID=p.IdaraID
 AND a.buildingActionTypeID_FK=2 AND a.buildingActionActive=1 AND a.IdaraId_FK=p.IdaraID AND a.residentInfoID_FK=d.residentInfoID_FK AND a.buildingDetailsID_FK=d.fromBuildingDetailsID_FK
 AND EXISTS(SELECT 1 FROM Housing.V_Occupant w WHERE w.ActionID=d.rootActionID_FK AND w.LastActionID=d.oldOccupancyActionID_FK AND w.residentInfoID=d.residentInfoID_FK AND w.buildingDetailsID=d.fromBuildingDetailsID_FK AND w.IdaraId=@IdaraID AND w.LastActionTypeID=2 AND w.ExitDate IS NULL);
 IF @@ROWCOUNT<>1 OR @ResidentInfoID IS NULL OR @GeneralNo IS NULL OR @OccupentDate IS NULL OR @ExitDate IS NULL OR @ExitDate<@OccupentDate OR NULLIF(LTRIM(RTRIM(@EntryData)),N'''') IS NULL
 THROW 50001,N''سياق التحضير التاريخي غير مكتمل.'',1;
        IF @Action=N''GENERATE''
        BEGIN
            -- Same resource name as Housing.GenerateExitServiceBillsForRequest.

                    declare @msg nvarchar(max) = CONCAT(N''ExitServiceCycle:'',@IdaraID,N'':'',@ResidentInfoID,N'':'',@BuildingDetailsID);

            EXEC @AppLockResult=sys.sp_getapplock
              @Resource=@msg,
              @LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=15000;
            IF @AppLockResult<0 THROW 50001,N''تعذر حجز معالجة الخدمات التاريخية.'',1;
        END;

        SET @HistoryFrom=@OccupentDate;
        SET @HistoryTo=DATEADD(DAY,-1,DATEFROMPARTS(YEAR(@ExitDate),MONTH(@ExitDate),1));
        IF @Action=N''PREVIEW''
        BEGIN
            IF @PreviewFrom IS NOT NULL AND @PreviewFrom>@HistoryFrom SET @HistoryFrom=@PreviewFrom;
            IF @PreviewTo IS NOT NULL AND @PreviewTo<@HistoryTo SET @HistoryTo=@PreviewTo;
            IF @PreviewFrom IS NOT NULL AND @PreviewTo IS NOT NULL AND @PreviewFrom>@PreviewTo
                THROW 50001,N''نطاق المعاينة غير صحيح.'',1;
            --IF @HistoryFrom<=@HistoryTo AND DATEDIFF(DAY,@HistoryFrom,@HistoryTo)>400
            --    THROW 50001,N''معاينة أكثر من 400 يوم غير مسموحة؛ حدد فترة أقصر.'',1;
        END;
        IF @HistoryFrom>@HistoryTo
        BEGIN
            IF @ReturnResult=1 SELECT @ExitRequestActionID AS Exit54,0 AS HistoricalDays,
                   N''NO_COMPLETED_HISTORICAL_MONTH'' AS Status;
            IF @Action=N''GENERATE'' AND @InitialTransactionCount=0 COMMIT TRANSACTION;
            RETURN;
        END;

        -- Protect the resident/home billing range against concurrent inserts
        -- while collecting coverage and generating missing bills. The same
        -- lock resource above serializes this engine with the exit-month engine.
        IF @Action=N''GENERATE''
        BEGIN
            DECLARE @LockedInvoiceCount BIGINT;
            SELECT @LockedInvoiceCount=COUNT_BIG(*)
            FROM Housing.Bills b WITH (UPDLOCK,HOLDLOCK)
            WHERE b.residentInfoID_FK=@ResidentInfoID
              AND b.buildingDetailsID=@BuildingDetailsID
              AND b.idaraID_FK=@IdaraID
              AND b.BillChargeTypeID_FK IN (2,3,4);
        END;

        ---------------------------------------------------------------------------
        -- RETRO_UNASSIGNED_INVOICE_SPLIT_V1 [REVIEW ONLY]
        -- Eligible monthly service invoices (no resident), issued before a backdated
        -- occupancy was registered, are replaced by a resident share and, when
        -- needed, a no-resident share. Never look at payments in this feature.
        -- PREVIEW builds the virtual replacement coverage but DOES NOT write.
        ---------------------------------------------------------------------------
        CREATE TABLE #RetroSplitPlan
        (
            SourceBillsID BIGINT NOT NULL PRIMARY KEY,
            BillFrom DATE NOT NULL,
            BillTo DATE NOT NULL,
            AssignedFrom DATE NOT NULL,
            AssignedTo DATE NOT NULL,
            TotalDays360 INT NOT NULL,
            AssignedDays360 INT NOT NULL,
            AssignedFactor DECIMAL(18,10) NOT NULL,
            AssignedTotal DECIMAL(18,2) NOT NULL,
            UnassignedTotal DECIMAL(18,2) NOT NULL,
            AssignedBillsID BIGINT NULL,
            UnassignedBillsID BIGINT NULL
        );

        INSERT INTO #RetroSplitPlan
            (SourceBillsID,BillFrom,BillTo,AssignedFrom,AssignedTo,
             TotalDays360,AssignedDays360,AssignedFactor,AssignedTotal,UnassignedTotal)
        SELECT
            b.BillsID,
            CONVERT(DATE,b.BillsFromDate),CONVERT(DATE,b.BillsToDate),
            CASE WHEN CONVERT(DATE,b.BillsFromDate)<@OccupentDate
                 THEN @OccupentDate ELSE CONVERT(DATE,b.BillsFromDate) END,
            CONVERT(DATE,b.BillsToDate),
            days.TotalDays360,days.AssignedDays360,
            CONVERT(DECIMAL(18,10),days.AssignedDays360*1.0/NULLIF(days.TotalDays360,0)),
            CAST(ROUND(b.TotalPrice*days.AssignedDays360*1.0/NULLIF(days.TotalDays360,0),2) AS DECIMAL(18,2)),
            CONVERT(DECIMAL(18,2),b.TotalPrice-
                CAST(ROUND(b.TotalPrice*days.AssignedDays360*1.0/NULLIF(days.TotalDays360,0),2) AS DECIMAL(18,2)))
        FROM Housing.Bills b WITH (UPDLOCK,HOLDLOCK)
        JOIN Housing.MeterRead mr ON mr.meterReadID=b.meterReadID
        LEFT JOIN Housing.BillChargeType ct ON ct.BillChargeTypeID=b.BillChargeTypeID_FK
        CROSS APPLY (SELECT CONVERT(DATE,b.BillsFromDate) AS BillFrom,
                            CONVERT(DATE,b.BillsToDate) AS BillTo,
                            CASE WHEN CONVERT(DATE,b.BillsFromDate)<@OccupentDate
                                 THEN @OccupentDate ELSE CONVERT(DATE,b.BillsFromDate) END AS AssignedFrom) dates
        CROSS APPLY
        (
            SELECT
              (YEAR(dates.BillTo)-YEAR(dates.BillFrom))*360
              +(MONTH(dates.BillTo)-MONTH(dates.BillFrom))*30
              +(CASE WHEN dates.BillTo=EOMONTH(dates.BillTo) AND DAY(dates.BillTo)<30 THEN 30
                     WHEN DAY(dates.BillTo)>30 THEN 30 ELSE DAY(dates.BillTo) END)
              -(CASE WHEN dates.BillFrom=EOMONTH(dates.BillFrom) AND DAY(dates.BillFrom)<30 THEN 30
                     WHEN DAY(dates.BillFrom)>30 THEN 30 ELSE DAY(dates.BillFrom) END)+1 AS TotalDays360,
              (YEAR(dates.BillTo)-YEAR(dates.AssignedFrom))*360
              +(MONTH(dates.BillTo)-MONTH(dates.AssignedFrom))*30
              +(CASE WHEN dates.BillTo=EOMONTH(dates.BillTo) AND DAY(dates.BillTo)<30 THEN 30
                     WHEN DAY(dates.BillTo)>30 THEN 30 ELSE DAY(dates.BillTo) END)
              -(CASE WHEN dates.AssignedFrom=EOMONTH(dates.AssignedFrom) AND DAY(dates.AssignedFrom)<30 THEN 30
                     WHEN DAY(dates.AssignedFrom)>30 THEN 30 ELSE DAY(dates.AssignedFrom) END)+1 AS AssignedDays360
        ) days
        WHERE b.residentInfoID_FK IS NULL
          AND b.buildingDetailsID=@BuildingDetailsID
          AND b.idaraID_FK=@IdaraID
          AND b.BillTypeID_FK=2 AND b.BillChargeTypeID_FK IN (2,3,4)
          AND b.BillActive=1 AND b.ParentBillsID_FK IS NULL
          AND b.TotalPrice>0
          AND b.BillsFromDate IS NOT NULL AND b.BillsToDate IS NOT NULL
          AND dates.BillFrom<=dates.BillTo
          AND dates.BillTo>=@HistoryFrom AND dates.BillTo<=@HistoryTo
          AND YEAR(dates.BillFrom)=YEAR(dates.BillTo)
          AND MONTH(dates.BillFrom)=MONTH(dates.BillTo)
          AND b.PeriodYear=YEAR(dates.BillFrom)
          AND b.PeriodMonth=MONTH(dates.BillFrom)
          AND days.TotalDays360>0
          AND days.AssignedDays360 BETWEEN 1 AND days.TotalDays360
          AND COALESCE(b.meterServiceTypeID,ct.MeterServiceTypeID_FK) IS NOT NULL
          AND mr.meterReadActive=1 AND mr.meterReadTypeID_FK=2
          AND mr.residentInfoID_FK IS NULL
          AND (mr.buildingDetailsID IS NULL OR mr.buildingDetailsID=@BuildingDetailsID)
          AND mr.IdaraID_FK=@IdaraID
          AND (b.meterID IS NULL OR b.meterID=mr.meterID_FK)
          AND NOT EXISTS
          (SELECT 1 FROM Housing.Bills child
           WHERE child.ParentBillsID_FK=b.BillsID);

        -- Rounding must not create a zero-value active replacement bill.
        IF EXISTS
        (
            SELECT 1 FROM #RetroSplitPlan p
            WHERE p.AssignedTotal<=0 OR p.UnassignedTotal<0
               OR (p.BillFrom<p.AssignedFrom AND p.UnassignedTotal<=0)
        )
            THROW 50001,N''مبلغ الفاتورة لا يسمح بتقسيم موثوق بعد التقريب إلى هللتين.'',1;

        -- Refuse ambiguous overlapping invoices rather than silently duplicating
        -- charges. All historical service overlaps for the same service are included.
        IF EXISTS
        (
            SELECT 1
            FROM #RetroSplitPlan p
            JOIN Housing.Bills sourceBill ON sourceBill.BillsID=p.SourceBillsID
            LEFT JOIN Housing.BillChargeType sourceCharge ON sourceCharge.BillChargeTypeID=sourceBill.BillChargeTypeID_FK
            JOIN Housing.Bills otherBill WITH (UPDLOCK,HOLDLOCK)
              ON otherBill.buildingDetailsID=@BuildingDetailsID
             AND otherBill.idaraID_FK=@IdaraID
             AND otherBill.BillActive=1
             AND otherBill.BillChargeTypeID_FK IN (2,3,4)
             AND otherBill.BillsID<>p.SourceBillsID
             AND CONVERT(DATE,otherBill.BillsFromDate)<=p.AssignedTo
             AND CONVERT(DATE,otherBill.BillsToDate)>=p.AssignedFrom
            LEFT JOIN Housing.BillChargeType otherCharge ON otherCharge.BillChargeTypeID=otherBill.BillChargeTypeID_FK
            WHERE COALESCE(sourceBill.meterServiceTypeID,sourceCharge.MeterServiceTypeID_FK)
                = COALESCE(otherBill.meterServiceTypeID,otherCharge.MeterServiceTypeID_FK)
        )
            THROW 50001,N''توجد فاتورة خدمات متداخلة؛ تعذر تقسيم الفاتورة غير المسندة بأمان.'',1;

        IF @Action=N''GENERATE''
        BEGIN
          DECLARE @RetroSourceID BIGINT,@RetroAssignedID BIGINT,@RetroUnassignedID BIGINT;
          DECLARE @RetroFrom DATE,@RetroTo DATE,@RetroAssignedFrom DATE,@RetroAssignedTo DATE;
          DECLARE @RetroFactor DECIMAL(18,10),@RetroAssignedTotal DECIMAL(18,2),@RetroUnassignedTotal DECIMAL(18,2);

          IF EXISTS(SELECT 1 FROM #RetroSplitPlan) THROW 50001,N''توجد فاتورة تاريخية غير مسندة تحتاج استكمال مسار ربط التجزئة قبل التنفيذ.'',1;
          WHILE EXISTS (SELECT 1 FROM #RetroSplitPlan WHERE AssignedBillsID IS NULL)
          BEGIN
            SELECT TOP(1) @RetroSourceID=SourceBillsID,@RetroFrom=BillFrom,@RetroTo=BillTo,
                   @RetroAssignedFrom=AssignedFrom,@RetroAssignedTo=AssignedTo,
                   @RetroFactor=AssignedFactor,@RetroAssignedTotal=AssignedTotal,
                   @RetroUnassignedTotal=UnassignedTotal
            FROM #RetroSplitPlan WHERE AssignedBillsID IS NULL ORDER BY SourceBillsID;

            -- Soft cancel the historical original; all replacement rows below are
            -- within the caller''s transaction (stage 60 -> 57).
            UPDATE b SET b.BillActive=0,b.CanceledBy=@EntryData,b.CanceledDate=SYSDATETIME()
            FROM Housing.Bills b WHERE b.BillsID=@RetroSourceID
              AND b.BillActive=1 AND b.residentInfoID_FK IS NULL;
            IF @@ROWCOUNT<>1
                THROW 50001,N''تغيرت الفاتورة التاريخية قبل تقسيمها؛ ألغيت المعالجة.'',1;

            -- Recreate resident share from same historic bill metadata, retaining
            -- source invoice as parent; proportionalize amount fields, not rates.
            INSERT INTO Housing.Bills
            (BillsUID,BillChargeTypeID_FK,BillTypeID_FK,CurrentPeriodID,PeriodMonth,PeriodYear,
             CurrentPeriodTax,meterNo,meterID,meterName_A,buildingDetailsNo,buildingUtilityTypeID,
             buildingDetailsID,meterTypeID,meterServiceTypeID,residentInfoID_FK,generalNo_FK,
             CurrentRead,LastRead,ReadDiff,PRICE,PRICETAX,meterServicePrice,meterServicePriceTAX,
             TotalPrice,BillsFromDate,BillsToDate,BillActive,idaraID_FK,entryData,hostName,
             ExitRequestActionID_FK,ParentBillsID_FK,meterReadID)
            SELECT NEWID(),b.BillChargeTypeID_FK,b.BillTypeID_FK,b.CurrentPeriodID,b.PeriodMonth,b.PeriodYear,
                   b.CurrentPeriodTax,b.meterNo,b.meterID,b.meterName_A,b.buildingDetailsNo,b.buildingUtilityTypeID,
                   b.buildingDetailsID,b.meterTypeID,b.meterServiceTypeID,@ResidentInfoID,@GeneralNo,
                   CASE WHEN @RetroFrom<@RetroAssignedFrom THEN 0 ELSE b.CurrentRead END,
                   CASE WHEN @RetroFrom<@RetroAssignedFrom THEN 0 ELSE b.LastRead END,
                   CASE WHEN @RetroFrom<@RetroAssignedFrom THEN 0 ELSE b.ReadDiff END,
                   CAST(ROUND(b.PRICE*@RetroFactor,2) AS DECIMAL(18,2)),
                   CAST(ROUND(b.PRICETAX*@RetroFactor,2) AS DECIMAL(18,2)),
                   CAST(ROUND(b.meterServicePrice*@RetroFactor,2) AS DECIMAL(18,2)),
                   CAST(ROUND(b.meterServicePriceTAX*@RetroFactor,2) AS DECIMAL(18,2)),
                   @RetroAssignedTotal,@RetroAssignedFrom,@RetroAssignedTo,1,@IdaraID,@EntryData,@HostName,
                   NULL,@RetroSourceID,b.meterReadID
            FROM Housing.Bills b WHERE b.BillsID=@RetroSourceID;
            IF @@ROWCOUNT<>1 THROW 50001,N''فشل إنشاء نصيب المستفيد من الفاتورة التاريخية.'',1;
            SET @RetroAssignedID=SCOPE_IDENTITY();

            SET @RetroUnassignedID=NULL;
            IF @RetroFrom<@RetroAssignedFrom
            BEGIN
              -- Unassigned historical remainder exactly balances original invoice.
              INSERT INTO Housing.Bills
              (BillsUID,BillChargeTypeID_FK,BillTypeID_FK,CurrentPeriodID,PeriodMonth,PeriodYear,
               CurrentPeriodTax,meterNo,meterID,meterName_A,buildingDetailsNo,buildingUtilityTypeID,
               buildingDetailsID,meterTypeID,meterServiceTypeID,residentInfoID_FK,generalNo_FK,
               CurrentRead,LastRead,ReadDiff,PRICE,PRICETAX,meterServicePrice,meterServicePriceTAX,
               TotalPrice,BillsFromDate,BillsToDate,BillActive,idaraID_FK,entryData,hostName,
               ExitRequestActionID_FK,ParentBillsID_FK,meterReadID)
              SELECT NEWID(),b.BillChargeTypeID_FK,b.BillTypeID_FK,b.CurrentPeriodID,b.PeriodMonth,b.PeriodYear,
                     b.CurrentPeriodTax,b.meterNo,b.meterID,b.meterName_A,b.buildingDetailsNo,b.buildingUtilityTypeID,
                     b.buildingDetailsID,b.meterTypeID,b.meterServiceTypeID,NULL,NULL,
                     0,0,0, -- derived allocation; physical reads retained on canceled original
                     b.PRICE - CAST(ROUND(b.PRICE*@RetroFactor,2) AS DECIMAL(18,2)),
                     b.PRICETAX - CAST(ROUND(b.PRICETAX*@RetroFactor,2) AS DECIMAL(18,2)),
                     b.meterServicePrice - CAST(ROUND(b.meterServicePrice*@RetroFactor,2) AS DECIMAL(18,2)),
                     b.meterServicePriceTAX - CAST(ROUND(b.meterServicePriceTAX*@RetroFactor,2) AS DECIMAL(18,2)),
                     @RetroUnassignedTotal,@RetroFrom,DATEADD(DAY,-1,@RetroAssignedFrom),1,@IdaraID,@EntryData,@HostName,
                     NULL,@RetroSourceID,b.meterReadID
              FROM Housing.Bills b WHERE b.BillsID=@RetroSourceID;
              IF @@ROWCOUNT<>1 THROW 50001,N''فشل إنشاء الجزء غير المسند من الفاتورة التاريخية.'',1;
              SET @RetroUnassignedID=SCOPE_IDENTITY();
            END;

            UPDATE #RetroSplitPlan
              SET AssignedBillsID=@RetroAssignedID,UnassignedBillsID=@RetroUnassignedID
            WHERE SourceBillsID=@RetroSourceID;

            INSERT INTO dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes)
            VALUES(N''[Housing].[Bills]'',N''SPLITUNASSIGNEDHISTORICALBILL'',@RetroSourceID,@EntryData,
                   CONCAT(N''Exit54='',@ExitRequestActionID,N''; AssignedBill='',@RetroAssignedID,
                          N''; UnassignedBill='',COALESCE(CONVERT(NVARCHAR(30),@RetroUnassignedID),N''NULL''),
                          N''; AssignedAmount='',@RetroAssignedTotal,
                          N''; UnassignedAmount='',@RetroUnassignedTotal));
          END;
        END;

        -- PERFORMANCE DRAFT: pre-stage active service bill coverage once.
        -- Preserve PREVIEW''s virtual retro-split coverage without modifying ledger rows.
        CREATE TABLE #CoverageBills
        (
            BillsID BIGINT NOT NULL PRIMARY KEY,
            ServiceID INT NULL,
            EffectiveFrom DATE NULL,
            EffectiveTo DATE NULL
        );

        INSERT INTO #CoverageBills(BillsID,ServiceID,EffectiveFrom,EffectiveTo)
        SELECT b.BillsID,
               COALESCE(b.meterServiceTypeID,chargeType.MeterServiceTypeID_FK),
               CASE WHEN b.residentInfoID_FK IS NULL AND @Action=N''PREVIEW''
                         AND p.SourceBillsID IS NOT NULL
                         AND dates.BillFrom<p.AssignedFrom
                    THEN p.AssignedFrom ELSE dates.BillFrom END,
               CASE WHEN b.residentInfoID_FK IS NULL AND @Action=N''PREVIEW''
                         AND p.SourceBillsID IS NOT NULL
                         AND dates.BillTo>p.AssignedTo
                    THEN p.AssignedTo ELSE dates.BillTo END
        FROM Housing.Bills b
        LEFT JOIN Housing.BillChargeType chargeType
          ON chargeType.BillChargeTypeID=b.BillChargeTypeID_FK
        LEFT JOIN #RetroSplitPlan p
          ON p.SourceBillsID=b.BillsID AND @Action=N''PREVIEW''
        CROSS APPLY (VALUES
        (
           COALESCE(CONVERT(DATE,b.BillsFromDate),
             CASE WHEN b.PeriodYear BETWEEN 1753 AND 9999
                    AND b.PeriodMonth BETWEEN 1 AND 12
                  THEN DATEFROMPARTS(b.PeriodYear,b.PeriodMonth,1) END),
           COALESCE(CONVERT(DATE,b.BillsToDate),
             CASE WHEN b.PeriodYear BETWEEN 1753 AND 9999
                    AND b.PeriodMonth BETWEEN 1 AND 12
                  THEN EOMONTH(DATEFROMPARTS(b.PeriodYear,b.PeriodMonth,1)) END)
        )) dates(BillFrom,BillTo)
        WHERE (b.residentInfoID_FK=@ResidentInfoID
               OR (@Action=N''PREVIEW'' AND b.residentInfoID_FK IS NULL
                   AND p.SourceBillsID IS NOT NULL))
          AND b.buildingDetailsID=@BuildingDetailsID
          AND b.idaraID_FK=@IdaraID
          AND b.BillActive=1
          AND b.BillChargeTypeID_FK IN (2,3,4)
          AND dates.BillFrom<=@HistoryTo
          AND dates.BillTo>=@HistoryFrom;

        CREATE INDEX IX_CoverageBills_Service_Period
            ON #CoverageBills(ServiceID,EffectiveFrom,EffectiveTo);

        -- Day/method classification copied from the tested current exit-month engine;
        -- history-specific change: space validity is checked against EACH BillDay.
    ;WITH Days AS
    (
        SELECT @HistoryFrom AS BillDay
        UNION ALL
        SELECT DATEADD(DAY,1,BillDay) FROM Days WHERE BillDay < @HistoryTo
    )
    SELECT
          d.BillDay
        , st.meterServiceTypeID AS ServiceID
        , st.meterServiceTypeName_A AS ServiceName
        , CONVERT(INT,CASE WHEN dept.HasLink=1 THEN 1 ELSE 0 END) AS LinkedToIdara
        , CONVERT(INT,CASE WHEN service.HasLink=1 THEN 1 ELSE 0 END) AS LinkedToBuilding
        , ISNULL(reading.CountMeters,0) AS ReadingMeters
        , ISNULL(fixed.CountMeters,0) AS FixedMeters
        , selectedPolicy.EstimatedBillingPolicyID AS SelectedPolicyID
        , ISNULL(spaces.MatchedSpaces,0) AS EligibleSpaces
        , ISNULL(fallback.CountRates,0) AS FixedFallbackRates
        , ISNULL(existingBill.CountBills,0) AS ExistingActiveBillsForDay
        , CONVERT(VARCHAR(25),CASE
            WHEN dept.HasLink IS NULL THEN ''NOT_LINKED_TO_IDARA''
            WHEN reading.CountMeters > 0 THEN ''READING_METER''
            WHEN fixed.CountMeters > 0 THEN ''FIXED_METER''
            WHEN service.HasLink IS NULL THEN ''NOT_LINKED_TO_BUILDING''
            WHEN spaces.MatchedSpaces > 0 THEN ''SPACE_ESTIMATED''
            WHEN fallback.CountRates > 0 THEN ''SERVICE_FIXED_FALLBACK''
            ELSE ''NO_ELIGIBLE_RATE'' END) AS ProposedMethod
    INTO #HistoryDays
    FROM Days d
    CROSS JOIN Housing.MeterServiceType st
    OUTER APPLY
    (
        SELECT TOP (1) 1 AS HasLink
        FROM Housing.MeterServiceTypeLinkedWithIdara il
        WHERE il.MeterServiceTypeID_FK=st.meterServiceTypeID
          AND (il.Idara_FK=@IdaraID OR il.Idara_FK IS NULL)
          AND (il.MeterServiceTypeLinkedWithIdaraActive=1 OR il.MeterServiceTypeLinkedWithIdaraEndDate IS NOT NULL)
          AND (il.MeterServiceTypeLinkedWithIdaraStartDate IS NULL OR CONVERT(date,il.MeterServiceTypeLinkedWithIdaraStartDate)<=d.BillDay)
          AND (il.MeterServiceTypeLinkedWithIdaraEndDate IS NULL OR CONVERT(date,il.MeterServiceTypeLinkedWithIdaraEndDate)>=d.BillDay)
    ) dept
    OUTER APPLY
    (
        SELECT TOP(1) 1 AS HasLink
        FROM Housing.BuildingDetailsMeterServices s
        WHERE s.BuildingDetailsID_FK=@BuildingDetailsID
          AND s.IdaraId_FK=@IdaraID
          AND s.MeterServicesTypeID_FK=st.meterServiceTypeID
          AND (s.BuildingDetailsMeterServicesActive=1 OR s.BuildingDetailsMeterServicesEndDate IS NOT NULL)
          AND (s.BuildingDetailsMeterServicesStartDate IS NULL OR CONVERT(date,s.BuildingDetailsMeterServicesStartDate)<=d.BillDay)
          AND (s.BuildingDetailsMeterServicesEndDate IS NULL OR CONVERT(date,s.BuildingDetailsMeterServicesEndDate)>=d.BillDay)
    ) service
    OUTER APPLY
    (
        SELECT COUNT(*) AS CountMeters
        FROM Housing.MeterForBuilding link
        JOIN Housing.Meter m ON m.meterID=link.meterID_FK
        JOIN Housing.MeterType mt ON mt.meterTypeID=m.meterTypeID_FK
        WHERE link.buildingDetailsID_FK=@BuildingDetailsID
          AND link.IdaraID_FK=@IdaraID
          AND link.meterForBuildingActive=1 AND m.meterActive=1 AND mt.meterTypeActive=1
          AND mt.IdaraId_FK=@IdaraID
          AND mt.meterServiceTypeID_FK=st.meterServiceTypeID
          AND mt.MeterCalculateTypeID_FK=1
          AND (link.meterForBuildingStartDate IS NULL OR CONVERT(date,link.meterForBuildingStartDate)<=d.BillDay)
          AND (link.meterForBuildingEndDate IS NULL OR CONVERT(date,link.meterForBuildingEndDate)>=d.BillDay)
          AND (m.meterStartDate IS NULL OR CONVERT(date,m.meterStartDate)<=d.BillDay)
          AND (m.meterEndDate IS NULL OR CONVERT(date,m.meterEndDate)>=d.BillDay)
    ) reading
    OUTER APPLY
    (
        SELECT COUNT(*) AS CountMeters
        FROM Housing.MeterForBuilding link
        JOIN Housing.Meter m ON m.meterID=link.meterID_FK
        JOIN Housing.MeterType mt ON mt.meterTypeID=m.meterTypeID_FK
        WHERE link.buildingDetailsID_FK=@BuildingDetailsID
          AND link.IdaraID_FK=@IdaraID
          AND link.meterForBuildingActive=1 AND m.meterActive=1 AND mt.meterTypeActive=1
          AND mt.IdaraId_FK=@IdaraID
          AND mt.meterServiceTypeID_FK=st.meterServiceTypeID
          AND mt.MeterCalculateTypeID_FK=2
          AND (link.meterForBuildingStartDate IS NULL OR CONVERT(date,link.meterForBuildingStartDate)<=d.BillDay)
          AND (link.meterForBuildingEndDate IS NULL OR CONVERT(date,link.meterForBuildingEndDate)>=d.BillDay)
          AND (m.meterStartDate IS NULL OR CONVERT(date,m.meterStartDate)<=d.BillDay)
          AND (m.meterEndDate IS NULL OR CONVERT(date,m.meterEndDate)>=d.BillDay)
    ) fixed
    OUTER APPLY
    (
        SELECT TOP(1) p.EstimatedBillingPolicyID
        FROM Housing.EstimatedBillingPolicy p
        WHERE p.EstimatedBillingPolicyActive=1
          AND (p.IdaraID_FK=@IdaraID OR p.IdaraID_FK IS NULL)
          AND p.EffectiveFrom<=d.BillDay
          AND (p.EffectiveTo IS NULL OR p.EffectiveTo>=d.BillDay)
        ORDER BY CASE WHEN p.IdaraID_FK=@IdaraID THEN 0 ELSE 1 END,
                 p.EffectiveFrom DESC,p.EstimatedBillingPolicyID DESC
    ) selectedPolicy
    OUTER APPLY
    (
        /* An eligible space overlapping ANY part of this period qualifies as an input.
           The future billing engine must preserve the user''s whole-period rule. */
        SELECT COUNT(*) AS MatchedSpaces
        FROM Housing.BuildingSpace sp
        JOIN Housing.EstimatedBillingPolicyDetails policyRule
          ON policyRule.BuildingSpaceTypeID_FK=sp.BuildingSpaceTypeID_FK
         AND policyRule.MeterServiceTypeID_FK=st.meterServiceTypeID
         AND policyRule.EstimatedBillingPolicyID_FK=selectedPolicy.EstimatedBillingPolicyID
         AND policyRule.EstimatedBillingPolicyDetailsActive=1
        WHERE sp.BuildingDetailsID_FK=@BuildingDetailsID AND sp.BuildingSpaceActive=1
          AND (sp.BuildingSpaceStartDate IS NULL OR CONVERT(date,sp.BuildingSpaceStartDate)<=d.BillDay)
          AND (sp.BuildingSpaceEndDate IS NULL OR CONVERT(date,sp.BuildingSpaceEndDate)>=d.BillDay)
    ) spaces
    OUTER APPLY
    (
        SELECT COUNT(*) AS CountRates
        FROM Housing.MeterServiceTypeFixedAmount amount
        WHERE amount.MeterServiceTypeID_FK=st.meterServiceTypeID
          AND (amount.idaraID_FK=@IdaraID OR amount.idaraID_FK IS NULL)
          AND amount.FixedAmount>0
          AND (amount.MeterServiceTypeFixedAmountActive=1 OR amount.MeterServiceTypeFixedAmountEndDate IS NOT NULL)
          AND (amount.MeterServiceTypeFixedAmountStartDate IS NULL OR CONVERT(date,amount.MeterServiceTypeFixedAmountStartDate)<=d.BillDay)
          AND (amount.MeterServiceTypeFixedAmountEndDate IS NULL OR CONVERT(date,amount.MeterServiceTypeFixedAmountEndDate)>=d.BillDay)
    ) fallback
    OUTER APPLY
    (
        SELECT COUNT(*) AS CountBills
        FROM #CoverageBills cb
        WHERE cb.ServiceID=st.meterServiceTypeID
          AND cb.EffectiveFrom<=d.BillDay
          AND cb.EffectiveTo>=d.BillDay
    ) existingBill
    WHERE st.meterServiceTypeActive=1
      AND (st.meterServiceTypeStartDate IS NULL OR CONVERT(date,st.meterServiceTypeStartDate)<=d.BillDay)
      AND (st.meterServiceTypeEndDate IS NULL OR CONVERT(date,st.meterServiceTypeEndDate)>=d.BillDay)
    OPTION (MAXRECURSION 0);


        CREATE CLUSTERED INDEX IX_HistoryDays ON #HistoryDays(ServiceID,BillDay);

        -- Do not trust a month-only date as exact partial-month coverage.
        -- Existing bills contribute to coverage; they do NOT prove their own correctness.
        CREATE TABLE #Issues
        (
          IssueType NVARCHAR(60) NOT NULL,
          ServiceID INT NULL,
          BillsID BIGINT NULL,
          FromDate DATE NULL, ToDate DATE NULL,
          Explanation NVARCHAR(300) NOT NULL,
          IsBlocking BIT NOT NULL DEFAULT (1)
        );
        -- Do not treat the obsolete bill-to-payment mapping as proof of collection.
        -- An existing active invoice covers its period in the ledger; when its
        -- meter link was retroactively shortened, surface a nonblocking warning.
        INSERT INTO #Issues(IssueType,ServiceID,BillsID,FromDate,ToDate,Explanation,IsBlocking)
        SELECT N''METER_ASSIGNMENT_HISTORY_WARNING'',b.meterServiceTypeID,b.BillsID,
               MIN(d.BillDay),MAX(d.BillDay),
               N''فاتورة نشطة تغطي فترة خارج تاريخ ربط العداد الحالي؛ تحقق من السجل التاريخي عند الحاجة دون افتراض سداد أو إعادة فوترة.'',
               CONVERT(BIT,0)
        FROM Housing.Bills b
        JOIN #HistoryDays d ON d.ServiceID=b.meterServiceTypeID
         AND d.BillDay BETWEEN CONVERT(DATE,b.BillsFromDate) AND CONVERT(DATE,b.BillsToDate)
        WHERE b.residentInfoID_FK=@ResidentInfoID AND b.buildingDetailsID=@BuildingDetailsID
          AND b.idaraID_FK=@IdaraID AND b.BillActive=1
          AND b.BillChargeTypeID_FK IN (2,3,4)
          AND b.meterID IS NOT NULL
          AND NOT EXISTS
          (
            SELECT 1 FROM Housing.MeterForBuilding link
            WHERE link.meterID_FK=b.meterID
              AND link.buildingDetailsID_FK=@BuildingDetailsID AND link.IdaraID_FK=@IdaraID
              AND (link.meterForBuildingActive=1 OR link.meterForBuildingEndDate IS NOT NULL)
              AND (link.meterForBuildingStartDate IS NULL OR CONVERT(DATE,link.meterForBuildingStartDate)<=d.BillDay)
              AND (link.meterForBuildingEndDate IS NULL OR CONVERT(DATE,link.meterForBuildingEndDate)>=d.BillDay)
          )
        GROUP BY b.meterServiceTypeID,b.BillsID;

        IF @Action=N''PREVIEW''
          INSERT INTO #Issues(IssueType,ServiceID,BillsID,FromDate,ToDate,Explanation,IsBlocking)
          SELECT N''AUTO_SPLIT_UNASSIGNED_BILL'',ct.MeterServiceTypeID_FK,p.SourceBillsID,
                 p.AssignedFrom,p.AssignedTo,
                 N''فاتورة غير مسندة ستقسم تلقائيًا قبل الإرسال إذا استوفت شروط الأهلية.'',
                 CONVERT(BIT,0)
          FROM #RetroSplitPlan p
          JOIN Housing.Bills b ON b.BillsID=p.SourceBillsID
          JOIN Housing.BillChargeType ct ON ct.BillChargeTypeID=b.BillChargeTypeID_FK;

        INSERT INTO #Issues(IssueType,ServiceID,BillsID,FromDate,ToDate,Explanation)
        SELECT N''DUPLICATE_ACTIVE_BILLS'',d.ServiceID,NULL,MIN(d.BillDay),MAX(d.BillDay),
               N''تغطية متداخلة لفواتير خدمات نشطة؛ يمنع إعادة إصدار الفترة.''
        FROM #HistoryDays d WHERE d.ExistingActiveBillsForDay>1
        GROUP BY d.ServiceID;

        INSERT INTO #Issues(IssueType,ServiceID,BillsID,FromDate,ToDate,Explanation)
        SELECT N''MISSING_READING_INVOICE'',d.ServiceID,NULL,MIN(d.BillDay),MAX(d.BillDay),
               N''توجد أيام قراءة عداد غير مفوترة؛ لا يجوز تحويلها تلقائيًا إلى تقدير.''
        FROM #HistoryDays d
        WHERE d.ExistingActiveBillsForDay=0 AND d.ProposedMethod=''READING_METER''
        GROUP BY d.ServiceID;

        INSERT INTO #Issues(IssueType,ServiceID,BillsID,FromDate,ToDate,Explanation)
        SELECT N''UNSUPPORTED_FIXED_METER'',d.ServiceID,NULL,MIN(d.BillDay),MAX(d.BillDay),
               N''استكمال العداد الثابت المتعدد يحتاج إصدارًا لكل عداد؛ إصدار هذه الفترات موقوف في V0.1.''
        FROM #HistoryDays d
        WHERE d.ExistingActiveBillsForDay=0 AND d.ProposedMethod=''FIXED_METER''
        GROUP BY d.ServiceID;

        INSERT INTO #Issues(IssueType,ServiceID,BillsID,FromDate,ToDate,Explanation)
        SELECT N''NO_EFFECTIVE_RATE'',d.ServiceID,NULL,MIN(d.BillDay),MAX(d.BillDay),
               N''فترة خدمة غير مفوترة بدون تعرفة سارية؛ لا يجوز تطبيق سياسة لاحقة بأثر رجعي.''
        FROM #HistoryDays d
        WHERE d.ExistingActiveBillsForDay=0 AND d.ProposedMethod=''NO_ELIGIBLE_RATE''
        GROUP BY d.ServiceID;

        -- Missing contiguous spans by service/method/policy and month.
        ;WITH Candidates AS
        (
          SELECT d.ServiceID,d.ServiceName,d.BillDay,d.ProposedMethod,d.SelectedPolicyID,
                 DATEFROMPARTS(YEAR(d.BillDay),MONTH(d.BillDay),1) AS CalendarMonth,
                 DATEDIFF(DAY,''20000101'',d.BillDay)-
                  ROW_NUMBER() OVER(PARTITION BY d.ServiceID,YEAR(d.BillDay),MONTH(d.BillDay),
                                                d.ProposedMethod,ISNULL(d.SelectedPolicyID,-1)
                                    ORDER BY d.BillDay) AS IslandKey
          FROM #HistoryDays d
          WHERE d.ExistingActiveBillsForDay=0
            AND d.ProposedMethod IN (''SPACE_ESTIMATED'',''SERVICE_FIXED_FALLBACK'')
        )
        , Grouped AS
        (
          SELECT ServiceID,MAX(ServiceName) AS ServiceName,
                 MIN(BillDay) AS SegmentStart,MAX(BillDay) AS SegmentEnd,
                 ProposedMethod,SelectedPolicyID,COUNT(*) AS CalendarDays
          FROM Candidates
          GROUP BY ServiceID,CalendarMonth,ProposedMethod,SelectedPolicyID,IslandKey
        )
        SELECT CONVERT(INT,ROW_NUMBER() OVER(ORDER BY SegmentStart,ServiceID)) AS SegmentID,
               ServiceID,ServiceName,SegmentStart,SegmentEnd,ProposedMethod,SelectedPolicyID,CalendarDays
        INTO #Segments FROM Grouped;

        -- A non-null active invoice using only PeriodYear/Month blocks a new partial
        -- invoice for that month regardless of the generic daily-preview classification.
        INSERT INTO #Issues(IssueType,ServiceID,BillsID,FromDate,ToDate,Explanation)
        SELECT DISTINCT N''WEAK_MONTH_OVERLAP'',s.ServiceID,b.BillsID,s.SegmentStart,s.SegmentEnd,
               N''فاتورة قائمة بتاريخ فترة ناقص في الشهر نفسه؛ لا يجوز إصدار جزئي بجانبها.''
        FROM #Segments s
        JOIN Housing.Bills b ON b.residentInfoID_FK=@ResidentInfoID
          AND b.buildingDetailsID=@BuildingDetailsID AND b.idaraID_FK=@IdaraID
          AND b.BillActive=1 AND b.BillChargeTypeID_FK IN (2,3,4)
          AND b.PeriodYear=YEAR(s.SegmentStart) AND b.PeriodMonth=MONTH(s.SegmentStart)
          AND (b.BillsFromDate IS NULL OR b.BillsToDate IS NULL)
        LEFT JOIN Housing.BillChargeType ct ON ct.BillChargeTypeID=b.BillChargeTypeID_FK
        WHERE COALESCE(b.meterServiceTypeID,ct.MeterServiceTypeID_FK)=s.ServiceID;

        IF @Action=N''PREVIEW''
        BEGIN
          SELECT @ExitRequestActionID AS Exit54,@ResidentInfoID AS ResidentInfoID,
                 @BuildingDetailsID AS BuildingDetailsID,@IdaraID AS IdaraID,
                 @HistoryFrom AS PeriodFrom,@HistoryTo AS PeriodTo,
                 @CurrentStage60 AS Stage60;
          SELECT IssueType,ServiceID,BillsID,FromDate,ToDate,Explanation,IsBlocking FROM #Issues
          ORDER BY IssueType,ServiceID,BillsID;
          SELECT SegmentID,ServiceID,ServiceName,SegmentStart,SegmentEnd,ProposedMethod,
                 SelectedPolicyID,CalendarDays FROM #Segments ORDER BY SegmentStart,ServiceID;
          SELECT d.ServiceID,MAX(d.ServiceName) AS ServiceName,
                 COUNT(*) AS TotalDays,
                 SUM(CASE WHEN d.ExistingActiveBillsForDay=0
                                AND d.ProposedMethod NOT IN (''NOT_LINKED_TO_IDARA'',''NOT_LINKED_TO_BUILDING'')
                           THEN 1 ELSE 0 END) AS UnbilledDays,
                 SUM(CASE WHEN d.ExistingActiveBillsForDay>1 THEN 1 ELSE 0 END) AS DuplicateDays
          FROM #HistoryDays d GROUP BY d.ServiceID ORDER BY d.ServiceID;
          SELECT CASE WHEN EXISTS(SELECT 1 FROM #Issues WHERE IsBlocking=1) THEN ''BLOCKED''
                      ELSE ''ELIGIBLE_FOR_LIMITED_GENERATE'' END AS PreviewDecision,
                 (SELECT COUNT(*) FROM #Issues WHERE IsBlocking=1) AS IssueCount,
                 (SELECT COUNT(*) FROM #Issues WHERE IsBlocking=0) AS WarningCount,
                 (SELECT COUNT(*) FROM #Segments) AS MissingSegments;
          RETURN;
        END;

        IF EXISTS (SELECT 1 FROM #Issues WHERE IsBlocking=1)
            THROW 50001,N''الفوترة التاريخية غير مؤهلة: توجد فجوات قراءة أو تعرفة/تغطية غير موثوقة؛ نفذ PREVIEW.'',1;

        -- Safe subset only: homogeneous estimation/fallback within a gap.
        -- We fail closed if the financial configuration changes inside a segment.
        CREATE TABLE #NewBills(BillsID BIGINT PRIMARY KEY,ServiceID INT,SegmentStart DATE,SegmentEnd DATE,Method NVARCHAR(25));
        DECLARE @SegmentID INT=0,@SegmentMax INT=(SELECT ISNULL(MAX(SegmentID),0) FROM #Segments);
        DECLARE @ServiceID INT,@SegmentStart DATE,@SegmentEnd DATE,@Method NVARCHAR(25),
                @PolicyID BIGINT,@BillingDays INT,@ChargeTypeID INT,@TaxID INT,
                @TaxRatePercent DECIMAL(18,6),@TaxApplicable BIT,@TaxInclusive BIT,
                @BeforeTax DECIMAL(18,2),@TaxAmount DECIMAL(18,2),@TotalPrice DECIMAL(18,2),
                @FixedAmount DECIMAL(18,2),@PeriodID INT,@BuildingNo NVARCHAR(200),
                @UtilityTypeID INT,@BillID BIGINT,@CalculationID BIGINT;
        SELECT @BuildingNo=bd.buildingDetailsNo,@UtilityTypeID=bd.buildingUtilityTypeID_FK
        FROM Housing.BuildingDetails bd
        WHERE bd.buildingDetailsID=@BuildingDetailsID AND bd.IdaraId_FK=@IdaraID;

        CREATE TABLE #SpaceAmounts
        (
          BuildingSpaceTypeID INT,SpaceCode NVARCHAR(50),SpaceName NVARCHAR(100),
          SpaceCount INT,AverageConsumption DECIMAL(18,6),UsageFactor DECIMAL(18,6),
          UnitPrice DECIMAL(18,6),UnitCode NVARCHAR(30),
          BeforeTax DECIMAL(18,2),Tax DECIMAL(18,2),Total DECIMAL(18,2)
        );
        WHILE @SegmentID<@SegmentMax
        BEGIN
          SET @SegmentID=@SegmentID+1;
          SELECT @ServiceID=ServiceID,@SegmentStart=SegmentStart,@SegmentEnd=SegmentEnd,
                 @Method=ProposedMethod,@PolicyID=SelectedPolicyID
          FROM #Segments WHERE SegmentID=@SegmentID;
          SET @ChargeTypeID=NULL; SET @TaxID=NULL; SET @TaxRatePercent=NULL;
          SET @FixedAmount=NULL; SET @TaxApplicable=1; SET @TaxInclusive=0;
          SET @BeforeTax=NULL; SET @TaxAmount=NULL; SET @TotalPrice=NULL;

          -- Count 30/360 billable days, preserving current exit-service convention.
          SET @BillingDays=(YEAR(@SegmentEnd)-YEAR(@SegmentStart))*360
             +(MONTH(@SegmentEnd)-MONTH(@SegmentStart))*30
             +CASE WHEN @SegmentEnd=EOMONTH(@SegmentEnd) AND DAY(@SegmentEnd)<30 THEN 30
                   WHEN DAY(@SegmentEnd)>30 THEN 30 ELSE DAY(@SegmentEnd) END
             -CASE WHEN @SegmentStart=EOMONTH(@SegmentStart) AND DAY(@SegmentStart)<30 THEN 30
                   WHEN DAY(@SegmentStart)>30 THEN 30 ELSE DAY(@SegmentStart) END +1;
          IF @BillingDays<1 OR @BillingDays>30
             THROW 50001,N''عدد أيام الفوترة التاريخية غير صحيح وفق 30/360.'',1;

          -- Configuration must not change inside this segment: tax, space applicability,
          -- fallback rate, and estimation inputs must remain stable day-by-day.
          IF @Method=N''SPACE_ESTIMATED''
          BEGIN
            SELECT @TaxApplicable=p.TaxApplicable,@TaxInclusive=p.TaxInclusive
            FROM Housing.EstimatedBillingPolicy p
            WHERE p.EstimatedBillingPolicyID=@PolicyID AND p.EstimatedBillingPolicyActive=1
              AND p.EffectiveFrom<=@SegmentStart
              AND (p.EffectiveTo IS NULL OR p.EffectiveTo>=@SegmentEnd);
            IF @@ROWCOUNT<>1
                THROW 50001,N''سياسة التقدير غير متاحة طوال الفترة.'',1;
            IF EXISTS
            (
              SELECT 1 FROM Housing.BuildingSpace sp
              JOIN Housing.EstimatedBillingPolicyDetails pd
                ON pd.BuildingSpaceTypeID_FK=sp.BuildingSpaceTypeID_FK
               AND pd.MeterServiceTypeID_FK=@ServiceID
               AND pd.EstimatedBillingPolicyID_FK=@PolicyID
               AND pd.EstimatedBillingPolicyDetailsActive=1
              WHERE sp.BuildingDetailsID_FK=@BuildingDetailsID AND sp.BuildingSpaceActive=1
                AND ((sp.BuildingSpaceStartDate>@SegmentStart AND sp.BuildingSpaceStartDate<=@SegmentEnd)
                   OR (sp.BuildingSpaceEndDate>=@SegmentStart AND sp.BuildingSpaceEndDate<@SegmentEnd))
            ) THROW 50001,N''تغيرت الفراغات المؤهلة خلال الفترة؛ يلزم تقسيم أكثر دقة.'',1;
          END
          ELSE
          BEGIN
            SELECT TOP (1) @FixedAmount=r.FixedAmount
            FROM Housing.MeterServiceTypeFixedAmount r
            WHERE r.MeterServiceTypeID_FK=@ServiceID AND r.FixedAmount>0
              AND (r.idaraID_FK=@IdaraID OR r.idaraID_FK IS NULL)
              AND (r.MeterServiceTypeFixedAmountActive=1 OR r.MeterServiceTypeFixedAmountEndDate IS NOT NULL)
              AND (r.MeterServiceTypeFixedAmountStartDate IS NULL OR CONVERT(DATE,r.MeterServiceTypeFixedAmountStartDate)<=@SegmentStart)
              AND (r.MeterServiceTypeFixedAmountEndDate IS NULL OR CONVERT(DATE,r.MeterServiceTypeFixedAmountEndDate)>=@SegmentEnd)
            ORDER BY CASE WHEN r.idaraID_FK=@IdaraID THEN 0 ELSE 1 END,
                     r.MeterServiceTypeFixedAmountStartDate DESC,r.MeterServiceTypeFixedAmountID DESC;
            IF @FixedAmount IS NULL THROW 50001,N''التعرفة الثابتة غير صالحة طوال الفترة.'',1;
            IF EXISTS
            (
              SELECT 1 FROM Housing.MeterServiceTypeFixedAmount r
              WHERE r.MeterServiceTypeID_FK=@ServiceID
                AND (r.idaraID_FK=@IdaraID OR r.idaraID_FK IS NULL)
                AND r.FixedAmount>0
                AND r.MeterServiceTypeFixedAmountStartDate>@SegmentStart
                AND r.MeterServiceTypeFixedAmountStartDate<=@SegmentEnd
            ) THROW 50001,N''تغيرت التعرفة الثابتة خلال الفترة؛ يلزم التقسيم.'',1;
          END;

          SELECT TOP(1) @TaxID=t.taxID,@TaxRatePercent=t.taxRate
          FROM dbo.Tax t
          WHERE t.taxActive=1 AND CONVERT(DATE,t.taxStartDate)<=@SegmentStart
            AND (t.taxEndDate IS NULL OR CONVERT(DATE,t.taxEndDate)>=@SegmentEnd)
          ORDER BY t.taxStartDate DESC,t.taxID DESC;
          IF @TaxApplicable=1 AND @TaxRatePercent IS NULL
              THROW 50001,N''ضريبة الخدمات غير متاحة طوال فترة الفاتورة.'',1;
          IF EXISTS
          (
            SELECT 1 FROM dbo.Tax t WHERE t.taxStartDate>@SegmentStart AND t.taxStartDate<=@SegmentEnd
              AND t.taxActive=1
          ) THROW 50001,N''تغيرت الضريبة خلال الفترة؛ يلزم تقسيمها.'',1;

          SELECT TOP (1) @ChargeTypeID=ct.BillChargeTypeID
          FROM Housing.BillChargeType ct
          WHERE ct.MeterServiceTypeID_FK=@ServiceID AND ct.BillChargeTypeActive=1
            AND ct.BillChargeTypeID IN (2,3,4)
          ORDER BY ct.BillChargeTypeID;
          IF @ChargeTypeID IS NULL
              THROW 50001,N''نوع رسم الخدمة غير متاح.'',1;

          DELETE FROM #SpaceAmounts;
          IF @Method=N''SPACE_ESTIMATED''
          BEGIN
            ;WITH SpaceCounts AS
            (
              SELECT sp.BuildingSpaceTypeID_FK,COUNT(*) AS SpaceCount
              FROM Housing.BuildingSpace sp
              WHERE sp.BuildingDetailsID_FK=@BuildingDetailsID AND sp.BuildingSpaceActive=1
                AND (sp.BuildingSpaceStartDate IS NULL OR CONVERT(DATE,sp.BuildingSpaceStartDate)<=@SegmentStart)
                AND (sp.BuildingSpaceEndDate IS NULL OR CONVERT(DATE,sp.BuildingSpaceEndDate)>=@SegmentEnd)
              GROUP BY sp.BuildingSpaceTypeID_FK
            )
            INSERT INTO #SpaceAmounts
            SELECT typ.BuildingSpaceTypeID,typ.BuildingSpaceTypeCode,typ.BuildingSpaceTypeName_A,
                   sc.SpaceCount,rule_.AverageDailyConsumption,rule_.UsageFactor,rule_.UnitPrice,rule_.UnitCode,
                   CAST(CASE WHEN @TaxApplicable=1 AND @TaxInclusive=1
                           THEN raw_.RawAmount/(1+ISNULL(@TaxRatePercent,0)/100.0)
                           ELSE raw_.RawAmount END AS DECIMAL(18,2)),
                   CAST(CASE WHEN @TaxApplicable=0 THEN 0
                           WHEN @TaxInclusive=1 THEN raw_.RawAmount-raw_.RawAmount/(1+ISNULL(@TaxRatePercent,0)/100.0)
                           ELSE raw_.RawAmount*@TaxRatePercent/100.0 END AS DECIMAL(18,2)),
                   CAST(CASE WHEN @TaxApplicable=1 AND @TaxInclusive=0
                           THEN raw_.RawAmount*(1+@TaxRatePercent/100.0)
                           ELSE raw_.RawAmount END AS DECIMAL(18,2))
            FROM SpaceCounts sc
            JOIN Housing.BuildingSpaceType typ
              ON typ.BuildingSpaceTypeID=sc.BuildingSpaceTypeID_FK AND typ.BuildingSpaceTypeActive=1
            JOIN Housing.EstimatedBillingPolicyDetails rule_
              ON rule_.EstimatedBillingPolicyID_FK=@PolicyID
             AND rule_.MeterServiceTypeID_FK=@ServiceID
             AND rule_.BuildingSpaceTypeID_FK=sc.BuildingSpaceTypeID_FK
             AND rule_.EstimatedBillingPolicyDetailsActive=1
            CROSS APPLY
            (SELECT CAST(sc.SpaceCount*rule_.AverageDailyConsumption*rule_.UsageFactor
                        *rule_.UnitPrice*@BillingDays AS DECIMAL(18,6)) AS RawAmount) raw_;
            IF NOT EXISTS(SELECT 1 FROM #SpaceAmounts)
               THROW 50001,N''لا توجد فراغات مؤهلة للفاتورة التاريخية.'',1;
            SELECT @BeforeTax=SUM(BeforeTax),@TaxAmount=SUM(Tax),@TotalPrice=SUM(Total)
            FROM #SpaceAmounts;
          END
          ELSE
          BEGIN
            SET @BeforeTax=CAST(@FixedAmount*@BillingDays/30.0 AS DECIMAL(18,2));
            SET @TaxAmount=CASE WHEN @TaxApplicable=1 THEN
                          CAST(@BeforeTax*@TaxRatePercent/100.0 AS DECIMAL(18,2)) ELSE 0 END;
            SET @TotalPrice=@BeforeTax+@TaxAmount;
          END;
          IF @TotalPrice IS NULL OR @TotalPrice<=0
              THROW 50001,N''مبلغ الفاتورة التاريخية غير صالح.'',1;
          SET @PeriodID=NULL;
          SELECT TOP(1) @PeriodID=p.billPeriodID
          FROM Housing.BillPeriodType bt JOIN Housing.BillPeriod p
            ON p.billPeriodTypeID_FK=bt.billPeriodTypeID AND p.IdaraId_FK=@IdaraID
          WHERE bt.meterServiceTypeID_FK=@ServiceID
            AND p.billPeriodStartDate<=@SegmentStart AND p.billPeriodEndDate>=@SegmentEnd
          ORDER BY p.billPeriodID DESC;

          -- Idempotency with shared row-range locks: no duplicate for any day.
          IF EXISTS
          (
            SELECT 1 FROM Housing.Bills b WITH (UPDLOCK,HOLDLOCK)
            LEFT JOIN Housing.BillChargeType ct ON ct.BillChargeTypeID=b.BillChargeTypeID_FK
            WHERE b.residentInfoID_FK=@ResidentInfoID AND b.buildingDetailsID=@BuildingDetailsID
              AND b.idaraID_FK=@IdaraID AND b.BillActive=1
              AND b.BillChargeTypeID_FK IN (2,3,4)
              AND COALESCE(b.meterServiceTypeID,ct.MeterServiceTypeID_FK)=@ServiceID
              AND CONVERT(DATE,b.BillsFromDate)<=@SegmentEnd
              AND CONVERT(DATE,b.BillsToDate)>=@SegmentStart
          ) THROW 50001,N''توجد فاتورة متداخلة مع الفترة المستهدفة؛ تم إيقاف الإصدار.'',1;

          INSERT INTO Housing.Bills
          (BillsUID,BillChargeTypeID_FK,BillTypeID_FK,CurrentPeriodID,PeriodMonth,PeriodYear,
           CurrentPeriodTax,meterNo,meterID,meterName_A,buildingDetailsNo,buildingUtilityTypeID,
           buildingDetailsID,meterTypeID,meterServiceTypeID,residentInfoID_FK,generalNo_FK,
           CurrentRead,LastRead,ReadDiff,PRICE,PRICETAX,meterServicePrice,meterServicePriceTAX,
           TotalPrice,BillsFromDate,BillsToDate,BillActive,idaraID_FK,entryData,hostName,ExitRequestActionID_FK)
          VALUES
          (NEWID(),@ChargeTypeID,2,@PeriodID,MONTH(@SegmentStart),YEAR(@SegmentStart),
           ISNULL(@TaxRatePercent,0),NULL,NULL,NULL,@BuildingNo,@UtilityTypeID,
           @BuildingDetailsID,NULL,@ServiceID,@ResidentInfoID,@GeneralNo,
           0,0,0,@BeforeTax,@TaxAmount,0,0,@TotalPrice,@SegmentStart,@SegmentEnd,
           1,@IdaraID,@EntryData,@HostName,NULL);
          SET @BillID=SCOPE_IDENTITY();
          INSERT Housing.HousingSwapBillLink(housingSwapFinancialPreparationID_FK,BillsID_FK,LinkRole,IsActive,IdaraID,entryData,hostName) VALUES(@PrepID,@BillID,2,1,@IdaraID,@EntryData,@HostName);
          INSERT INTO Housing.BillCalculation
          (BillsID_FK,CalculationMethod,EstimatedBillingPolicyID_FK,BillingDays,TaxApplicable,TaxInclusive,
           TaxID_FK,TaxRate,AmountBeforeTax,TaxAmount,TotalAmount,CalculationReason,entryData,hostName)
          VALUES
          (@BillID,@Method,@PolicyID,@BillingDays,@TaxApplicable,@TaxInclusive,
           CASE WHEN @TaxApplicable=1 THEN @TaxID ELSE NULL END,
           CASE WHEN @TaxApplicable=1 THEN @TaxRatePercent/100.0 ELSE 0 END,
           @BeforeTax,@TaxAmount,@TotalPrice,
           CONCAT(N''استكمال خدمة تاريخية للتبديل؛ التحضير '',@PrepID),@EntryData,@HostName);
          SET @CalculationID=SCOPE_IDENTITY();
          IF @Method=N''SPACE_ESTIMATED''
          BEGIN
            INSERT INTO Housing.BillCalculationDetails
            (BillCalculationID_FK,BuildingSpaceTypeID_FK,SpaceTypeCode,SpaceTypeName_A,SpaceCount,
             AverageDailyConsumption,UsageFactor,UnitPrice,UnitCode,BillingDays,
             AmountBeforeTax,TaxAmount,TotalAmount,entryData,hostName)
            SELECT @CalculationID,BuildingSpaceTypeID,SpaceCode,SpaceName,SpaceCount,
                   AverageConsumption,UsageFactor,UnitPrice,UnitCode,@BillingDays,
                   BeforeTax,Tax,Total,@EntryData,@HostName FROM #SpaceAmounts;
          END;
          INSERT INTO dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes)
          VALUES (N''[Housing].[Bills]'',N''GENERATEHISTORICALSERVICEBILL'',@BillID,@EntryData,
                  CONCAT(N''SwapPrep='',@PrepID,N''; Service='',@ServiceID,
                         N''; From='',CONVERT(NVARCHAR(10),@SegmentStart,23),
                         N''; To='',CONVERT(NVARCHAR(10),@SegmentEnd,23)));
          INSERT INTO #NewBills VALUES(@BillID,@ServiceID,@SegmentStart,@SegmentEnd,@Method);
        END;
        IF @ReturnResult=1 SELECT BillsID,ServiceID,SegmentStart,SegmentEnd,Method FROM #NewBills ORDER BY SegmentStart,ServiceID;
        IF @InitialTransactionCount=0 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @InitialTransactionCount=0 AND XACT_STATE()<>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;';
 PRINT N'DEFINITION_ACCEPTED: Housing.GenerateHousingSwapHistoricalServiceBills';
 -- 01_SQL/GenerateHousingSwapServiceBills.draft.sql | blob 0ee7c9ea9cb10595558cb27ece32b872bc0bed16
 SET @CurrentObject=N'Housing.GenerateHousingSwapServiceBills';
 EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE Housing.GenerateHousingSwapServiceBills
 @PrepID BIGINT,@IdaraID BIGINT,@EntryData NVARCHAR(20),@HostName NVARCHAR(200),@ExitDate DATE
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @@TRANCOUNT<>1 OR XACT_STATE()<>1 THROW 50001,N''تتطلب العملية معاملة التحضير.'',1;
 -- Internal worker: require caller-owned financial coordination lock.
 IF @IdaraID IS NULL OR @IdaraID<=0 OR APPLOCK_MODE(N''public'',CONCAT(N''Housing.BillingWriter:'',@IdaraID),N''Transaction'')<>N''Exclusive''
 THROW 50001,N''لم يتم حجز المعالجة المالية للتحضير.'',1;
 DECLARE @Action NVARCHAR(20)=N''GENERATE'',@ExitRequestActionID BIGINT=NULL,
 @ResidentInfoID BIGINT,@GeneralNo BIGINT,@BuildingDetailsID BIGINT,@OccupentDate DATE;
 SELECT @ResidentInfoID=d.residentInfoID_FK,@BuildingDetailsID=d.fromBuildingDetailsID_FK,
 @OccupentDate=p.OccupancyStartDate,@GeneralNo=a.generalNo_FK
 FROM Housing.HousingSwapFinancialPreparation p WITH(UPDLOCK,HOLDLOCK)
 JOIN Housing.HousingSwapDetails d ON d.housingSwapDetailsID=p.housingSwapDetailsID_FK
 JOIN Housing.HousingSwap s ON s.housingSwapID=d.housingSwapID_FK
 JOIN Housing.HousingSwapBuildingReservation r ON r.housingSwapID_FK=s.housingSwapID AND r.buildingDetailsID_FK=d.fromBuildingDetailsID_FK AND r.IsReleased=0
 JOIN Housing.BuildingAction a ON a.buildingActionID=d.oldOccupancyActionID_FK
 WHERE p.housingSwapFinancialPreparationID=@PrepID AND p.IsClosed=0 AND p.PreparationStatus=1 AND p.IdaraID=@IdaraID
 AND d.IsReleased=0 AND s.IsClosed=0 AND s.housingSwapStatusID_FK=1 AND d.IdaraID=p.IdaraID AND s.IdaraID=p.IdaraID AND r.IdaraID=p.IdaraID
 AND a.buildingActionTypeID_FK=2 AND a.buildingActionActive=1 AND a.IdaraId_FK=p.IdaraID
 AND a.residentInfoID_FK=d.residentInfoID_FK AND a.buildingDetailsID_FK=d.fromBuildingDetailsID_FK
 AND EXISTS(SELECT 1 FROM Housing.V_Occupant w WHERE w.ActionID=d.rootActionID_FK AND w.LastActionID=d.oldOccupancyActionID_FK AND w.residentInfoID=d.residentInfoID_FK AND w.buildingDetailsID=d.fromBuildingDetailsID_FK AND w.IdaraId=@IdaraID AND w.LastActionTypeID=2 AND w.ExitDate IS NULL);
 IF @@ROWCOUNT<>1 OR @ResidentInfoID IS NULL OR @GeneralNo IS NULL OR @OccupentDate IS NULL OR @ExitDate IS NULL OR @ExitDate<@OccupentDate
 THROW 50001,N''سياق الطرف المحجوز غير مكتمل.'',1;
 -- PREVIEW does not generate bills and deliberately requires no enrolled cycle.
    -- It is NOT an authorization to perform a financial operation.
    DECLARE @MonthStart DATE = DATEFROMPARTS(YEAR(@ExitDate),MONTH(@ExitDate),1);
    IF @OccupentDate IS NOT NULL AND @OccupentDate > @MonthStart SET @MonthStart = @OccupentDate;

    IF @ExitDate IS NULL OR @BuildingDetailsID IS NULL OR @ResidentInfoID IS NULL OR @IdaraID IS NULL
        THROW 50001, N''بيانات الفحص ناقصة'', 1;

    IF OBJECT_ID(''tempdb..#ExitServiceDayPreview'') IS NOT NULL DROP TABLE #ExitServiceDayPreview;

    ;WITH Days AS
    (
        SELECT @MonthStart AS BillDay
        UNION ALL
        SELECT DATEADD(DAY,1,BillDay) FROM Days WHERE BillDay < @ExitDate
    )
    SELECT
          d.BillDay
        , st.meterServiceTypeID AS ServiceID
        , st.meterServiceTypeName_A AS ServiceName
        , CONVERT(INT,CASE WHEN dept.HasLink=1 THEN 1 ELSE 0 END) AS LinkedToIdara
        , CONVERT(INT,CASE WHEN service.HasLink=1 THEN 1 ELSE 0 END) AS LinkedToBuilding
        , ISNULL(reading.CountMeters,0) AS ReadingMeters
        , ISNULL(fixed.CountMeters,0) AS FixedMeters
        , selectedPolicy.EstimatedBillingPolicyID AS SelectedPolicyID
        , ISNULL(spaces.MatchedSpaces,0) AS EligibleSpaces
        , ISNULL(fallback.CountRates,0) AS FixedFallbackRates
        , ISNULL(existingBill.CountBills,0) AS ExistingActiveBillsForDay
        , CONVERT(VARCHAR(25),CASE
            WHEN dept.HasLink IS NULL THEN ''NOT_LINKED_TO_IDARA''
            WHEN reading.CountMeters > 0 THEN ''READING_METER''
            WHEN fixed.CountMeters > 0 THEN ''FIXED_METER''
            WHEN service.HasLink IS NULL THEN ''NOT_LINKED_TO_BUILDING''
            WHEN spaces.MatchedSpaces > 0 THEN ''SPACE_ESTIMATED''
            WHEN fallback.CountRates > 0 THEN ''SERVICE_FIXED_FALLBACK''
            ELSE ''NO_ELIGIBLE_RATE'' END) AS ProposedMethod
    INTO #ExitServiceDayPreview
    FROM Days d
    CROSS JOIN Housing.MeterServiceType st
    OUTER APPLY
    (
        SELECT TOP (1) 1 AS HasLink
        FROM Housing.MeterServiceTypeLinkedWithIdara il
        WHERE il.MeterServiceTypeID_FK=st.meterServiceTypeID
          AND (il.Idara_FK=@IdaraID OR il.Idara_FK IS NULL)
          AND (il.MeterServiceTypeLinkedWithIdaraActive=1 OR il.MeterServiceTypeLinkedWithIdaraEndDate IS NOT NULL)
          AND (il.MeterServiceTypeLinkedWithIdaraStartDate IS NULL OR CONVERT(date,il.MeterServiceTypeLinkedWithIdaraStartDate)<=d.BillDay)
          AND (il.MeterServiceTypeLinkedWithIdaraEndDate IS NULL OR CONVERT(date,il.MeterServiceTypeLinkedWithIdaraEndDate)>=d.BillDay)
    ) dept
    OUTER APPLY
    (
        SELECT TOP(1) 1 AS HasLink
        FROM Housing.BuildingDetailsMeterServices s
        WHERE s.BuildingDetailsID_FK=@BuildingDetailsID
          AND s.IdaraId_FK=@IdaraID
          AND s.MeterServicesTypeID_FK=st.meterServiceTypeID
          AND (s.BuildingDetailsMeterServicesActive=1 OR s.BuildingDetailsMeterServicesEndDate IS NOT NULL)
          AND (s.BuildingDetailsMeterServicesStartDate IS NULL OR CONVERT(date,s.BuildingDetailsMeterServicesStartDate)<=d.BillDay)
          AND (s.BuildingDetailsMeterServicesEndDate IS NULL OR CONVERT(date,s.BuildingDetailsMeterServicesEndDate)>=d.BillDay)
    ) service
    OUTER APPLY
    (
        SELECT COUNT(*) AS CountMeters
        FROM Housing.MeterForBuilding link
        JOIN Housing.Meter m ON m.meterID=link.meterID_FK
        JOIN Housing.MeterType mt ON mt.meterTypeID=m.meterTypeID_FK
        WHERE link.buildingDetailsID_FK=@BuildingDetailsID
          AND link.IdaraID_FK=@IdaraID
          AND link.meterForBuildingActive=1 AND m.meterActive=1 AND mt.meterTypeActive=1
          AND mt.IdaraId_FK=@IdaraID
          AND mt.meterServiceTypeID_FK=st.meterServiceTypeID
          AND mt.MeterCalculateTypeID_FK=1
          AND (link.meterForBuildingStartDate IS NULL OR CONVERT(date,link.meterForBuildingStartDate)<=d.BillDay)
          AND (link.meterForBuildingEndDate IS NULL OR CONVERT(date,link.meterForBuildingEndDate)>=d.BillDay)
          AND (m.meterStartDate IS NULL OR CONVERT(date,m.meterStartDate)<=d.BillDay)
          AND (m.meterEndDate IS NULL OR CONVERT(date,m.meterEndDate)>=d.BillDay)
    ) reading
    OUTER APPLY
    (
        SELECT COUNT(*) AS CountMeters
        FROM Housing.MeterForBuilding link
        JOIN Housing.Meter m ON m.meterID=link.meterID_FK
        JOIN Housing.MeterType mt ON mt.meterTypeID=m.meterTypeID_FK
        WHERE link.buildingDetailsID_FK=@BuildingDetailsID
          AND link.IdaraID_FK=@IdaraID
          AND link.meterForBuildingActive=1 AND m.meterActive=1 AND mt.meterTypeActive=1
          AND mt.IdaraId_FK=@IdaraID
          AND mt.meterServiceTypeID_FK=st.meterServiceTypeID
          AND mt.MeterCalculateTypeID_FK=2
          AND (link.meterForBuildingStartDate IS NULL OR CONVERT(date,link.meterForBuildingStartDate)<=d.BillDay)
          AND (link.meterForBuildingEndDate IS NULL OR CONVERT(date,link.meterForBuildingEndDate)>=d.BillDay)
          AND (m.meterStartDate IS NULL OR CONVERT(date,m.meterStartDate)<=d.BillDay)
          AND (m.meterEndDate IS NULL OR CONVERT(date,m.meterEndDate)>=d.BillDay)
    ) fixed
    OUTER APPLY
    (
        SELECT TOP(1) p.EstimatedBillingPolicyID
        FROM Housing.EstimatedBillingPolicy p
        WHERE p.EstimatedBillingPolicyActive=1
          AND (p.IdaraID_FK=@IdaraID OR p.IdaraID_FK IS NULL)
          AND p.EffectiveFrom<=d.BillDay
          AND (p.EffectiveTo IS NULL OR p.EffectiveTo>=d.BillDay)
        ORDER BY CASE WHEN p.IdaraID_FK=@IdaraID THEN 0 ELSE 1 END,
                 p.EffectiveFrom DESC,p.EstimatedBillingPolicyID DESC
    ) selectedPolicy
    OUTER APPLY
    (
        /* An eligible space overlapping ANY part of this period qualifies as an input.
           The future billing engine must preserve the user''s whole-period rule. */
        SELECT COUNT(*) AS MatchedSpaces
        FROM Housing.BuildingSpace sp
        JOIN Housing.EstimatedBillingPolicyDetails policyRule
          ON policyRule.BuildingSpaceTypeID_FK=sp.BuildingSpaceTypeID_FK
         AND policyRule.MeterServiceTypeID_FK=st.meterServiceTypeID
         AND policyRule.EstimatedBillingPolicyID_FK=selectedPolicy.EstimatedBillingPolicyID
         AND policyRule.EstimatedBillingPolicyDetailsActive=1
        WHERE sp.BuildingDetailsID_FK=@BuildingDetailsID AND sp.BuildingSpaceActive=1
          AND (sp.BuildingSpaceStartDate IS NULL OR CONVERT(date,sp.BuildingSpaceStartDate)<=@ExitDate)
          AND (sp.BuildingSpaceEndDate IS NULL OR CONVERT(date,sp.BuildingSpaceEndDate)>=@MonthStart)
    ) spaces
    OUTER APPLY
    (
        SELECT COUNT(*) AS CountRates
        FROM Housing.MeterServiceTypeFixedAmount amount
        WHERE amount.MeterServiceTypeID_FK=st.meterServiceTypeID
          AND (amount.idaraID_FK=@IdaraID OR amount.idaraID_FK IS NULL)
          AND amount.FixedAmount>0
          AND (amount.MeterServiceTypeFixedAmountActive=1 OR amount.MeterServiceTypeFixedAmountEndDate IS NOT NULL)
          AND (amount.MeterServiceTypeFixedAmountStartDate IS NULL OR CONVERT(date,amount.MeterServiceTypeFixedAmountStartDate)<=d.BillDay)
          AND (amount.MeterServiceTypeFixedAmountEndDate IS NULL OR CONVERT(date,amount.MeterServiceTypeFixedAmountEndDate)>=d.BillDay)
    ) fallback
    OUTER APPLY
    (
        SELECT COUNT(*) AS CountBills
        FROM Housing.Bills b
        LEFT JOIN Housing.BillChargeType chargeType
          ON chargeType.BillChargeTypeID=b.BillChargeTypeID_FK
        WHERE b.residentInfoID_FK=@ResidentInfoID
          AND b.buildingDetailsID=@BuildingDetailsID
          AND b.idaraID_FK=@IdaraID
          AND (b.meterServiceTypeID=st.meterServiceTypeID
               OR (b.meterServiceTypeID IS NULL AND chargeType.MeterServiceTypeID_FK=st.meterServiceTypeID))
          AND b.BillActive=1
          AND b.BillChargeTypeID_FK IN (2,3,4)
          AND COALESCE(CONVERT(date,b.BillsFromDate),
                CASE WHEN b.PeriodYear BETWEEN 1753 AND 9999 AND b.PeriodMonth BETWEEN 1 AND 12
                THEN DATEFROMPARTS(b.PeriodYear,b.PeriodMonth,1) END) <=d.BillDay
          AND COALESCE(CONVERT(date,b.BillsToDate),
                CASE WHEN b.PeriodYear BETWEEN 1753 AND 9999 AND b.PeriodMonth BETWEEN 1 AND 12
                THEN EOMONTH(DATEFROMPARTS(b.PeriodYear,b.PeriodMonth,1)) END) >=d.BillDay
    ) existingBill
    WHERE st.meterServiceTypeActive=1
      AND (st.meterServiceTypeStartDate IS NULL OR CONVERT(date,st.meterServiceTypeStartDate)<=d.BillDay)
      AND (st.meterServiceTypeEndDate IS NULL OR CONVERT(date,st.meterServiceTypeEndDate)>=d.BillDay)
    OPTION (MAXRECURSION 40);

    IF @Action = N''PREVIEW''
    BEGIN
    -- Result 1: per-service method and date spans (NO prices or invoice changes).
    ;WITH Numbered AS
    (
        SELECT *, DATEDIFF(DAY,CONVERT(date,''20000101'',112),BillDay)
            - ROW_NUMBER() OVER(PARTITION BY ServiceID,ProposedMethod,ISNULL(SelectedPolicyID,-1),
                                          CASE WHEN ExistingActiveBillsForDay>0 THEN 1 ELSE 0 END
                                ORDER BY BillDay) AS IslandKey
        FROM #ExitServiceDayPreview
    )
    SELECT ServiceID,MAX(ServiceName) AS ServiceName,
           MIN(BillDay) AS SegmentStart,MAX(BillDay) AS SegmentEnd,
           ProposedMethod,SelectedPolicyID,
           MAX(ReadingMeters) AS MaxReadingMeters,
           MAX(FixedMeters) AS MaxFixedMeters,
           MAX(EligibleSpaces) AS MaxEligibleSpaces,
           MAX(FixedFallbackRates) AS MaxFallbackRates,
           MAX(ExistingActiveBillsForDay) AS MaxExistingBillsPerDay,
           COUNT(*) AS DaysInSegment
    FROM Numbered
    GROUP BY ServiceID,ProposedMethod,SelectedPolicyID,
             CASE WHEN ExistingActiveBillsForDay>0 THEN 1 ELSE 0 END,IslandKey
    ORDER BY ServiceID,SegmentStart;

    -- Result 2: Any unexpected changes in method/policy within the same exit month.
    SELECT ServiceID,MAX(ServiceName) AS ServiceName,
           COUNT(DISTINCT ProposedMethod) AS DistinctMethods,
           COUNT(DISTINCT ISNULL(SelectedPolicyID,-1)) AS DistinctPolicyIDs,
           SUM(CASE WHEN ExistingActiveBillsForDay>0 THEN 1 ELSE 0 END) AS DaysWithExistingBill,
           SUM(CASE WHEN ProposedMethod IN (''NO_ELIGIBLE_RATE'',''NOT_LINKED_TO_BUILDING'')
                    AND LinkedToIdara=1 THEN 1 ELSE 0 END) AS DaysWithMissingBuildingRate
    FROM #ExitServiceDayPreview
    GROUP BY ServiceID
    ORDER BY ServiceID;

    -- Result 3: Existing service bills overlapping the proposed month, if any.
    SELECT b.BillsID,b.BillTypeID_FK,b.BillChargeTypeID_FK,b.meterServiceTypeID,
           b.BillsFromDate,b.BillsToDate,b.PeriodYear,b.PeriodMonth,
           b.ExitRequestActionID_FK,b.TotalPrice,b.BillActive
    FROM Housing.Bills b
    WHERE b.residentInfoID_FK=@ResidentInfoID
      AND b.buildingDetailsID=@BuildingDetailsID
      AND b.idaraID_FK=@IdaraID
      AND b.BillActive=1 AND b.BillChargeTypeID_FK IN (2,3,4)
      AND COALESCE(CONVERT(date,b.BillsFromDate),
            CASE WHEN b.PeriodYear BETWEEN 1753 AND 9999 AND b.PeriodMonth BETWEEN 1 AND 12
            THEN DATEFROMPARTS(b.PeriodYear,b.PeriodMonth,1) END)<=@ExitDate
      AND COALESCE(CONVERT(date,b.BillsToDate),
            CASE WHEN b.PeriodYear BETWEEN 1753 AND 9999 AND b.PeriodMonth BETWEEN 1 AND 12
            THEN EOMONTH(DATEFROMPARTS(b.PeriodYear,b.PeriodMonth,1)) END)>=@MonthStart
    ORDER BY b.BillsToDate DESC,b.BillsID DESC;

    DROP TABLE #ExitServiceDayPreview;
    RETURN;
    END;

    -- EXIT_SERVICE_GENERATE_V1: never produces a reading-meter invoice.
    -- REGENERATE/CANCEL remain disabled until paid-bill and refund safeguards are implemented.
    IF @Action = N''GENERATE''
    BEGIN
        DECLARE @PriorTranCount INT = @@TRANCOUNT;
        BEGIN TRY
            IF @PriorTranCount = 0 BEGIN TRANSACTION;

            DECLARE @AppLockResult INT;
            DECLARE @AppLockResource NVARCHAR(255) =
                CONCAT(N''ExitServiceCycle:'',@IdaraID,N'':'',@ResidentInfoID,N'':'',@BuildingDetailsID);
            EXEC @AppLockResult = sys.sp_getapplock
                 @Resource = @AppLockResource
               , @LockMode = N''Exclusive'', @LockOwner = N''Transaction'', @LockTimeout = 15000;
            IF @AppLockResult < 0
                THROW 50001, N''تعذر حجز معالجة خدمات الإخلاء؛ أعد المحاولة.'', 1;

            -- Swap context validated above; original exit-cycle guard remains in original procedure.
-- EXIT_SERVICE_DAY_SEGMENTS_V2 (DRAFT): charge only uncovered eligible days.
            -- All authorization, cycle-state and locking guards above remain unchanged.
            -- Fail closed when an existing active bill cannot be assigned a trustworthy period.
            IF EXISTS
            (
                SELECT 1 FROM Housing.Bills b WITH (UPDLOCK,HOLDLOCK)
                LEFT JOIN Housing.BillChargeType ct ON ct.BillChargeTypeID=b.BillChargeTypeID_FK
                WHERE b.residentInfoID_FK=@ResidentInfoID AND b.buildingDetailsID=@BuildingDetailsID
                  AND b.idaraID_FK=@IdaraID AND b.BillActive=1
                  AND b.BillChargeTypeID_FK IN (2,3,4)
                  AND (b.meterServiceTypeID IS NOT NULL OR ct.MeterServiceTypeID_FK IS NOT NULL)
                  AND
                  (
                    (b.BillsFromDate IS NULL AND (b.PeriodYear NOT BETWEEN 1900 AND 9999 OR b.PeriodMonth NOT BETWEEN 1 AND 12))
                    OR (b.BillsToDate IS NULL AND (b.PeriodYear NOT BETWEEN 1900 AND 9999 OR b.PeriodMonth NOT BETWEEN 1 AND 12))
                  )
            )
                THROW 50001, N''توجد فاتورة خدمة نشطة لا يمكن تحديد فترة تغطيتها؛ يلزم مراجعتها قبل إصدار الإخلاء.'', 1;

            DECLARE @TaxID INT=NULL, @TaxRatePercent DECIMAL(18,6)=NULL;
            SELECT TOP (1) @TaxID=t.taxID, @TaxRatePercent=t.taxRate
            FROM dbo.Tax t WHERE t.taxActive=1
              AND CONVERT(date,t.taxStartDate)<=@ExitDate
              AND (t.taxEndDate IS NULL OR CONVERT(date,t.taxEndDate)>=@ExitDate)
            ORDER BY t.taxStartDate DESC,t.taxID DESC;

            -- Daily candidates. The reading-meter billing route owns all reading-meter days.
            -- Fixed-meter rows must be generated per meter, not just per service.
            CREATE TABLE #ExitChargeDays
            (
                BillDay DATE NOT NULL,
                ServiceID INT NOT NULL,
                Method VARCHAR(25) NOT NULL,
                PolicyID BIGINT NULL,
                MeterID BIGINT NULL,
                MeterTypeID INT NULL,
                MeterNo NVARCHAR(100) NULL,
                MeterName NVARCHAR(200) NULL,
                FixedAmount DECIMAL(18,2) NULL,
                RateStatus NVARCHAR(30) NULL
            );
            -- For SERVICE_FIXED_FALLBACK / SPACE_ESTIMATED / missing-rate service paths.
            INSERT INTO #ExitChargeDays
                (BillDay,ServiceID,Method,PolicyID,FixedAmount,RateStatus)
            SELECT p.BillDay,p.ServiceID,
                   CASE WHEN p.ProposedMethod=''SPACE_ESTIMATED''
                        THEN ''SPACE_ESTIMATED'' ELSE ''SERVICE_FIXED_FALLBACK'' END,
                   CASE WHEN p.ProposedMethod=''SPACE_ESTIMATED'' THEN p.SelectedPolicyID ELSE NULL END,
                   CASE WHEN p.ProposedMethod=''SPACE_ESTIMATED'' THEN NULL
                        ELSE COALESCE(rate.FixedAmount,0) END,
                   CASE WHEN p.ProposedMethod=''SPACE_ESTIMATED'' THEN NULL
                        WHEN rate.FixedAmount IS NULL THEN N''MISSING_RATE_ZERO''
                        WHEN rate.FixedAmount=0 THEN N''ZERO_CONFIGURED_RATE''
                        ELSE N''POSITIVE_RATE'' END
            FROM #ExitServiceDayPreview p
            OUTER APPLY
            (
                SELECT TOP (1) fr.FixedAmount
                FROM Housing.MeterServiceTypeFixedAmount fr
                WHERE fr.MeterServiceTypeID_FK=p.ServiceID
                  AND (fr.idaraID_FK=@IdaraID OR fr.idaraID_FK IS NULL)
                  AND (fr.MeterServiceTypeFixedAmountActive=1 OR fr.MeterServiceTypeFixedAmountEndDate IS NOT NULL)
                  AND (fr.MeterServiceTypeFixedAmountStartDate IS NULL OR CONVERT(date,fr.MeterServiceTypeFixedAmountStartDate)<=p.BillDay)
                  AND (fr.MeterServiceTypeFixedAmountEndDate IS NULL OR CONVERT(date,fr.MeterServiceTypeFixedAmountEndDate)>=p.BillDay)
                ORDER BY CASE WHEN fr.idaraID_FK=@IdaraID THEN 0 ELSE 1 END,
                         fr.MeterServiceTypeFixedAmountStartDate DESC,fr.MeterServiceTypeFixedAmountID DESC
            ) rate
            WHERE p.LinkedToIdara=1 AND p.LinkedToBuilding=1
              AND p.ReadingMeters=0 AND p.FixedMeters=0
              AND p.ProposedMethod IN (''SPACE_ESTIMATED'',''SERVICE_FIXED_FALLBACK'',''NO_ELIGIBLE_RATE'');

            -- FIXED_METER rows: one day per eligible physical fixed meter.
            INSERT INTO #ExitChargeDays
                (BillDay,ServiceID,Method,MeterID,MeterTypeID,MeterNo,MeterName,FixedAmount,RateStatus)
            SELECT DISTINCT p.BillDay,p.ServiceID,''FIXED_METER'',m.meterID,mt.meterTypeID,
                   m.meterNo,m.meterName_A,COALESCE(rate.FixedAmount,0),
                   CASE WHEN rate.FixedAmount IS NULL THEN N''MISSING_RATE_ZERO''
                        WHEN rate.FixedAmount=0 THEN N''ZERO_CONFIGURED_RATE''
                        ELSE N''POSITIVE_RATE'' END
            FROM #ExitServiceDayPreview p
            JOIN Housing.MeterForBuilding link
              ON link.buildingDetailsID_FK=@BuildingDetailsID AND link.IdaraID_FK=@IdaraID
            JOIN Housing.Meter m ON m.meterID=link.meterID_FK
            JOIN Housing.MeterType mt ON mt.meterTypeID=m.meterTypeID_FK
            OUTER APPLY
            (
                SELECT TOP (1) fr.FixedAmount
                FROM Housing.MeterTypeFixedAmount fr
                WHERE fr.MeterTypeID_FK=mt.meterTypeID
                  AND (fr.idaraID_FK=@IdaraID OR fr.idaraID_FK IS NULL)
                  AND (fr.MeterTypeFixedAmountActive=1 OR fr.MeterTypeFixedAmountEndDate IS NOT NULL)
                  AND (fr.MeterTypeFixedAmountStartDate IS NULL OR CONVERT(date,fr.MeterTypeFixedAmountStartDate)<=p.BillDay)
                  AND (fr.MeterTypeFixedAmountEndDate IS NULL OR CONVERT(date,fr.MeterTypeFixedAmountEndDate)>=p.BillDay)
                ORDER BY CASE WHEN fr.idaraID_FK=@IdaraID THEN 0 ELSE 1 END,
                         fr.MeterTypeFixedAmountStartDate DESC,fr.MeterTypeFixedAmountID DESC
            ) rate
            WHERE p.LinkedToIdara=1 AND p.ReadingMeters=0 AND p.FixedMeters>0
              AND mt.meterServiceTypeID_FK=p.ServiceID AND mt.MeterCalculateTypeID_FK=2
              AND mt.IdaraId_FK=@IdaraID
              AND link.meterForBuildingActive=1 AND m.meterActive=1 AND mt.meterTypeActive=1
              AND (link.meterForBuildingStartDate IS NULL OR CONVERT(date,link.meterForBuildingStartDate)<=p.BillDay)
              AND (link.meterForBuildingEndDate IS NULL OR CONVERT(date,link.meterForBuildingEndDate)>=p.BillDay)
              AND (m.meterStartDate IS NULL OR CONVERT(date,m.meterStartDate)<=p.BillDay)
              AND (m.meterEndDate IS NULL OR CONVERT(date,m.meterEndDate)>=p.BillDay);

            -- Prevent accidental omission if preview says fixed meters exist, but none is enumerable.
            IF EXISTS
            (
                SELECT 1 FROM #ExitServiceDayPreview p
                WHERE p.ReadingMeters=0 AND p.FixedMeters>0
                  AND (SELECT COUNT(*) FROM #ExitChargeDays d
                       WHERE d.BillDay=p.BillDay AND d.ServiceID=p.ServiceID AND d.Method=''FIXED_METER'')<>p.FixedMeters
            )
                THROW 50001, N''تعذر مطابقة جميع العدادات الثابتة خلال فترة الإخلاء.'', 1;

            -- Coverage is per service for non-meter services; per meter for fixed-meter services.
            -- A reading-meter bill must NOT silently mask a different fixed meter.
            -- Explicit dates win; period fallback is used only for legacy null dates.
            CREATE TABLE #ExitUncoveredDays
            (
                BillDay DATE NOT NULL, ServiceID INT NOT NULL, Method VARCHAR(25) NOT NULL,
                PolicyID BIGINT NULL, MeterID BIGINT NULL, MeterTypeID INT NULL,
                MeterNo NVARCHAR(100) NULL, MeterName NVARCHAR(200) NULL,
                FixedAmount DECIMAL(18,2) NULL, RateStatus NVARCHAR(30) NULL
            );
            INSERT INTO #ExitUncoveredDays
            SELECT d.* FROM #ExitChargeDays d
            WHERE NOT EXISTS
            (
                SELECT 1
                FROM Housing.Bills b WITH (UPDLOCK,HOLDLOCK)
                LEFT JOIN Housing.BillChargeType ct ON ct.BillChargeTypeID=b.BillChargeTypeID_FK
                WHERE b.residentInfoID_FK=@ResidentInfoID AND b.buildingDetailsID=@BuildingDetailsID
                  AND b.idaraID_FK=@IdaraID AND b.BillActive=1
                  AND b.BillChargeTypeID_FK IN (2,3,4)
                  AND (b.meterServiceTypeID=d.ServiceID
                       OR (b.meterServiceTypeID IS NULL AND ct.MeterServiceTypeID_FK=d.ServiceID))
                  AND ( (d.MeterID IS NULL AND b.meterID IS NULL)
                        OR (d.MeterID IS NOT NULL AND b.meterID=d.MeterID) )
                  AND COALESCE(CONVERT(date,b.BillsFromDate),
                        CASE WHEN b.PeriodYear BETWEEN 1900 AND 9999 AND b.PeriodMonth BETWEEN 1 AND 12
                             THEN DATEFROMPARTS(b.PeriodYear,b.PeriodMonth,1) END)<=d.BillDay
                  AND COALESCE(CONVERT(date,b.BillsToDate),
                        CASE WHEN b.PeriodYear BETWEEN 1900 AND 9999 AND b.PeriodMonth BETWEEN 1 AND 12
                             THEN EOMONTH(DATEFROMPARTS(b.PeriodYear,b.PeriodMonth,1)) END)>=d.BillDay
            );

            -- Group consecutive missing dates with matching method, meter, rate and policy.
            CREATE TABLE #BillTargets
            (
                TargetID INT IDENTITY(1,1) PRIMARY KEY,
                ServiceID INT NOT NULL, Method VARCHAR(25) NOT NULL,
                ChargeTypeID INT NULL,
                SegmentFrom DATE NOT NULL, SegmentTo DATE NOT NULL,
                PolicyID BIGINT NULL, MeterID BIGINT NULL, MeterTypeID INT NULL,
                MeterNo NVARCHAR(100) NULL, MeterName NVARCHAR(200) NULL,
                FixedAmount DECIMAL(18,2) NULL, RateStatus NVARCHAR(30) NULL,
                TaxApplicable BIT NOT NULL, TaxInclusive BIT NOT NULL
            );
            ;WITH Islands AS
            (
                SELECT d.*,
                       DATEDIFF(DAY,CONVERT(date,''20000101'',112),d.BillDay)
                        - ROW_NUMBER() OVER
                          (PARTITION BY d.ServiceID,d.Method,ISNULL(d.MeterID,-1),
                                        ISNULL(d.PolicyID,-1),ISNULL(d.FixedAmount,-1),ISNULL(d.RateStatus,N''-'')
                           ORDER BY d.BillDay) AS IslandKey
                FROM #ExitUncoveredDays d
            ), Segments AS
            (
                SELECT ServiceID,Method,PolicyID,MeterID,MeterTypeID,
                       MAX(MeterNo) MeterNo,MAX(MeterName) MeterName,
                       FixedAmount,RateStatus, MIN(BillDay) SegmentFrom,MAX(BillDay) SegmentTo
                FROM Islands
                GROUP BY ServiceID,Method,PolicyID,MeterID,MeterTypeID,FixedAmount,RateStatus,IslandKey
            )
            INSERT INTO #BillTargets
                (ServiceID,Method,ChargeTypeID,SegmentFrom,SegmentTo,PolicyID,MeterID,MeterTypeID,
                 MeterNo,MeterName,FixedAmount,RateStatus,TaxApplicable,TaxInclusive)
            SELECT s.ServiceID,s.Method,ct.BillChargeTypeID,s.SegmentFrom,s.SegmentTo,
                   s.PolicyID,s.MeterID,s.MeterTypeID,s.MeterNo,s.MeterName,s.FixedAmount,s.RateStatus,
                   COALESCE(p.TaxApplicable,CONVERT(bit,1)),COALESCE(p.TaxInclusive,CONVERT(bit,0))
            FROM Segments s
            OUTER APPLY
            (
                SELECT TOP (1) BillChargeTypeID FROM Housing.BillChargeType ct
                WHERE ct.MeterServiceTypeID_FK=s.ServiceID AND ct.BillChargeTypeActive=1
                  AND ct.BillChargeTypeID IN (2,3,4)
                ORDER BY ct.BillChargeTypeID
            ) ct
            LEFT JOIN Housing.EstimatedBillingPolicy p
              ON s.Method=''SPACE_ESTIMATED''
             AND p.EstimatedBillingPolicyID=s.PolicyID AND p.EstimatedBillingPolicyActive=1;

            IF EXISTS (SELECT 1 FROM #BillTargets WHERE ChargeTypeID IS NULL)
                THROW 50001, N''لا يوجد نوع رسم نشط مطابق للخدمة.'', 1;
            IF EXISTS (SELECT 1 FROM #BillTargets WHERE Method=''SPACE_ESTIMATED'' AND PolicyID IS NULL)
                THROW 50001, N''سياسة تقدير الخدمات غير متاحة.'', 1;
            IF @TaxRatePercent IS NULL AND EXISTS (SELECT 1 FROM #BillTargets WHERE TaxApplicable=1)
                THROW 50001, N''تعذر تحديد ضريبة الخدمات السارية في تاريخ الإخلاء.'', 1;

            DECLARE @BillID BIGINT, @TargetID INT=0, @TotalTargets INT;
            SELECT @TotalTargets=COUNT(*) FROM #BillTargets;
            DECLARE @BuildingNo NVARCHAR(200), @UtilityTypeID INT;
            SELECT @BuildingNo=bd.buildingDetailsNo,@UtilityTypeID=bd.buildingUtilityTypeID_FK
            FROM Housing.BuildingDetails bd
            WHERE bd.buildingDetailsID=@BuildingDetailsID AND bd.IdaraId_FK=@IdaraID;

            WHILE @TargetID < @TotalTargets
            BEGIN
                SET @TargetID=@TargetID+1;
                DECLARE @TargetService INT,@TargetCharge INT,@TargetMethod VARCHAR(25),
                        @TargetPolicy BIGINT,@TargetMeter BIGINT,@TargetMeterType INT,
                        @TargetMeterNo NVARCHAR(100),@TargetMeterName NVARCHAR(200),
                        @TargetFixed DECIMAL(18,2),@TargetRateStatus NVARCHAR(30),
                        @SegmentFrom DATE,@SegmentTo DATE,@TaxApp BIT,@TaxIncl BIT;
                SELECT @TargetService=ServiceID,@TargetCharge=ChargeTypeID,
                       @TargetMethod=Method,@TargetPolicy=PolicyID,
                       @TargetMeter=MeterID,@TargetMeterType=MeterTypeID,
                       @TargetMeterNo=MeterNo,@TargetMeterName=MeterName,
                       @TargetFixed=FixedAmount,@TargetRateStatus=RateStatus,
                       @SegmentFrom=SegmentFrom,@SegmentTo=SegmentTo,
                       @TaxApp=TaxApplicable,@TaxIncl=TaxInclusive
                FROM #BillTargets WHERE TargetID=@TargetID;

                -- 30/360 segment convention, mirroring the existing fixed billing engine.
                DECLARE @SegmentBillingDays INT =
                      (YEAR(@SegmentTo)-YEAR(@SegmentFrom))*360
                    + (MONTH(@SegmentTo)-MONTH(@SegmentFrom))*30
                    + CASE WHEN @SegmentTo=EOMONTH(@SegmentTo) AND DAY(@SegmentTo)<30 THEN 30
                           WHEN DAY(@SegmentTo)>30 THEN 30 ELSE DAY(@SegmentTo) END
                    - CASE WHEN @SegmentFrom=EOMONTH(@SegmentFrom) AND DAY(@SegmentFrom)<30 THEN 30
                           WHEN DAY(@SegmentFrom)>30 THEN 30 ELSE DAY(@SegmentFrom) END+1;
                IF @SegmentBillingDays NOT BETWEEN 1 AND 30
                    THROW 50001, N''مدة شريحة فوترة خدمات الإخلاء غير صحيحة.'', 1;

                DECLARE @BeforeTax DECIMAL(18,2)=0,@AmountTax DECIMAL(18,2)=0,
                        @AmountTotal DECIMAL(18,2)=0;
                IF @TargetMethod=''SPACE_ESTIMATED''
                BEGIN
                    CREATE TABLE #SpaceAmounts
                    (
                        BuildingSpaceTypeID INT NOT NULL,
                        SpaceCode NVARCHAR(50) NULL,SpaceName NVARCHAR(100) NULL,
                        SpaceCount INT NOT NULL,AverageConsumption DECIMAL(18,6) NOT NULL,
                        UsageFactor DECIMAL(18,6) NOT NULL,UnitPrice DECIMAL(18,6) NOT NULL,
                        UnitCode NVARCHAR(30) NOT NULL,
                        BeforeTax DECIMAL(18,2) NOT NULL,Tax DECIMAL(18,2) NOT NULL,
                        Total DECIMAL(18,2) NOT NULL
                    );
                    ;WITH SpaceCounts AS
                    (
                        SELECT sp.BuildingSpaceTypeID_FK,COUNT(*) AS SpaceCount
                        FROM Housing.BuildingSpace sp
                        WHERE sp.BuildingDetailsID_FK=@BuildingDetailsID AND sp.BuildingSpaceActive=1
                          AND (sp.BuildingSpaceStartDate IS NULL OR sp.BuildingSpaceStartDate<=@SegmentTo)
                          AND (sp.BuildingSpaceEndDate IS NULL OR sp.BuildingSpaceEndDate>=@SegmentFrom)
                        GROUP BY sp.BuildingSpaceTypeID_FK
                    )
                    INSERT #SpaceAmounts
                    SELECT typ.BuildingSpaceTypeID,typ.BuildingSpaceTypeCode,
                           typ.BuildingSpaceTypeName_A,c.SpaceCount,rule_.AverageDailyConsumption,
                           rule_.UsageFactor,rule_.UnitPrice,rule_.UnitCode,
                           CAST(CASE WHEN @TaxApp=1 AND @TaxIncl=1
                                     THEN raw_.RawAmount/(1+ISNULL(@TaxRatePercent,0)/100.0)
                                     ELSE raw_.RawAmount END AS DECIMAL(18,2)),
                           CAST(CASE WHEN @TaxApp=0 THEN 0
                                     WHEN @TaxIncl=1 THEN raw_.RawAmount-
                                          raw_.RawAmount/(1+ISNULL(@TaxRatePercent,0)/100.0)
                                     ELSE raw_.RawAmount*(@TaxRatePercent/100.0) END AS DECIMAL(18,2)),
                           CAST(CASE WHEN @TaxApp=1 AND @TaxIncl=0
                                     THEN raw_.RawAmount*(1+@TaxRatePercent/100.0)
                                     ELSE raw_.RawAmount END AS DECIMAL(18,2))
                    FROM SpaceCounts c
                    JOIN Housing.BuildingSpaceType typ ON typ.BuildingSpaceTypeID=c.BuildingSpaceTypeID_FK
                      AND typ.BuildingSpaceTypeActive=1
                    JOIN Housing.EstimatedBillingPolicyDetails rule_
                      ON rule_.EstimatedBillingPolicyID_FK=@TargetPolicy
                     AND rule_.MeterServiceTypeID_FK=@TargetService
                     AND rule_.BuildingSpaceTypeID_FK=c.BuildingSpaceTypeID_FK
                     AND rule_.EstimatedBillingPolicyDetailsActive=1
                    CROSS APPLY
                    (
                        SELECT CAST(c.SpaceCount*rule_.AverageDailyConsumption*
                          rule_.UsageFactor*rule_.UnitPrice*@SegmentBillingDays AS DECIMAL(18,6)) AS RawAmount
                    ) raw_;
                    IF NOT EXISTS(SELECT 1 FROM #SpaceAmounts)
                        THROW 50001, N''لا توجد فراغات مؤهلة لشريحة فاتورة الإخلاء التقديرية.'', 1;
                    SELECT @BeforeTax=SUM(BeforeTax),@AmountTax=SUM(Tax),
                           @AmountTotal=SUM(Total) FROM #SpaceAmounts;
                END
                ELSE
                BEGIN
                    SET @BeforeTax=CAST(@TargetFixed*@SegmentBillingDays/30.0 AS DECIMAL(18,2));
                    SET @AmountTax=CASE WHEN @TaxApp=1
                         THEN CAST(@BeforeTax*@TaxRatePercent/100.0 AS DECIMAL(18,2))
                         ELSE 0 END;
                    SET @AmountTotal=@BeforeTax+@AmountTax;
                END;
                IF @AmountTotal<0 OR @AmountTotal IS NULL
                    THROW 50001, N''المبلغ المحتسب لشريحة فاتورة الإخلاء غير صالح.'', 1;

                DECLARE @PeriodID INT=NULL;
                SELECT TOP(1) @PeriodID=period.billPeriodID
                FROM Housing.BillPeriodType periodType
                JOIN Housing.BillPeriod period ON period.billPeriodTypeID_FK=periodType.billPeriodTypeID
                                           AND period.IdaraId_FK=@IdaraID
                WHERE periodType.meterServiceTypeID_FK=@TargetService
                  AND period.billPeriodStartDate<=@SegmentTo
                  AND period.billPeriodEndDate>=@SegmentFrom
                ORDER BY period.billPeriodID DESC;

                INSERT INTO Housing.Bills
                (BillsUID,BillChargeTypeID_FK,BillTypeID_FK,CurrentPeriodID,
                 PeriodMonth,PeriodYear,CurrentPeriodTax,meterNo,meterID,meterName_A,
                 buildingDetailsNo,buildingUtilityTypeID,buildingDetailsID,meterTypeID,meterServiceTypeID,
                 residentInfoID_FK,generalNo_FK,CurrentRead,LastRead,ReadDiff,
                 PRICE,PRICETAX,meterServicePrice,meterServicePriceTAX,TotalPrice,
                 BillsFromDate,BillsToDate,BillActive,idaraID_FK,entryData,hostName,
                 ExitRequestActionID_FK)
                VALUES
                (NEWID(),@TargetCharge,3,@PeriodID,MONTH(@SegmentFrom),YEAR(@SegmentFrom),
                 ISNULL(@TaxRatePercent,0),@TargetMeterNo,@TargetMeter,@TargetMeterName,
                 @BuildingNo,@UtilityTypeID,@BuildingDetailsID,@TargetMeterType,@TargetService,
                 @ResidentInfoID,@GeneralNo,0,0,0,
                 @BeforeTax,@AmountTax,0,0,@AmountTotal,
                 @SegmentFrom,@SegmentTo,1,@IdaraID,@EntryData,@HostName,@ExitRequestActionID);
                SET @BillID=SCOPE_IDENTITY();
                INSERT Housing.HousingSwapBillLink(housingSwapFinancialPreparationID_FK,BillsID_FK,LinkRole,IsActive,IdaraID,entryData,hostName)
                VALUES(@PrepID,@BillID,2,1,@IdaraID,@EntryData,@HostName);

                INSERT INTO Housing.BillCalculation
                (BillsID_FK,CalculationMethod,EstimatedBillingPolicyID_FK,BillingDays,
                 TaxApplicable,TaxInclusive,TaxID_FK,TaxRate,
                 AmountBeforeTax,TaxAmount,TotalAmount,CalculationReason,entryData,hostName)
                VALUES
                (@BillID,CASE WHEN @TargetMethod=''FIXED_METER'' THEN N''METER_FIXED''
                              ELSE CONVERT(NVARCHAR(40),@TargetMethod) END,
                 @TargetPolicy,@SegmentBillingDays,
                 @TaxApp,@TaxIncl,CASE WHEN @TaxApp=1 THEN @TaxID ELSE NULL END,
                 CASE WHEN @TaxApp=1 THEN @TaxRatePercent/100.0 ELSE 0 END,
                 @BeforeTax,@AmountTax,@AmountTotal,
                 CASE WHEN @TargetRateStatus=N''MISSING_RATE_ZERO''
                      THEN N''MISSING_RATE_ZERO | لم توجد تعرفة مؤهلة؛ رصدت الفترة بقيمة صفرية دون مطالبة.''
                      WHEN @TargetRateStatus=N''ZERO_CONFIGURED_RATE''
                      THEN N''ZERO_CONFIGURED_RATE | التعرفة المعتمدة صفرية لهذه الفترة.''
                      ELSE N''فاتورة خدمات الإخلاء عن أيام غير مغطاة بفواتير سابقة.'' END,
                 @EntryData,@HostName);

                IF @TargetMethod=''SPACE_ESTIMATED''
                BEGIN
                    DECLARE @CalculationID BIGINT=SCOPE_IDENTITY();
                    INSERT INTO Housing.BillCalculationDetails
                    (BillCalculationID_FK,BuildingSpaceTypeID_FK,SpaceTypeCode,SpaceTypeName_A,
                     SpaceCount,AverageDailyConsumption,UsageFactor,UnitPrice,UnitCode,BillingDays,
                     AmountBeforeTax,TaxAmount,TotalAmount,entryData,hostName)
                    SELECT @CalculationID,BuildingSpaceTypeID,SpaceCode,SpaceName,
                           SpaceCount,AverageConsumption,UsageFactor,UnitPrice,UnitCode,@SegmentBillingDays,
                           BeforeTax,Tax,Total,@EntryData,@HostName FROM #SpaceAmounts;
                    DROP TABLE #SpaceAmounts;
                END;
            END;
            IF @PriorTranCount=0 COMMIT TRANSACTION;
            DROP TABLE #ExitServiceDayPreview;
            RETURN;
        END TRY
        BEGIN CATCH
            IF CURSOR_STATUS(''local'',''ServiceCursor'')>=-1
            BEGIN
                IF CURSOR_STATUS(''local'',''ServiceCursor'')>=0 CLOSE ServiceCursor;
                DEALLOCATE ServiceCursor;
            END;
            IF @PriorTranCount=0 AND XACT_STATE()<>0 ROLLBACK TRANSACTION;
            THROW;
        END CATCH;
    END;
END;';
 PRINT N'DEFINITION_ACCEPTED: Housing.GenerateHousingSwapServiceBills';
 -- 01_SQL/PrepareHousingSwapFinancial.integrated.draft.sql | blob a7b24f3f3083afbfef4b9d13926ef704fa8c3356
 SET @CurrentObject=N'Housing.PrepareHousingSwapFinancial';
 EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE Housing.PrepareHousingSwapFinancial
 @ActionID BIGINT,
 @RowVersionToken NVARCHAR(100),
 @SwapRowVersionToken NVARCHAR(100),
 @Cutoff DATE,
 @idaraID_FK NVARCHAR(10),
 @entryData NVARCHAR(20),
 @hostName NVARCHAR(200)
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @@TRANCOUNT<>1 OR XACT_STATE()<>1 THROW 50001,N''تتطلب العملية معاملة بوابة النظام.'',1;
 DECLARE @Idara INT=TRY_CONVERT(INT,@idaraID_FK),@Actor NVARCHAR(20)=@entryData,@Host NVARCHAR(200)=@hostName,
 @User BIGINT=TRY_CONVERT(BIGINT,@entryData),@ReqVersion BINARY(8)=TRY_CONVERT(BINARY(8),@RowVersionToken,1),
 @SwapVersion BINARY(8)=TRY_CONVERT(BINARY(8),@SwapRowVersionToken,1),@SwapID BIGINT,@Type INT,@LockResult INT,@Key BIGINT,@Group INT,@Resource NVARCHAR(255);
 IF @User IS NULL OR @Idara IS NULL OR @Idara<=0 OR @ActionID IS NULL OR @ActionID<=0 OR @ReqVersion IS NULL OR @SwapVersion IS NULL
 OR ISNULL(LEN(@RowVersionToken),0)<>18 OR ISNULL(LEN(@SwapRowVersionToken),0)<>18 OR @Cutoff IS NULL OR @Cutoff>CONVERT(DATE,GETDATE())
 THROW 50001,N''بيانات التحضير غير صحيحة.'',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UsersDetails ud ON ud.usersID_FK=u.usersID WHERE u.usersID=@User AND u.usersActive=1 AND ud.userActive=1 AND ud.IdaraID=@Idara)
 THROW 50001,N''المستخدم لا يتبع للإدارة الحالية.'',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.V_GetListUserPermission v JOIN dbo.ft_UserPagePermissions(@User,N''HousingSwapRequest'') p ON p.permissionTypeName_E=v.permissionTypeName_E WHERE v.userID=@User AND v.menuName_E=N''HousingSwapRequest'' AND v.permissionTypeName_E=N''PREPAREHOUSINGSWAP'' AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK=@Idara) AND CAST(v.permissionStartDate AS DATE)<=CAST(GETDATE() AS DATE) AND (v.permissionEndDate IS NULL OR CAST(v.permissionEndDate AS DATE)>CAST(GETDATE() AS DATE)))
 THROW 50001,N''عفوا لاتملك صلاحية لهذه العملية.'',1;
 -- Candidate billing gate; existing writer integration remains mandatory.
 DECLARE @SwapBillingGateResource NVARCHAR(255)=CONCAT(N''Housing.BillingWriter:'',CONVERT(BIGINT,@Idara));
 EXEC @LockResult=sys.sp_getapplock @Resource=@SwapBillingGateResource,@LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=10000,@DbPrincipal=N''public'';
 IF @LockResult<0 THROW 50001,N''تجري معالجة مالية في الإدارة؛ يرجى إعادة المحاولة.'',1;
 EXEC @LockResult=sys.sp_getapplock @Resource=N''Housing.HousingSwapRequest:Participants'',@LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=10000;
 IF @LockResult<0 THROW 50001,N''تعذر قفل طلب التبديل.'',1;
 SELECT @SwapID=s.housingSwapID,@Type=s.housingSwapTypeID_FK
 FROM Housing.HousingSwap s JOIN Housing.HousingSwapRequest q ON q.housingSwapRequestID=s.housingSwapRequestID_FK
 WHERE q.housingSwapRequestID=@ActionID AND q.IdaraID=@Idara AND q.rowVersion=@ReqVersion AND q.IsClosed=0 AND q.housingSwapRequestStatusID_FK=5
 AND s.IdaraID=@Idara AND s.rowVersion=@SwapVersion AND s.IsClosed=0 AND s.housingSwapStatusID_FK=1 AND s.housingSwapTypeID_FK=q.housingSwapTypeID_FK;
 IF @SwapID IS NULL OR @Type NOT IN(1,2) THROW 50001,N''الطلب غير مؤهل للتحضير أو تغيرت بياناته.'',1;
 DECLARE @Locks TABLE(GroupNo INT,EntityID BIGINT,PRIMARY KEY(GroupNo,EntityID));
 INSERT @Locks SELECT 1,residentInfoID_FK FROM Housing.HousingSwapDetails WHERE housingSwapID_FK=@SwapID AND IsReleased=0;
 INSERT @Locks SELECT 2,buildingDetailsID_FK FROM Housing.HousingSwapBuildingReservation WHERE housingSwapID_FK=@SwapID AND IsReleased=0;
 INSERT @Locks SELECT 3,EntityID FROM @Locks WHERE GroupNo=1;
 WHILE EXISTS(SELECT 1 FROM @Locks)
 BEGIN
 SELECT TOP(1) @Group=GroupNo,@Key=EntityID FROM @Locks ORDER BY GroupNo,EntityID;
 SET @Resource=CASE @Group WHEN 1 THEN CONCAT(N''Housing.ResidentHousing:'',@Key) WHEN 2 THEN CONCAT(N''Housing.Occupancy:'',@Idara,N'':'',@Key) ELSE CONCAT(N''Housing.ResidentOccupancy:'',@Key) END;
 EXEC @LockResult=sys.sp_getapplock @Resource=@Resource,@LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=10000;
 IF @LockResult<0 THROW 50001,N''تعذر قفل أحد الأطراف أو المنازل.'',1;
 DELETE @Locks WHERE GroupNo=@Group AND EntityID=@Key;
 END;
 IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapRequest WITH(UPDLOCK,HOLDLOCK) WHERE housingSwapRequestID=@ActionID AND IdaraID=@Idara AND rowVersion=@ReqVersion AND IsClosed=0 AND housingSwapRequestStatusID_FK=5)
 OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwap WITH(UPDLOCK,HOLDLOCK) WHERE housingSwapID=@SwapID AND IdaraID=@Idara AND rowVersion=@SwapVersion AND IsClosed=0 AND housingSwapStatusID_FK=1)
 THROW 50001,N''تغير الطلب أثناء التحضير.'',1;
 DECLARE @Parties TABLE(PrepID BIGINT PRIMARY KEY,ResidentID BIGINT UNIQUE,HomeID BIGINT UNIQUE,StartDate DATE NOT NULL,GeneralNo BIGINT NOT NULL);
 INSERT @Parties
 SELECT p.housingSwapFinancialPreparationID,d.residentInfoID_FK,d.fromBuildingDetailsID_FK,p.OccupancyStartDate,a.generalNo_FK
 FROM Housing.HousingSwapDetails d WITH(UPDLOCK,HOLDLOCK)
 JOIN Housing.HousingSwapFinancialPreparation p WITH(UPDLOCK,HOLDLOCK) ON p.housingSwapDetailsID_FK=d.housingSwapDetailsID
 JOIN Housing.BuildingAction a ON a.buildingActionID=d.oldOccupancyActionID_FK
 WHERE d.housingSwapID_FK=@SwapID AND d.IsReleased=0 AND d.IdaraID=@Idara AND p.IdaraID=@Idara AND p.IsClosed=0 AND p.PreparationStatus=1 AND p.FinancialCutoffDate IS NULL
 AND a.buildingActionTypeID_FK=2 AND a.buildingActionActive=1 AND a.IdaraId_FK=@Idara AND a.residentInfoID_FK=d.residentInfoID_FK AND a.buildingDetailsID_FK=d.fromBuildingDetailsID_FK
 AND EXISTS(SELECT 1 FROM Housing.V_Occupant w WHERE w.ActionID=d.rootActionID_FK AND w.LastActionID=d.oldOccupancyActionID_FK AND w.residentInfoID=d.residentInfoID_FK AND w.buildingDetailsID=d.fromBuildingDetailsID_FK AND w.IdaraId=@Idara AND w.LastActionTypeID=2 AND w.ExitDate IS NULL AND CONVERT(DATE,w.OccupentDate)=p.OccupancyStartDate);
 IF (SELECT COUNT(*) FROM @Parties)<>CASE WHEN @Type=1 THEN 1 ELSE 2 END OR EXISTS(SELECT 1 FROM @Parties WHERE StartDate>@Cutoff)
 THROW 50001,N''بيانات إشغال أطراف التبديل غير متسقة.'',1;
 DECLARE @Reservations TABLE(ID BIGINT PRIMARY KEY,HomeID BIGINT UNIQUE);
 INSERT @Reservations SELECT housingSwapBuildingReservationID,buildingDetailsID_FK FROM Housing.HousingSwapBuildingReservation WITH(UPDLOCK,HOLDLOCK) WHERE housingSwapID_FK=@SwapID AND IdaraID=@Idara AND IsReleased=0;
 IF (SELECT COUNT(*) FROM @Reservations)<>2 OR EXISTS(SELECT 1 FROM Housing.HousingSwapDetails d WHERE d.housingSwapID_FK=@SwapID AND (NOT EXISTS(SELECT 1 FROM @Reservations r WHERE r.HomeID=d.fromBuildingDetailsID_FK) OR NOT EXISTS(SELECT 1 FROM @Reservations r WHERE r.HomeID=d.toBuildingDetailsID_FK)))
 THROW 50001,N''حجوزات التبديل غير متسقة.'',1;
 -- Candidate meter completeness gate, before any financial writes.
 -- Evaluate eligible consumption meters at the proposed cutoff, never the preview date.
 -- This does not approve the cutoff policy, create exit reads, or calculate service bills.
 DECLARE @HSMExpected TABLE(ReservationID BIGINT NOT NULL,HomeID BIGINT NOT NULL,MeterID BIGINT NOT NULL,MaxRead BIGINT NULL,PRIMARY KEY(ReservationID,MeterID));
 INSERT @HSMExpected(ReservationID,HomeID,MeterID,MaxRead)
 SELECT DISTINCT r.ID,r.HomeID,m.meterID,mt.meterMaxRead
 FROM @Reservations r
 JOIN Housing.MeterForBuilding l WITH(UPDLOCK,HOLDLOCK) ON l.buildingDetailsID_FK=r.HomeID
 JOIN Housing.Meter m WITH(UPDLOCK,HOLDLOCK) ON m.meterID=l.meterID_FK
 JOIN Housing.MeterType mt WITH(UPDLOCK,HOLDLOCK) ON mt.meterTypeID=m.meterTypeID_FK
 WHERE l.IdaraID_FK=@Idara AND l.meterForBuildingActive=1
 AND (l.meterForBuildingStartDate IS NULL OR CONVERT(DATE,l.meterForBuildingStartDate)<=@Cutoff)
 AND (l.meterForBuildingEndDate IS NULL OR CONVERT(DATE,l.meterForBuildingEndDate)>=@Cutoff)
 AND m.IdaraId_FK=@Idara AND m.meterActive=1
 AND (m.meterStartDate IS NULL OR CONVERT(DATE,m.meterStartDate)<=@Cutoff)
 AND (m.meterEndDate IS NULL OR CONVERT(DATE,m.meterEndDate)>=@Cutoff)
 AND mt.IdaraId_FK=@Idara AND mt.meterTypeActive=1 AND mt.MeterCalculateTypeID_FK=1
 AND (mt.meterTypeStartDate IS NULL OR CONVERT(DATE,mt.meterTypeStartDate)<=@Cutoff)
 AND (mt.meterTypeEndDate IS NULL OR CONVERT(DATE,mt.meterTypeEndDate)>=@Cutoff);
 IF EXISTS(SELECT 1 FROM @HSMExpected WHERE MaxRead IS NULL OR MaxRead<=0)
 THROW 50001,N''الحد الأعلى لأحد العدادات غير معرف.'',1;
 IF EXISTS(SELECT MeterID FROM @HSMExpected GROUP BY MeterID HAVING COUNT(*)>1)
 THROW 50001,N''يوجد عداد مشترك بين المنازل المحجوزة؛ يلزم التحقق.'',1;
 IF EXISTS(SELECT 1 FROM @HSMExpected e WHERE
 (SELECT COUNT(*) FROM Housing.MeterForBuilding l WITH(UPDLOCK,HOLDLOCK)
 WHERE l.meterID_FK=e.MeterID AND l.meterForBuildingActive=1
 AND (l.meterForBuildingStartDate IS NULL OR CONVERT(DATE,l.meterForBuildingStartDate)<=@Cutoff)
 AND (l.meterForBuildingEndDate IS NULL OR CONVERT(DATE,l.meterForBuildingEndDate)>=@Cutoff))<>1)
 THROW 50001,N''ارتباط أحد العدادات غير فريد.'',1;
 DECLARE @HSMApproved TABLE(SwapReadID BIGINT PRIMARY KEY,ReservationID BIGINT,MeterID BIGINT,ReadValue BIGINT,ReadAt DATETIME2(3),BaselineID INT NULL,UNIQUE(ReservationID,MeterID));
 INSERT @HSMApproved
 SELECT sr.housingSwapMeterReadID,e.ReservationID,e.MeterID,sr.meterReadValue,sr.dateOfRead,sr.baselineMeterReadID_FK
 FROM @HSMExpected e
 JOIN Housing.HousingSwapMeterRead sr WITH(UPDLOCK,HOLDLOCK)
 ON sr.housingSwapBuildingReservationID_FK=e.ReservationID AND sr.meterID_FK=e.MeterID
 JOIN Housing.HousingSwapBuildingReservation r ON r.housingSwapBuildingReservationID=e.ReservationID
 WHERE sr.IdaraID=@Idara AND sr.IsActive=1 AND sr.approvedAt IS NOT NULL AND sr.approvedBy IS NOT NULL
 AND sr.approvedAt>=sr.dateOfRead AND sr.approvedAt<=SYSDATETIME()
 AND sr.dateOfRead>=r.reservedAt AND sr.dateOfRead<=SYSDATETIME()
 AND CONVERT(DATE,sr.dateOfRead)=@Cutoff -- conservative candidate, pending cutoff policy
 AND sr.meterReadValue BETWEEN 0 AND e.MaxRead
 AND sr.exitMeterReadID_FK IS NULL AND sr.occupancyMeterReadID_FK IS NULL;
 IF (SELECT COUNT(*) FROM @HSMExpected)<>(SELECT COUNT(*) FROM @HSMApproved)
 THROW 50001,N''لم تكتمل القراءات المعتمدة لجميع العدادات المؤهلة.'',1;
 IF EXISTS(SELECT 1 FROM @Reservations r JOIN Housing.HousingSwapMeterRead sr WITH(UPDLOCK,HOLDLOCK)
 ON sr.housingSwapBuildingReservationID_FK=r.ID AND sr.IsActive=1
 WHERE NOT EXISTS(SELECT 1 FROM @HSMApproved a WHERE a.SwapReadID=sr.housingSwapMeterReadID))
 THROW 50001,N''توجد قراءة نشطة غير مطابقة للعدادات المؤهلة.'',1;
 -- Outgoing homes require a verifiable baseline; vacant homes may have no prior read.
 IF EXISTS(SELECT 1 FROM @HSMApproved a JOIN @HSMExpected e ON e.ReservationID=a.ReservationID AND e.MeterID=a.MeterID
 WHERE (a.BaselineID IS NULL AND EXISTS(SELECT 1 FROM @Parties p WHERE p.HomeID=e.HomeID))
 OR (a.BaselineID IS NOT NULL AND NOT EXISTS(SELECT 1 FROM Housing.MeterRead m WITH(UPDLOCK,HOLDLOCK)
 WHERE m.meterReadID=a.BaselineID AND m.meterID_FK=a.MeterID AND m.IdaraID_FK=@Idara
 AND m.buildingDetailsID=e.HomeID AND m.meterReadActive=1 AND COALESCE(m.dateOfRead,m.entryDate)<=a.ReadAt AND m.meterReadValue BETWEEN 0 AND e.MaxRead)))
 THROW 50001,N''القراءة المرجعية غير صالحة للتحضير المالي.'',1;
 IF EXISTS(SELECT 1 FROM @HSMApproved a OUTER APPLY(
 SELECT TOP(1) m.meterReadID FROM Housing.MeterRead m WITH(UPDLOCK,HOLDLOCK)
 WHERE m.meterID_FK=a.MeterID AND m.meterReadActive=1 ORDER BY COALESCE(m.dateOfRead,m.entryDate) DESC,m.meterReadID DESC
 ) latest WHERE ISNULL(latest.meterReadID,-1)<>ISNULL(a.BaselineID,-1))
 THROW 50001,N''تغيرت القراءة المرجعية بعد تسجيل قراءة التبديل.'',1;
 -- Zero eligible meters produces an empty set; no artificial reading is inserted.
 -- Missing/invalid meter metadata, rollover, and financial writer concurrency still need QA.

 -- Original calculator uses GETDATE for tax/tariff context and INT for both readings.
 IF EXISTS(SELECT 1 FROM @HSMApproved a JOIN @HSMExpected e
 ON e.ReservationID=a.ReservationID AND e.MeterID=a.MeterID
 JOIN @Parties p ON p.HomeID=e.HomeID
 WHERE @Cutoff<>CONVERT(DATE,GETDATE())
 OR TRY_CONVERT(INT,a.MeterID) IS NULL OR TRY_CONVERT(INT,e.HomeID) IS NULL
 OR TRY_CONVERT(INT,a.ReadValue) IS NULL)
 THROW 50001,N''تاريخ القطع أو قيمة العداد لا تتوافق مع محرك الفوترة الحالي.'',1;

 DECLARE @HSMOutgoing TABLE(SwapReadID BIGINT PRIMARY KEY,PrepID BIGINT NOT NULL,
 MeterID BIGINT NOT NULL UNIQUE,HomeID BIGINT NOT NULL,ResidentID BIGINT NOT NULL,
 GeneralNo BIGINT NOT NULL,BaselineID INT NOT NULL,NewValue BIGINT NOT NULL,
 OldValue BIGINT NOT NULL,ReadAt DATETIME2(3) NOT NULL);
 INSERT @HSMOutgoing
 SELECT a.SwapReadID,p.PrepID,a.MeterID,e.HomeID,p.ResidentID,p.GeneralNo,
 a.BaselineID,a.ReadValue,m.meterReadValue,a.ReadAt
 FROM @HSMApproved a JOIN @HSMExpected e ON e.ReservationID=a.ReservationID AND e.MeterID=a.MeterID
 JOIN @Parties p ON p.HomeID=e.HomeID
 JOIN Housing.MeterRead m WITH(UPDLOCK,HOLDLOCK) ON m.meterReadID=a.BaselineID
 WHERE m.meterReadActive=1 AND m.IdaraID_FK=@Idara AND m.buildingDetailsID=e.HomeID
 AND m.meterID_FK=a.MeterID AND m.residentInfoID_FK=p.ResidentID
 AND m.generalNo_FK=p.GeneralNo AND COALESCE(m.dateOfRead,m.entryDate)>=p.StartDate
 AND TRY_CONVERT(INT,m.meterReadValue) IS NOT NULL;
 IF (SELECT COUNT(*) FROM @HSMOutgoing)<>(SELECT COUNT(*) FROM @HSMApproved a JOIN @HSMExpected e
 ON e.ReservationID=a.ReservationID AND e.MeterID=a.MeterID JOIN @Parties p ON p.HomeID=e.HomeID)
 THROW 50001,N''القراءة المرجعية لا تطابق المستفيد والمنزل الحاليين.'',1;

 -- A periodic bill or an existing exit bill after the baseline requires explicit
 -- reconciliation, not blind cancellation. Preserve real payments.
 IF EXISTS(SELECT 1 FROM @HSMOutgoing x JOIN Housing.MeterRead base ON base.meterReadID=x.BaselineID
 JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.meterID=x.MeterID AND b.BillActive=1
 LEFT JOIN Housing.MeterRead br ON br.meterReadID=b.meterReadID
 WHERE (b.meterReadID IS NULL OR b.meterReadID<>x.BaselineID) AND
 (br.dateOfRead>=base.dateOfRead OR b.BillsToDate>base.dateOfRead
 OR (br.meterReadID IS NULL AND (b.PeriodYear IS NULL OR b.PeriodMonth IS NULL
 OR b.PeriodYear>YEAR(base.dateOfRead) OR (b.PeriodYear=YEAR(base.dateOfRead) AND b.PeriodMonth>=MONTH(base.dateOfRead))))))
 THROW 50001,N''توجد فاتورة خدمات تحتاج تسوية قبل إنشاء فاتورة التبديل.'',1;


 -- Requires @HSMOutgoing, @Cutoff, @Idara and existing transaction locks.
 DECLARE @HSMPeriodic TABLE(SwapReadID BIGINT NOT NULL,BillID BIGINT NOT NULL,
 ReadID INT NULL,Classification NVARCHAR(50) NOT NULL,PRIMARY KEY(SwapReadID,BillID));
 INSERT @HSMPeriodic
 SELECT x.SwapReadID,b.BillsID,b.meterReadID,
 CASE
 WHEN b.BillTypeID_FK=2 AND b.residentInfoID_FK=x.ResidentID
 AND b.generalNo_FK=x.GeneralNo AND b.buildingDetailsID=x.HomeID AND b.idaraID_FK=@Idara
 AND b.PeriodYear=YEAR(@Cutoff) AND b.PeriodMonth=MONTH(@Cutoff)
 AND mr.meterReadID=x.BaselineID AND mr.meterReadActive=1 AND mr.meterReadTypeID_FK=2
 AND mr.meterID_FK=x.MeterID AND mr.residentInfoID_FK=x.ResidentID AND mr.generalNo_FK=x.GeneralNo
 AND mr.buildingDetailsID=x.HomeID AND mr.IdaraID_FK=@Idara AND mr.meterReadValue=x.OldValue
 AND b.CurrentRead=x.OldValue AND b.TotalPrice IS NOT NULL AND b.TotalPrice>=0
 AND COALESCE(mr.dateOfRead,mr.entryDate)<=x.ReadAt
 AND (b.BillsToDate IS NULL OR CONVERT(DATE,b.BillsToDate)<=@Cutoff)
 THEN N''RETAIN_BASELINE_MONTHLY''
 ELSE N''REQUIRES_RECONCILIATION'' END
 FROM @HSMOutgoing x
 JOIN Housing.MeterRead base ON base.meterReadID=x.BaselineID
 JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.meterID=x.MeterID AND b.BillActive=1
 LEFT JOIN Housing.MeterRead mr WITH(UPDLOCK,HOLDLOCK) ON mr.meterReadID=b.meterReadID
 WHERE (b.PeriodYear=YEAR(@Cutoff) AND b.PeriodMonth=MONTH(@Cutoff))
 OR b.PeriodYear IS NULL OR b.PeriodMonth IS NULL
 OR b.BillsToDate>COALESCE(base.dateOfRead,base.entryDate)
 OR COALESCE(mr.dateOfRead,mr.entryDate)>COALESCE(base.dateOfRead,base.entryDate);
 IF EXISTS(SELECT 1 FROM @HSMPeriodic WHERE Classification=N''REQUIRES_RECONCILIATION'')
 OR EXISTS(SELECT SwapReadID FROM @HSMPeriodic GROUP BY SwapReadID HAVING COUNT(*)>1)
 THROW 50001,N''توجد فاتورة دورية غير مطابقة أو متداخلة؛ يلزم مراجعة مالية.'',1;
 -- Existing native monthly invoice remains active and is linked as role 1
 -- only after the financial activation guard. It is never canceled here.
 -- Reject any existing mutation ownership or conflicting preparation link.
 IF EXISTS(SELECT 1 FROM @HSMPeriodic z JOIN @HSMOutgoing x ON x.SwapReadID=z.SwapReadID
 JOIN Housing.HousingSwapBillLink l WITH(UPDLOCK,HOLDLOCK) ON l.BillsID_FK=z.BillID
 WHERE (l.IsActive=1 AND l.LinkRole>1) OR l.housingSwapFinancialPreparationID_FK=x.PrepID)
 THROW 50001,N''توجد ملكية مالية سابقة للفاتورة الدورية؛ يلزم التحقق.'',1;

 -- Reuse the original calculator, without a new MeterRead yet: sentinel -1
 -- excludes no existing positive identity; require exact returned baseline.
 -- This is only a compatibility preview, never an invoice authorization.
 DECLARE @HSMQuote TABLE(SwapReadID BIGINT, BaselineID INT, MeterID BIGINT,
 HomeID BIGINT, IdaraID BIGINT, ChargeID INT, CurrentRead BIGINT, LastRead BIGINT,
 ReadDiff BIGINT, Price DECIMAL(18,2), PriceTax DECIMAL(18,2),
 ServicePrice DECIMAL(18,2), ServiceTax DECIMAL(18,2), Total DECIMAL(18,2));
 INSERT @HSMQuote
 SELECT x.SwapReadID,f.meterReadID,f.meterID,f.buildingDetailsID,f.IdaraId_FK,
 f.BillChargeTypeID_FK,f.CurrentRead,f.LastRead,f.ReadDiff,f.PRICE,f.PRICETAX,
 f.meterServicePrice,f.meterServicePriceTAX,f.TotalPrice
 FROM @HSMOutgoing x
 CROSS APPLY Housing.CalculteElectrictyBills_ByNewReadValue_ForInsert(x.MeterID,CONVERT(INT,x.NewValue),-1) f;
 IF EXISTS(SELECT 1 FROM @HSMOutgoing x WHERE (SELECT COUNT(*) FROM @HSMQuote q WHERE q.SwapReadID=x.SwapReadID)<>1)
 THROW 50001,N''نتيجة محرك احتساب الخدمات غير فريدة أو مفقودة.'',1;
 IF EXISTS(SELECT 1 FROM @HSMQuote q JOIN @HSMOutgoing x ON x.SwapReadID=q.SwapReadID
 WHERE q.BaselineID IS NULL OR q.BaselineID<>x.BaselineID OR q.MeterID IS NULL OR q.MeterID<>x.MeterID
 OR q.HomeID IS NULL OR q.HomeID<>x.HomeID OR q.IdaraID IS NULL OR q.IdaraID<>@Idara
 OR q.ChargeID IS NULL OR q.CurrentRead IS NULL OR q.CurrentRead<>x.NewValue
 OR q.LastRead IS NULL OR q.LastRead<>x.OldValue OR q.ReadDiff IS NULL OR q.ReadDiff<0
 OR TRY_CONVERT(INT,q.ReadDiff) IS NULL OR q.Price IS NULL OR q.PriceTax IS NULL
 OR q.ServicePrice IS NULL OR q.ServiceTax IS NULL OR q.Total IS NULL
 OR q.Price<0 OR q.PriceTax<0 OR q.ServicePrice<0 OR q.ServiceTax<0 OR q.Total<0)
 THROW 50001,N''تعذر مطابقة مخرجات احتساب الخدمات مع قراءة التبديل.'',1;
 -- Existing calculator handles rollover. Do not introduce a second formula.
 -- Pending: tariff uniqueness, service fee duplication, historical period overlap,
 -- writer lock coordination, exact bill insert and links, cancellation compensation.
 -- No writes are made by this fragment.

 -- Hard stop: these contracts are intentionally not guessed.
 -- Meter approval must prove every required reading and exact exit bill linkage.
 -- Cutoff policy must derive from approved readings and agreed responsibility boundary.
 -- Financial writers must share compatible locks; overlapping bills need tracked compensation.
 THROW 51000,N''لم يعتمد بعد عقد القراءات وتاريخ القطع والتزامن المالي.'',1;
 -- Existing tested rent engine, then historical and current service engines per outgoing party.
DECLARE @RentExisting TABLE(BillsID BIGINT PRIMARY KEY,PrepID BIGINT,FromDate DATE,ToDate DATE,PeriodYear INT,PeriodMonth INT,Amount DECIMAL(18,2));
DECLARE @RentPlan TABLE(PrepID BIGINT,GapFrom DATE,GapTo DATE,Amount DECIMAL(18,2),BillType INT,PRIMARY KEY(PrepID,GapFrom,GapTo));
DECLARE @RentNew TABLE(BillsID BIGINT PRIMARY KEY);
DECLARE @RentExpected INT;
INSERT @RentExisting
SELECT b.BillsID,p.PrepID,CONVERT(DATE,b.BillsFromDate),CONVERT(DATE,b.BillsToDate),b.PeriodYear,b.PeriodMonth,b.TotalPrice
FROM @Parties p JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK)
 ON b.residentInfoID_FK=p.ResidentID AND b.buildingDetailsID=p.HomeID AND b.idaraID_FK=@Idara
WHERE b.BillActive=1 AND b.BillChargeTypeID_FK=1
 AND (b.BillsToDate IS NULL OR CONVERT(DATE,b.BillsToDate)>=p.StartDate);
IF EXISTS(SELECT 1 FROM @RentExisting e JOIN @Parties p ON p.PrepID=e.PrepID
 WHERE (e.FromDate IS NULL OR e.ToDate IS NULL OR e.FromDate>e.ToDate)
 AND (CASE WHEN e.PeriodYear BETWEEN 1753 AND 9999 AND e.PeriodMonth BETWEEN 1 AND 12 THEN EOMONTH(DATEFROMPARTS(e.PeriodYear,e.PeriodMonth,1)) END IS NULL
 OR CASE WHEN e.PeriodYear BETWEEN 1753 AND 9999 AND e.PeriodMonth BETWEEN 1 AND 12 THEN EOMONTH(DATEFROMPARTS(e.PeriodYear,e.PeriodMonth,1)) END>=p.StartDate))
 THROW 50001,N''فاتورة إيجار قائمة بفترة غير موثوقة.'',1;
IF EXISTS(SELECT 1 FROM @RentExisting WHERE ToDate>@Cutoff)
 THROW 50001,N''توجد فاتورة إيجار تتجاوز تاريخ القطع وتحتاج معالجة قبل التحضير.'',1;
;WITH Months AS (
 SELECT p.PrepID,p.StartDate,DATEFROMPARTS(YEAR(p.StartDate),MONTH(p.StartDate),1) MonthStart FROM @Parties p
 UNION ALL
 SELECT PrepID,StartDate,DATEADD(MONTH,1,MonthStart) FROM Months WHERE MonthStart<DATEFROMPARTS(YEAR(@Cutoff),MONTH(@Cutoff),1)
), Days AS (
 SELECT m.PrepID,m.MonthStart,DATEADD(DAY,n.n,m.MonthStart) BillDay FROM Months m
 CROSS JOIN (VALUES(0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),(12),(13),(14),(15),(16),(17),(18),(19),(20),(21),(22),(23),(24),(25),(26),(27),(28),(29),(30)) n(n)
 WHERE DATEADD(DAY,n.n,m.MonthStart)>=m.StartDate AND DATEADD(DAY,n.n,m.MonthStart)<=@Cutoff AND DATEADD(DAY,n.n,m.MonthStart)<=EOMONTH(m.MonthStart)
), Missing AS (
 SELECT d.*,DATEADD(DAY,-CONVERT(INT,ROW_NUMBER() OVER(PARTITION BY d.PrepID,d.MonthStart ORDER BY d.BillDay)),d.BillDay) GroupKey
 FROM Days d WHERE NOT EXISTS(SELECT 1 FROM @RentExisting e WHERE e.PrepID=d.PrepID AND d.BillDay BETWEEN e.FromDate AND e.ToDate)
), Gaps AS (
 SELECT PrepID,MonthStart,MIN(BillDay) GapFrom,MAX(BillDay) GapTo FROM Missing GROUP BY PrepID,MonthStart,GroupKey
)
INSERT @RentPlan
SELECT g.PrepID,g.GapFrom,g.GapTo,CASE WHEN f.CalcFromDate=g.GapFrom AND f.CalcToDate=g.GapTo THEN f.RentForMonth END,
 CASE WHEN g.MonthStart=DATEFROMPARTS(YEAR(@Cutoff),MONTH(@Cutoff),1) THEN 3 ELSE 2 END
FROM Gaps g JOIN @Parties p ON p.PrepID=g.PrepID
OUTER APPLY Housing.fn_CalcBuildingRent_ForOneMonth(CONVERT(INT,p.HomeID),g.GapFrom,YEAR(g.MonthStart),MONTH(g.MonthStart),g.GapTo) f
OPTION(MAXRECURSION 0);
IF EXISTS(SELECT 1 FROM @RentPlan WHERE Amount IS NULL OR Amount<0)
 THROW 50001,N''لم تحدد قيمة الإيجار لفترة غير مفوترة.'',1;
SELECT @RentExpected=COUNT(*) FROM @RentPlan;
INSERT Housing.Bills(BillsUID,BillChargeTypeID_FK,BillTypeID_FK,PeriodMonth,PeriodYear,buildingDetailsID,residentInfoID_FK,generalNo_FK,PRICE,PRICETAX,TotalPrice,buildingRentTypeID_FK,BillsFromDate,BillsToDate,BillActive,idaraID_FK,entryDate,entryData,hostName)
OUTPUT inserted.BillsID INTO @RentNew(BillsID)
SELECT NEWID(),1,g.BillType,MONTH(g.GapFrom),YEAR(g.GapFrom),p.HomeID,p.ResidentID,p.GeneralNo,g.Amount,0,g.Amount,1,g.GapFrom,g.GapTo,1,@Idara,GETDATE(),@Actor,@Host
FROM @RentPlan g JOIN @Parties p ON p.PrepID=g.PrepID
WHERE NOT EXISTS(SELECT 1 FROM Housing.Bills b WITH(UPDLOCK,HOLDLOCK)
 WHERE b.residentInfoID_FK=p.ResidentID AND b.buildingDetailsID=p.HomeID AND b.idaraID_FK=@Idara AND b.BillActive=1 AND b.BillChargeTypeID_FK=1 AND CONVERT(DATE,b.BillsFromDate)<=g.GapTo AND CONVERT(DATE,b.BillsToDate)>=g.GapFrom);
IF @@ROWCOUNT<>@RentExpected THROW 50002,N''فشل حفظ فواتير الإيجار المطلوبة دون تكرار.'',1;
INSERT Housing.HousingSwapBillLink(housingSwapFinancialPreparationID_FK,BillsID_FK,LinkRole,IsActive,IdaraID,entryData,hostName)
SELECT p.PrepID,b.BillsID,2,1,@Idara,@Actor,@Host
FROM @RentNew n JOIN Housing.Bills b ON b.BillsID=n.BillsID JOIN @Parties p ON p.ResidentID=b.residentInfoID_FK AND p.HomeID=b.buildingDetailsID;
IF @@ROWCOUNT<>@RentExpected THROW 50002,N''فشل ربط فواتير الإيجار بتحضير الطرف.'',1;
INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes)
SELECT N''[Housing].[Bills]'',N''HOUSINGSWAP_PREPARATION'',BillsID,@Actor,N''إنشاء فاتورة إيجار ضمن تحضير التبديل.'' FROM @RentNew;

 DECLARE @PrepID BIGINT,@IdaraID INT=@Idara,@EntryData NVARCHAR(20)=@Actor,@HostName NVARCHAR(200)=@Host,@ExitDate DATE=@Cutoff;
DECLARE @ExScope TABLE(ID BIGINT PRIMARY KEY,TypeID BIGINT,Percentage INT,StartAt DATETIME,EndAt DATETIME);
DECLARE @ExPairs TABLE(ExID BIGINT,BillID BIGINT,LinkID BIGINT,PRIMARY KEY(ExID,BillID));
DECLARE @ExBefore TABLE(ID BIGINT PRIMARY KEY);
 DECLARE @Pending TABLE(ID BIGINT PRIMARY KEY);
 INSERT @Pending SELECT PrepID FROM @Parties;
 WHILE EXISTS(SELECT 1 FROM @Pending)
 BEGIN
 SELECT @PrepID=MIN(ID) FROM @Pending;
 -- Clear per-party work tables explicitly; no data can carry over to the second party.
 DELETE FROM @ExScope;
 DELETE FROM @ExPairs;
 DELETE FROM @ExBefore;
 EXEC Housing.GenerateHousingSwapHistoricalServiceBills @PrepID=@PrepID,@IdaraID=@IdaraID,@EntryData=@EntryData,@HostName=@HostName,@ExitDate=@ExitDate;
 -- Reviewed worker scope: current-month fixed/estimated only; does not issue reading-meter bills.
 -- Historical worker covers completed months and rejects unresolved reading gaps/retro-splits.
 EXEC Housing.GenerateHousingSwapServiceBills @PrepID=@PrepID,@IdaraID=@IdaraID,@EntryData=@EntryData,@HostName=@HostName,@ExitDate=@ExitDate;
 DECLARE @ExResident BIGINT,@ExHome BIGINT,@ExStart DATE;
SELECT @ExResident=d.residentInfoID_FK,@ExHome=d.fromBuildingDetailsID_FK,@ExStart=p.OccupancyStartDate
FROM Housing.HousingSwapFinancialPreparation p WITH(UPDLOCK,HOLDLOCK)
JOIN Housing.HousingSwapDetails d ON d.housingSwapDetailsID=p.housingSwapDetailsID_FK
WHERE p.housingSwapFinancialPreparationID=@PrepID AND p.IdaraID=@IdaraID AND p.IsClosed=0 AND p.PreparationStatus=1 AND d.IsReleased=0 AND d.IdaraID=@IdaraID;
IF @@ROWCOUNT<>1 OR @ExitDate IS NULL OR @ExitDate<@ExStart
 THROW 50001,N''سياق تحضير الإعفاء غير صحيح.'',1;

INSERT @ExScope
SELECT e.residentRentExemptionID,e.residentRentExemptionTypeID_FK,t.ResidentRentExemptionTypePercentage,
 e.residentRentExemptionStartDate,e.residentRentExemptionEndDate
FROM Housing.ResidentRentExemption e WITH(UPDLOCK,HOLDLOCK)
LEFT JOIN Housing.ResidentRentExemptionType t ON t.ResidentRentExemptionTypeID=e.residentRentExemptionTypeID_FK
WHERE e.residentInfoID_FK=@ExResident AND e.buildingDetailsID_FK=@ExHome AND e.idaraID_FK=@IdaraID
 AND e.residentRentExemptionActive=1
 AND (e.residentRentExemptionEndDate IS NULL OR CONVERT(DATE,e.residentRentExemptionEndDate)>=@ExStart);
IF EXISTS(SELECT 1 FROM @ExScope WHERE StartAt IS NULL OR TypeID IS NULL OR Percentage IS NULL OR Percentage NOT BETWEEN 1 AND 100 OR CONVERT(DATE,StartAt)>@ExitDate OR (EndAt IS NOT NULL AND EndAt<StartAt))
 THROW 50001,N''إعفاء قائم يحتاج مراجعة قبل تحديد نهاية مسؤوليته.'',1;
-- Existing payment coverage beyond cutoff requires explicit compensation, not broad cancellation.
IF EXISTS(SELECT 1 FROM @ExScope e JOIN Housing.ResidentRentExemptionPayment x WITH(UPDLOCK,HOLDLOCK) ON x.residentRentExemptionID_FK=e.ID WHERE x.paymentActive=1 AND x.exemptionToDate>@ExitDate)
 THROW 50001,N''يوجد سداد إعفاء يمتد بعد تاريخ القطع؛ يلزم معالجة أثره قبل التحضير.'',1;
INSERT Housing.HousingSwapExemptionClosure(housingSwapFinancialPreparationID_FK,residentRentExemptionID_FK,exemptionTypeID_FK,exemptionPercentage,OriginalStartDate,OriginalEndDate,AppliedEndDate,OriginalActive,IsActive,appliedAt,appliedBy,IdaraID,entryData,hostName)
SELECT @PrepID,e.ID,e.TypeID,e.Percentage,e.StartAt,e.EndAt,@ExitDate,1,1,SYSDATETIME(),@EntryData,@IdaraID,@EntryData,@HostName
FROM @ExScope e WHERE e.EndAt IS NULL OR CONVERT(DATE,e.EndAt)>@ExitDate;
DECLARE @ExClosed INT=@@ROWCOUNT;
UPDATE e SET residentRentExemptionEndDate=@ExitDate
FROM Housing.ResidentRentExemption e
JOIN Housing.HousingSwapExemptionClosure c ON c.residentRentExemptionID_FK=e.residentRentExemptionID
WHERE c.housingSwapFinancialPreparationID_FK=@PrepID AND c.IsActive=1 AND e.residentRentExemptionActive=1
 AND e.residentRentExemptionStartDate=c.OriginalStartDate
 AND (e.residentRentExemptionEndDate=c.OriginalEndDate OR (e.residentRentExemptionEndDate IS NULL AND c.OriginalEndDate IS NULL));
IF @@ROWCOUNT<>@ExClosed THROW 50002,N''تغيرت بيانات الإعفاء أثناء التحضير.'',1;

INSERT @ExPairs
SELECT e.ID,b.BillsID,l.housingSwapBillLinkID
FROM @ExScope e JOIN Housing.HousingSwapBillLink l ON l.housingSwapFinancialPreparationID_FK=@PrepID AND l.IsActive=1 AND l.LinkRole IN(2,4)
JOIN Housing.Bills b ON b.BillsID=l.BillsID_FK
WHERE b.BillActive=1 AND b.BillChargeTypeID_FK=1 AND b.residentInfoID_FK=@ExResident AND b.buildingDetailsID=@ExHome AND b.idaraID_FK=@IdaraID
 AND CONVERT(DATE,b.BillsFromDate)<=CASE WHEN e.EndAt IS NOT NULL AND CONVERT(DATE,e.EndAt)<@ExitDate THEN CONVERT(DATE,e.EndAt) ELSE @ExitDate END
 AND CONVERT(DATE,b.BillsToDate)>=CONVERT(DATE,e.StartAt);
DECLARE @ExID BIGINT,@ExBill BIGINT,@ExLink BIGINT;

WHILE EXISTS(SELECT 1 FROM @ExPairs)
BEGIN
 SELECT TOP(1) @ExID=ExID,@ExBill=BillID,@ExLink=LinkID FROM @ExPairs ORDER BY ExID,BillID;
 DELETE FROM @ExBefore;
 INSERT @ExBefore SELECT residentRentExemptionPaymentID FROM Housing.ResidentRentExemptionPayment WITH(UPDLOCK,HOLDLOCK) WHERE residentRentExemptionID_FK=@ExID AND billsID_FK=@ExBill;
 EXEC Housing.SyncRentExemptionPayments @Action=N''GENERATE'',@ResidentRentExemptionID=@ExID,@ThroughDate=@ExitDate,@SourceType=N''SWAP_PREPARATION'',@EntryData=@EntryData,@HostName=@HostName,@TargetBillsID=@ExBill;
 INSERT Housing.HousingSwapExemptionPaymentLink(housingSwapBillLinkID_FK,residentRentExemptionPaymentID_FK,IdaraID,entryData,hostName)
 SELECT @ExLink,x.residentRentExemptionPaymentID,@IdaraID,@EntryData,@HostName
 FROM Housing.ResidentRentExemptionPayment x
 WHERE x.residentRentExemptionID_FK=@ExID AND x.billsID_FK=@ExBill AND x.paymentActive=1 AND x.sourceType=N''SWAP_PREPARATION''
 AND NOT EXISTS(SELECT 1 FROM @ExBefore old WHERE old.ID=x.residentRentExemptionPaymentID);
 DELETE @ExPairs WHERE ExID=@ExID AND BillID=@ExBill;
END;
INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes)
SELECT N''[Housing].[ResidentRentExemption]'',N''HOUSINGSWAP_PREPARATION'',residentRentExemptionID_FK,@EntryData,N''تحديد نهاية الإعفاء في المنزل السابق ضمن تحضير التبديل.''
FROM Housing.HousingSwapExemptionClosure WHERE housingSwapFinancialPreparationID_FK=@PrepID AND IsActive=1;
 DELETE @Pending WHERE ID=@PrepID;
 END;
 -- Meter write core: scope separated from current fixed/estimated worker.
 -- The global activation guard above remains; no production enablement.
 -- Link only positively classified existing monthly invoices as immutable role 1.
 INSERT Housing.HousingSwapBillLink(housingSwapFinancialPreparationID_FK,BillsID_FK,LinkRole,IsActive,IdaraID,entryData,hostName)
 SELECT x.PrepID,z.BillID,1,1,@Idara,@Actor,@Host
 FROM @HSMPeriodic z JOIN @HSMOutgoing x ON x.SwapReadID=z.SwapReadID
 WHERE z.Classification=N''RETAIN_BASELINE_MONTHLY'';
 IF @@ROWCOUNT<>(SELECT COUNT(*) FROM @HSMPeriodic)
 THROW 50002,N''تعذر حفظ روابط الفواتير الدورية الأصلية.'',1;
 BEGIN

 DECLARE @HSMWriteTodo TABLE(ID BIGINT PRIMARY KEY);
 INSERT @HSMWriteTodo SELECT SwapReadID FROM @HSMOutgoing;
 DECLARE @HSMID BIGINT,@HSMPrep BIGINT,@HSMMeter BIGINT,@HSMHome BIGINT,
 @HSMResident BIGINT,@HSMGeneral BIGINT,@HSMValue BIGINT,@HSMOld BIGINT,
 @HSMBaseline INT,@HSMReadAt DATETIME2(3),@HSMReadID INT,@HSMBillID BIGINT,
 @HSMHomeNo NVARCHAR(50),@HSMFrom DATE,@HSMCharge INT,@HSMService INT;
 WHILE EXISTS(SELECT 1 FROM @HSMWriteTodo)
 BEGIN
 SELECT @HSMID=MIN(ID) FROM @HSMWriteTodo;
 SELECT @HSMPrep=x.PrepID,@HSMMeter=x.MeterID,@HSMHome=x.HomeID,
 @HSMResident=x.ResidentID,@HSMGeneral=x.GeneralNo,@HSMValue=x.NewValue,
 @HSMOld=x.OldValue,@HSMBaseline=x.BaselineID,@HSMReadAt=x.ReadAt,
 @HSMFrom=CASE WHEN p.StartDate>DATEFROMPARTS(YEAR(@Cutoff),MONTH(@Cutoff),1)
 THEN p.StartDate ELSE DATEFROMPARTS(YEAR(@Cutoff),MONTH(@Cutoff),1) END
 FROM @HSMOutgoing x JOIN @Parties p ON p.PrepID=x.PrepID WHERE x.SwapReadID=@HSMID;
 SET @HSMHomeNo=NULL;
 SELECT @HSMHomeNo=b.buildingDetailsNo FROM Housing.BuildingDetails b
 WHERE b.buildingDetailsID=@HSMHome AND b.IdaraId_FK=@Idara AND b.buildingDetailsActive=1;
 IF @HSMHomeNo IS NULL OR @Cutoff<>CONVERT(DATE,GETDATE()) OR @HSMFrom>@Cutoff
 THROW 50001,N''بيانات فترة فاتورة التبديل غير صحيحة.'',1;
 -- Only the exact retained baseline invoice is permitted. All other overlap
 -- remains fail-closed; no guessed historical split or duplicate fee rule.
 IF EXISTS(SELECT 1 FROM Housing.Bills b WITH(UPDLOCK,HOLDLOCK)
 WHERE b.meterID=@HSMMeter AND b.BillActive=1
 AND (b.PeriodYear IS NULL OR b.PeriodMonth IS NULL
 OR (b.PeriodYear=YEAR(@Cutoff) AND b.PeriodMonth=MONTH(@Cutoff))
 OR b.BillsToDate>=@HSMFrom)
 AND NOT EXISTS(SELECT 1 FROM @HSMPeriodic z
 WHERE z.SwapReadID=@HSMID AND z.BillID=b.BillsID AND z.Classification=N''RETAIN_BASELINE_MONTHLY''))
 THROW 50001,N''توجد فاتورة خدمات متداخلة تحتاج تسوية.'',1;
 IF EXISTS(SELECT 1 FROM @HSMPeriodic z LEFT JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.BillsID=z.BillID
 WHERE z.SwapReadID=@HSMID AND (b.BillsID IS NULL OR ISNULL(b.BillActive,0)<>1
 OR ISNULL(b.meterReadID,-1)<>@HSMBaseline OR ISNULL(b.CurrentRead,-1)<>@HSMOld
 OR ISNULL(b.meterID,-1)<>@HSMMeter OR ISNULL(b.residentInfoID_FK,-1)<>@HSMResident
 OR ISNULL(b.generalNo_FK,-1)<>@HSMGeneral OR ISNULL(b.buildingDetailsID,-1)<>@HSMHome
 OR ISNULL(b.idaraID_FK,-1)<>@Idara OR ISNULL(b.BillTypeID_FK,-1)<>2
 OR ISNULL(b.PeriodYear,-1)<>YEAR(@Cutoff) OR ISNULL(b.PeriodMonth,-1)<>MONTH(@Cutoff)))
 THROW 50001,N''تغيرت الفاتورة الدورية الأصلية أثناء التحضير.'',1;
 -- A native calculator nonzero service fee on top of the retained invoice
 -- requires approved fee treatment. Do not suppress or duplicate it.
 IF EXISTS(SELECT 1 FROM @HSMPeriodic z JOIN @HSMQuote q ON q.SwapReadID=z.SwapReadID
 WHERE z.SwapReadID=@HSMID AND (q.ServicePrice<>0 OR q.ServiceTax<>0))
 THROW 50001,N''تحتاج رسوم الخدمة مع الفاتورة الدورية إلى تسوية معتمدة.'',1;
 IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapMeterRead sr WITH(UPDLOCK,HOLDLOCK)
 WHERE sr.housingSwapMeterReadID=@HSMID AND sr.IdaraID=@Idara AND sr.IsActive=1
 AND sr.approvedAt IS NOT NULL AND sr.approvedBy IS NOT NULL
 AND sr.exitMeterReadID_FK IS NULL AND sr.occupancyMeterReadID_FK IS NULL
 AND sr.baselineMeterReadID_FK=@HSMBaseline AND sr.meterID_FK=@HSMMeter
 AND sr.meterReadValue=@HSMValue AND sr.dateOfRead=@HSMReadAt)
 THROW 50001,N''تغيرت قراءة التبديل المعتمدة.'',1;
 -- The normal exit SP uses billPeriodID 1 and read type 3.
 -- Verify this convention on live schema before release.
 INSERT Housing.MeterRead(meterReadTypeID_FK,meterID_FK,billPeriodID_FK,residentInfoID_FK,
 generalNo_FK,buildingDetailsID,buildingDetailsNo,dateOfRead,meterReadValue,
 buildingActionID_FK,meterReadActive,IdaraID_FK,entryData,hostName)
 VALUES(3,@HSMMeter,1,@HSMResident,@HSMGeneral,@HSMHome,@HSMHomeNo,
 @HSMReadAt,@HSMValue,NULL,1,@Idara,@Actor,@Host);
 SET @HSMReadID=CONVERT(INT,SCOPE_IDENTITY());
 IF @HSMReadID IS NULL THROW 50002,N''تعذر تسجيل قراءة الإخلاء المحضرة.'',1;

 -- Recalculate using the real inserted read ID, excluding it from the baseline.
 -- The exact existing calculator supplies all ten tariff tiers and taxes.
 SELECT f.* INTO #HSMWriteQuote
 FROM Housing.CalculteElectrictyBills_ByNewReadValue_ForInsert(@HSMMeter,CONVERT(INT,@HSMValue),@HSMReadID) f;
 IF (SELECT COUNT(*) FROM #HSMWriteQuote)<>1 OR NOT EXISTS(
 SELECT 1 FROM #HSMWriteQuote f JOIN @HSMQuote q ON q.SwapReadID=@HSMID
 WHERE f.meterReadID=@HSMBaseline AND f.meterID=@HSMMeter AND f.buildingDetailsID=@HSMHome
 AND f.IdaraId_FK=@Idara AND f.residentInfoID_FK=@HSMResident AND f.generalNo_FK=@HSMGeneral
 AND f.CurrentRead=@HSMValue AND f.LastRead=@HSMOld AND f.ReadDiff=q.ReadDiff
 AND f.BillChargeTypeID_FK=q.ChargeID AND f.PRICE=q.Price AND f.PRICETAX=q.PriceTax
 AND f.meterServicePrice=q.ServicePrice AND f.meterServicePriceTAX=q.ServiceTax AND f.TotalPrice=q.Total)
 THROW 50001,N''تغيرت نتيجة احتساب فاتورة الخدمات.'',1;
 SELECT @HSMCharge=BillChargeTypeID_FK,@HSMService=meterServiceTypeID FROM #HSMWriteQuote;
 IF @HSMCharge IS NULL OR @HSMService IS NULL OR NOT EXISTS(SELECT 1 FROM Housing.BillChargeType
 WHERE BillChargeTypeID=@HSMCharge AND MeterServiceTypeID_FK=@HSMService)
 THROW 50001,N''تصنيف مطالبة الخدمة غير صحيح.'',1;

 INSERT Housing.Bills(BillChargeTypeID_FK,BillTypeID_FK,PerviosPeriodID,CurrentPeriodID,
 PeriodMonth,PeriodYear,BillsFromDate,BillsToDate,CurrentPeriodTax,meterNo,meterID,meterName_A,meterName_E,
 meterDescription,buildingDetailsNo,buildingUtilityTypeID,buildingDetailsID,meterTypeID,meterServiceTypeID,
 meterReadID,residentInfoID_FK,generalNo_FK,CurrentRead,LastRead,ReadDiff,
 meterSlideMinValue1,meterSlideMaxValue1,SlidePriceFactor1,PriceForSlide1,meterSlideMinValue2,meterSlideMaxValue2,SlidePriceFactor2,PriceForSlide2,meterSlideMinValue3,meterSlideMaxValue3,SlidePriceFactor3,PriceForSlide3,meterSlideMinValue4,meterSlideMaxValue4,SlidePriceFactor4,PriceForSlide4,meterSlideMinValue5,meterSlideMaxValue5,SlidePriceFactor5,PriceForSlide5,meterSlideMinValue6,meterSlideMaxValue6,SlidePriceFactor6,PriceForSlide6,meterSlideMinValue7,meterSlideMaxValue7,SlidePriceFactor7,PriceForSlide7,meterSlideMinValue8,meterSlideMaxValue8,SlidePriceFactor8,PriceForSlide8,meterSlideMinValue9,meterSlideMaxValue9,SlidePriceFactor9,PriceForSlide9,meterSlideMinValue10,meterSlideMaxValue10,SlidePriceFactor10,PriceForSlide10,
 PRICE,PRICETAX,meterServicePrice,meterServicePriceTAX,TotalPrice,BillActive,idaraID_FK,entryDate,entryData,hostName)
 SELECT @HSMCharge,3,f.PerviosPeriodID,1,MONTH(@Cutoff),YEAR(@Cutoff),@HSMFrom,@Cutoff,
 f.CurrentPeriodTax,f.meterNo,f.meterID,f.meterName_A,f.meterName_E,f.meterDescription,
 f.buildingDetailsNo,f.buildingUtilityTypeID,@HSMHome,f.meterTypeID,f.meterServiceTypeID,
 @HSMReadID,@HSMResident,@HSMGeneral,f.CurrentRead,f.LastRead,f.ReadDiff,
 f.meterSlideMinValue1,f.meterSlideMaxValue1,f.SlidePriceFactor1,f.PriceForSlide1,f.meterSlideMinValue2,f.meterSlideMaxValue2,f.SlidePriceFactor2,f.PriceForSlide2,f.meterSlideMinValue3,f.meterSlideMaxValue3,f.SlidePriceFactor3,f.PriceForSlide3,f.meterSlideMinValue4,f.meterSlideMaxValue4,f.SlidePriceFactor4,f.PriceForSlide4,f.meterSlideMinValue5,f.meterSlideMaxValue5,f.SlidePriceFactor5,f.PriceForSlide5,f.meterSlideMinValue6,f.meterSlideMaxValue6,f.SlidePriceFactor6,f.PriceForSlide6,f.meterSlideMinValue7,f.meterSlideMaxValue7,f.SlidePriceFactor7,f.PriceForSlide7,f.meterSlideMinValue8,f.meterSlideMaxValue8,f.SlidePriceFactor8,f.PriceForSlide8,f.meterSlideMinValue9,f.meterSlideMaxValue9,f.SlidePriceFactor9,f.PriceForSlide9,f.meterSlideMinValue10,f.meterSlideMaxValue10,f.SlidePriceFactor10,f.PriceForSlide10,
 f.PRICE,f.PRICETAX,f.meterServicePrice,f.meterServicePriceTAX,f.TotalPrice,1,@Idara,GETDATE(),@Actor,@Host
 FROM #HSMWriteQuote f
 WHERE NOT EXISTS(SELECT 1 FROM Housing.Bills b WITH(UPDLOCK,HOLDLOCK) WHERE b.meterReadID=@HSMReadID AND b.BillActive=1);
 IF @@ROWCOUNT<>1 THROW 50002,N''تعذر إنشاء فاتورة خدمات واحدة للقراءة.'',1;
 SET @HSMBillID=CONVERT(BIGINT,SCOPE_IDENTITY());
 INSERT Housing.HousingSwapBillLink(housingSwapFinancialPreparationID_FK,BillsID_FK,LinkRole,IsActive,IdaraID,entryData,hostName)
 VALUES(@HSMPrep,@HSMBillID,2,1,@Idara,@Actor,@Host);
 UPDATE Housing.HousingSwapMeterRead SET exitMeterReadID_FK=@HSMReadID
 WHERE housingSwapMeterReadID=@HSMID AND IsActive=1 AND exitMeterReadID_FK IS NULL AND occupancyMeterReadID_FK IS NULL;
 IF @@ROWCOUNT<>1 THROW 50002,N''تعذر ربط قراءة الإخلاء بالتبديل.'',1;
 INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes)
 VALUES(N''[Housing].[MeterRead]'',N''HOUSINGSWAP_PREPARATION'',@HSMReadID,@Actor,N''تسجيل قراءة إخلاء محضرة للتبديل.''),
 (N''[Housing].[Bills]'',N''HOUSINGSWAP_PREPARATION'',@HSMBillID,@Actor,N''إنشاء فاتورة خدمات مرتبطة بتحضير التبديل.'');
 DROP TABLE #HSMWriteQuote;
 DELETE @HSMWriteTodo WHERE ID=@HSMID;
 END;
 -- Keep the new reading and claim unbound to BuildingAction until atomic execution.
 -- No payments modified; only outgoing occupied homes generate claims.
 -- Mandatory remaining gates: exact service-period coverage, tariff uniqueness,
 -- periodic writer compatibility, cancellation restoration, full rollback tests.

 END;
 DECLARE @RequireCleared BIT=0;
 DECLARE @GateParties TABLE(ResidentID BIGINT PRIMARY KEY,HomeID BIGINT NOT NULL);
INSERT @GateParties
SELECT residentInfoID_FK,fromBuildingDetailsID_FK
FROM Housing.HousingSwapDetails WITH(UPDLOCK,HOLDLOCK)
WHERE housingSwapID_FK=@SwapID AND IdaraID=@IdaraID AND IsReleased=0;
DECLARE @GateType INT;
SELECT @GateType=housingSwapTypeID_FK FROM Housing.HousingSwap WITH(UPDLOCK,HOLDLOCK)
WHERE housingSwapID=@SwapID AND IdaraID=@IdaraID AND IsClosed=0;
IF @GateType IS NULL OR @GateType NOT IN(1,2)
 OR (SELECT COUNT(*) FROM @GateParties)<>CASE WHEN @GateType=1 THEN 1 ELSE 2 END
 THROW 50001,N''تعذر تحديد أطراف التبديل للتصفية المالية.'',1;
-- Separate groups by resident, home (NULL = eligible general balance), and charge.
-- No offset across any of these groups. Do not round nonzero residuals to zero.
DECLARE @GateBalance TABLE(
 ResidentID BIGINT NOT NULL,HomeID BIGINT NULL,ChargeID INT NULL,
 Claims DECIMAL(38,2) NOT NULL,Paid DECIMAL(38,2) NOT NULL,Remaining DECIMAL(38,2) NOT NULL
);
-- Reuse the two native eligibility views, grouping NULL home as a real
-- general-balance group. Native combined view uses equality on NULL home.
-- Sum signed amounts rather than subtracting two DECIMAL(38,2) sums.
INSERT @GateBalance
SELECT v.ResidentID,v.HomeID,v.ChargeID,SUM(v.Claims),SUM(v.Paid),SUM(v.Net)
FROM (
 SELECT c.residentInfoID AS ResidentID,c.buildingDetailsID AS HomeID,c.BillChargeTypeID AS ChargeID,
 CONVERT(DECIMAL(38,2),ISNULL(c.SumBillsTotalPrice,0)) AS Claims,CONVERT(DECIMAL(38,2),0) AS Paid,
 CONVERT(DECIMAL(38,2),ISNULL(c.SumBillsTotalPrice,0)) AS Net
 FROM Housing.V_SumBillsTotalPriceForResident c JOIN @GateParties p ON p.ResidentID=c.residentInfoID
 WHERE c.idaraID=@IdaraID AND (c.buildingDetailsID=p.HomeID OR c.buildingDetailsID IS NULL)
 UNION ALL
 SELECT c.residentInfoID,c.buildingDetailsID,c.BillChargeTypeID,CONVERT(DECIMAL(38,2),0),
 CONVERT(DECIMAL(38,2),ISNULL(c.SumTotalPaidBills,0)),-CONVERT(DECIMAL(38,2),ISNULL(c.SumTotalPaidBills,0))
 FROM Housing.V_SumBillsTotalPaidByResident c JOIN @GateParties p ON p.ResidentID=c.residentInfoID
 WHERE c.idaraID=@IdaraID AND (c.buildingDetailsID=p.HomeID OR c.buildingDetailsID IS NULL)
) v GROUP BY v.ResidentID,v.HomeID,v.ChargeID;
IF EXISTS(SELECT 1 FROM @GateBalance WHERE ChargeID IS NULL)
 OR EXISTS(SELECT 1 FROM @GateBalance GROUP BY ResidentID,HomeID,ChargeID HAVING COUNT(*)>1)
 THROW 50002,N''نتائج مجموعات الأرصدة غير متسقة.'',1;
DECLARE @GateDebtCount INT=(SELECT COUNT(*) FROM @GateBalance WHERE Remaining>0);
DECLARE @GateSurplusCount INT=(SELECT COUNT(*) FROM @GateBalance WHERE Remaining<0);
DECLARE @GateIsCleared BIT=CASE WHEN @GateDebtCount=0 AND @GateSurplusCount=0 THEN 1 ELSE 0 END;
-- During preparation nonzero balances are normal: keep invoices and reservations committed.
-- Caller must expose readiness through the existing ApprovalDL, not an extra result set under INSERT EXEC.
-- Recompute, never trust a browser flag or previously cached cleared state.
IF @RequireCleared=1 AND @GateIsCleared=0
 THROW 50001,N''لا يمكن تنفيذ التبديل قبل تصفية جميع المديونيات والفوائض للأطراف حسب نوع الخدمة ونطاق الرصيد.'',1;
 -- Persist exact active claim set at the end of preparation; payments remain mutable.
 UPDATE p SET FinancialCutoffDate=@Cutoff,PreparationStatus=2,preparedAt=SYSDATETIME(),preparedBy=@Actor,
 ClaimSnapshotHash=HASHBYTES(''SHA2_256'',CONVERT(NVARCHAR(MAX),COALESCE((
 SELECT b.BillsID,b.BillsUID,b.BillChargeTypeID_FK,b.BillTypeID_FK,b.PerviosPeriodID,b.CurrentPeriodID,b.PeriodMonth,b.PeriodYear,b.CurrentPeriodTax,b.meterID,b.buildingUtilityTypeID,b.buildingDetailsID,b.meterTypeID,b.meterServiceTypeID,b.meterReadID,b.residentInfoID_FK,b.generalNo_FK,b.CurrentRead,b.LastRead,b.ReadDiff,b.meterSlideMinValue1,b.meterSlideMaxValue1,b.SlidePriceFactor1,b.PriceForSlide1,b.meterSlideMinValue2,b.meterSlideMaxValue2,b.SlidePriceFactor2,b.PriceForSlide2,b.meterSlideMinValue3,b.meterSlideMaxValue3,b.SlidePriceFactor3,b.PriceForSlide3,b.meterSlideMinValue4,b.meterSlideMaxValue4,b.SlidePriceFactor4,b.PriceForSlide4,b.meterSlideMinValue5,b.meterSlideMaxValue5,b.SlidePriceFactor5,b.PriceForSlide5,b.meterSlideMinValue6,b.meterSlideMaxValue6,b.SlidePriceFactor6,b.PriceForSlide6,b.meterSlideMinValue7,b.meterSlideMaxValue7,b.SlidePriceFactor7,b.PriceForSlide7,b.meterSlideMinValue8,b.meterSlideMaxValue8,b.SlidePriceFactor8,b.PriceForSlide8,b.meterSlideMinValue9,b.meterSlideMaxValue9,b.SlidePriceFactor9,b.PriceForSlide9,b.meterSlideMinValue10,b.meterSlideMaxValue10,b.SlidePriceFactor10,b.PriceForSlide10,b.PRICE,b.PRICETAX,b.meterServicePrice,b.meterServicePriceTAX,b.TotalPrice,b.buildingRentTypeID_FK,b.BillsFromDate,b.BillsToDate,b.PenaltyReason,b.ExitRequestActionID_FK,b.BillActive,b.CanceledBy,b.idaraID_FK,b.entryDate,b.ParentBillsID_FK,b.SplitType,b.SplitDate,b.SplitBy,b.CanceledDate,b.RentCalculationReason
 FROM Housing.Bills b WITH(UPDLOCK,HOLDLOCK)
 WHERE b.residentInfoID_FK=x.ResidentID AND b.idaraID_FK=@Idara AND b.BillActive=1
 AND (b.buildingDetailsID=x.HomeID OR b.buildingDetailsID IS NULL)
 ORDER BY b.BillsID FOR JSON PATH, INCLUDE_NULL_VALUES
),N''[]''))),ClaimSnapshotVersion=1
 FROM Housing.HousingSwapFinancialPreparation p JOIN @Parties x ON x.PrepID=p.housingSwapFinancialPreparationID WHERE p.PreparationStatus=1 AND p.IsClosed=0;
 IF @@ROWCOUNT<>(SELECT COUNT(*) FROM @Parties) THROW 50002,N''تعذر تثبيت حالة التحضير.'',1;
 -- Status 2 = prepared; not financial clearance. Recompute clearance on execution.
 UPDATE Housing.HousingSwap SET housingSwapStatusID_FK=2 WHERE housingSwapID=@SwapID AND rowVersion=@SwapVersion AND IsClosed=0 AND housingSwapStatusID_FK=1;
 IF @@ROWCOUNT<>1 THROW 50002,N''تعذر تحديث حالة التبديل.'',1;
 INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes) VALUES(N''[Housing].[HousingSwap]'',N''PREPAREHOUSINGSWAP'',@SwapID,@Actor,N''تم التحضير المالي للتبديل.'');
 SELECT 1 AS IsSuccessful,CASE WHEN @GateIsCleared=1 THEN N''اكتمل التحضير المالي؛ يلزم التحقق النهائي عند التنفيذ.'' ELSE N''اكتمل التحضير المالي؛ بانتظار تصفية الأرصدة.'' END AS Message_;
END;';
 PRINT N'DEFINITION_ACCEPTED: Housing.PrepareHousingSwapFinancial';
 -- 01_SQL/ExecuteHousingSwap.integrated.draft.sql | blob f9a8d1243c1238abd3f3311469e0a33a3b16d634
 SET @CurrentObject=N'Housing.ExecuteHousingSwap';
 EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE Housing.ExecuteHousingSwap
 @ActionID BIGINT,
 @RowVersionToken NVARCHAR(100),
 @SwapRowVersionToken NVARCHAR(100),
 @PartyInputJson NVARCHAR(MAX),
 @idaraID_FK NVARCHAR(10),
 @entryData NVARCHAR(20),
 @hostName NVARCHAR(200)
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @@TRANCOUNT<>1 OR XACT_STATE()<>1 THROW 50001,N''تتطلب العملية معاملة بوابة النظام.'',1;
 DECLARE @IdaraID INT=TRY_CONVERT(INT,@idaraID_FK),@ActorID BIGINT=TRY_CONVERT(BIGINT,@entryData),
 @ReqRV BINARY(8)=TRY_CONVERT(BINARY(8),@RowVersionToken,1),@SwapRV BINARY(8)=TRY_CONVERT(BINARY(8),@SwapRowVersionToken,1),
 @SwapID BIGINT,@ExecType INT,@LockResult INT,@LockName NVARCHAR(255),@LockGroup INT,@LockID BIGINT;
 IF @ActorID IS NULL OR @ActorID<=0 OR @IdaraID IS NULL OR @IdaraID<=0 OR @ActionID IS NULL OR @ActionID<=0
 OR @ReqRV IS NULL OR @SwapRV IS NULL OR ISNULL(LEN(@RowVersionToken),0)<>18 OR ISNULL(LEN(@SwapRowVersionToken),0)<>18
 THROW 50001,N''بيانات التنفيذ غير صحيحة.'',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UsersDetails ud ON ud.usersID_FK=u.usersID WHERE u.usersID=@ActorID AND u.usersActive=1 AND ud.userActive=1 AND ud.IdaraID=@IdaraID)
 THROW 50001,N''المستخدم لا يتبع للإدارة الحالية.'',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.V_GetListUserPermission v JOIN dbo.ft_UserPagePermissions(@ActorID,N''HousingSwapRequest'') p ON p.permissionTypeName_E=v.permissionTypeName_E
 WHERE v.userID=@ActorID AND v.menuName_E=N''HousingSwapRequest'' AND v.permissionTypeName_E=N''EXECUTEHOUSINGSWAP''
 AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK=@IdaraID) AND CAST(v.permissionStartDate AS DATE)<=CAST(GETDATE() AS DATE)
 AND (v.permissionEndDate IS NULL OR CAST(v.permissionEndDate AS DATE)>CAST(GETDATE() AS DATE)))
 THROW 50001,N''عفوا لاتملك صلاحية لهذه العملية.'',1;
 -- Reuse the native permissions for the two real workflow actions created below.
 -- Conservative candidate: no new grants, no bypass, no change to other pages.
 IF EXISTS(
 SELECT 1 FROM (VALUES
 (N''FinancialAuditForExtendAndEvictions'',N''FINANCIALAUDITFOREXTENDANDEVICTIONS''),
 (N''HousingExit'',N''APPROVEHOUSINGEXIT'')) required(PageName,ActionName)
 WHERE NOT EXISTS(SELECT 1 FROM dbo.V_GetListUserPermission v
 JOIN dbo.ft_UserPagePermissions(@ActorID,required.PageName) p ON p.permissionTypeName_E=v.permissionTypeName_E
 WHERE v.userID=@ActorID AND v.menuName_E=required.PageName AND v.permissionTypeName_E=required.ActionName
 AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK=@IdaraID)
 AND CONVERT(DATE,v.permissionStartDate)<=CONVERT(DATE,GETDATE())
 AND (v.permissionEndDate IS NULL OR CONVERT(DATE,v.permissionEndDate)>CONVERT(DATE,GETDATE()))))
 THROW 50001,N''يتطلب تنفيذ التبديل صلاحية التدقيق المالي واعتماد الإخلاء الأصلية.'',1;
 -- Candidate billing gate; existing writer integration remains mandatory.
 DECLARE @SwapBillingGateResource NVARCHAR(255)=CONCAT(N''Housing.BillingWriter:'',CONVERT(BIGINT,@IdaraID));
 EXEC @LockResult=sys.sp_getapplock @Resource=@SwapBillingGateResource,@LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=10000,@DbPrincipal=N''public'';
 IF @LockResult<0 THROW 50001,N''تجري معالجة مالية في الإدارة؛ يرجى إعادة المحاولة.'',1;
 EXEC @LockResult=sys.sp_getapplock @Resource=N''Housing.HousingSwapRequest:Participants'',@LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=10000;
 IF @LockResult<0 THROW 50001,N''تعذر قفل طلبات التبديل.'',1;
 SELECT @SwapID=s.housingSwapID,@ExecType=s.housingSwapTypeID_FK
 FROM Housing.HousingSwap s JOIN Housing.HousingSwapRequest q ON q.housingSwapRequestID=s.housingSwapRequestID_FK
 WHERE q.housingSwapRequestID=@ActionID AND q.IdaraID=@IdaraID AND q.rowVersion=@ReqRV AND q.IsClosed=0 AND q.housingSwapRequestStatusID_FK=5
 AND q.approvedByUsersID_FK IS NOT NULL AND q.approvedAt IS NOT NULL AND q.decisionDate IS NOT NULL
 AND s.IdaraID=@IdaraID AND s.rowVersion=@SwapRV AND s.IsClosed=0 AND s.housingSwapStatusID_FK=2 AND s.housingSwapTypeID_FK=q.housingSwapTypeID_FK;
 IF @SwapID IS NULL OR @ExecType NOT IN(1,2) THROW 50001,N''الطلب غير مؤهل للتنفيذ أو تغيرت بياناته.'',1;
 DECLARE @ExecCount INT=CASE @ExecType WHEN 1 THEN 1 ELSE 2 END;
 DECLARE @ExecLocks TABLE(GroupNo INT,EntityID BIGINT,PRIMARY KEY(GroupNo,EntityID));
 INSERT @ExecLocks SELECT 1,residentInfoID_FK FROM Housing.HousingSwapDetails WHERE housingSwapID_FK=@SwapID AND IsReleased=0;
 INSERT @ExecLocks SELECT 2,buildingDetailsID_FK FROM Housing.HousingSwapBuildingReservation WHERE housingSwapID_FK=@SwapID AND IsReleased=0;
 INSERT @ExecLocks SELECT 3,EntityID FROM @ExecLocks WHERE GroupNo=1;
 IF (SELECT COUNT(*) FROM @ExecLocks WHERE GroupNo=1)<>@ExecCount OR (SELECT COUNT(*) FROM @ExecLocks WHERE GroupNo=2)<>2
 THROW 50001,N''عدد الأطراف أو الحجوزات غير مطابق.'',1;
 WHILE EXISTS(SELECT 1 FROM @ExecLocks)
 BEGIN
 SELECT TOP(1) @LockGroup=GroupNo,@LockID=EntityID FROM @ExecLocks ORDER BY GroupNo,EntityID;
 SET @LockName=CASE @LockGroup WHEN 1 THEN CONCAT(N''Housing.ResidentHousing:'',@LockID) WHEN 2 THEN CONCAT(N''Housing.Occupancy:'',@IdaraID,N'':'',@LockID) ELSE CONCAT(N''Housing.ResidentOccupancy:'',@LockID) END;
 EXEC @LockResult=sys.sp_getapplock @Resource=@LockName,@LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=10000;
 IF @LockResult<0 THROW 50001,N''تعذر قفل أحد الأطراف أو المنازل.'',1;
 DELETE @ExecLocks WHERE GroupNo=@LockGroup AND EntityID=@LockID;
 END;
 IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapRequest WITH(UPDLOCK,HOLDLOCK) WHERE housingSwapRequestID=@ActionID AND IdaraID=@IdaraID AND rowVersion=@ReqRV AND IsClosed=0 AND housingSwapRequestStatusID_FK=5)
 OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwap WITH(UPDLOCK,HOLDLOCK) WHERE housingSwapID=@SwapID AND IdaraID=@IdaraID AND rowVersion=@SwapRV AND IsClosed=0 AND housingSwapStatusID_FK=2)
 THROW 50001,N''تغير الطلب أثناء الحصول على الأقفال.'',1;
 IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapStatus WHERE housingSwapStatusID=5 AND IsClosed=1 AND housingSwapStatusActive=1 AND (IdaraID IS NULL OR IdaraID=@IdaraID))
 OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwapRequestStatus WHERE housingSwapRequestStatusID=6 AND IsClosed=1 AND housingSwapRequestStatusActive=1 AND (IdaraID IS NULL OR IdaraID=@IdaraID))
 THROW 50001,N''حالات الإكمال غير متاحة.'',1;
 IF EXISTS(SELECT 1 FROM Housing.HousingSwapDetails d WHERE d.housingSwapID_FK=@SwapID AND (d.IsReleased=1 OR d.IdaraID IS NULL OR d.IdaraID<>@IdaraID OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwapBuildingReservation r WHERE r.housingSwapID_FK=@SwapID AND r.buildingDetailsID_FK=d.fromBuildingDetailsID_FK AND r.IdaraID=@IdaraID AND r.IsReleased=0) OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwapBuildingReservation r WHERE r.housingSwapID_FK=@SwapID AND r.buildingDetailsID_FK=d.toBuildingDetailsID_FK AND r.IdaraID=@IdaraID AND r.IsReleased=0)))
 THROW 50001,N''حجوزات الأطراف غير متسقة.'',1;
 -- Candidate input contract; JSON fields must eventually be bound to genuine documents.
 IF ISNULL(ISJSON(@PartyInputJson),0)<>1 OR LEFT(LTRIM(@PartyInputJson),1)<>N''[''
 THROW 50001,N''بيانات أطراف التنفيذ غير صحيحة.'',1;
 -- Defense in depth: gateway constructs JSON, but worker validates it independently.
 IF DATALENGTH(@PartyInputJson)>40000 OR (SELECT COUNT(*) FROM OPENJSON(@PartyInputJson))<>@ExecCount
 OR EXISTS(SELECT 1 FROM OPENJSON(@PartyInputJson) WHERE [type]<>5)
 THROW 50001,N''عدد أطراف التنفيذ أو بنية البيانات غير صحيحة.'',1;
 IF EXISTS(SELECT 1 FROM OPENJSON(@PartyInputJson) j
 CROSS APPLY OPENJSON(j.value) k
 GROUP BY j.[key],k.[key] HAVING COUNT(*)>1)
 THROW 50001,N''توجد حقول مكررة في بيانات التنفيذ.'',1;
 IF EXISTS(SELECT 1 FROM OPENJSON(@PartyInputJson) j
 CROSS APPLY OPENJSON(j.value) k
 WHERE k.[key] COLLATE Latin1_General_100_BIN2 NOT IN(N''DetailID'',N''AssignPeriodID'',N''LetterNo'',N''LetterDate'',N''Custody'',N''PhysicalExitDate'',N''OccupancyDate''))
 THROW 50001,N''توجد حقول غير معتمدة في بيانات التنفيذ.'',1;
 IF EXISTS(SELECT 1 FROM OPENJSON(@PartyInputJson) j
 WHERE TRY_CONVERT(BIGINT,JSON_VALUE(j.value,''$.DetailID'')) IS NULL
 OR NULLIF(LTRIM(RTRIM(JSON_VALUE(j.value,''$.LetterNo''))),N'''') IS NULL
 OR DATALENGTH(JSON_VALUE(j.value,''$.LetterNo''))>400
 OR TRY_CONVERT(DATE,JSON_VALUE(j.value,''$.LetterDate''),23) IS NULL
 OR TRY_CONVERT(DATE,JSON_VALUE(j.value,''$.LetterDate''),23)>CONVERT(DATE,GETDATE())
 OR TRY_CONVERT(DATE,JSON_VALUE(j.value,''$.PhysicalExitDate''),23) IS NULL
 OR TRY_CONVERT(DATE,JSON_VALUE(j.value,''$.OccupancyDate''),23) IS NULL)
 THROW 50001,N''بيانات الطرف أو الخطاب أو التواريخ غير صحيحة.'',1;
 DECLARE @ExitInput TABLE(DetailID BIGINT PRIMARY KEY,PhysicalExitDate DATE NOT NULL);
 DECLARE @NewOccupancyInput TABLE(DetailID BIGINT PRIMARY KEY,OccupancyDate DATE NOT NULL,AssignPeriodID BIGINT NULL,LetterNo NVARCHAR(200),LetterDate DATE,Custody NVARCHAR(4000));
 INSERT @ExitInput SELECT DetailID,PhysicalExitDate FROM OPENJSON(@PartyInputJson) WITH(DetailID BIGINT,PhysicalExitDate DATE);
 INSERT @NewOccupancyInput SELECT DetailID,OccupancyDate,AssignPeriodID,LetterNo,LetterDate,Custody FROM OPENJSON(@PartyInputJson) WITH(DetailID BIGINT,OccupancyDate DATE,AssignPeriodID BIGINT,LetterNo NVARCHAR(200),LetterDate DATE,Custody NVARCHAR(4000));
 -- Native physical handover and occupancy dates are server dates, not backdated client values.
 IF EXISTS(SELECT 1 FROM @ExitInput WHERE PhysicalExitDate<>CONVERT(DATE,GETDATE()))
 OR EXISTS(SELECT 1 FROM @NewOccupancyInput WHERE OccupancyDate<>CONVERT(DATE,GETDATE()))
 THROW 50001,N''تاريخ الإخلاء والتسكين الفعلي يجب أن يطابق تاريخ الخادم.'',1;
 IF (SELECT COUNT(*) FROM @ExitInput)<>@ExecCount OR EXISTS(SELECT 1 FROM @ExitInput i WHERE NOT EXISTS(SELECT 1 FROM Housing.HousingSwapDetails d WHERE d.housingSwapDetailsID=i.DetailID AND d.housingSwapID_FK=@SwapID AND d.IdaraID=@IdaraID AND d.IsReleased=0))
 THROW 50001,N''بيانات التنفيذ لا تطابق الأطراف.'',1;
 -- Deliberate stop before any operational mutation until the unresolved
 -- financial, date, allocation, meter and authorization contracts are proven.
 THROW 51000,N''شروط تفعيل التنفيذ الذري لم تستكمل.'',1;
 DECLARE @RequireCleared BIT=1;
DECLARE @GateParties TABLE(ResidentID BIGINT PRIMARY KEY,HomeID BIGINT NOT NULL);
INSERT @GateParties
SELECT residentInfoID_FK,fromBuildingDetailsID_FK
FROM Housing.HousingSwapDetails WITH(UPDLOCK,HOLDLOCK)
WHERE housingSwapID_FK=@SwapID AND IdaraID=@IdaraID AND IsReleased=0;
-- Coordinate with existing financial settlement/refund writers by reusing
-- their exact lock keys, restricted to this swap''s participants and charge types.
-- Includes inactive charge types with historical claims. Does not require
-- modifications to native procedures or hold locks while users settle.
DECLARE @HSSettlementLocks TABLE(ResidentID BIGINT,ChargeID INT,Kind TINYINT,HomeID BIGINT,
 PRIMARY KEY(ResidentID,ChargeID,Kind));
INSERT @HSSettlementLocks
SELECT p.ResidentID,c.BillChargeTypeID,k.Kind,p.HomeID
FROM @GateParties p CROSS JOIN Housing.BillChargeType c
CROSS JOIN (VALUES(1),(2),(3)) k(Kind);
DECLARE @HSSetResident BIGINT,@HSSetCharge INT,@HSSetKind TINYINT,@HSSetHome BIGINT;
WHILE EXISTS(SELECT 1 FROM @HSSettlementLocks)
BEGIN
 SELECT TOP(1) @HSSetResident=ResidentID,@HSSetCharge=ChargeID,@HSSetKind=Kind,@HSSetHome=HomeID
 FROM @HSSettlementLocks ORDER BY ResidentID,ChargeID,Kind;
 SET @LockName=CASE @HSSetKind
 WHEN 1 THEN CONCAT(N''HUPR|'',@IdaraID,N''|'',@HSSetResident,N''|'',@HSSetCharge)
 WHEN 2 THEN CONCAT(N''HFA|'',@IdaraID,N''|'',@HSSetResident,N''|'',@HSSetCharge,N''|GENERAL'')
 ELSE CONCAT(N''HFA|'',@IdaraID,N''|'',@HSSetResident,N''|'',@HSSetCharge,N''|'',@HSSetHome) END;
 EXEC @LockResult=sys.sp_getapplock @Resource=@LockName,@LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=10000,@DbPrincipal=N''public'';
 IF @LockResult<0 THROW 50001,N''تجري تسوية مالية لأحد أطراف التبديل؛ يرجى إعادة المحاولة.'',1;
 DELETE @HSSettlementLocks WHERE ResidentID=@HSSetResident AND ChargeID=@HSSetCharge AND Kind=@HSSetKind;
END;
DECLARE @GateType INT;
SELECT @GateType=housingSwapTypeID_FK FROM Housing.HousingSwap WITH(UPDLOCK,HOLDLOCK)
WHERE housingSwapID=@SwapID AND IdaraID=@IdaraID AND IsClosed=0;
IF @GateType IS NULL OR @GateType NOT IN(1,2)
 OR (SELECT COUNT(*) FROM @GateParties)<>CASE WHEN @GateType=1 THEN 1 ELSE 2 END
 THROW 50001,N''تعذر تحديد أطراف التبديل للتصفية المالية.'',1;
-- Separate groups by resident, home (NULL = eligible general balance), and charge.
-- No offset across any of these groups. Do not round nonzero residuals to zero.
DECLARE @GateBalance TABLE(
 ResidentID BIGINT NOT NULL,HomeID BIGINT NULL,ChargeID INT NULL,
 Claims DECIMAL(38,2) NOT NULL,Paid DECIMAL(38,2) NOT NULL,Remaining DECIMAL(38,2) NOT NULL
);
-- Reuse the two native eligibility views, grouping NULL home as a real
-- general-balance group. Native combined view uses equality on NULL home.
-- Sum signed amounts rather than subtracting two DECIMAL(38,2) sums.
INSERT @GateBalance
SELECT v.ResidentID,v.HomeID,v.ChargeID,SUM(v.Claims),SUM(v.Paid),SUM(v.Net)
FROM (
 SELECT c.residentInfoID AS ResidentID,c.buildingDetailsID AS HomeID,c.BillChargeTypeID AS ChargeID,
 CONVERT(DECIMAL(38,2),ISNULL(c.SumBillsTotalPrice,0)) AS Claims,CONVERT(DECIMAL(38,2),0) AS Paid,
 CONVERT(DECIMAL(38,2),ISNULL(c.SumBillsTotalPrice,0)) AS Net
 FROM Housing.V_SumBillsTotalPriceForResident c JOIN @GateParties p ON p.ResidentID=c.residentInfoID
 WHERE c.idaraID=@IdaraID AND (c.buildingDetailsID=p.HomeID OR c.buildingDetailsID IS NULL)
 UNION ALL
 SELECT c.residentInfoID,c.buildingDetailsID,c.BillChargeTypeID,CONVERT(DECIMAL(38,2),0),
 CONVERT(DECIMAL(38,2),ISNULL(c.SumTotalPaidBills,0)),-CONVERT(DECIMAL(38,2),ISNULL(c.SumTotalPaidBills,0))
 FROM Housing.V_SumBillsTotalPaidByResident c JOIN @GateParties p ON p.ResidentID=c.residentInfoID
 WHERE c.idaraID=@IdaraID AND (c.buildingDetailsID=p.HomeID OR c.buildingDetailsID IS NULL)
) v GROUP BY v.ResidentID,v.HomeID,v.ChargeID;
IF EXISTS(SELECT 1 FROM @GateBalance WHERE ChargeID IS NULL)
 OR EXISTS(SELECT 1 FROM @GateBalance GROUP BY ResidentID,HomeID,ChargeID HAVING COUNT(*)>1)
 THROW 50002,N''نتائج مجموعات الأرصدة غير متسقة.'',1;
DECLARE @GateDebtCount INT=(SELECT COUNT(*) FROM @GateBalance WHERE Remaining>0);
DECLARE @GateSurplusCount INT=(SELECT COUNT(*) FROM @GateBalance WHERE Remaining<0);
DECLARE @GateIsCleared BIT=CASE WHEN @GateDebtCount=0 AND @GateSurplusCount=0 THEN 1 ELSE 0 END;
-- During preparation nonzero balances are normal: keep invoices and reservations committed.
-- Caller must expose readiness through the existing ApprovalDL, not an extra result set under INSERT EXEC.
-- Recompute, never trust a browser flag or previously cached cleared state.
IF @RequireCleared=1 AND @GateIsCleared=0
 THROW 50001,N''لا يمكن تنفيذ التبديل قبل تصفية جميع المديونيات والفوائض للأطراف حسب نوع الخدمة ونطاق الرصيد.'',1;

IF @@TRANCOUNT<>1 OR XACT_STATE()<>1
 THROW 50001,N''تتطلب مرحلة الإخلاء معاملة التبديل الذرية.'',1;
DECLARE @OutParty TABLE(
 DetailID BIGINT PRIMARY KEY,PrepID BIGINT UNIQUE,ResidentID BIGINT UNIQUE,
 HomeID BIGINT UNIQUE,RootID BIGINT,OldID BIGINT,GeneralNo BIGINT NOT NULL,
 HomeNo NVARCHAR(20),OccupancyStart DATE,FinancialCutoff DATE,PhysicalExit DATE,
 ReservationID BIGINT UNIQUE,Exit54 BIGINT NULL,Exit59 BIGINT NULL,
 Exit60 BIGINT NULL,Exit57 BIGINT NULL,Exit58 BIGINT NULL,Exit3 BIGINT NULL,
 Operational62 BIGINT NULL);
-- @ExitInput(DetailID,PhysicalExitDate) is a verified caller-side context,
-- NOT a browser-controlled date or a date fabricated from a meter read.
INSERT @OutParty(DetailID,PrepID,ResidentID,HomeID,RootID,OldID,GeneralNo,HomeNo,OccupancyStart,FinancialCutoff,PhysicalExit,ReservationID)
SELECT d.housingSwapDetailsID,p.housingSwapFinancialPreparationID,d.residentInfoID_FK,d.fromBuildingDetailsID_FK,d.rootActionID_FK,d.oldOccupancyActionID_FK,a.generalNo_FK,b.buildingDetailsNo,p.OccupancyStartDate,p.FinancialCutoffDate,i.PhysicalExitDate,r.housingSwapBuildingReservationID
FROM Housing.HousingSwapDetails d WITH(UPDLOCK,HOLDLOCK)
JOIN Housing.HousingSwap s WITH(UPDLOCK,HOLDLOCK) ON s.housingSwapID=d.housingSwapID_FK
JOIN Housing.HousingSwapFinancialPreparation p WITH(UPDLOCK,HOLDLOCK) ON p.housingSwapDetailsID_FK=d.housingSwapDetailsID
JOIN Housing.HousingSwapBuildingReservation r WITH(UPDLOCK,HOLDLOCK) ON r.housingSwapID_FK=s.housingSwapID AND r.buildingDetailsID_FK=d.fromBuildingDetailsID_FK AND r.IsReleased=0
JOIN Housing.BuildingAction a ON a.buildingActionID=d.oldOccupancyActionID_FK
JOIN Housing.BuildingDetails b ON b.buildingDetailsID=d.fromBuildingDetailsID_FK
JOIN @ExitInput i ON i.DetailID=d.housingSwapDetailsID
WHERE s.housingSwapID=@SwapID AND s.IdaraID=@IdaraID AND s.IsClosed=0 AND s.housingSwapStatusID_FK=2
 AND d.IdaraID=@IdaraID AND d.IsReleased=0 AND d.finalExitActionID_FK IS NULL AND d.financialApprovalActionID_FK IS NULL
 AND p.IdaraID=@IdaraID AND p.IsClosed=0 AND p.PreparationStatus=2 AND p.preparedAt IS NOT NULL AND p.ExitRequestActionID_FK IS NULL
 AND r.IdaraID=@IdaraID AND b.IdaraId_FK=@IdaraID AND b.buildingDetailsActive=1
 AND a.buildingActionTypeID_FK=2 AND a.buildingActionActive=1 AND a.residentInfoID_FK=d.residentInfoID_FK AND a.buildingDetailsID_FK=d.fromBuildingDetailsID_FK AND a.IdaraId_FK=@IdaraID
 AND EXISTS(SELECT 1 FROM Housing.V_Occupant w WHERE w.ActionID=d.rootActionID_FK AND w.LastActionID=d.oldOccupancyActionID_FK AND w.residentInfoID=d.residentInfoID_FK AND w.buildingDetailsID=d.fromBuildingDetailsID_FK AND w.IdaraId=@IdaraID AND w.LastActionTypeID=2 AND w.ExitDate IS NULL);
DECLARE @OutExpected INT=(SELECT CASE housingSwapTypeID_FK WHEN 1 THEN 1 WHEN 2 THEN 2 END FROM Housing.HousingSwap WHERE housingSwapID=@SwapID);
IF @OutExpected IS NULL OR (SELECT COUNT(*) FROM @OutParty)<>@OutExpected OR (SELECT COUNT(*) FROM @ExitInput)<>@OutExpected
 OR EXISTS(SELECT 1 FROM @OutParty WHERE PhysicalExit IS NULL OR FinancialCutoff IS NULL OR OccupancyStart IS NULL OR PhysicalExit<OccupancyStart OR PhysicalExit>CONVERT(DATE,GETDATE()))
 THROW 50001,N''بيانات أطراف الإخلاء غير مكتملة أو تغير الإشغال.'',1;
-- Current draft cannot prove a safe split between financial and physical dates.
-- Do not silently rewrite either date.
IF EXISTS(SELECT 1 FROM @OutParty WHERE FinancialCutoff<>PhysicalExit)
 THROW 51000,N''اختلاف تاريخ القطع والاستلام يحتاج اعتماد معالجة المسؤولية.'',1;
IF NOT EXISTS(SELECT 1 FROM Housing.BuildingActionType WHERE buildingActionTypeID=62 AND buildingActionTypeActive=1 AND buildingStatusID_FK=2 AND IsResident=0)
 THROW 50001,N''إجراء الإتاحة 62 غير مطابق للتعريف الحالي.'',1;
DECLARE @OutReads TABLE(SwapReadID BIGINT PRIMARY KEY,DetailID BIGINT,MeterID BIGINT,ReadID INT UNIQUE);
INSERT @OutReads
SELECT sr.housingSwapMeterReadID,p.DetailID,sr.meterID_FK,sr.exitMeterReadID_FK
FROM @OutParty p JOIN Housing.HousingSwapMeterRead sr WITH(UPDLOCK,HOLDLOCK) ON sr.housingSwapBuildingReservationID_FK=p.ReservationID
JOIN Housing.MeterRead mr WITH(UPDLOCK,HOLDLOCK) ON mr.meterReadID=sr.exitMeterReadID_FK
WHERE sr.IsActive=1 AND sr.IdaraID=@IdaraID AND sr.approvedAt IS NOT NULL AND sr.approvedBy IS NOT NULL
 AND sr.occupancyMeterReadID_FK IS NULL AND mr.meterReadActive=1 AND mr.meterReadTypeID_FK=3
 AND mr.meterID_FK=sr.meterID_FK AND mr.residentInfoID_FK=p.ResidentID AND mr.generalNo_FK=p.GeneralNo
 AND mr.buildingDetailsID=p.HomeID AND mr.IdaraID_FK=@IdaraID AND mr.meterReadValue=sr.meterReadValue AND mr.buildingActionID_FK IS NULL;
IF EXISTS(SELECT 1 FROM @OutParty p JOIN Housing.HousingSwapMeterRead sr ON sr.housingSwapBuildingReservationID_FK=p.ReservationID WHERE sr.IsActive=1 AND NOT EXISTS(SELECT 1 FROM @OutReads x WHERE x.SwapReadID=sr.housingSwapMeterReadID))
 THROW 50001,N''توجد قراءة إخلاء غير معتمدة أو مرتبطة بإجراء آخر.'',1;
-- Only attach new, tracked exit-type claims. Existing and historical monthly
-- claims must keep their original classification and linkage.
DECLARE @OutBills TABLE(BillID BIGINT PRIMARY KEY,DetailID BIGINT);
INSERT @OutBills
SELECT b.BillsID,p.DetailID
FROM @OutParty p JOIN Housing.HousingSwapBillLink l WITH(UPDLOCK,HOLDLOCK) ON l.housingSwapFinancialPreparationID_FK=p.PrepID
JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.BillsID=l.BillsID_FK
WHERE l.IsActive=1 AND l.IdaraID=@IdaraID AND l.LinkRole=2 AND b.BillActive=1 AND b.BillTypeID_FK=3 AND b.ExitRequestActionID_FK IS NULL
 AND b.residentInfoID_FK=p.ResidentID AND b.generalNo_FK=p.GeneralNo AND b.buildingDetailsID=p.HomeID AND b.idaraID_FK=@IdaraID;
IF EXISTS(SELECT 1 FROM @OutParty p JOIN Housing.HousingSwapBillLink l ON l.housingSwapFinancialPreparationID_FK=p.PrepID JOIN Housing.Bills b ON b.BillsID=l.BillsID_FK WHERE l.IsActive=1 AND l.LinkRole=2 AND b.BillTypeID_FK=3 AND NOT EXISTS(SELECT 1 FROM @OutBills x WHERE x.BillID=b.BillsID))
 THROW 50001,N''فاتورة إخلاء محضرة غير مطابقة لنطاق التبديل.'',1;
IF EXISTS(SELECT 1 FROM @OutParty p JOIN Housing.HousingSwapBillLink l ON l.housingSwapFinancialPreparationID_FK=p.PrepID WHERE l.IsActive=1 AND l.LinkRole IN(3,4))
 THROW 51000,N''توجد آثار تجزئة تحتاج ربطا معتمدا قبل التنفيذ.'',1;
-- Activation remains blocked: prove required-meter completeness, exact bill
-- lineage, service/rent coverage, exemption ownership and final zero balances
-- with compatible locks, and map genuine approval authority for action 58.

 IF APPLOCK_MODE(N''public'',CONCAT(N''Housing.BillingWriter:'',@IdaraID),N''Transaction'')<>N''Exclusive''
 THROW 50001,N''لم يتم حجز المعالجة المالية للإدارة.'',1;
 -- Revalidate every reserved home, including the vacant destination.
 DECLARE @FreshHomes TABLE(ReservationID BIGINT PRIMARY KEY,HomeID BIGINT UNIQUE);
 INSERT @FreshHomes SELECT housingSwapBuildingReservationID,buildingDetailsID_FK
 FROM Housing.HousingSwapBuildingReservation WITH(UPDLOCK,HOLDLOCK)
 WHERE housingSwapID_FK=@SwapID AND IdaraID=@IdaraID AND IsReleased=0;
 IF (SELECT COUNT(*) FROM @FreshHomes)<>2 THROW 50001,N''تغيرت حجوزات التبديل.'',1;
 DECLARE @FreshDate DATE=CONVERT(DATE,GETDATE());
 DECLARE @FreshMeters TABLE(ReservationID BIGINT,MeterID BIGINT,MaxRead BIGINT,PRIMARY KEY(ReservationID,MeterID));
 INSERT @FreshMeters
 SELECT DISTINCT r.ReservationID,m.meterID,t.meterMaxRead
 FROM @FreshHomes r JOIN Housing.MeterForBuilding l WITH(UPDLOCK,HOLDLOCK) ON l.buildingDetailsID_FK=r.HomeID
 JOIN Housing.Meter m WITH(UPDLOCK,HOLDLOCK) ON m.meterID=l.meterID_FK
 JOIN Housing.MeterType t WITH(UPDLOCK,HOLDLOCK) ON t.meterTypeID=m.meterTypeID_FK
 WHERE l.IdaraID_FK=@IdaraID AND l.meterForBuildingActive=1
 AND (l.meterForBuildingStartDate IS NULL OR CONVERT(DATE,l.meterForBuildingStartDate)<=@FreshDate)
 AND (l.meterForBuildingEndDate IS NULL OR CONVERT(DATE,l.meterForBuildingEndDate)>=@FreshDate)
 AND m.IdaraId_FK=@IdaraID AND m.meterActive=1
 AND (m.meterStartDate IS NULL OR CONVERT(DATE,m.meterStartDate)<=@FreshDate)
 AND (m.meterEndDate IS NULL OR CONVERT(DATE,m.meterEndDate)>=@FreshDate)
 AND t.IdaraId_FK=@IdaraID AND t.meterTypeActive=1 AND t.MeterCalculateTypeID_FK=1
 AND (t.meterTypeStartDate IS NULL OR CONVERT(DATE,t.meterTypeStartDate)<=@FreshDate)
 AND (t.meterTypeEndDate IS NULL OR CONVERT(DATE,t.meterTypeEndDate)>=@FreshDate);
 IF EXISTS(SELECT MeterID FROM @FreshMeters GROUP BY MeterID HAVING COUNT(*)>1)
 OR EXISTS(SELECT 1 FROM @FreshMeters WHERE MaxRead IS NULL OR MaxRead<=0)
 THROW 50001,N''تغير تعريف العدادات أو ارتباطها.'',1;
 IF EXISTS(SELECT 1 FROM @FreshMeters e WHERE NOT EXISTS(
 SELECT 1 FROM Housing.HousingSwapMeterRead sr WITH(UPDLOCK,HOLDLOCK)
 WHERE sr.housingSwapBuildingReservationID_FK=e.ReservationID AND sr.meterID_FK=e.MeterID
 AND sr.IdaraID=@IdaraID AND sr.IsActive=1 AND sr.approvedAt IS NOT NULL AND sr.approvedBy IS NOT NULL
 AND sr.meterReadValue BETWEEN 0 AND e.MaxRead AND sr.occupancyMeterReadID_FK IS NULL
 AND CONVERT(DATE,sr.dateOfRead)=@FreshDate))
 OR EXISTS(SELECT 1 FROM @FreshHomes r JOIN Housing.HousingSwapMeterRead sr WITH(UPDLOCK,HOLDLOCK)
 ON sr.housingSwapBuildingReservationID_FK=r.ReservationID AND sr.IsActive=1
 WHERE NOT EXISTS(SELECT 1 FROM @FreshMeters e WHERE e.ReservationID=r.ReservationID AND e.MeterID=sr.meterID_FK))
 THROW 50001,N''تغيرت العدادات أو لم تعد القراءات المعتمدة صالحة للتنفيذ.'',1;
 -- Latest read must remain the tracked exit read for outgoing homes,
 -- or the captured baseline for a vacant home. No new periodic read accepted.
 IF EXISTS(SELECT 1 FROM @FreshHomes r JOIN Housing.HousingSwapMeterRead sr
 ON sr.housingSwapBuildingReservationID_FK=r.ReservationID AND sr.IsActive=1
 OUTER APPLY(SELECT TOP(1) m.meterReadID FROM Housing.MeterRead m WITH(UPDLOCK,HOLDLOCK)
 WHERE m.meterID_FK=sr.meterID_FK AND m.meterReadActive=1
 ORDER BY COALESCE(m.dateOfRead,m.entryDate) DESC,m.meterReadID DESC) latest
 WHERE ISNULL(latest.meterReadID,-1)<>ISNULL(COALESCE(sr.exitMeterReadID_FK,sr.baselineMeterReadID_FK),-1))
 THROW 50001,N''توجد قراءة جديدة بعد التحضير؛ يلزم إعادة التحقق المالي.'',1;
 -- One exact active exit-service claim per prepared outgoing reading.
 IF EXISTS(SELECT 1 FROM @OutReads r JOIN @OutParty p ON p.DetailID=r.DetailID
 WHERE (SELECT COUNT(*) FROM Housing.Bills b WITH(UPDLOCK,HOLDLOCK)
 JOIN Housing.HousingSwapBillLink l ON l.BillsID_FK=b.BillsID AND l.IsActive=1 AND l.LinkRole=2
 WHERE b.meterReadID=r.ReadID AND b.BillActive=1 AND b.BillTypeID_FK=3
 AND b.meterID=r.MeterID AND b.residentInfoID_FK=p.ResidentID AND b.buildingDetailsID=p.HomeID
 AND b.idaraID_FK=@IdaraID AND l.IdaraID=@IdaraID AND l.housingSwapFinancialPreparationID_FK=p.PrepID
 AND b.ExitRequestActionID_FK IS NULL AND b.TotalPrice IS NOT NULL)<>1
 OR (SELECT COUNT(*) FROM Housing.Bills b WITH(UPDLOCK,HOLDLOCK) WHERE b.meterReadID=r.ReadID AND b.BillActive=1)<>1)
 THROW 50001,N''تغير ارتباط فاتورة قراءة الإخلاء.'',1;
 -- Reject active claims beyond prepared responsibility boundary or newly
 -- created untracked claims after preparation. Existing payments remain allowed.
 IF EXISTS(SELECT 1 FROM @OutParty p
 JOIN Housing.HousingSwapFinancialPreparation f ON f.housingSwapFinancialPreparationID=p.PrepID
 JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.residentInfoID_FK=p.ResidentID
 AND b.buildingDetailsID=p.HomeID AND b.idaraID_FK=@IdaraID AND b.BillActive=1
 WHERE CONVERT(DATE,b.BillsToDate)>p.FinancialCutoff
 OR (b.entryDate>=f.preparedAt AND NOT EXISTS(SELECT 1 FROM Housing.HousingSwapBillLink l
 WHERE l.housingSwapFinancialPreparationID_FK=p.PrepID AND l.BillsID_FK=b.BillsID AND l.IsActive=1 AND l.IdaraID=@IdaraID)))
 THROW 50001,N''توجد مطالبة مالية جديدة أو تجاوز لتاريخ القطع؛ يلزم مراجعة التحضير.'',1;
 IF EXISTS(
 SELECT 1 FROM @OutParty x JOIN Housing.HousingSwapFinancialPreparation f WITH(UPDLOCK,HOLDLOCK)
 ON f.housingSwapFinancialPreparationID=x.PrepID
 WHERE (f.ClaimSnapshotHash IS NULL OR ISNULL(f.ClaimSnapshotVersion,0)<>1
 OR f.ClaimSnapshotHash<>HASHBYTES(''SHA2_256'',CONVERT(NVARCHAR(MAX),COALESCE((
 SELECT b.BillsID,b.BillsUID,b.BillChargeTypeID_FK,b.BillTypeID_FK,b.PerviosPeriodID,b.CurrentPeriodID,b.PeriodMonth,b.PeriodYear,b.CurrentPeriodTax,b.meterID,b.buildingUtilityTypeID,b.buildingDetailsID,b.meterTypeID,b.meterServiceTypeID,b.meterReadID,b.residentInfoID_FK,b.generalNo_FK,b.CurrentRead,b.LastRead,b.ReadDiff,b.meterSlideMinValue1,b.meterSlideMaxValue1,b.SlidePriceFactor1,b.PriceForSlide1,b.meterSlideMinValue2,b.meterSlideMaxValue2,b.SlidePriceFactor2,b.PriceForSlide2,b.meterSlideMinValue3,b.meterSlideMaxValue3,b.SlidePriceFactor3,b.PriceForSlide3,b.meterSlideMinValue4,b.meterSlideMaxValue4,b.SlidePriceFactor4,b.PriceForSlide4,b.meterSlideMinValue5,b.meterSlideMaxValue5,b.SlidePriceFactor5,b.PriceForSlide5,b.meterSlideMinValue6,b.meterSlideMaxValue6,b.SlidePriceFactor6,b.PriceForSlide6,b.meterSlideMinValue7,b.meterSlideMaxValue7,b.SlidePriceFactor7,b.PriceForSlide7,b.meterSlideMinValue8,b.meterSlideMaxValue8,b.SlidePriceFactor8,b.PriceForSlide8,b.meterSlideMinValue9,b.meterSlideMaxValue9,b.SlidePriceFactor9,b.PriceForSlide9,b.meterSlideMinValue10,b.meterSlideMaxValue10,b.SlidePriceFactor10,b.PriceForSlide10,b.PRICE,b.PRICETAX,b.meterServicePrice,b.meterServicePriceTAX,b.TotalPrice,b.buildingRentTypeID_FK,b.BillsFromDate,b.BillsToDate,b.PenaltyReason,b.ExitRequestActionID_FK,b.BillActive,b.CanceledBy,b.idaraID_FK,b.entryDate,b.ParentBillsID_FK,b.SplitType,b.SplitDate,b.SplitBy,b.CanceledDate,b.RentCalculationReason
 FROM Housing.Bills b WITH(UPDLOCK,HOLDLOCK)
 WHERE b.residentInfoID_FK=x.ResidentID AND b.idaraID_FK=@IdaraID AND b.BillActive=1
 AND (b.buildingDetailsID=x.HomeID OR b.buildingDetailsID IS NULL)
 ORDER BY b.BillsID FOR JSON PATH, INCLUDE_NULL_VALUES
),N''[]'')))))
 THROW 50001,N''تغيرت المطالبات منذ التحضير أو لم تحفظ بصمتها؛ يلزم مراجعة التحضير المالي.'',1;
 -- Recompute clearance after claim/read freshness checks, immediately before writes.
 -- The shared writer protocol must also cover payment and settlement writers.
 DELETE FROM @GateBalance;
-- Reuse the two native eligibility views, grouping NULL home as a real
-- general-balance group. Native combined view uses equality on NULL home.
-- Sum signed amounts rather than subtracting two DECIMAL(38,2) sums.
INSERT @GateBalance
SELECT v.ResidentID,v.HomeID,v.ChargeID,SUM(v.Claims),SUM(v.Paid),SUM(v.Net)
FROM (
 SELECT c.residentInfoID AS ResidentID,c.buildingDetailsID AS HomeID,c.BillChargeTypeID AS ChargeID,
 CONVERT(DECIMAL(38,2),ISNULL(c.SumBillsTotalPrice,0)) AS Claims,CONVERT(DECIMAL(38,2),0) AS Paid,
 CONVERT(DECIMAL(38,2),ISNULL(c.SumBillsTotalPrice,0)) AS Net
 FROM Housing.V_SumBillsTotalPriceForResident c JOIN @GateParties p ON p.ResidentID=c.residentInfoID
 WHERE c.idaraID=@IdaraID AND (c.buildingDetailsID=p.HomeID OR c.buildingDetailsID IS NULL)
 UNION ALL
 SELECT c.residentInfoID,c.buildingDetailsID,c.BillChargeTypeID,CONVERT(DECIMAL(38,2),0),
 CONVERT(DECIMAL(38,2),ISNULL(c.SumTotalPaidBills,0)),-CONVERT(DECIMAL(38,2),ISNULL(c.SumTotalPaidBills,0))
 FROM Housing.V_SumBillsTotalPaidByResident c JOIN @GateParties p ON p.ResidentID=c.residentInfoID
 WHERE c.idaraID=@IdaraID AND (c.buildingDetailsID=p.HomeID OR c.buildingDetailsID IS NULL)
) v GROUP BY v.ResidentID,v.HomeID,v.ChargeID;
IF EXISTS(SELECT 1 FROM @GateBalance WHERE ChargeID IS NULL)
 OR EXISTS(SELECT 1 FROM @GateBalance GROUP BY ResidentID,HomeID,ChargeID HAVING COUNT(*)>1)
 THROW 50002,N''نتائج مجموعات الأرصدة غير متسقة.'',1;
 -- Match the native exit audit: missing home ledger evidence is not zero.
 IF EXISTS(SELECT 1 FROM @GateParties p WHERE NOT EXISTS(
 SELECT 1 FROM @GateBalance g WHERE g.ResidentID=p.ResidentID AND g.HomeID=p.HomeID))
 THROW 50001,N''تعذر إثبات الرصيد المالي للمنزل السابق لأحد الأطراف.'',1;
 SET @GateDebtCount=(SELECT COUNT(*) FROM @GateBalance WHERE Remaining>0);
 SET @GateSurplusCount=(SELECT COUNT(*) FROM @GateBalance WHERE Remaining<0);
 SET @GateIsCleared=CASE WHEN @GateDebtCount=0 AND @GateSurplusCount=0 THEN 1 ELSE 0 END;
 IF @GateIsCleared=0
 THROW 50001,N''تغير الرصيد المالي بعد التحقق؛ يلزم تصفية المديونيات والفوائض.'',1;
 -- Require every tracked generated claim to have a corresponding ledger group.
 IF EXISTS(SELECT 1 FROM @OutParty p
 JOIN Housing.HousingSwapBillLink l ON l.housingSwapFinancialPreparationID_FK=p.PrepID AND l.IsActive=1 AND l.LinkRole=2
 LEFT JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.BillsID=l.BillsID_FK
 WHERE b.BillsID IS NULL OR ISNULL(b.BillActive,0)<>1
 OR ISNULL(b.idaraID_FK,-1)<>@IdaraID OR ISNULL(b.residentInfoID_FK,-1)<>p.ResidentID
 OR ISNULL(b.buildingDetailsID,-1)<>p.HomeID OR b.TotalPrice IS NULL OR b.TotalPrice<0
 OR NOT EXISTS(SELECT 1 FROM @GateBalance g WHERE g.ResidentID=p.ResidentID
 AND g.HomeID=p.HomeID AND g.ChargeID=b.BillChargeTypeID_FK))
 THROW 50001,N''توجد مطالبة محضرة غير ممثلة في مجموعات الرصيد.'',1;
 -- Claim identity and financial attributes are now revalidated above.
 -- Remaining: tariff metadata drift, historical coverage, payment writer concurrency,
 -- physical custody and dates. The next activation gate remains in force.

THROW 51000,N''لم يكتمل عقد التنفيذ المالي والإخلاء الفعلي.'',1;
DECLARE @OutTodo TABLE(ID BIGINT PRIMARY KEY);
INSERT @OutTodo SELECT DetailID FROM @OutParty;
DECLARE @OD BIGINT,@OP BIGINT,@OR BIGINT,@OG BIGINT,@OH BIGINT,@ONo NVARCHAR(20),@OS DATE,@OE DATE,
 @Parent BIGINT,@A54 BIGINT,@A59 BIGINT,@A60 BIGINT,@A57 BIGINT,@A58 BIGINT,@A3 BIGINT,@A62 BIGINT,@ExpectedRows INT;
WHILE EXISTS(SELECT 1 FROM @OutTodo)
BEGIN
 SELECT @OD=MIN(ID) FROM @OutTodo;
 SELECT @OP=PrepID,@OR=ResidentID,@OG=GeneralNo,@OH=HomeID,@ONo=HomeNo,@OS=OccupancyStart,@OE=PhysicalExit,@Parent=OldID FROM @OutParty WHERE DetailID=@OD;
 SET @A59=NULL;
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionActive,buildingActionNote,buildingActionParentID,buildingActionDate,OccupentDate,ExitDate,IdaraId_FK,entryData,hostName)
 VALUES(54,@OR,@OG,@OH,@ONo,1,N''إخلاء ضمن تبديل السكن'',@Parent,@OE,@OS,@OE,@IdaraID,@EntryData,@HostName);
 SET @A54=CONVERT(BIGINT,SCOPE_IDENTITY()); SET @Parent=@A54;
 INSERT Housing.ExitFinancialProcessingCycle(ExitRequestActionID_FK,ProcessingVersion,CreatedAt,entryData,hostName)
 VALUES(@A54,1,SYSDATETIME(),@EntryData,@HostName);
 IF EXISTS(SELECT 1 FROM @OutReads WHERE DetailID=@OD)
 BEGIN
  INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionActive,buildingActionNote,buildingActionParentID,buildingActionDate,OccupentDate,ExitDate,IdaraId_FK,entryData,hostName)
  VALUES(59,@OR,@OG,@OH,@ONo,1,N''قراءات إخلاء معتمدة ضمن التبديل'',@Parent,@OE,@OS,@OE,@IdaraID,@EntryData,@HostName);
  SET @A59=CONVERT(BIGINT,SCOPE_IDENTITY()); SET @Parent=@A59;
  SELECT @ExpectedRows=COUNT(*) FROM @OutReads WHERE DetailID=@OD;
  UPDATE mr SET buildingActionID_FK=@A59 FROM Housing.MeterRead mr JOIN @OutReads x ON x.ReadID=mr.meterReadID WHERE x.DetailID=@OD AND mr.buildingActionID_FK IS NULL AND mr.meterReadActive=1 AND mr.meterReadTypeID_FK=3;
  IF @@ROWCOUNT<>@ExpectedRows THROW 50002,N''تعذر ربط قراءات الإخلاء المحضرة.'',1;
 END;
 SELECT @ExpectedRows=COUNT(*) FROM @OutBills WHERE DetailID=@OD;
 UPDATE b SET ExitRequestActionID_FK=@A54 FROM Housing.Bills b JOIN @OutBills x ON x.BillID=b.BillsID WHERE x.DetailID=@OD AND b.ExitRequestActionID_FK IS NULL AND b.BillActive=1 AND b.BillTypeID_FK=3;
 IF @@ROWCOUNT<>@ExpectedRows THROW 50002,N''تعذر ربط فواتير الإخلاء المحضرة.'',1;
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionActive,buildingActionNote,buildingActionParentID,buildingActionDate,OccupentDate,ExitDate,IdaraId_FK,entryData,hostName)
 VALUES(60,@OR,@OG,@OH,@ONo,1,N''استكمال تحضير الإخلاء للتبديل'',@Parent,@OE,@OS,@OE,@IdaraID,@EntryData,@HostName);
 SET @A60=CONVERT(BIGINT,SCOPE_IDENTITY());
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionActive,buildingActionNote,buildingActionParentID,buildingActionDate,OccupentDate,ExitDate,IdaraId_FK,entryData,hostName)
 VALUES(57,@OR,@OG,@OH,@ONo,1,N''إحالة مالية ضمن التبديل'',@A60,@OE,@OS,@OE,@IdaraID,@EntryData,@HostName);
 SET @A57=CONVERT(BIGINT,SCOPE_IDENTITY());
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,buildingStatusID_FK,residentInfoID_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionDate,buildingActionNote,buildingActionActive,buildingActionParentID,IdaraId_FK,entryDate,entryData,hostName)
 VALUES(62,2,NULL,@OH,@ONo,GETDATE(),N''إتاحة المنزل ضمن تبديل السكن'',1,NULL,@IdaraID,GETDATE(),@EntryData,@HostName);
 SET @A62=CONVERT(BIGINT,SCOPE_IDENTITY());
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionActive,buildingActionNote,buildingActionParentID,buildingActionDate,OccupentDate,ExitDate,IdaraId_FK,entryData,hostName)
 VALUES(58,@OR,@OG,@OH,@ONo,1,N''اعتماد التصفية المالية للتبديل'',@A57,GETDATE(),@OS,@OE,@IdaraID,@EntryData,@HostName);
 SET @A58=CONVERT(BIGINT,SCOPE_IDENTITY());
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionActive,buildingActionNote,buildingActionParentID,buildingActionDate,OccupentDate,ExitDate,IdaraId_FK,entryData,hostName)
 VALUES(3,@OR,@OG,@OH,@ONo,1,N''إخلاء نهائي ضمن التبديل'',@A58,@OE,@OS,@OE,@IdaraID,@EntryData,@HostName);
 SET @A3=CONVERT(BIGINT,SCOPE_IDENTITY());
 UPDATE Housing.HousingSwapDetails SET financialApprovalActionID_FK=@A58,finalExitActionID_FK=@A3 WHERE housingSwapDetailsID=@OD AND housingSwapID_FK=@SwapID AND IsReleased=0 AND finalExitActionID_FK IS NULL AND financialApprovalActionID_FK IS NULL;
 IF @@ROWCOUNT<>1 THROW 50002,N''تعذر حفظ روابط الإخلاء.'',1;
 UPDATE Housing.HousingSwapFinancialPreparation SET ExitRequestActionID_FK=@A54,PreparationStatus=4,IsClosed=1,closedAt=SYSDATETIME(),closeReason=N''ربط التحضير بدورة الإخلاء الفعلية للتبديل'' WHERE housingSwapFinancialPreparationID=@OP AND PreparationStatus=2 AND IsClosed=0 AND ExitRequestActionID_FK IS NULL;
 IF @@ROWCOUNT<>1 THROW 50002,N''تعذر إغلاق التحضير المالي.'',1;
 UPDATE @OutParty SET Exit54=@A54,Exit59=@A59,Exit60=@A60,Exit57=@A57,Exit58=@A58,Exit3=@A3,Operational62=@A62 WHERE DetailID=@OD;
 INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes) VALUES(N''[Housing].[BuildingAction]'',N''EXECUTEHOUSINGSWAP'',@A3,@EntryData,N''إخلاء نهائي مرتبط بمعاملة التبديل.'');
 DELETE @OutTodo WHERE ID=@OD;
END;
IF EXISTS(SELECT 1 FROM @OutParty p WHERE NOT EXISTS(SELECT 1 FROM Housing.V_WaitingList w WHERE w.ActionID=p.RootID AND w.LastActionID=p.Exit3 AND w.LastActionTypeID=3 AND w.residentInfoID=p.ResidentID AND w.IdaraId=@IdaraID))
 OR EXISTS(SELECT 1 FROM @OutParty p JOIN Housing.V_Occupant w ON w.residentInfoID=p.ResidentID OR w.buildingDetailsID=p.HomeID)
 THROW 50002,N''لم تتحقق نتيجة الإخلاء لجميع الأطراف.'',1;
-- Continue occupancy phase in the SAME transaction, then final release/closure.
-- No independent commit here. No payment changes and no regeneration.

IF @@TRANCOUNT<>1 OR XACT_STATE()<>1
 THROW 50001,N''تتطلب مرحلة التسكين معاملة التبديل الذرية.'',1;
DECLARE @NewParty TABLE(
 DetailID BIGINT PRIMARY KEY,ResidentID BIGINT UNIQUE,GeneralNo BIGINT NOT NULL,
 RootID BIGINT NOT NULL,FromHome BIGINT NOT NULL,ToHome BIGINT UNIQUE,
 ExitID BIGINT NOT NULL,ClassID INT NOT NULL,OrderID INT NULL,IsSide BIT NOT NULL,
 ReservationID BIGINT UNIQUE,HomeNo NVARCHAR(20),DecisionNo NVARCHAR(200),DecisionDate DATE,
 OccupancyDate DATE NOT NULL,PeriodID BIGINT NULL,LetterNo NVARCHAR(200),LetterDate DATE,
 Custody NVARCHAR(4000),AllocationID BIGINT NULL,ReadActionID BIGINT NULL,ReadyID BIGINT NULL,OccupancyID BIGINT NULL
);
INSERT @NewParty(DetailID,ResidentID,GeneralNo,RootID,FromHome,ToHome,ExitID,ClassID,OrderID,IsSide,ReservationID,HomeNo,DecisionNo,DecisionDate,OccupancyDate,PeriodID,LetterNo,LetterDate,Custody)
SELECT d.housingSwapDetailsID,d.residentInfoID_FK,old.generalNo_FK,d.rootActionID_FK,d.fromBuildingDetailsID_FK,d.toBuildingDetailsID_FK,
 d.finalExitActionID_FK,wc.waitingClassID,root.buildingActionExtraType2,
 CASE WHEN wc.idara_FK IS NULL THEN 0 ELSE 1 END,
 r.housingSwapBuildingReservationID,b.buildingDetailsNo,q.decisionNumber,q.decisionDate,
 i.OccupancyDate,i.AssignPeriodID,i.LetterNo,i.LetterDate,i.Custody
FROM Housing.HousingSwapDetails d WITH(UPDLOCK,HOLDLOCK)
JOIN Housing.HousingSwap s ON s.housingSwapID=d.housingSwapID_FK
JOIN Housing.HousingSwapRequest q ON q.housingSwapRequestID=s.housingSwapRequestID_FK
JOIN Housing.BuildingAction root ON root.buildingActionID=d.rootActionID_FK
JOIN Housing.WaitingClass wc ON wc.waitingClassID=root.buildingActionExtraType1
JOIN Housing.BuildingAction old ON old.buildingActionID=d.oldOccupancyActionID_FK
JOIN Housing.BuildingAction ex ON ex.buildingActionID=d.finalExitActionID_FK
JOIN Housing.HousingSwapBuildingReservation r WITH(UPDLOCK,HOLDLOCK) ON r.housingSwapID_FK=s.housingSwapID AND r.buildingDetailsID_FK=d.toBuildingDetailsID_FK AND r.IsReleased=0
JOIN Housing.BuildingDetails b ON b.buildingDetailsID=d.toBuildingDetailsID_FK
JOIN @NewOccupancyInput i ON i.DetailID=d.housingSwapDetailsID
WHERE s.housingSwapID=@SwapID AND s.IdaraID=@IdaraID AND s.IsClosed=0
 AND q.IdaraID=@IdaraID AND q.IsClosed=0 AND q.approvedAt IS NOT NULL
 AND d.IdaraID=@IdaraID AND d.IsReleased=0 AND d.newOccupancyActionID_FK IS NULL AND d.newAllocationActionID_FK IS NULL
 AND root.buildingActionActive=1 AND root.buildingActionTypeID_FK IN(1,7,25) AND root.residentInfoID_FK=d.residentInfoID_FK AND root.IdaraId_FK=@IdaraID
 AND (wc.idara_FK IS NULL OR wc.idara_FK=@IdaraID)
 AND old.buildingActionTypeID_FK=2 AND old.buildingActionActive=1 AND old.residentInfoID_FK=d.residentInfoID_FK AND old.buildingDetailsID_FK=d.fromBuildingDetailsID_FK AND old.IdaraId_FK=@IdaraID
 AND ex.buildingActionTypeID_FK=3 AND ex.buildingActionActive=1 AND ex.residentInfoID_FK=d.residentInfoID_FK AND ex.buildingDetailsID_FK=d.fromBuildingDetailsID_FK AND ex.IdaraId_FK=@IdaraID AND ex.ExitDate IS NOT NULL
 AND r.IdaraID=@IdaraID AND b.IdaraId_FK=@IdaraID AND b.buildingDetailsActive=1;
DECLARE @NewExpected INT=(SELECT CASE housingSwapTypeID_FK WHEN 1 THEN 1 WHEN 2 THEN 2 END FROM Housing.HousingSwap WHERE housingSwapID=@SwapID);
IF @NewExpected IS NULL OR (SELECT COUNT(*) FROM @NewParty)<>@NewExpected OR (SELECT COUNT(*) FROM @NewOccupancyInput)<>@NewExpected
 OR EXISTS(SELECT 1 FROM @NewParty WHERE OccupancyDate>CONVERT(DATE,GETDATE()) OR DecisionDate IS NULL
 OR NULLIF(LTRIM(RTRIM(LetterNo)),N'''') IS NULL OR LetterDate IS NULL
 OR LetterDate>CONVERT(DATE,GETDATE()))
 THROW 50001,N''بيانات الأطراف أو مستندات التسكين غير مكتملة.'',1;
-- Candidate date consistency check; no client date is authoritative.
IF EXISTS(SELECT 1 FROM @NewParty n JOIN @OutParty o ON o.DetailID=n.DetailID
 WHERE n.OccupancyDate<o.PhysicalExit OR n.OccupancyDate<o.FinancialCutoff)
 THROW 50001,N''تاريخ التسكين يسبق الإخلاء أو تاريخ القطع المالي.'',1;
-- Preserve existing protection: no new occupancy before the last actual exit.
-- Shared-day financial handling remains an activation blocker; no implicit +1
-- or backdating of physical handover to satisfy this check.
IF EXISTS(SELECT 1 FROM @NewParty p JOIN Housing.V_Occupant w ON w.buildingDetailsID=p.ToHome OR w.residentInfoID=p.ResidentID)
 THROW 50001,N''لم يكتمل إخلاء جميع الأطراف أو توجد حركة إشغال متعارضة.'',1;
IF EXISTS(SELECT 1 FROM @NewParty p WHERE NOT EXISTS(
 SELECT 1 FROM Housing.V_WaitingList w WHERE w.ActionID=p.RootID AND w.LastActionID=p.ExitID AND w.LastActionTypeID=3 AND w.residentInfoID=p.ResidentID AND w.IdaraId=@IdaraID))
 THROW 50001,N''سلسلة الإخلاء لا تطابق سجل الانتظار الأصلي.'',1;
-- No fabricated historical/ordinary AssignPeriod: the final integration must
-- prove a legitimate main-list allocation context, not just an existing ID.
IF EXISTS(SELECT 1 FROM @NewParty p WHERE p.IsSide=0 AND NOT EXISTS(
 SELECT 1 FROM Housing.AssignPeriod a WITH(UPDLOCK,HOLDLOCK) WHERE a.AssignPeriodID=p.PeriodID AND a.WaitingClassID_FK=p.ClassID AND a.IdaraId_FK=@IdaraID AND a.AssignPeriodActive=1 AND a.AssignPeriodClose=1 AND a.AssignPeriodEnddate IS NULL AND a.IsHistoricalOccupancy=0))
 OR EXISTS(SELECT 1 FROM @NewParty WHERE IsSide=1 AND PeriodID IS NOT NULL)
 THROW 50001,N''سياق محضر التخصيص غير مطابق لنوع قائمة الانتظار.'',1;
-- Required meter set mirrors the current custody action''s active attachment
-- criterion. The full integration must reconcile fixed-rate/non-reading
-- meters with MeterReadForOccubentAndExitDL and the tested SWAP branch.
DECLARE @NewMeter TABLE(DetailID BIGINT,MeterID BIGINT,SwapReadID BIGINT NULL,ReadValue BIGINT NULL,ReadAt DATETIME2(3) NULL,PRIMARY KEY(DetailID,MeterID));
INSERT @NewMeter(DetailID,MeterID)
SELECT p.DetailID,m.MeterID FROM @NewParty p
JOIN @FreshMeters m ON m.ReservationID=p.ReservationID;
-- Reuse the exact consumption-meter set already revalidated before exit.
-- No fixed-rate meter receives an artificial occupancy reading.
UPDATE x SET SwapReadID=r.housingSwapMeterReadID,ReadValue=r.meterReadValue,ReadAt=r.dateOfRead
FROM @NewMeter x JOIN @NewParty p ON p.DetailID=x.DetailID
JOIN Housing.HousingSwapMeterRead r WITH(UPDLOCK,HOLDLOCK) ON r.housingSwapBuildingReservationID_FK=p.ReservationID AND r.meterID_FK=x.MeterID
WHERE r.IsActive=1 AND r.IdaraID=@IdaraID AND r.approvedAt IS NOT NULL AND r.approvedBy IS NOT NULL AND r.occupancyMeterReadID_FK IS NULL;
IF EXISTS(SELECT 1 FROM @NewMeter WHERE SwapReadID IS NULL OR ReadValue IS NULL OR ReadAt IS NULL)
 OR EXISTS(SELECT 1 FROM @NewParty p JOIN Housing.HousingSwapMeterRead r ON r.housingSwapBuildingReservationID_FK=p.ReservationID WHERE r.IsActive=1 AND NOT EXISTS(SELECT 1 FROM @NewMeter x WHERE x.DetailID=p.DetailID AND x.MeterID=r.meterID_FK))
 THROW 50001,N''قراءات التسكين المعتمدة لا تطابق عدادات الوجهة.'',1;
-- Internal hard stop until period, side-list re-entry, billing boundary and
-- genuine document inputs have been resolved and integrated.
THROW 51000,N''عقد التخصيص والتسكين وتاريخ المسؤولية لم يكتمل اعتماده.'',1;
DECLARE @NewTodo TABLE(ID BIGINT PRIMARY KEY);
INSERT @NewTodo SELECT DetailID FROM @NewParty;
DECLARE @NDetail BIGINT,@NR BIGINT,@NG BIGINT,@NH BIGINT,@NParent BIGINT,@NClass INT,@NOrder INT,@NSide BIT,@NPeriod BIGINT,
 @NNo NVARCHAR(20),@NDecision NVARCHAR(200),@NDecisionDate DATE,@NDate DATE,@NLetter NVARCHAR(200),@NLetterDate DATE,@NCustody NVARCHAR(4000),
 @NAllocation BIGINT,@N45 BIGINT,@N46 BIGINT,@N47 BIGINT,@N2 BIGINT,@NReadID INT,@NMeter BIGINT,@NSwapRead BIGINT,@NValue BIGINT,@NReadAt DATETIME2(3);
WHILE EXISTS(SELECT 1 FROM @NewTodo)
BEGIN
 SELECT @NDetail=MIN(ID) FROM @NewTodo;
 SELECT @NR=ResidentID,@NG=GeneralNo,@NH=ToHome,@NParent=ExitID,@NClass=ClassID,@NOrder=OrderID,@NSide=IsSide,@NPeriod=PeriodID,
 @NNo=HomeNo,@NDecision=DecisionNo,@NDecisionDate=DecisionDate,@NDate=OccupancyDate,@NLetter=LetterNo,@NLetterDate=LetterDate,@NCustody=Custody
 FROM @NewParty WHERE DetailID=@NDetail;
 SET @N46=NULL; SET @NAllocation=NULL;
 IF @NSide=0
 BEGIN
  INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingActionParentID,buildingActionExtraType1,buildingActionExtraType2,AssignPeriodID_FK,buildingActionActive,buildingActionNote,IdaraId_FK,entryData,hostName)
  VALUES(27,@NR,@NG,@NParent,@NClass,@NOrder,@NPeriod,1,N''تبديل سكن'',@IdaraID,@EntryData,@HostName);
  SET @NParent=CONVERT(BIGINT,SCOPE_IDENTITY());
  INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionDecisionNo,buildingActionDecisionDate,buildingActionParentID,AssignPeriodID_FK,buildingActionActive,buildingActionNote,IdaraId_FK,entryData,hostName)
  VALUES(38,@NR,@NG,@NH,@NNo,@NDecision,@NDecisionDate,@NParent,@NPeriod,1,N''تبديل سكن'',@IdaraID,@EntryData,@HostName);
  SET @NParent=CONVERT(BIGINT,SCOPE_IDENTITY()); SET @NAllocation=@NParent;
 END;
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionDecisionNo,buildingActionDecisionDate,buildingActionParentID,buildingActionExtraType1,buildingActionExtraType2,AssignPeriodID_FK,buildingActionActive,buildingActionNote,IdaraId_FK,entryData,hostName)
 VALUES(45,@NR,@NG,@NH,@NNo,@NDecision,@NDecisionDate,@NParent,@NClass,@NOrder,@NPeriod,1,N''تبديل سكن'',@IdaraID,@EntryData,@HostName);
 SET @N45=CONVERT(BIGINT,SCOPE_IDENTITY()); SET @NParent=@N45;
 IF @NSide=1 SET @NAllocation=@N45;
 IF @NAllocation IS NULL THROW 50002,N''تعذر تحديد إجراء التخصيص الجديد.'',1;
 IF EXISTS(SELECT 1 FROM @NewMeter WHERE DetailID=@NDetail)
 BEGIN
  INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionDecisionNo,buildingActionDecisionDate,CustdyRecord,buildingActionParentID,AssignPeriodID_FK,buildingActionActive,IdaraId_FK,entryData,hostName)
  VALUES(46,@NR,@NG,@NH,@NNo,@NDecision,@NDecisionDate,@NCustody,@NParent,@NPeriod,1,@IdaraID,@EntryData,@HostName);
  SET @N46=CONVERT(BIGINT,SCOPE_IDENTITY()); SET @NParent=@N46;
  DECLARE @NReads TABLE(MeterID BIGINT PRIMARY KEY);
  INSERT @NReads SELECT MeterID FROM @NewMeter WHERE DetailID=@NDetail;
  WHILE EXISTS(SELECT 1 FROM @NReads)
  BEGIN
   SELECT @NMeter=MIN(MeterID) FROM @NReads;
   SELECT @NSwapRead=SwapReadID,@NValue=ReadValue,@NReadAt=ReadAt FROM @NewMeter WHERE DetailID=@NDetail AND MeterID=@NMeter;
   INSERT Housing.MeterRead(meterReadTypeID_FK,meterID_FK,billPeriodID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID,buildingDetailsNo,dateOfRead,meterReadValue,buildingActionID_FK,meterReadActive,IdaraID_FK,entryData,hostName)
   VALUES(1,@NMeter,1,@NR,@NG,@NH,@NNo,@NReadAt,@NValue,@N46,1,@IdaraID,@EntryData,@HostName);
   SET @NReadID=CONVERT(INT,SCOPE_IDENTITY());
   UPDATE Housing.HousingSwapMeterRead SET occupancyMeterReadID_FK=@NReadID WHERE housingSwapMeterReadID=@NSwapRead AND IsActive=1 AND occupancyMeterReadID_FK IS NULL;
   IF @@ROWCOUNT<>1 THROW 50002,N''تعذر ربط قراءة التسكين المعتمدة.'',1;
   INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes) VALUES(N''[Housing].[MeterRead]'',N''EXECUTEHOUSINGSWAP'',@NReadID,@EntryData,N''قراءة تسكين نوع 1 ضمن تبديل السكن.'');
   DELETE @NReads WHERE MeterID=@NMeter;
  END;
 END;
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionDecisionNo,buildingActionDecisionDate,CustdyRecord,buildingActionParentID,AssignPeriodID_FK,buildingActionActive,IdaraId_FK,entryData,hostName)
 VALUES(47,@NR,@NG,@NH,@NNo,@NDecision,@NDecisionDate,@NCustody,@NParent,@NPeriod,1,@IdaraID,@EntryData,@HostName);
 SET @N47=CONVERT(BIGINT,SCOPE_IDENTITY());
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionDecisionNo,buildingActionDecisionDate,buildingActionExtraText2,buildingActionExtraText3,buildingActionDate,OccupentDate,buildingActionParentID,buildingActionExtraType1,buildingActionExtraType2,AssignPeriodID_FK,buildingActionActive,buildingActionNote,IdaraId_FK,entryData,hostName)
 VALUES(2,@NR,@NG,@NH,@NNo,@NDecision,@NDecisionDate,CONVERT(NVARCHAR(10),@NLetterDate,23),@NLetter,@NDate,@NDate,@N47,@NClass,@NOrder,@NPeriod,1,N''تبديل سكن'',@IdaraID,@EntryData,@HostName);
 SET @N2=CONVERT(BIGINT,SCOPE_IDENTITY());
 UPDATE Housing.HousingSwapDetails SET newAllocationActionID_FK=@NAllocation,newOccupancyActionID_FK=@N2 WHERE housingSwapDetailsID=@NDetail AND housingSwapID_FK=@SwapID AND IsReleased=0 AND newOccupancyActionID_FK IS NULL AND newAllocationActionID_FK IS NULL;
 IF @@ROWCOUNT<>1 THROW 50002,N''تعذر ربط التسكين الجديد بمعاملة التبديل.'',1;
 UPDATE @NewParty SET AllocationID=@NAllocation,ReadActionID=@N46,ReadyID=@N47,OccupancyID=@N2 WHERE DetailID=@NDetail;
 INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes) VALUES(N''[Housing].[BuildingAction]'',N''EXECUTEHOUSINGSWAP'',@N2,@EntryData,N''تسكين المستفيد في وجهة التبديل.'');
 DELETE @NewTodo WHERE ID=@NDetail;
END;
IF EXISTS(SELECT 1 FROM @NewParty p WHERE NOT EXISTS(SELECT 1 FROM Housing.V_Occupant w WHERE w.ActionID=p.RootID AND w.LastActionID=p.OccupancyID AND w.residentInfoID=p.ResidentID AND w.buildingDetailsID=p.ToHome AND w.IdaraId=@IdaraID AND w.LastActionTypeID=2 AND w.ExitDate IS NULL))
 THROW 50002,N''نتيجة الإشغال الجديدة لا تطابق أطراف التبديل.'',1;
IF EXISTS(SELECT 1 FROM @NewParty n
 LEFT JOIN Housing.BuildingAction a ON a.buildingActionID=n.AllocationID
 WHERE a.buildingActionID IS NULL OR ISNULL(a.buildingActionTypeID_FK,-1)<>CASE WHEN n.IsSide=1 THEN 45 ELSE 38 END
 OR ISNULL(a.buildingActionActive,0)<>1 OR ISNULL(a.residentInfoID_FK,-1)<>n.ResidentID
 OR ISNULL(a.buildingDetailsID_FK,-1)<>n.ToHome OR ISNULL(a.IdaraId_FK,-1)<>@IdaraID)
 THROW 50002,N''رابط التخصيص الجديد لا يطابق فئة الانتظار والوجهة.'',1;
-- Previous occupancy date/tariff boundary and financial concurrency still require QA.
 -- Validate final state before releasing any reservation.
 IF (SELECT COUNT(*) FROM @OutParty)<>@ExecCount OR (SELECT COUNT(*) FROM @NewParty)<>@ExecCount
 OR EXISTS(SELECT 1 FROM @NewParty n JOIN @OutParty o ON o.DetailID=n.DetailID WHERE n.OccupancyID IS NULL OR o.Exit3 IS NULL OR n.ExitID<>o.Exit3)
 OR EXISTS(SELECT 1 FROM Housing.HousingSwapDetails d WHERE d.housingSwapID_FK=@SwapID AND (d.financialApprovalActionID_FK IS NULL OR d.finalExitActionID_FK IS NULL OR d.newAllocationActionID_FK IS NULL OR d.newOccupancyActionID_FK IS NULL))
 OR (SELECT COUNT(*) FROM Housing.HousingSwapFinancialPreparation p JOIN Housing.HousingSwapDetails d ON d.housingSwapDetailsID=p.housingSwapDetailsID_FK WHERE d.housingSwapID_FK=@SwapID AND p.PreparationStatus=4 AND p.IsClosed=1 AND p.ExitRequestActionID_FK IS NOT NULL)<>@ExecCount
 THROW 50002,N''لم تكتمل روابط الإخلاء والتسكين والتحضير.'',1;
 IF EXISTS(SELECT 1 FROM @NewMeter m JOIN @NewParty n ON n.DetailID=m.DetailID WHERE NOT EXISTS(
 SELECT 1 FROM Housing.HousingSwapMeterRead sr JOIN Housing.MeterRead mr ON mr.meterReadID=sr.occupancyMeterReadID_FK
 WHERE sr.housingSwapMeterReadID=m.SwapReadID AND sr.IsActive=1 AND mr.meterReadActive=1 AND mr.meterReadTypeID_FK=1 AND mr.meterID_FK=m.MeterID
 AND mr.residentInfoID_FK=n.ResidentID AND mr.buildingDetailsID=n.ToHome AND mr.buildingActionID_FK=n.ReadActionID AND mr.IdaraID_FK=@IdaraID AND mr.meterReadValue=m.ReadValue))
 THROW 50002,N''ربط قراءات التسكين النهائية غير مكتمل.'',1;
 DECLARE @ClosedAt DATETIME=GETDATE();
 UPDATE Housing.HousingSwapBuildingReservation SET IsReleased=1,releasedAt=@ClosedAt,releaseReason=N''اكتمال تبديل السكن''
 WHERE housingSwapID_FK=@SwapID AND IdaraID=@IdaraID AND IsReleased=0;
 IF @@ROWCOUNT<>2 THROW 50002,N''تعذر تحرير حجوزات المنازل.'',1;
 UPDATE Housing.HousingSwapDetails SET IsReleased=1,releasedAt=@ClosedAt
 WHERE housingSwapID_FK=@SwapID AND IdaraID=@IdaraID AND IsReleased=0;
 IF @@ROWCOUNT<>@ExecCount THROW 50002,N''تعذر تحرير أطراف التبديل.'',1;
 UPDATE Housing.HousingSwap SET housingSwapStatusID_FK=5,IsClosed=1,closedAt=@ClosedAt,closeReason=N''اكتمال تبديل السكن''
 WHERE housingSwapID=@SwapID AND IdaraID=@IdaraID AND rowVersion=@SwapRV AND IsClosed=0 AND housingSwapStatusID_FK=2;
 IF @@ROWCOUNT<>1 THROW 50002,N''تعذر إغلاق معاملة التبديل.'',1;
 UPDATE Housing.HousingSwapRequest SET housingSwapRequestStatusID_FK=6,IsClosed=1,closedAt=@ClosedAt,closeReason=N''اكتمال تبديل السكن''
 WHERE housingSwapRequestID=@ActionID AND IdaraID=@IdaraID AND rowVersion=@ReqRV AND IsClosed=0 AND housingSwapRequestStatusID_FK=5;
 IF @@ROWCOUNT<>1 THROW 50002,N''تعذر إغلاق طلب التبديل.'',1;
 INSERT Housing.HousingSwapRequestHistory(housingSwapRequestID_FK,previousStatusID_FK,newStatusID_FK,performedByUsersID_FK,reason,decisionNumber,decisionDate,relatedActionID_FK,IdaraID,entryDate,entryData,hostName)
 SELECT q.housingSwapRequestID,5,6,@ActorID,N''اكتمال تبديل السكن'',q.decisionNumber,q.decisionDate,n.OccupancyID,@IdaraID,@ClosedAt,@entryData,@hostName
 FROM Housing.HousingSwapRequest q JOIN @NewParty n ON n.ResidentID=q.residentInfoID_FK WHERE q.housingSwapRequestID=@ActionID;
 IF @@ROWCOUNT<>1 THROW 50002,N''تعذر تسجيل تاريخ إكمال الطلب.'',1;
 INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes) VALUES(N''[Housing].[HousingSwap]'',N''EXECUTEHOUSINGSWAP'',@SwapID,@entryData,N''اكتمال الإخلاء والتسكين وتحرير الحجوزات ضمن معاملة واحدة.'');
 SELECT 1 AS IsSuccessful,N''تم تنفيذ تبديل السكن بنجاح.'' AS Message_;
 -- Gateway commits only on successful completion. No nested commit.
END;';
 PRINT N'DEFINITION_ACCEPTED: Housing.ExecuteHousingSwap';
 -- 01_SQL/CancelPreparedHousingSwap.integrated.draft.sql | blob fc49accce64327c2a379387525c0b0c5fba01ba5
 SET @CurrentObject=N'Housing.CancelPreparedHousingSwap';
 EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE Housing.CancelPreparedHousingSwap
 @ActionID BIGINT,
 @RowVersionToken NVARCHAR(100),
 @SwapRowVersionToken NVARCHAR(100),
 @Notes NVARCHAR(1000),
 @idaraID_FK NVARCHAR(10),
 @entryData NVARCHAR(20),
 @hostName NVARCHAR(200)
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @@TRANCOUNT<>1 OR XACT_STATE()<>1 THROW 50001,N''تتطلب العملية معاملة بوابة النظام.'',1;
 DECLARE @IdaraID INT=TRY_CONVERT(INT,@idaraID_FK),@ActorID BIGINT=TRY_CONVERT(BIGINT,@entryData),
 @ReqRV BINARY(8)=TRY_CONVERT(BINARY(8),@RowVersionToken,1),@SwapRV BINARY(8)=TRY_CONVERT(BINARY(8),@SwapRowVersionToken,1),
 @SwapID BIGINT,@ExecType INT,@LockResult INT,@LockName NVARCHAR(255),@LockGroup INT,@LockID BIGINT;
 IF @ActorID IS NULL OR @ActorID<=0 OR @IdaraID IS NULL OR @IdaraID<=0 OR @ActionID IS NULL OR @ActionID<=0
 OR @ReqRV IS NULL OR @SwapRV IS NULL OR ISNULL(LEN(@RowVersionToken),0)<>18 OR ISNULL(LEN(@SwapRowVersionToken),0)<>18
 THROW 50001,N''بيانات التنفيذ غير صحيحة.'',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UsersDetails ud ON ud.usersID_FK=u.usersID WHERE u.usersID=@ActorID AND u.usersActive=1 AND ud.userActive=1 AND ud.IdaraID=@IdaraID)
 THROW 50001,N''المستخدم لا يتبع للإدارة الحالية.'',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.V_GetListUserPermission v JOIN dbo.ft_UserPagePermissions(@ActorID,N''HousingSwapRequest'') p ON p.permissionTypeName_E=v.permissionTypeName_E
 WHERE v.userID=@ActorID AND v.menuName_E=N''HousingSwapRequest'' AND v.permissionTypeName_E=N''CANCELHOUSINGSWAP''
 AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK=@IdaraID) AND CAST(v.permissionStartDate AS DATE)<=CAST(GETDATE() AS DATE)
 AND (v.permissionEndDate IS NULL OR CAST(v.permissionEndDate AS DATE)>CAST(GETDATE() AS DATE)))
 THROW 50001,N''عفوا لاتملك صلاحية لهذه العملية.'',1;
 -- Candidate billing gate; existing writer integration remains mandatory.
 DECLARE @SwapBillingGateResource NVARCHAR(255)=CONCAT(N''Housing.BillingWriter:'',CONVERT(BIGINT,@IdaraID));
 EXEC @LockResult=sys.sp_getapplock @Resource=@SwapBillingGateResource,@LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=10000,@DbPrincipal=N''public'';
 IF @LockResult<0 THROW 50001,N''تجري معالجة مالية في الإدارة؛ يرجى إعادة المحاولة.'',1;
 EXEC @LockResult=sys.sp_getapplock @Resource=N''Housing.HousingSwapRequest:Participants'',@LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=10000;
 IF @LockResult<0 THROW 50001,N''تعذر قفل طلبات التبديل.'',1;
 SELECT @SwapID=s.housingSwapID,@ExecType=s.housingSwapTypeID_FK
 FROM Housing.HousingSwap s JOIN Housing.HousingSwapRequest q ON q.housingSwapRequestID=s.housingSwapRequestID_FK
 WHERE q.housingSwapRequestID=@ActionID AND q.IdaraID=@IdaraID AND q.rowVersion=@ReqRV AND q.IsClosed=0 AND q.housingSwapRequestStatusID_FK=5
 AND q.approvedByUsersID_FK IS NOT NULL AND q.approvedAt IS NOT NULL AND q.decisionDate IS NOT NULL
 AND s.IdaraID=@IdaraID AND s.rowVersion=@SwapRV AND s.IsClosed=0 AND s.housingSwapStatusID_FK IN(1,2) AND s.housingSwapTypeID_FK=q.housingSwapTypeID_FK;
 IF @SwapID IS NULL OR @ExecType NOT IN(1,2) THROW 50001,N''الطلب غير مؤهل للتنفيذ أو تغيرت بياناته.'',1;
 DECLARE @ExecCount INT=CASE @ExecType WHEN 1 THEN 1 ELSE 2 END;
 DECLARE @ExecLocks TABLE(GroupNo INT,EntityID BIGINT,PRIMARY KEY(GroupNo,EntityID));
 INSERT @ExecLocks SELECT 1,residentInfoID_FK FROM Housing.HousingSwapDetails WHERE housingSwapID_FK=@SwapID AND IsReleased=0;
 INSERT @ExecLocks SELECT 2,buildingDetailsID_FK FROM Housing.HousingSwapBuildingReservation WHERE housingSwapID_FK=@SwapID AND IsReleased=0;
 INSERT @ExecLocks SELECT 3,EntityID FROM @ExecLocks WHERE GroupNo=1;
 IF (SELECT COUNT(*) FROM @ExecLocks WHERE GroupNo=1)<>@ExecCount OR (SELECT COUNT(*) FROM @ExecLocks WHERE GroupNo=2)<>2
 THROW 50001,N''عدد الأطراف أو الحجوزات غير مطابق.'',1;
 WHILE EXISTS(SELECT 1 FROM @ExecLocks)
 BEGIN
 SELECT TOP(1) @LockGroup=GroupNo,@LockID=EntityID FROM @ExecLocks ORDER BY GroupNo,EntityID;
 SET @LockName=CASE @LockGroup WHEN 1 THEN CONCAT(N''Housing.ResidentHousing:'',@LockID) WHEN 2 THEN CONCAT(N''Housing.Occupancy:'',@IdaraID,N'':'',@LockID) ELSE CONCAT(N''Housing.ResidentOccupancy:'',@LockID) END;
 EXEC @LockResult=sys.sp_getapplock @Resource=@LockName,@LockMode=N''Exclusive'',@LockOwner=N''Transaction'',@LockTimeout=10000;
 IF @LockResult<0 THROW 50001,N''تعذر قفل أحد الأطراف أو المنازل.'',1;
 DELETE @ExecLocks WHERE GroupNo=@LockGroup AND EntityID=@LockID;
 END;
 IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapRequest WITH(UPDLOCK,HOLDLOCK) WHERE housingSwapRequestID=@ActionID AND IdaraID=@IdaraID AND rowVersion=@ReqRV AND IsClosed=0 AND housingSwapRequestStatusID_FK=5)
 OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwap WITH(UPDLOCK,HOLDLOCK) WHERE housingSwapID=@SwapID AND IdaraID=@IdaraID AND rowVersion=@SwapRV AND IsClosed=0 AND housingSwapStatusID_FK IN(1,2))
 THROW 50001,N''تغير الطلب أثناء الحصول على الأقفال.'',1;
 IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapStatus WHERE housingSwapStatusID=6 AND IsClosed=1 AND housingSwapStatusActive=1 AND (IdaraID IS NULL OR IdaraID=@IdaraID))
 OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwapRequestStatus WHERE housingSwapRequestStatusID=8 AND IsClosed=1 AND housingSwapRequestStatusActive=1 AND (IdaraID IS NULL OR IdaraID=@IdaraID))
 THROW 50001,N''حالات الإكمال غير متاحة.'',1;
 IF EXISTS(SELECT 1 FROM Housing.HousingSwapDetails d WHERE d.housingSwapID_FK=@SwapID AND (d.IsReleased=1 OR d.IdaraID IS NULL OR d.IdaraID<>@IdaraID OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwapBuildingReservation r WHERE r.housingSwapID_FK=@SwapID AND r.buildingDetailsID_FK=d.fromBuildingDetailsID_FK AND r.IdaraID=@IdaraID AND r.IsReleased=0) OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwapBuildingReservation r WHERE r.housingSwapID_FK=@SwapID AND r.buildingDetailsID_FK=d.toBuildingDetailsID_FK AND r.IdaraID=@IdaraID AND r.IsReleased=0)))
 THROW 50001,N''حجوزات الأطراف غير متسقة.'',1;

 IF NULLIF(LTRIM(RTRIM(@Notes)),N'''') IS NULL THROW 50001,N''سبب الإلغاء مطلوب.'',1;
 DECLARE @CanceledAt DATETIME=GETDATE(),@Why NVARCHAR(1000)=@Notes;
 DECLARE @CancelParty TABLE(DetailID BIGINT PRIMARY KEY,PrepID BIGINT UNIQUE,ResidentID BIGINT UNIQUE,HomeID BIGINT UNIQUE,RootID BIGINT,OldID BIGINT);
 INSERT @CancelParty
 SELECT d.housingSwapDetailsID,p.housingSwapFinancialPreparationID,d.residentInfoID_FK,d.fromBuildingDetailsID_FK,d.rootActionID_FK,d.oldOccupancyActionID_FK
 FROM Housing.HousingSwapDetails d WITH(UPDLOCK,HOLDLOCK)
 JOIN Housing.HousingSwapFinancialPreparation p WITH(UPDLOCK,HOLDLOCK) ON p.housingSwapDetailsID_FK=d.housingSwapDetailsID
 WHERE d.housingSwapID_FK=@SwapID AND d.IdaraID=@IdaraID AND d.IsReleased=0
 AND d.financialApprovalActionID_FK IS NULL AND d.finalExitActionID_FK IS NULL AND d.newAllocationActionID_FK IS NULL AND d.newOccupancyActionID_FK IS NULL
 AND p.IdaraID=@IdaraID AND p.IsClosed=0 AND p.PreparationStatus IN(1,2) AND p.ExitRequestActionID_FK IS NULL
 AND EXISTS(SELECT 1 FROM Housing.V_Occupant w WHERE w.ActionID=d.rootActionID_FK AND w.LastActionID=d.oldOccupancyActionID_FK AND w.LastActionTypeID=2 AND w.residentInfoID=d.residentInfoID_FK AND w.buildingDetailsID=d.fromBuildingDetailsID_FK AND w.IdaraId=@IdaraID AND w.ExitDate IS NULL);
 IF (SELECT COUNT(*) FROM @CancelParty)<>@ExecCount THROW 50001,N''تغير الإشغال أو بدأ التنفيذ الفعلي؛ تعذر الإلغاء.'',1;
 IF EXISTS(
 SELECT 1 FROM @CancelParty x JOIN Housing.HousingSwapFinancialPreparation f WITH(UPDLOCK,HOLDLOCK)
 ON f.housingSwapFinancialPreparationID=x.PrepID
 WHERE f.PreparationStatus=2 AND (f.ClaimSnapshotHash IS NULL OR ISNULL(f.ClaimSnapshotVersion,0)<>1
 OR f.ClaimSnapshotHash<>HASHBYTES(''SHA2_256'',CONVERT(NVARCHAR(MAX),COALESCE((
 SELECT b.BillsID,b.BillsUID,b.BillChargeTypeID_FK,b.BillTypeID_FK,b.PerviosPeriodID,b.CurrentPeriodID,b.PeriodMonth,b.PeriodYear,b.CurrentPeriodTax,b.meterID,b.buildingUtilityTypeID,b.buildingDetailsID,b.meterTypeID,b.meterServiceTypeID,b.meterReadID,b.residentInfoID_FK,b.generalNo_FK,b.CurrentRead,b.LastRead,b.ReadDiff,b.meterSlideMinValue1,b.meterSlideMaxValue1,b.SlidePriceFactor1,b.PriceForSlide1,b.meterSlideMinValue2,b.meterSlideMaxValue2,b.SlidePriceFactor2,b.PriceForSlide2,b.meterSlideMinValue3,b.meterSlideMaxValue3,b.SlidePriceFactor3,b.PriceForSlide3,b.meterSlideMinValue4,b.meterSlideMaxValue4,b.SlidePriceFactor4,b.PriceForSlide4,b.meterSlideMinValue5,b.meterSlideMaxValue5,b.SlidePriceFactor5,b.PriceForSlide5,b.meterSlideMinValue6,b.meterSlideMaxValue6,b.SlidePriceFactor6,b.PriceForSlide6,b.meterSlideMinValue7,b.meterSlideMaxValue7,b.SlidePriceFactor7,b.PriceForSlide7,b.meterSlideMinValue8,b.meterSlideMaxValue8,b.SlidePriceFactor8,b.PriceForSlide8,b.meterSlideMinValue9,b.meterSlideMaxValue9,b.SlidePriceFactor9,b.PriceForSlide9,b.meterSlideMinValue10,b.meterSlideMaxValue10,b.SlidePriceFactor10,b.PriceForSlide10,b.PRICE,b.PRICETAX,b.meterServicePrice,b.meterServicePriceTAX,b.TotalPrice,b.buildingRentTypeID_FK,b.BillsFromDate,b.BillsToDate,b.PenaltyReason,b.ExitRequestActionID_FK,b.BillActive,b.CanceledBy,b.idaraID_FK,b.entryDate,b.ParentBillsID_FK,b.SplitType,b.SplitDate,b.SplitBy,b.CanceledDate,b.RentCalculationReason
 FROM Housing.Bills b WITH(UPDLOCK,HOLDLOCK)
 WHERE b.residentInfoID_FK=x.ResidentID AND b.idaraID_FK=@IdaraID AND b.BillActive=1
 AND (b.buildingDetailsID=x.HomeID OR b.buildingDetailsID IS NULL)
 ORDER BY b.BillsID FOR JSON PATH, INCLUDE_NULL_VALUES
),N''[]'')))))
 THROW 50001,N''تغيرت المطالبات منذ التحضير أو لم تحفظ بصمتها؛ يلزم مراجعة التحضير المالي.'',1;
 DECLARE @CancelBill TABLE(LinkID BIGINT PRIMARY KEY,BillID BIGINT UNIQUE,RoleID TINYINT,OriginalID BIGINT NULL,OriginalActive BIT NULL,OriginalBy NVARCHAR(1000),OriginalDate DATETIME NULL);
 INSERT @CancelBill
 SELECT l.housingSwapBillLinkID,l.BillsID_FK,l.LinkRole,l.OriginalBillsID_FK,l.OriginalBillActive,l.OriginalCanceledBy,l.OriginalCanceledDate
 FROM Housing.HousingSwapBillLink l WITH(UPDLOCK,HOLDLOCK) JOIN @CancelParty p ON p.PrepID=l.housingSwapFinancialPreparationID_FK
 WHERE l.IsActive=1 AND l.IdaraID=@IdaraID;
 IF EXISTS(SELECT 1 FROM Housing.HousingSwapBillLink l JOIN @CancelParty p ON p.PrepID=l.housingSwapFinancialPreparationID_FK WHERE l.IsActive=1 AND l.IdaraID<>@IdaraID)
 THROW 50001,N''أثر مالي خارج نطاق الإدارة.'',1;
 -- Reject missing invoices and unknown roles before any compensation.
 IF EXISTS(SELECT 1 FROM @CancelBill c
 LEFT JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.BillsID=c.BillID
 WHERE b.BillsID IS NULL OR c.RoleID IS NULL OR c.RoleID NOT IN(1,2,3,4))
 THROW 50001,N''توجد روابط فواتير مفقودة أو غير معتمدة في تحضير التبديل.'',1;
 -- Role 1: pre-existing invoice, NEVER cancel it.
 IF EXISTS(SELECT 1 FROM @CancelBill c JOIN Housing.HousingSwapBillLink l ON l.housingSwapBillLinkID=c.LinkID
 JOIN @CancelParty p ON p.PrepID=l.housingSwapFinancialPreparationID_FK
 JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.BillsID=c.BillID
 WHERE c.RoleID=1 AND (ISNULL(b.BillActive,0)<>1 OR ISNULL(b.idaraID_FK,-1)<>@IdaraID
 OR ISNULL(b.buildingDetailsID,-1)<>p.HomeID OR ISNULL(b.residentInfoID_FK,-1)<>p.ResidentID))
 THROW 50001,N''تغير إسناد فاتورة أصلية مرتبطة بالتبديل؛ يلزم المراجعة.'',1;
 -- Role 2: newly created claim, cancel without reversing actual settlement.
 -- Roles 3/4: replacement and corrective children require complete lineage.
 IF EXISTS(SELECT 1 FROM @CancelBill c JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.BillsID=c.BillID JOIN Housing.HousingSwapBillLink l ON l.housingSwapBillLinkID=c.LinkID JOIN @CancelParty p ON p.PrepID=l.housingSwapFinancialPreparationID_FK
 WHERE c.RoleID IN(2,4) AND (ISNULL(b.BillActive,0)<>1 OR b.ExitRequestActionID_FK IS NOT NULL OR ISNULL(b.idaraID_FK,-1)<>@IdaraID OR ISNULL(b.buildingDetailsID,-1)<>p.HomeID OR ISNULL(b.residentInfoID_FK,-1)<>p.ResidentID))
 THROW 50001,N''تغيرت إحدى الفواتير المحضرة؛ يلزم التحقق من الإسناد.'',1;
 -- Historical correction can include unassigned children. This narrow
 -- implementation intentionally does NOT restore split invoices yet.
 IF EXISTS(SELECT 1 FROM @CancelBill WHERE RoleID IN(3,4))
 THROW 51000,N''استعادة الفواتير المجزأة تحتاج استكمال عقد التعويض.'',1;
 DECLARE @CancelRead TABLE(SwapReadID BIGINT PRIMARY KEY,ExitReadID INT NULL);
 INSERT @CancelRead SELECT m.housingSwapMeterReadID,m.exitMeterReadID_FK
 FROM Housing.HousingSwapMeterRead m WITH(UPDLOCK,HOLDLOCK)
 JOIN Housing.HousingSwapBuildingReservation r ON r.housingSwapBuildingReservationID=m.housingSwapBuildingReservationID_FK
 WHERE r.housingSwapID_FK=@SwapID AND r.IsReleased=0 AND r.IdaraID=@IdaraID AND m.IdaraID=@IdaraID AND m.IsActive=1 AND m.occupancyMeterReadID_FK IS NULL;
 IF EXISTS(SELECT 1 FROM Housing.HousingSwapMeterRead m JOIN Housing.HousingSwapBuildingReservation r ON r.housingSwapBuildingReservationID=m.housingSwapBuildingReservationID_FK WHERE r.housingSwapID_FK=@SwapID AND m.IsActive=1 AND NOT EXISTS(SELECT 1 FROM @CancelRead x WHERE x.SwapReadID=m.housingSwapMeterReadID))
 THROW 50001,N''توجد قراءة تسكين أو قراءة خارج نطاق الإلغاء.'',1;
 IF EXISTS(SELECT 1 FROM @CancelRead x JOIN Housing.HousingSwapMeterRead s ON s.housingSwapMeterReadID=x.SwapReadID JOIN Housing.HousingSwapBuildingReservation r ON r.housingSwapBuildingReservationID=s.housingSwapBuildingReservationID_FK
 WHERE x.ExitReadID IS NOT NULL AND NOT EXISTS(SELECT 1 FROM Housing.MeterRead m WITH(UPDLOCK,HOLDLOCK) JOIN @CancelParty p ON p.HomeID=r.buildingDetailsID_FK WHERE m.meterReadID=x.ExitReadID AND m.meterReadActive=1 AND m.meterReadTypeID_FK=3 AND m.buildingActionID_FK IS NULL AND m.meterID_FK=s.meterID_FK AND m.buildingDetailsID=p.HomeID AND m.residentInfoID_FK=p.ResidentID AND m.IdaraID_FK=@IdaraID AND m.meterReadValue=s.meterReadValue))
 THROW 50001,N''تغيرت قراءة الإخلاء المحضرة.'',1;
 IF EXISTS(SELECT 1 FROM Housing.HousingSwapPeriodicReadEffect e JOIN @CancelRead r ON r.SwapReadID=e.housingSwapMeterReadID_FK WHERE e.IsActive=1)
 THROW 51000,N''استعادة قراءة دورية سابقة تحتاج إثبات عدم وجود قراءات لاحقة.'',1;
 DECLARE @CancelEx TABLE(ClosureID BIGINT PRIMARY KEY,ExemptionID BIGINT UNIQUE,OldEnd DATETIME NULL);
 INSERT @CancelEx SELECT c.housingSwapExemptionClosureID,c.residentRentExemptionID_FK,c.OriginalEndDate
 FROM Housing.HousingSwapExemptionClosure c WITH(UPDLOCK,HOLDLOCK) JOIN @CancelParty p ON p.PrepID=c.housingSwapFinancialPreparationID_FK
 JOIN Housing.ResidentRentExemption e WITH(UPDLOCK,HOLDLOCK) ON e.residentRentExemptionID=c.residentRentExemptionID_FK
 WHERE c.IsActive=1 AND c.IdaraID=@IdaraID AND c.appliedAt IS NOT NULL AND c.appliedBy IS NOT NULL
 AND e.idaraID_FK=@IdaraID AND e.residentInfoID_FK=p.ResidentID AND e.buildingDetailsID_FK=p.HomeID
 AND e.residentRentExemptionActive=c.OriginalActive AND e.residentRentExemptionStartDate=c.OriginalStartDate
 AND e.residentRentExemptionTypeID_FK=c.exemptionTypeID_FK AND e.residentRentExemptionEndDate=CONVERT(DATETIME,c.AppliedEndDate);
 IF EXISTS(SELECT 1 FROM Housing.HousingSwapExemptionClosure c JOIN @CancelParty p ON p.PrepID=c.housingSwapFinancialPreparationID_FK WHERE c.IsActive=1 AND NOT EXISTS(SELECT 1 FROM @CancelEx x WHERE x.ClosureID=c.housingSwapExemptionClosureID))
 THROW 50001,N''تغيرت بيانات الإعفاء بعد التحضير.'',1;
 -- Only synthetic exemption credits created by this swap can be reversed.
 -- Ordinary resident payments are never disabled here.
 DECLARE @CancelCredit TABLE(LinkID BIGINT PRIMARY KEY,PaymentID BIGINT UNIQUE,DeductID INT UNIQUE);
 INSERT @CancelCredit
 SELECT ep.residentRentExemptionPaymentID,b.paymentID,b.deductListID_FK
 FROM Housing.HousingSwapExemptionPaymentLink x JOIN @CancelBill l ON l.LinkID=x.housingSwapBillLinkID_FK
 JOIN Housing.ResidentRentExemptionPayment ep WITH(UPDLOCK,HOLDLOCK) ON ep.residentRentExemptionPaymentID=x.residentRentExemptionPaymentID_FK
 JOIN Housing.BuildingPayment b WITH(UPDLOCK,HOLDLOCK) ON b.paymentID=ep.paymentID_FK
 JOIN Housing.DeductList dl WITH(UPDLOCK,HOLDLOCK) ON dl.deductListID=b.deductListID_FK
 JOIN Housing.HousingSwapBillLink bl ON bl.housingSwapBillLinkID=l.LinkID JOIN @CancelParty p ON p.PrepID=bl.housingSwapFinancialPreparationID_FK
 WHERE x.IdaraID=@IdaraID AND l.RoleID=2 AND ep.billsID_FK=l.BillID AND ep.paymentActive=1 AND ep.sourceType=N''SWAP_PREPARATION''
 AND b.buildingPayementActive=1 AND b.IdaraId_FK=@IdaraID AND b.residentInfoID_FK=p.ResidentID AND TRY_CONVERT(BIGINT,b.buildingDetailsID_FK)=p.HomeID AND b.amount=ep.exemptionAmount AND b.UnallocatedRefundID_FK IS NULL
 AND dl.deductActive=1 AND dl.IdaraId_FK=@IdaraID
 AND NOT EXISTS(SELECT 1 FROM Housing.BuildingPayment other WITH(UPDLOCK,HOLDLOCK) WHERE other.deductListID_FK=b.deductListID_FK AND other.paymentID<>b.paymentID);
 IF EXISTS(SELECT 1 FROM Housing.HousingSwapExemptionPaymentLink x JOIN @CancelBill l ON l.LinkID=x.housingSwapBillLinkID_FK WHERE NOT EXISTS(SELECT 1 FROM @CancelCredit c WHERE c.LinkID=x.residentRentExemptionPaymentID_FK))
 THROW 50001,N''تعذر إثبات ملكية سدادات الإعفاء المحضرة.'',1;
 -- Additional cancellation guards: preserve original payments and report history.
 IF EXISTS(SELECT 1 FROM @CancelBill c JOIN Housing.DeductListReportDetails d WITH(UPDLOCK,HOLDLOCK)
 ON d.BillsID_FK=c.BillID WHERE c.RoleID IN(2,3,4))
 THROW 50001,N''توجد مطالبة مرتبطة بمسير استقطاع؛ يلزم مراجعة الإلغاء المالي.'',1;
 IF EXISTS(SELECT 1 FROM @CancelRead c JOIN Housing.MeterRead m ON m.meterReadID=c.ExitReadID
 JOIN Housing.MeterRead later WITH(UPDLOCK,HOLDLOCK) ON later.meterID_FK=m.meterID_FK
 WHERE later.meterReadActive=1 AND later.meterReadID<>m.meterReadID AND
 (COALESCE(later.dateOfRead,later.entryDate)>COALESCE(m.dateOfRead,m.entryDate)
 OR (COALESCE(later.dateOfRead,later.entryDate)=COALESCE(m.dateOfRead,m.entryDate) AND later.meterReadID>m.meterReadID)))
 THROW 50001,N''توجد قراءة لاحقة لقراءة التبديل؛ يلزم مراجعة الإلغاء.'',1;
 IF EXISTS(SELECT 1 FROM @CancelRead c JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK)
 ON b.meterReadID=c.ExitReadID AND b.BillActive=1 WHERE NOT EXISTS(
 SELECT 1 FROM @CancelBill cb WHERE cb.BillID=b.BillsID AND cb.RoleID=2))
 THROW 50001,N''توجد فاتورة مرتبطة بقراءة التبديل خارج نطاق الإلغاء.'',1;
 -- Conservative: any report detail (including draft/canceled) blocks until report policy is reviewed.
 -- Existing real payments are not canceled; refund and settlement dependencies remain pending.
 -- Reject missing meter baselines before deactivating a prepared exit read.
 IF EXISTS(SELECT 1 FROM @CancelRead c
 JOIN Housing.HousingSwapMeterRead s ON s.housingSwapMeterReadID=c.SwapReadID
 LEFT JOIN Housing.MeterRead b WITH(UPDLOCK,HOLDLOCK) ON b.meterReadID=s.baselineMeterReadID_FK
 WHERE c.ExitReadID IS NOT NULL AND
 (b.meterReadID IS NULL OR ISNULL(b.meterReadActive,0)<>1
 OR ISNULL(b.meterID_FK,-1)<>s.meterID_FK OR ISNULL(b.IdaraID_FK,-1)<>@IdaraID))
 THROW 50001,N''تغيرت القراءة المرجعية؛ لا يمكن استعادة حالة العداد بأمان.'',1;
 -- Before enabling: verify no issued deduction report, downstream settlement,
 -- refund or transfer depends on these claims/credits, and prove compatible
 -- locks with all financial and meter writers. No guess or broad reversal.
 THROW 51000,N''لم تستكمل حراسة التبعيات المالية والقراءات اللاحقة للإلغاء.'',1;
 DECLARE @Affected INT;
 SELECT @Affected=COUNT(*) FROM @CancelCredit;
 UPDATE b SET buildingPayementActive=0,disactiveReason=@Why FROM Housing.BuildingPayment b JOIN @CancelCredit c ON c.PaymentID=b.paymentID WHERE b.buildingPayementActive=1;
 IF @@ROWCOUNT<>@Affected THROW 50002,N''تعذر إلغاء سدادات الإعفاء المنشأة للتبديل.'',1;
 UPDATE d SET deductActive=0 FROM Housing.DeductList d JOIN @CancelCredit c ON c.DeductID=d.deductListID WHERE d.deductActive=1;
 IF @@ROWCOUNT<>@Affected THROW 50002,N''تعذر إلغاء مستندات الإعفاء الخاصة بالتبديل.'',1;
 UPDATE e SET paymentActive=0,canceledBy=@entryData,canceledDate=@CanceledAt,canceledReason=LEFT(@Why,500) FROM Housing.ResidentRentExemptionPayment e JOIN @CancelCredit c ON c.LinkID=e.residentRentExemptionPaymentID WHERE e.paymentActive=1;
 IF @@ROWCOUNT<>@Affected THROW 50002,N''تعذر إغلاق روابط سدادات الإعفاء.'',1;
 SELECT @Affected=COUNT(*) FROM @CancelBill WHERE RoleID=2;
 UPDATE b SET BillActive=0,CanceledBy=@entryData,CanceledDate=@CanceledAt FROM Housing.Bills b JOIN @CancelBill c ON c.BillID=b.BillsID WHERE c.RoleID=2 AND b.BillActive=1;
 IF @@ROWCOUNT<>@Affected THROW 50002,N''تعذر إلغاء المطالبات المنشأة للتبديل.'',1;
 SELECT @Affected=COUNT(*) FROM @CancelRead WHERE ExitReadID IS NOT NULL;
 UPDATE m SET meterReadActive=0,CanceledBy=@entryData FROM Housing.MeterRead m JOIN @CancelRead c ON c.ExitReadID=m.meterReadID WHERE m.meterReadActive=1 AND m.meterReadTypeID_FK=3 AND m.buildingActionID_FK IS NULL;
 IF @@ROWCOUNT<>@Affected THROW 50002,N''تعذر إلغاء قراءات الإخلاء المحضرة.'',1;
 SELECT @Affected=COUNT(*) FROM @CancelEx;
 UPDATE e SET residentRentExemptionEndDate=c.OldEnd FROM Housing.ResidentRentExemption e JOIN @CancelEx c ON c.ExemptionID=e.residentRentExemptionID;
 IF @@ROWCOUNT<>@Affected THROW 50002,N''تعذر استعادة مدة الإعفاء الأصلية.'',1;
 UPDATE e SET IsActive=0,closedAt=@CanceledAt,closedBy=@entryData,closeReason=@Why FROM Housing.HousingSwapExemptionClosure e JOIN @CancelEx c ON c.ClosureID=e.housingSwapExemptionClosureID WHERE e.IsActive=1;
 IF @@ROWCOUNT<>@Affected THROW 50002,N''تعذر إغلاق آثار الإعفاء.'',1;
 UPDATE l SET IsActive=0,closedAt=@CanceledAt,closeReason=@Why FROM Housing.HousingSwapBillLink l JOIN @CancelBill c ON c.LinkID=l.housingSwapBillLinkID WHERE l.IsActive=1;
 IF @@ROWCOUNT<>(SELECT COUNT(*) FROM @CancelBill) THROW 50002,N''تعذر إغلاق روابط الفواتير.'',1;
 UPDATE m SET IsActive=0,canceledAt=@CanceledAt,canceledBy=@entryData,cancelReason=@Why FROM Housing.HousingSwapMeterRead m JOIN @CancelRead c ON c.SwapReadID=m.housingSwapMeterReadID WHERE m.IsActive=1;
 IF @@ROWCOUNT<>(SELECT COUNT(*) FROM @CancelRead) THROW 50002,N''تعذر إغلاق قراءات التبديل.'',1;
 IF EXISTS(SELECT 1 FROM @CancelParty p WHERE NOT EXISTS(SELECT 1 FROM Housing.V_Occupant w WHERE w.ActionID=p.RootID AND w.LastActionID=p.OldID AND w.residentInfoID=p.ResidentID AND w.buildingDetailsID=p.HomeID AND w.IdaraId=@IdaraID AND w.LastActionTypeID=2 AND w.ExitDate IS NULL))
 THROW 50002,N''لم تتحقق سلامة الإشغال الأصلي.'',1;
 UPDATE f SET PreparationStatus=5,IsClosed=1,closedAt=@CanceledAt,closeReason=@Why FROM Housing.HousingSwapFinancialPreparation f JOIN @CancelParty p ON p.PrepID=f.housingSwapFinancialPreparationID WHERE f.IsClosed=0 AND f.ExitRequestActionID_FK IS NULL;
 IF @@ROWCOUNT<>@ExecCount THROW 50002,N''تعذر إغلاق التحضير.'',1;
 UPDATE Housing.HousingSwapDetails SET IsReleased=1,releasedAt=@CanceledAt WHERE housingSwapID_FK=@SwapID AND IdaraID=@IdaraID AND IsReleased=0;
 IF @@ROWCOUNT<>@ExecCount THROW 50002,N''تعذر تحرير الأطراف.'',1;
 UPDATE Housing.HousingSwapBuildingReservation SET IsReleased=1,releasedAt=@CanceledAt,releaseReason=@Why WHERE housingSwapID_FK=@SwapID AND IdaraID=@IdaraID AND IsReleased=0;
 IF @@ROWCOUNT<>2 THROW 50002,N''تعذر تحرير المنزلين.'',1;
 UPDATE Housing.HousingSwap SET housingSwapStatusID_FK=6,IsClosed=1,closedAt=@CanceledAt,closeReason=@Why WHERE housingSwapID=@SwapID AND IdaraID=@IdaraID AND rowVersion=@SwapRV AND IsClosed=0 AND housingSwapStatusID_FK IN(1,2);
 IF @@ROWCOUNT<>1 THROW 50002,N''تعذر إغلاق التبديل.'',1;
 UPDATE Housing.HousingSwapRequest SET housingSwapRequestStatusID_FK=8,IsClosed=1,closedAt=@CanceledAt,closeReason=@Why WHERE housingSwapRequestID=@ActionID AND IdaraID=@IdaraID AND rowVersion=@ReqRV AND IsClosed=0 AND housingSwapRequestStatusID_FK=5;
 IF @@ROWCOUNT<>1 THROW 50002,N''تعذر إغلاق الطلب.'',1;
 INSERT Housing.HousingSwapRequestHistory(housingSwapRequestID_FK,previousStatusID_FK,newStatusID_FK,performedByUsersID_FK,reason,relatedActionID_FK,IdaraID,entryDate,entryData,hostName)
 SELECT q.housingSwapRequestID,5,8,@ActorID,@Why,q.sourceOccupancyActionID_FK,@IdaraID,@CanceledAt,@entryData,@hostName FROM Housing.HousingSwapRequest q WHERE q.housingSwapRequestID=@ActionID;
 INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes) VALUES(N''[Housing].[HousingSwap]'',N''CANCELHOUSINGSWAP'',@SwapID,@entryData,@Why);
 SELECT 1 AS IsSuccessful,N''تم إلغاء التبديل واستعادة الحالة وتحرير الحجوزات.'' AS Message_;
END;';
 PRINT N'DEFINITION_ACCEPTED: Housing.CancelPreparedHousingSwap';
 -- 01_SQL/HousingSwapRequestDL.operational.draft.sql | blob 289e5e9a17fbfe41e671b98f4f35df4d7a245d7d
 SET @CurrentObject=N'Housing.HousingSwapRequestDL';
 EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE [Housing].[HousingSwapRequestDL]
      @pageName_ NVARCHAR(400)
    , @idaraID   INT
    , @entrydata INT
    , @hostname  NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    IF @pageName_ IS NULL OR @pageName_ <> N''HousingSwapRequest''
        THROW 50001, N''الصفحة غير صحيحة.'', 1;
        IF @idaraID IS NULL OR @idaraID <= 0 OR @entrydata IS NULL
            THROW 50001, N''بيانات المستخدم أو الإدارة غير صحيحة.'', 1;

        IF NOT EXISTS
        (
            SELECT 1 FROM dbo.Users u
            INNER JOIN dbo.UsersDetails ud ON ud.usersID_FK = u.usersID
            WHERE u.usersID = @entrydata AND u.usersActive = 1
              AND ud.userActive = 1 AND ud.IdaraID = @idaraID
        )
            THROW 50001, N''المستخدم لا يتبع للإدارة الحالية.'', 1;

        IF NOT EXISTS
        (
            SELECT 1 FROM dbo.V_GetListUserPermission v
            INNER JOIN dbo.ft_UserPagePermissions(@entrydata, N''HousingSwapRequest'') p
                ON p.permissionTypeName_E = v.permissionTypeName_E
            WHERE v.userID = @entrydata AND v.menuName_E = N''HousingSwapRequest''
              AND v.permissionTypeName_E IN (N''INSERTHOUSINGSWAPREQUEST'', N''UPDATEHOUSINGSWAPREQUEST'', N''CANCELHOUSINGSWAPREQUEST'', N''SUBMITHOUSINGSWAPREQUEST'',N''RESERVEHOUSINGSWAP'',N''PREPAREHOUSINGSWAP'',N''EXECUTEHOUSINGSWAP'',N''CANCELHOUSINGSWAP'',N''INSERTHOUSINGSWAPMETERREAD'',N''UPDATEHOUSINGSWAPMETERREAD'',N''APPROVEHOUSINGSWAPMETERREAD'')
              AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK = @idaraID)
              AND CAST(v.permissionStartDate AS DATE) <= CAST(GETDATE() AS DATE)
              AND (v.permissionEndDate IS NULL OR CAST(v.permissionEndDate AS DATE) > CAST(GETDATE() AS DATE))
        )
            THROW 50001, N''عفوا لاتملك صلاحية لهذه العملية.'', 1;

    DECLARE @SwapPermissions TABLE(ActionName NVARCHAR(200) PRIMARY KEY);
    INSERT @SwapPermissions
    SELECT DISTINCT v.permissionTypeName_E
    FROM dbo.V_GetListUserPermission v
    JOIN dbo.ft_UserPagePermissions(@entrydata,N''HousingSwapRequest'') p ON p.permissionTypeName_E=v.permissionTypeName_E
    WHERE v.userID=@entrydata AND v.menuName_E=N''HousingSwapRequest''
      AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK=@idaraID)
      AND CAST(v.permissionStartDate AS DATE)<=CAST(GETDATE() AS DATE)
      AND (v.permissionEndDate IS NULL OR CAST(v.permissionEndDate AS DATE)>CAST(GETDATE() AS DATE))
      AND v.permissionTypeName_E IN(N''RESERVEHOUSINGSWAP'',N''PREPAREHOUSINGSWAP'',N''EXECUTEHOUSINGSWAP'',N''CANCELHOUSINGSWAP'',N''INSERTHOUSINGSWAPMETERREAD'',N''UPDATEHOUSINGSWAPMETERREAD'',N''APPROVEHOUSINGSWAPMETERREAD'');

    -- Keep original result sets 1-3 and append operational data only.
    -- DataSet 1: requests (DataSet 0 is returned by Masters_DataLoad).
    SELECT r.housingSwapRequestID AS ActionID,
           r.residentInfoID_FK AS residentInfoID,
           CONCAT_WS(N'' '', rd.firstName_A, rd.secondName_A, rd.thirdName_A, rd.lastName_A) AS fullname,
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
               CONCAT_WS(N'' '', rd2.firstName_A, rd2.secondName_A, rd2.thirdName_A, rd2.lastName_A)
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
                AND EXISTS(SELECT 1 FROM @SwapPermissions WHERE ActionName=N''CANCELHOUSINGSWAP'') THEN 1 ELSE 0 END) AS CanRequestCancel,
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
      AND EXISTS(SELECT 1 FROM @SwapPermissions WHERE ActionName=N''RESERVEHOUSINGSWAP'')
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
           NULLIF(LTRIM(RTRIM(CONCAT_WS(N'' '',rd.firstName_A,rd.secondName_A,rd.thirdName_A,rd.lastName_A))),N'''') AS PartyFullName,
           ap.EligiblePeriodCount,CASE WHEN ap.EligiblePeriodCount=1 THEN ap.CandidatePeriodID END AS CandidateAssignPeriodID,
           CASE WHEN wc.waitingClassID IS NULL THEN N''فئة غير محددة''
                WHEN wc.idara_FK IS NOT NULL THEN N''قائمة جانبية''
                WHEN NOT EXISTS(SELECT 1 FROM @SwapPermissions WHERE ActionName=N''EXECUTEHOUSINGSWAP'') THEN N''غير متاح''
                WHEN ap.EligiblePeriodCount=1 THEN N''فترة تخصيص مرشحة''
                WHEN ap.EligiblePeriodCount=0 THEN N''لا توجد فترة مفتوحة''
                ELSE N''توجد عدة فترات؛ يلزم التحقق'' END AS AllocationContextStatus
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
        AND EXISTS(SELECT 1 FROM @SwapPermissions WHERE ActionName=N''EXECUTEHOUSINGSWAP'')) ap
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
    SELECT CONCAT(CONVERT(VARCHAR(20),r.housingSwapBuildingReservationID),'':'',CONVERT(VARCHAR(20),m.meterID)) AS MeterRowID,
           q.housingSwapRequestID AS ActionID,r.housingSwapBuildingReservationID,m.meterID,
           b.buildingDetailsNo,m.meterNo,mt.meterTypeName_A,mt.meterMaxRead,
           lastRead.meterReadValue AS BaselineReadValue,sr.meterReadValue,sr.dateOfRead,sr.approvedAt,
           CONVERT(VARCHAR(18),CONVERT(BINARY(8),q.rowVersion),1) AS RowVersionToken,
           CONVERT(VARCHAR(18),CONVERT(BINARY(8),s.rowVersion),1) AS SwapRowVersionToken,
           CONVERT(VARCHAR(18),CONVERT(BINARY(8),sr.rowVersion),1) AS MeterReadRowVersionToken,
           CASE WHEN sr.housingSwapMeterReadID IS NULL THEN N''بانتظار التسجيل''
                WHEN sr.approvedAt IS NULL THEN N''بانتظار الاعتماد'' ELSE N''معتمدة'' END AS ReadStatus,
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
      AND EXISTS(SELECT 1 FROM @SwapPermissions WHERE ActionName IN(N''INSERTHOUSINGSWAPMETERREAD'',N''UPDATEHOUSINGSWAPMETERREAD'',N''APPROVEHOUSINGSWAPMETERREAD''))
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

END;';
 PRINT N'DEFINITION_ACCEPTED: Housing.HousingSwapRequestDL';
 -- 03_Gateway/Masters_CRUD_ApprovalRouting.patch.sql | blob 22a406def0a3c47f87770b7ea863167f2c89db4f
 SET @CurrentObject=N'dbo.Masters_CRUD';
 EXEC sys.sp_executesql N'CREATE OR ALTER PROCEDURE [dbo].[Masters_CRUD]
      @pageName_      NVARCHAR(400)
    , @ActionType     NVARCHAR(100)
    , @idaraID        INT
    , @entrydata      INT
    , @hostName       NVARCHAR(4000) = NULL
    , @parameter_01   NVARCHAR(4000) = NULL
    , @parameter_02   NVARCHAR(4000) = NULL
    , @parameter_03   NVARCHAR(4000) = NULL
    , @parameter_04   NVARCHAR(4000) = NULL
    , @parameter_05   NVARCHAR(4000) = NULL
    , @parameter_06   NVARCHAR(4000) = NULL
    , @parameter_07   NVARCHAR(4000) = NULL
    , @parameter_08   NVARCHAR(4000) = NULL
    , @parameter_09   NVARCHAR(4000) = NULL
    , @parameter_10   NVARCHAR(4000) = NULL
    , @parameter_11   NVARCHAR(4000) = NULL
    , @parameter_12   NVARCHAR(4000) = NULL
    , @parameter_13   NVARCHAR(4000) = NULL
    , @parameter_14   NVARCHAR(4000) = NULL
    , @parameter_15   NVARCHAR(4000) = NULL
    , @parameter_16   NVARCHAR(4000) = NULL
    , @parameter_17   NVARCHAR(4000) = NULL
    , @parameter_18   NVARCHAR(4000) = NULL
    , @parameter_19   NVARCHAR(4000) = NULL
    , @parameter_20   NVARCHAR(4000) = NULL
    , @parameter_21   NVARCHAR(4000) = NULL
    , @parameter_22   NVARCHAR(4000) = NULL
    , @parameter_23   NVARCHAR(4000) = NULL
    , @parameter_24   NVARCHAR(4000) = NULL
    , @parameter_25   NVARCHAR(4000) = NULL
    , @parameter_26   NVARCHAR(4000) = NULL
    , @parameter_27   NVARCHAR(4000) = NULL
    , @parameter_28   NVARCHAR(4000) = NULL
    , @parameter_29   NVARCHAR(4000) = NULL
    , @parameter_30   NVARCHAR(4000) = NULL
    , @parameter_31   NVARCHAR(4000) = NULL
    , @parameter_32   NVARCHAR(4000) = NULL
    , @parameter_33   NVARCHAR(4000) = NULL
    , @parameter_34   NVARCHAR(4000) = NULL
    , @parameter_35   NVARCHAR(4000) = NULL
    , @parameter_36   NVARCHAR(4000) = NULL
    , @parameter_37   NVARCHAR(4000) = NULL
    , @parameter_38   NVARCHAR(4000) = NULL
    , @parameter_39   NVARCHAR(4000) = NULL
    , @parameter_40   NVARCHAR(4000) = NULL
    , @parameter_41   NVARCHAR(4000) = NULL
    , @parameter_42   NVARCHAR(4000) = NULL
    , @parameter_43   NVARCHAR(4000) = NULL
    , @parameter_44   NVARCHAR(4000) = NULL
    , @parameter_45   NVARCHAR(4000) = NULL
    , @parameter_46   NVARCHAR(4000) = NULL
    , @parameter_47   NVARCHAR(4000) = NULL
    , @parameter_48   NVARCHAR(4000) = NULL
    , @parameter_49   NVARCHAR(4000) = NULL
    , @parameter_50   NVARCHAR(4000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @tc INT = @@TRANCOUNT;

    DECLARE @Result TABLE (IsSuccessful INT, Message_ NVARCHAR(4000));
    DECLARE @ok  INT = 0;
    DECLARE @msg NVARCHAR(4000) = N'''';

    -- Notification Outbox
    DECLARE @SendNotif BIT = 0;
    DECLARE @NotifTitle NVARCHAR(200)  = NULL;
    DECLARE @NotifBody  NVARCHAR(2000) = NULL;
    DECLARE @NotifUrl   NVARCHAR(500)  = NULL;

    DECLARE @NotifUserID        BIGINT = NULL;
    DECLARE @NotifDistributorID BIGINT = NULL;
    DECLARE @NotifRoleID        BIGINT = NULL;
    DECLARE @NotifDsdID         BIGINT = NULL;
    DECLARE @NotifIdaraID       BIGINT = NULL;
    DECLARE @NotifMenuID        BIGINT = NULL;
    DECLARE @NotifPermissionTypeID BIGINT = NULL;
    DECLARE @NotifPermissionTypeIDs NVARCHAR(500) = NULL;

    DECLARE @NotifStartDate NVARCHAR(500) = NULL;
    DECLARE @NotifEndDate   NVARCHAR(500) = NULL;
    DECLARE @entrydataname   NVARCHAR(500) = NULL;
    set @entrydataname = (SELECT u.FullName FROM V_GetListUsersInDSD u WHERE U.usersID =@entrydata)


    BEGIN TRY
        IF @tc = 0
            BEGIN TRAN;

        -- reset outbox
        SET @SendNotif = 0;
        SET @NotifTitle = NULL;
        SET @NotifBody  = NULL;
        SET @NotifUrl   = NULL;
        SET @NotifUserID = NULL;
        SET @NotifDistributorID = NULL;
        SET @NotifRoleID  = NULL;
        SET @NotifDsdID = NULL;
        SET @NotifPermissionTypeID = NULL;
        SET @NotifPermissionTypeIDs = NULL;
        SET @NotifStartDate = NULL;
        SET @NotifEndDate = NULL;
        ----------------------------------------------------------------
        -- Permission
        ----------------------------------------------------------------
        IF @pageName_ = ''Permission''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;

            IF @ActionType = ''INSERTPERMISSION''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[PermissionSP]
                      @Action                         = @ActionType
                    , @DistributorPermissionTypeID_FK = @parameter_02
                    , @permissionStartDate            = @parameter_03
                    , @permissionEndDate              = @parameter_04
                    , @permissionNote                 = @parameter_05
                    , @UsersID                        = @parameter_06
                    , @RoleID                         = @parameter_07
                    , @IdaraID                        = @parameter_08
                    , @DeptID                         = @parameter_09
                    , @SectionID                      = @parameter_10
                    , @DivisonID                      = @parameter_11
                    , @distributorID                  = @parameter_12
                    , @searchID                       = @parameter_13
                    , @InIdaraID                      = @idaraID
                    , @entryData                      = @entrydata
                    , @hostName                       = @hostName;
            END
            ELSE IF @ActionType = ''INSERTFULLACCESS''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[PermissionSP]
                      @Action                              = @ActionType
                    , @distributorIDFroGiveAllPermissions   = @parameter_01
                    , @permissionStartDate                  = @parameter_02
                    , @permissionEndDate                    = @parameter_03
                    , @permissionNote                       = @parameter_04
                    , @UsersID                              = @parameter_05
                    , @RoleID                               = @parameter_06
                    , @IdaraID                              = @parameter_07
                    , @DeptID                               = @parameter_08
                    , @SectionID                            = @parameter_09
                    , @DivisonID                            = @parameter_10
                    , @distributorID                        = @parameter_11
                    , @searchID                             = @parameter_12
                    , @InIdaraID                      = @idaraID
                    , @entryData                            = @entrydata
                    , @hostName                             = @hostName;
            END
            ELSE IF @ActionType = ''UPDATEPERMISSION''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[PermissionSP]
                      @Action               = @ActionType
                    , @PermissionID         = @parameter_01
                    , @permissionStartDate  = @parameter_04
                    , @permissionEndDate    = @parameter_05
                    , @permissionNote       = @parameter_06
                    , @InIdaraID                      = @idaraID
                    , @entryData            = @entrydata
                    , @hostName             = @hostName;
            END
            ELSE IF @ActionType = ''DELETEPERMISSION''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[PermissionSP]
                      @Action                         = @ActionType
                    , @PermissionID                   = @parameter_01
                    , @DistributorPermissionTypeID_FK = @parameter_02
                    , @permissionStartDate            = @parameter_03
                    , @permissionEndDate              = @parameter_04
                    , @permissionNote                 = @parameter_05
                    , @UsersID                        = @parameter_06
                    , @RoleID                         = @parameter_07
                    , @IdaraID                        = @parameter_08
                    , @DeptID                         = @parameter_09
                    , @SectionID                      = @parameter_10
                    , @DivisonID                      = @parameter_11
                    , @distributorID                  = @parameter_12
                    , @searchID                       = @parameter_13
                    , @InIdaraID                      = @idaraID
                    , @entryData                      = @entrydata
                    , @hostName                       = @hostName;
            END
            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END


        ----------------------------------------------------------------
        -- PagesManagment
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''PagesManagment''
        BEGIN
            DECLARE @PagesManagmentRequiredAction NVARCHAR(200) =
                CASE
                    WHEN @ActionType IN (''AddProgram'') THEN ''ADDPROGRAM''
                    WHEN @ActionType IN (''EditProgram'') THEN ''EDITPROGRAM''
                    WHEN @ActionType IN (''DeleteProgram'') THEN ''DELETEPROGRAM''
                    WHEN @ActionType IN (''AddMenuList'', ''AddPage'') THEN ''ADDMENU''
                    WHEN @ActionType IN (''EditMenuList'', ''EditPage'') THEN ''EDITMENU''
                    WHEN @ActionType IN (''DeleteMenuList'', ''DeletePage'') THEN ''DELETEMENU''
                    WHEN @ActionType IN (''AddPagePermission'') THEN ''ADDPERMISSION''
                    WHEN @ActionType IN (''EditPagePermission'') THEN ''EDITPERMISSION''
                    WHEN @ActionType IN (''DeletePagePermission'') THEN ''DELETEPERMISSION''
                    ELSE @ActionType
                END;

            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND UPPER(v.permissionTypeName_E) = @PagesManagmentRequiredAction
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;

            IF @ActionType = ''AddProgram''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[PagesManagmentSP]
                    @Action                          = @ActionType
                  , @programID                       = NULL
                  , @programName_A                   = @parameter_02
                  , @programName_E                   = @parameter_03
                  , @programDescription              = @parameter_04
                  , @programActive                   = NULL
                  , @programLink                     = @parameter_06
                  , @programIcon                     = @parameter_07
                  , @programSerial                   = @parameter_08
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;

            END


            ELSE IF @ActionType = ''EditProgram''
            BEGIN
               INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[PagesManagmentSP]
                    @Action                          = @ActionType
                  , @programID                       = @parameter_01
                  , @programName_A                   = @parameter_02
                  , @programName_E                   = @parameter_03
                  , @programDescription              = @parameter_04
                  , @programActive                   = NULL
                  , @programLink                     = @parameter_06
                  , @programIcon                     = @parameter_07
                  , @programSerial                   = @parameter_08
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;
            END


             ELSE IF @ActionType = ''DeleteProgram''
            BEGIN
               INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[PagesManagmentSP]
                    @Action                          = @ActionType
                  , @programID                       = @parameter_01
                  , @programName_A                   = @parameter_02
                  , @programName_E                   = @parameter_03
                  , @programDescription              = @parameter_04
                  , @programActive                   = @parameter_09
                  , @programLink                     = @parameter_06
                  , @programIcon                     = @parameter_07
                  , @programSerial                   = @parameter_08
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;
            END


               ELSE IF @ActionType = ''AddMenuList''
            BEGIN
               INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[PagesManagmentSP]
                    @Action                          = @ActionType
                  , @programID                       = @parameter_01
                  , @programName_A                   = @parameter_02
                  , @programName_E                   = @parameter_03
                  , @programDescription              = @parameter_04
                  , @programSerial                   = @parameter_05


                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;
            END

            ELSE IF @ActionType = ''EditMenuList''
            BEGIN
               INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[PagesManagmentSP]
                    @Action                          = @ActionType
                  , @programID                       = @parameter_09
                  , @programName_A                   = @parameter_03
                  , @programName_E                   = @parameter_04
                  , @programDescription              = @parameter_07
                  , @programSerial                   = @parameter_10
                  , @menuID                          = @parameter_02
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;
            END

            ELSE IF @ActionType = ''DeleteMenuList''
            BEGIN
               INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[PagesManagmentSP]
                    @Action                          = @ActionType
                  , @programActive                   = @parameter_11
                  , @menuID                          = @parameter_02
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;
            END

            ELSE IF @ActionType = ''AddPage''
            BEGIN
               INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[PagesManagmentSP]
                    @Action                          = @ActionType
                  , @programID                       = @parameter_01
                  , @parentMenuID                    = @parameter_02
                  , @programName_A                   = @parameter_03
                  , @programName_E                   = @parameter_04
                  , @programDescription              = @parameter_05
                  , @programLink                     = @parameter_06
                  , @programSerial                   = @parameter_07
                  , @programActive                   = NULL
                  , @isDashboard                     = NULL
                  , @PageLvl                         = @parameter_10
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;
            END

            ELSE IF @ActionType = ''EditPage''
            BEGIN
               INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[PagesManagmentSP]
                    @Action                          = @ActionType
                  , @menuID                          = @parameter_02
                  , @programName_A                   = @parameter_03
                  , @programName_E                   = @parameter_04
                  , @programDescription              = @parameter_07
                  , @programLink                     = @parameter_06
                  , @parentMenuID                    = @parameter_08
                  , @programID                       = @parameter_09
                  , @programSerial                   = @parameter_10
                  , @isDashboard                     = NULL
                  , @PageLvl                         = @parameter_13
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;
            END

            ELSE IF @ActionType = ''DeletePage''
            BEGIN
               INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[PagesManagmentSP]
                    @Action                          = @ActionType
                  , @menuID                          = @parameter_02
                  , @programActive                   = @parameter_11
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;
            END

            ELSE IF @ActionType = ''AddPagePermission''
            BEGIN
               INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[PagesManagmentSP]
                    @Action                          = @ActionType
                  , @menuID                          = @parameter_02
                  , @permissionTypeName_A            = @parameter_03
                  , @permissionTypeName_E            = @parameter_04
                  , @permissionAuthLvl               = @parameter_05
                  , @programActive                   = NULL
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;
            END

            ELSE IF @ActionType = ''EditPagePermission''
            BEGIN
               INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[PagesManagmentSP]
                    @Action                          = @ActionType
                  , @distributorPermissionTypeID     = @parameter_01
                  , @permissionTypeID                = @parameter_02
                  , @permissionAuthLvl               = @parameter_07
                  , @permissionTypeName_A            = @parameter_08
                  , @permissionTypeName_E            = @parameter_09
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;
            END

            ELSE IF @ActionType = ''DeletePagePermission''
            BEGIN
               INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[PagesManagmentSP]
                    @Action                          = @ActionType
                  , @distributorPermissionTypeID     = @parameter_01
                  , @programActive                   = @parameter_06
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;
            END







            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END



        ----------------------------------------------------------------
        -- Users
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''Users''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = CASE
                      WHEN @ActionType = N''REACTIVATEUSER'' THEN N''UPDATEUSERS''
                      ELSE @ActionType
                  END
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;

            IF @ActionType = ''INSERTUSERS''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [DBO].[UsersSP]
                    @Action                          = @ActionType
                  , @usersID                         = NULL
                  , @nationalID                      = @parameter_02
                  , @GeneralNo                       = @parameter_03
                  , @firstName_A                     = @parameter_04
                  , @secondName_A                    = @parameter_05
                  , @thirdName_A                     = @parameter_06
                  , @forthName_A                     = @parameter_07
                  , @lastName_A                      = @parameter_08
                  , @firstName_E                     = @parameter_09
                  , @secondName_E                    = @parameter_10
                  , @thirdName_E                     = @parameter_11
                  , @forthName_E                     = @parameter_12
                  , @lastName_E                      = @parameter_13
                  , @UsersAuthTypeID                 = @parameter_14
                  , @userTypeID_FK                   = @parameter_16
                  , @IdaraID                         = @parameter_17
                  , @nationalIDIssueDate             = @parameter_22
                  , @dateOfBirth                     = @parameter_23
                  , @genderID_FK                     = @parameter_24
                  , @nationalityID_FK                = @parameter_25
                  , @religionID_FK                   = @parameter_26
                  , @maritalStatusID_FK              = @parameter_27
                  , @educationID_FK                  = @parameter_28
                  , @userNote                        = @parameter_20
                  , @distributorID                   = @parameter_36
                  , @TemporaryPassword               = @parameter_37
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;

            END


			ELSE IF @ActionType = N''UPDATEHOUSINGDASHBOARDSCOPE''
				BEGIN
				    INSERT INTO @Result(IsSuccessful, Message_)
				    EXEC dbo.UsersSP
				          @Action            = @ActionType
				        , @usersID           = @parameter_01
				        , @ShowFullDashboard = @parameter_38
				        , @userNote          = @parameter_35
				        , @idaraID_FK        = @idaraID
				        , @entryData         = @entrydata
				        , @hostName          = @hostName;
				END

            ELSE IF @ActionType = ''UPDATEUSERS''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [DBO].[UsersSP]
                    @Action                          = @ActionType
                  , @usersID                         = @parameter_01
                  , @nationalID                      = @parameter_02
                  , @GeneralNo                       = @parameter_03
                  , @firstName_A                     = @parameter_04
                  , @secondName_A                    = @parameter_05
                  , @thirdName_A                     = @parameter_06
                  , @forthName_A                     = @parameter_07
                  , @lastName_A                      = @parameter_08
                  , @firstName_E                     = @parameter_09
                  , @secondName_E                    = @parameter_10
                  , @thirdName_E                     = @parameter_11
                  , @forthName_E                     = @parameter_12
                  , @lastName_E                      = @parameter_13
                  , @UsersAuthTypeID                 = @parameter_14
                  , @userTypeID_FK                   = @parameter_16
                  , @IdaraID                         = @parameter_17
                  , @nationalIDIssueDate             = @parameter_22
                  , @dateOfBirth                     = @parameter_23
                  , @genderID_FK                     = @parameter_24
                  , @nationalityID_FK                = @parameter_25
                  , @religionID_FK                   = @parameter_26
                  , @maritalStatusID_FK              = @parameter_27
                  , @educationID_FK                  = @parameter_28
                  , @userNote                        = @parameter_35
                  , @distributorID                   = @parameter_36
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;

            END

             

              ELSE IF @ActionType = ''DELETEUSERS''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [DBO].[UsersSP]
                    @Action                          = @ActionType
                  , @usersID                         = @parameter_01
                  , @nationalID                      = @parameter_02
                  , @GeneralNo                       = @parameter_03
                  , @firstName_A                     = @parameter_04
                  , @secondName_A                    = @parameter_05
                  , @thirdName_A                     = @parameter_06
                  , @forthName_A                     = @parameter_07
                  , @lastName_A                      = @parameter_08
                  , @firstName_E                     = @parameter_09
                  , @secondName_E                    = @parameter_10
                  , @thirdName_E                     = @parameter_11
                  , @forthName_E                     = @parameter_12
                  , @lastName_E                      = @parameter_13
                  , @UsersAuthTypeID                 = @parameter_14
                  , @userTypeID_FK                   = @parameter_16
                  , @IdaraID                         = @parameter_17
                  , @nationalIDIssueDate             = @parameter_22
                  , @dateOfBirth                     = @parameter_23
                  , @genderID_FK                     = @parameter_24
                  , @nationalityID_FK                = @parameter_25
                  , @religionID_FK                   = @parameter_26
                  , @maritalStatusID_FK              = @parameter_27
                  , @educationID_FK                  = @parameter_28
                  , @userNote                        = @parameter_35
                  , @distributorID                   = @parameter_36
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;

            END

          
              ELSE IF @ActionType = ''RESETUSERPASSWORD''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [DBO].[ReSetUserPassword]
                    @Action                          = @ActionType
                  , @usersID                         = @parameter_01
                  , @NationalID                      = NULL
                  , @PlainPassword                   = @parameter_37
                  , @OldPassword                     = NULL
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;

            END

              ELSE IF @ActionType = ''REACTIVATEUSER''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [DBO].[UsersSP]
                    @Action                          = @ActionType
                  , @usersID                         = @parameter_01
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;

            END





            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END




         ----------------------------------------------------------------
        -- ManagerList
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''ManagerList''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;

            IF @ActionType = ''INSERTMANAGERLIST''
            BEGIN

                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[ManagerListSP]
                      @Action                   = @ActionType
                    , @ManagerListID            = NULL
                    , @ManagerListTypeID_FK     = @parameter_02
                    , @ManagerListName          = @parameter_03
                    , @ManagerListRank          = @parameter_04
                    , @ManagerListPosition      = @parameter_05
                    , @ManagerListDescription   = @parameter_08
                    , @idaraID_FK               = @idaraID
                    , @entryData                = @entrydata
                    , @hostName                 = @hostName;

               
            END
            ELSE IF @ActionType = ''UPDATEMANAGERLIST''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [dbo].[ManagerListSP]
                      @Action                   = @ActionType
                    , @ManagerListID            = @parameter_01
                    , @ManagerListTypeID_FK     = @parameter_02
                    , @ManagerListName          = @parameter_03
                    , @ManagerListRank          = @parameter_04
                    , @ManagerListPosition      = @parameter_05
                    , @ManagerListDescription   = @parameter_08
                    , @idaraID_FK               = @idaraID
                    , @entryData                = @entrydata
                    , @hostName                 = @hostName;

             
            END
           
            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END




        ----------------------------------------------------------------
        -- BuildingType
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''BuildingType''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;

            IF @ActionType = ''INSERTBUILDINGTYPE''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[BuildingTypeSP]
                      @Action                  = @ActionType
                    , @buildingTypeID          = NULL
                    , @buildingTypeCode        = @parameter_01
                    , @buildingTypeName_A      = @parameter_02
                    , @buildingTypeName_E      = @parameter_03
                    , @buildingTypeDescription = @parameter_04
                    , @idaraID_FK              = @idaraID
                    , @entryData               = @entrydata
                    , @hostName                = @hostName;

               
            END
            ELSE IF @ActionType = ''UPDATEBUILDINGTYPE''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[BuildingTypeSP]
                      @Action                  = @ActionType
                    , @buildingTypeID          = @parameter_01
                    , @buildingTypeCode        = @parameter_02
                    , @buildingTypeName_A      = @parameter_03
                    , @buildingTypeName_E      = @parameter_04
                    , @buildingTypeDescription = @parameter_10
                    , @idaraID_FK              = @idaraID
                    , @entryData               = @entrydata
                    , @hostName                = @hostName;

             
            END
            ELSE IF @ActionType = ''DELETEBUILDINGTYPE''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[BuildingTypeSP]
                      @Action         = @ActionType
                    , @buildingTypeID = @parameter_01
                    , @entryData      = @entrydata
                    , @hostName       = @hostName;

                -- (اختياري) إشعار حذف
            END
            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END

        ----------------------------------------------------------------
        -- BuildingClass
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''BuildingClass''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;

            IF @ActionType = ''INSERTBUILDINGCLASS''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[BuildingClassSP]
                      @Action                   = @ActionType
                    , @BuildingClassName_A      = @parameter_01
                    , @BuildingClassName_E      = @parameter_02
                    , @BuildingClassDescription = @parameter_03
                    , @idaraID_FK               = @idaraID
                    , @entryData                = @entrydata
                    , @hostName                 = @hostName;

               
            END
            ELSE IF @ActionType = ''UPDATEBUILDINGCLASS''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[BuildingClassSP]
                      @Action                   = @ActionType
                    , @BuildingClassID          = @parameter_01
                    , @BuildingClassName_A      = @parameter_02
                    , @BuildingClassName_E      = @parameter_03
                    , @BuildingClassDescription = @parameter_10
                    , @idaraID_FK               = @idaraID
                    , @entryData                = @entrydata
                    , @hostName                 = @hostName;
            END
            ELSE IF @ActionType = ''DELETEBUILDINGCLASS''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[BuildingClassSP]
                      @Action          = @ActionType
                    , @BuildingClassID = @parameter_01
                    , @entryData       = @entrydata
                    , @hostName        = @hostName;
            END
            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END

        ----------------------------------------------------------------
        -- BuildingSpaces
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''BuildingSpaces''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;

            IF @ActionType = ''INSERTBUILDINGSPACES''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[BuildingSpacesSP]
                      @Action                 = @ActionType
                    , @BuildingDetailsID_FK   = @parameter_01
                    , @BuildingSpaceTypeID_FK = @parameter_02
                    , @BuildingSpaceName      = @parameter_03
                    , @BuildingSpaceLength    = @parameter_04
                    , @BuildingSpaceWidth     = @parameter_05
                    , @BuildingSpaceArea      = @parameter_06
                    , @BuildingSpaceStartDate = @parameter_07
                    , @BuildingSpaceEndDate   = @parameter_08
                    , @BuildingSpaceRemark    = @parameter_09
                    , @idaraID_FK             = @idaraID
                    , @entryData              = @entrydata
                    , @hostName               = @hostName;
            END
            ELSE IF @ActionType = ''UPDATEBUILDINGSPACES''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[BuildingSpacesSP]
                      @Action                 = @ActionType
                    , @BuildingSpaceID        = @parameter_01
                    , @BuildingSpaceName      = @parameter_02
                    , @BuildingSpaceLength    = @parameter_03
                    , @BuildingSpaceWidth     = @parameter_04
                    , @BuildingSpaceArea      = @parameter_05
                    , @BuildingSpaceStartDate = @parameter_06
                    , @BuildingSpaceEndDate   = @parameter_07
                    , @BuildingSpaceRemark    = @parameter_08
                    , @idaraID_FK             = @idaraID
                    , @entryData              = @entrydata
                    , @hostName               = @hostName;
            END
            ELSE IF @ActionType = ''DELETEBUILDINGSPACES''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[BuildingSpacesSP]
                      @Action          = @ActionType
                    , @BuildingSpaceID = @parameter_01
                    , @idaraID_FK      = @idaraID
                    , @entryData       = @entrydata
                    , @hostName        = @hostName;
            END
            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END

        ----------------------------------------------------------------
        -- BuildingUtilityType
        ----------------------------------------------------------------
      
        ELSE IF @pageName_ = ''BuildingUtilityType''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;

            IF @ActionType = ''INSERTBUILDINGUTILITYTYPE''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[BuildingUtilityTypeSP]
                      @Action                         = @ActionType
                    , @buildingUtilityTypeName_A      = @parameter_01
                    , @buildingUtilityTypeName_E      = @parameter_02
                    , @buildingUtilityTypeDescription = @parameter_03
                    , @buildingUtilityTypeStartDate   = @parameter_04
                    , @buildingUtilityTypeEndDate     = @parameter_05
                    , @buildingUtilityIsRent          = @parameter_06
                    , @idaraID_FK                     = @idaraID
                    , @entryData                      = @entrydata
                    , @hostName                       = @hostName;

                
            END
            ELSE IF @ActionType = ''UPDATEBUILDINGUTILITYTYPE''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[BuildingUtilityTypeSP]
                      @Action                         = @ActionType
                    , @buildingUtilityTypeID          = @parameter_01
                    , @buildingUtilityTypeName_A      = @parameter_02
                    , @buildingUtilityTypeName_E      = @parameter_03
                    , @buildingUtilityTypeDescription = @parameter_10
                    , @buildingUtilityTypeStartDate   = @parameter_06
                    , @buildingUtilityTypeEndDate     = @parameter_07
                    , @buildingUtilityIsRent          = @parameter_08
                    , @idaraID_FK                     = @idaraID
                    , @entryData                      = @entrydata
                    , @hostName                       = @hostName;
            END
            ELSE IF @ActionType = ''DELETEBUILDINGUTILITYTYPE''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[BuildingUtilityTypeSP]
                      @Action                = @ActionType
                    , @buildingUtilityTypeID = @parameter_01
                    , @entryData             = @entrydata
                    , @hostName              = @hostName;
            END
            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END

        ----------------------------------------------------------------
        -- MilitaryLocation
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''MilitaryLocation''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;

            IF @ActionType = ''INSERTMILITARYLOCATION''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[MilitaryLocationSP]
                    @Action                          = @ActionType
                  , @militaryLocationID              = NULL
                  , @militaryLocationCode            = @parameter_01
                  , @militaryAreaCityID_FK           = @parameter_02
                  , @militaryLocationName_A          = @parameter_04
                  , @militaryLocationName_E          = @parameter_05
                  , @militaryLocationCoordinates     = @parameter_06
                  , @militaryLocationDescription     = @parameter_07
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;

               
            END
            ELSE IF @ActionType = ''UPDATEMILITARYLOCATION''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[MilitaryLocationSP]
                    @Action                          = @ActionType
                  , @militaryLocationID              = @parameter_01
                  , @militaryLocationCode            = @parameter_02
                  , @militaryAreaCityID_FK           = @parameter_03
                  , @militaryLocationName_A          = @parameter_05
                  , @militaryLocationName_E          = @parameter_06
                  , @militaryLocationCoordinates     = @parameter_07
                  , @militaryLocationDescription     = @parameter_08
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;
            END
            ELSE IF @ActionType = ''DELETEMILITARYLOCATION''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[MilitaryLocationSP]
                    @Action                          = @ActionType
                  , @militaryLocationID              = @parameter_01
                  , @militaryLocationCode            = @parameter_02
                  , @militaryAreaCityID_FK           = @parameter_03
                  , @militaryLocationName_A          = @parameter_04
                  , @militaryLocationName_E          = @parameter_05
                  , @militaryLocationCoordinates     = @parameter_06
                  , @militaryLocationDescription     = @parameter_07
                  , @militaryLocationActive          = @parameter_08
                  , @idaraID_FK                      = @idaraID
                  , @entryData                       = @entrydata
                  , @hostName                        = @hostName;
            END
            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END


         ----------------------------------------------------------------
        -- BuildingDetails
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''BuildingDetails''
        BEGIN
          
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;

            IF @ActionType = ''INSERTBUILDINGDETAILS''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[BuildingDetailsSP]
                    @Action                         = @ActionType
                  , @buildingDetailsNo              = @parameter_02
                  , @buildingDetailsRooms           = @parameter_03
                  , @buildingLevelsCount            = @parameter_04
                  , @buildingDetailsArea            = @parameter_05
                  , @buildingDetailsCoordinates     = @parameter_06
                  , @buildingTypeID_FK              = @parameter_16
                  , @buildingClassID_FK             = @parameter_07
                  , @militaryLocationID_FK          = @parameter_08
                  , @buildingUtilityTypeID_FK       = @parameter_15
                  , @buildingDetailsTel_1           = @parameter_09
                  , @buildingDetailsTel_2           = @parameter_10
                  , @buildingDetailsRemark          = @parameter_14
                  , @buildingDetailsStartDate       = @parameter_13
                  , @buildingDetailsEndDate         = @parameter_18
                  , @buildingRentTypeID_FK          = @parameter_11
                  , @buildingRentAmount             = @parameter_12
                  , @ElectrictyService              = @parameter_19
                  , @WaterService                   = @parameter_20      
                  , @GasService                     = @parameter_21        
                  , @idaraID_FK                     = @idaraID
                  , @entryData                      = @entrydata
                  , @hostName                       = @hostName;
                           
               
            END

              ELSE IF @ActionType = ''UPDATEBUILDINGDETAILS''
            BEGIN
                 INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[BuildingDetailsSP]
                    @Action                         = @ActionType
                  , @buildingDetailsID              = @parameter_01
                  , @buildingDetailsNo              = @parameter_02
                  , @buildingDetailsRooms           = @parameter_03
                  , @buildingLevelsCount            = @parameter_04
                  , @buildingDetailsArea            = @parameter_05
                  , @buildingDetailsCoordinates     = @parameter_06
                  , @buildingTypeID_FK              = @parameter_07
                  , @buildingUtilityTypeID_FK       = @parameter_08
                  , @militaryLocationID_FK          = @parameter_09
                  , @buildingClassID_FK             = @parameter_10
                  , @buildingDetailsTel_1           = @parameter_11
                  , @buildingDetailsTel_2           = @parameter_12
                  , @buildingDetailsRemark          = @parameter_16
                  , @buildingDetailsStartDate       = @parameter_15
                  , @buildingDetailsEndDate         = @parameter_18
                  , @buildingRentTypeID_FK          = @parameter_13
                  , @buildingRentAmount             = @parameter_14
                  , @ElectrictyService              = @parameter_19
                  , @WaterService                   = @parameter_20      
                  , @GasService                     = @parameter_21  
                  , @idaraID_FK                     = @idaraID
                  , @entryData                      = @entrydata
                  , @hostName                       = @hostName;

            END

             ELSE IF @ActionType = ''DELETEBUILDINGDETAILS''
            BEGIN
                 INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[BuildingDetailsSP]
                    @Action                         = @ActionType
                  , @buildingDetailsID              = @parameter_01
                  , @buildingDetailsNo              = @parameter_02
                  , @buildingDetailsRooms           = @parameter_03
                  , @buildingLevelsCount            = @parameter_04
                  , @buildingDetailsArea            = @parameter_05
                  , @buildingDetailsCoordinates     = @parameter_06
                  , @buildingTypeID_FK              = @parameter_07
                  --, @buildingUtilityTypeID_FK       = @parameter_08
                  , @militaryLocationID_FK          = @parameter_09
                  , @buildingClassID_FK             = @parameter_10
                  , @buildingDetailsTel_1           = @parameter_11
                  , @buildingDetailsTel_2           = @parameter_12
                  , @buildingDetailsRemark          = @parameter_16
                  , @buildingDetailsStartDate       = @parameter_15
                  , @buildingDetailsActive          = @parameter_16
                  , @buildingRentTypeID_FK          = @parameter_13
                  , @buildingRentAmount             = @parameter_14
                  , @ElectrictyService              = @parameter_19
                  , @WaterService                   = @parameter_20      
                  , @GasService                     = @parameter_21  
                  , @idaraID_FK                     = @idaraID
                  , @entryData                      = @entrydata
                  , @hostName                       = @hostName;

            END

            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END



        ----------------------------------------------------------------
        -- BuildingDetails
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''Residents''
        BEGIN
          
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;

            IF @ActionType = ''INSERTRESIDENTS''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[ResidentsSP]
                    @Action               = @ActionType
                  , @NationalID           = @parameter_01
                  , @generalNo            = @parameter_02
                  , @firstName_A          = @parameter_03
                  , @secondName_A         = @parameter_04
                  , @thirdName_A          = @parameter_05
                  , @lastName_A           = @parameter_06
                  , @firstName_E          = @parameter_07
                  , @secondName_E         = @parameter_08
                  , @thirdName_E          = @parameter_09
                  , @lastName_E           = @parameter_10
                  , @rankID_FK            = @parameter_11
                  , @militaryUnitID_FK    = @parameter_12
                  , @martialStatusID_FK   = @parameter_13
                  , @nationalityID_FK     = @parameter_14
                  , @dependinceCounter    = @parameter_15
                  , @genderID_FK          = @parameter_16
                  , @birthDate            = @parameter_17
                  , @Mobile               = @parameter_18
                  , @notes                = @parameter_19
                  , @idaraID_FK           = @idaraID
                  , @entryData            = @entrydata
                  , @hostName             = @hostName;
                           
               
            END

              ELSE IF @ActionType = ''UPDATERESIDENTS''
            BEGIN
                 INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[ResidentsSP]
                    @Action               = @ActionType
                  , @residentInfoID       = @parameter_01
                  , @NationalID           = @parameter_02
                  , @generalNo            = @parameter_03
                  , @firstName_A          = @parameter_04
                  , @secondName_A         = @parameter_05
                  , @thirdName_A          = @parameter_06
                  , @lastName_A           = @parameter_07
                  , @firstName_E          = @parameter_08
                  , @secondName_E         = @parameter_09
                  , @thirdName_E          = @parameter_10
                  , @lastName_E           = @parameter_11
                  , @rankID_FK            = @parameter_14
                  , @militaryUnitID_FK    = @parameter_16
                  , @martialStatusID_FK   = @parameter_18
                  , @nationalityID_FK     = @parameter_21
                  , @dependinceCounter    = @parameter_20
                  , @genderID_FK          = @parameter_23
                  , @birthDate            = @parameter_25
                  , @Mobile               = @parameter_26
                  , @notes                = @parameter_27
                  , @idaraID_FK           = @idaraID
                  , @entryData            = @entrydata
                  , @hostName             = @hostName;

            END

             ELSE IF @ActionType = ''DELETERESIDENTS''
            BEGIN
                 INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[ResidentsSP]
                    @Action               = @ActionType
                  , @residentInfoID       = @parameter_01
                  , @idaraID_FK           = @idaraID
                  , @entryData            = @entrydata
                  , @hostName             = @hostName;

            END

            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END




       ----------------------------------------------------------------
        -- WaitingListByResident
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''WaitingListByResident''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            

            DELETE FROM @Result;

              IF @ActionType = ''INSERTWAITINGLIST''
            BEGIN

           

             IF (
               select count(*) from Housing.V_MoveWaitingList f
               where f.residentInfoID  = @parameter_01 and f.LastActionID is null
            ) > 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا يوجد طلب نقل للمستفيد تحت الاجراء لايمكن عمل اي اجراء الى حين الانتهاء منه'';
                GOTO Finish;
            END

                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[WaitingListByResidentSP]
                    @Action                       = @ActionType
                  , @ActionID                     = NULL
                  , @residentInfoID_FK            = @parameter_01
                  , @NationalID                   = @parameter_02
                  , @GeneralNo                    = @parameter_03
                  , @buildingActionDecisionNo     = @parameter_04
                  , @buildingActionDecisionDate   = @parameter_05
                  , @WaitingClassID               = @parameter_06
                  , @WaitingOrderTypeID           = @parameter_07
                  , @Notes                        = @parameter_08
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;
                           
               
            END

              ELSE IF @ActionType = ''UPDATEWAITINGLIST''
            BEGIN

          

             IF (
               select count(*) from Housing.V_MoveWaitingList f
               where f.residentInfoID  = @parameter_01 and f.LastActionID is null
            ) > 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا يوجد طلب نقل للمستفيد تحت الاجراء لايمكن عمل اي اجراء الى حين الانتهاء منه'';
                GOTO Finish;
            END

                  INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[WaitingListByResidentSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID_FK            = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @buildingActionDecisionNo     = @parameter_05
                  , @buildingActionDecisionDate   = @parameter_06
                  , @WaitingClassID               = @parameter_07
                  , @WaitingOrderTypeID           = @parameter_08
                  , @Notes                        = @parameter_09
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

            END

             ELSE IF @ActionType = ''DELETEWAITINGLIST''
            BEGIN

           

             IF (
               select count(*) from Housing.V_MoveWaitingList f
               where f.residentInfoID  = @parameter_01 and f.LastActionID is null
            ) > 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا يوجد طلب نقل للمستفيد تحت الاجراء لايمكن عمل اي اجراء الى حين الانتهاء منه'';
                GOTO Finish;
            END

                 INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[WaitingListByResidentSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID_FK            = @parameter_20
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

            END



              ELSE IF @ActionType = ''INSERTOCCUBENTLETTER''
            BEGIN


             IF (
               select count(*) from Housing.V_MoveWaitingList f
               where f.residentInfoID  = @parameter_01 and f.LastActionID is null
            ) > 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا يوجد طلب نقل للمستفيد تحت الاجراء لايمكن عمل اي اجراء الى حين الانتهاء منه'';
                GOTO Finish;
            END

                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[WaitingListByResidentSP]
                    @Action                       = @ActionType
                  , @ActionID                     = NULL
                  , @residentInfoID_FK            = @parameter_01
                  , @NationalID                   = @parameter_02
                  , @GeneralNo                    = @parameter_03
                  , @buildingActionDecisionNo     = @parameter_04
                  , @buildingActionDecisionDate   = @parameter_05
                  , @WaitingClassID               = @parameter_06
                  , @WaitingOrderTypeID           = @parameter_07
                  , @Notes                        = @parameter_08
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;
                           
               
            END

             ELSE IF @ActionType = ''UPDATEOCCUBENTLETTER''
            BEGIN

          

             IF (
               select count(*) from Housing.V_MoveWaitingList f
               where f.residentInfoID  = @parameter_01 and f.LastActionID is null
            ) > 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا يوجد طلب نقل للمستفيد تحت الاجراء لايمكن عمل اي اجراء الى حين الانتهاء منه'';
                GOTO Finish;
            END

                  INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[WaitingListByResidentSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID_FK            = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @buildingActionDecisionNo     = @parameter_05
                  , @buildingActionDecisionDate   = @parameter_06
                  , @WaitingClassID               = @parameter_07
                  , @WaitingOrderTypeID           = @parameter_08
                  , @Notes                        = @parameter_09
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

            END


             ELSE IF @ActionType = ''DELETEOCCUBENTLETTER''
            BEGIN



             IF (
               select count(*) from Housing.V_MoveWaitingList f
               where f.residentInfoID  = @parameter_01 and f.LastActionID is null
            ) > 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا يوجد طلب نقل للمستفيد تحت الاجراء لايمكن عمل اي اجراء الى حين الانتهاء منه'';
                GOTO Finish;
            END

                 INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[WaitingListByResidentSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID_FK            = @parameter_20
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

            END

             ELSE IF @ActionType = ''MOVEWAITINGLIST''
            BEGIN


             IF (
               select count(*) from Housing.V_MoveWaitingList f
               where f.residentInfoID  = @parameter_01 and f.LastActionID is null
            ) > 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا يوجد طلب نقل للمستفيد تحت الاجراء لايمكن عمل اي اجراء الى حين الانتهاء منه'';
                GOTO Finish;
            END

                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[WaitingListByResidentSP]
                    @Action                       = @ActionType
                  --, @ActionID                     = @parameter_01
                  , @residentInfoID_FK            = @parameter_01
                  , @NationalID                   = @parameter_02
                  , @GeneralNo                    = @parameter_03
                  , @buildingActionDecisionNo     = @parameter_30
                  , @buildingActionDecisionDate   = @parameter_31
                  --, @WaitingClassID               = @parameter_07
                  --, @WaitingOrderTypeID           = @parameter_08
                  , @Notes                        = @parameter_13
                  , @NewIdaraForMoveWaitingList   = @parameter_12
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;


                   -- إشعار (من الماستر فقط)
                    SET @SendNotif  = 1;
                    SET @NotifTitle = N''طلب نقل سجلات انتظار جديد وارد للادارة 📩'';
                    SET @NotifBody  = N''يوجد نقل سجلات انتظار جديد وارد للادارة اضغط هنا للاطلاع عليه'';
                    SET @NotifUrl   = N''/Housing/WaitingListMoveList'';

                    SET @NotifUserID                 = NULL;
                    SET @NotifDistributorID          = NULL;
                    SET @NotifRoleID                 = NULL;
                    SET @NotifDsdID                  = NULL;
                    SET @NotifPermissionTypeID       = NULL;
                    SET @NotifPermissionTypeIDs      = NULL;
                    SET @NotifIdaraID                = @parameter_12;
                    SET @NotifMenuID                 = 275;
                    SET @NotifStartDate              = NULL;
                    SET @NotifEndDate                = NULL;
                           
            END 


             ELSE IF @ActionType = ''DELETEMOVEWAITINGLIST''
            BEGIN


                 INSERT INTO @Result(IsSuccessful, Message_)
                 EXEC [Housing].[WaitingListByResidentSP]
                      @Action                       = @ActionType
                  , @ActionID                     = @parameter_25
                  , @residentInfoID_FK            = @parameter_01
                  , @NationalID                   = @parameter_02
                  , @GeneralNo                    = @parameter_03
                  , @buildingActionDecisionNo     = @parameter_05
                  , @buildingActionDecisionDate   = @parameter_06
                  , @Notes                        = @parameter_26
                  , @NewIdaraForMoveWaitingList   = @parameter_10
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

                    SET @SendNotif  = 1;
                    SET @NotifTitle = N''الغاء نقل سجلات انتظار وارد اليكم  ⚠️'';
                    SET @NotifBody  = N''تم الغاء نقل سجلات الانتظارالوارد لديكم من قبل الادارة المرسلة اضغط هنا للاطلاع عليه'';
                    SET @NotifUrl   = N''/Housing/WaitingListMoveList'';


                    SET @NotifUserID                 = NULL;
                    SET @NotifDistributorID          = NULL;
                    SET @NotifRoleID                 = NULL;
                    SET @NotifDsdID                  = NULL;
                    SET @NotifPermissionTypeID       = NULL;
                    SET @NotifPermissionTypeIDs      = NULL;
                    SET @NotifIdaraID                = @parameter_10;
                    SET @NotifMenuID                 = 275;
                    SET @NotifStartDate              = NULL;
                    SET @NotifEndDate                = NULL;

                           

            END





              ELSE IF @ActionType = ''DELETERESIDENTALLWAITINGLIST''
            BEGIN


            

             IF (
               select count(*) from Housing.V_MoveWaitingList f
               where f.residentInfoID  = @parameter_01 and f.LastActionID is null
            ) > 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا يوجد طلب نقل للمستفيد تحت الاجراء لايمكن عمل اي اجراء الى حين الانتهاء منه'';
                GOTO Finish;
            END

                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[WaitingListByResidentSP]
                    @Action                       = @ActionType
                  --, @ActionID                     = @parameter_01
                  , @residentInfoID_FK            = @parameter_01
                  , @NationalID                   = @parameter_02
                  , @GeneralNo                    = @parameter_03
                  , @buildingActionDecisionNo     = @parameter_30
                  , @buildingActionDecisionDate   = @parameter_31
                  , @ActionTypeID                 = @parameter_15
                  --, @WaitingClassID               = @parameter_07
                  --, @WaitingOrderTypeID           = @parameter_08
                  , @Notes                        = @parameter_13
                  --, @NewIdaraForMoveWaitingList   = @parameter_12
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;
                           
            END 




            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        end

		        ----------------------------------------------------------------
        -- HousingSwapRequest
        ----------------------------------------------------------------
-- Candidate meter actions; use existing /crud/update and secure session parameters.
-- p01 request, p24 request RV, p31 swap RV, p35 reservation, p36 meter,
-- p37 new read, p38 read RV, p23 reason. No new transport or controller endpoint.
-- Keep this branch ahead of the original HousingSwapRequest branch.
ELSE IF @pageName_ = ''HousingSwapRequest'' AND @ActionType IN
    (N''INSERTHOUSINGSWAPMETERREAD'',N''UPDATEHOUSINGSWAPMETERREAD'',N''APPROVEHOUSINGSWAPMETERREAD'')
BEGIN
    IF NOT EXISTS(SELECT 1 FROM dbo.V_GetListUserPermission v
        WHERE v.userID=@entrydata AND v.menuName_E=@pageName_ AND v.permissionTypeName_E=@ActionType)
    BEGIN
        SET @ok=0; SET @msg=N''عفوا لاتملك صلاحية لهذه العملية''; GOTO Finish;
    END;
    DECLARE @HSMRequest BIGINT=TRY_CONVERT(BIGINT,@parameter_01),
            @HSMReservation BIGINT=TRY_CONVERT(BIGINT,@parameter_35),
            @HSMMeter BIGINT=TRY_CONVERT(BIGINT,@parameter_36);
    IF @HSMRequest IS NULL OR @HSMRequest<=0
       OR @HSMReservation IS NULL OR @HSMReservation<=0
       OR @HSMMeter IS NULL OR @HSMMeter<=0
       OR ISNULL(DATALENGTH(@parameter_24),0)<>36 OR TRY_CONVERT(BINARY(8),@parameter_24,1) IS NULL
       OR ISNULL(DATALENGTH(@parameter_31),0)<>36 OR TRY_CONVERT(BINARY(8),@parameter_31,1) IS NULL
       OR (@ActionType<>N''INSERTHOUSINGSWAPMETERREAD'' AND
           (ISNULL(DATALENGTH(@parameter_38),0)<>36 OR TRY_CONVERT(BINARY(8),@parameter_38,1) IS NULL))
       OR (@ActionType=N''INSERTHOUSINGSWAPMETERREAD'' AND NULLIF(@parameter_38,N'''') IS NOT NULL)
       OR (@ActionType=N''APPROVEHOUSINGSWAPMETERREAD'' AND NULLIF(@parameter_37,N'''') IS NOT NULL)
       OR DATALENGTH(@parameter_37)>2000 OR DATALENGTH(@parameter_23)>2000
       THROW 50001,N''بيانات قراءة عداد التبديل غير صحيحة.'',1;
    DELETE FROM @Result;
    INSERT INTO @Result(IsSuccessful,Message_)
    EXEC Housing.HousingSwapMeterReadSP @Action=@ActionType,@ActionID=@HSMRequest,
        @ReservationID=@HSMReservation,@meterID=@HSMMeter,
        @NewMeterReadValue=@parameter_37,@RowVersionToken=@parameter_24,
        @SwapRowVersionToken=@parameter_31,@MeterReadRowVersionToken=@parameter_38,
        @Notes=@parameter_23,@idaraID_FK=@idaraID,@entryData=@entrydata,@hostName=@hostName;
    IF (SELECT COUNT(*) FROM @Result)<>1
        THROW 50002,N''نتيجة إجراء قراءة التبديل غير متسقة.'',1;
    SELECT @ok=IsSuccessful,@msg=Message_ FROM @Result;
    GOTO Finish;
END

-- Insert immediately before the existing HousingSwapRequest branch.
-- Existing request creation/edit/cancellation actions remain unchanged.
ELSE IF @pageName_ = ''HousingSwapRequest'' AND @ActionType IN(N''RESERVEHOUSINGSWAP'',N''CANCELHOUSINGSWAP'',N''PREPAREHOUSINGSWAP'',N''EXECUTEHOUSINGSWAP'')
BEGIN
    IF NOT EXISTS(SELECT 1 FROM dbo.V_GetListUserPermission v
        WHERE v.userID=@entrydata AND v.menuName_E=@pageName_ AND v.permissionTypeName_E=@ActionType)
    BEGIN
        SET @ok=0; SET @msg=N''عفوا لاتملك صلاحية لهذه العملية''; GOTO Finish;
    END;
    DELETE FROM @Result;
    IF @ActionType IN(N''RESERVEHOUSINGSWAP'',N''CANCELHOUSINGSWAP'',N''PREPAREHOUSINGSWAP'',N''EXECUTEHOUSINGSWAP'')
    BEGIN
        DECLARE @HSRouteRequest BIGINT=TRY_CONVERT(BIGINT,@parameter_01),
                @HSRouteTarget BIGINT=TRY_CONVERT(BIGINT,NULLIF(@parameter_30,N'''')),
                @HSRouteCutoff DATE=TRY_CONVERT(DATE,@parameter_32,23);
        IF @HSRouteRequest IS NULL OR @HSRouteRequest<=0
          OR ISNULL(DATALENGTH(@parameter_24),0)<>36
          OR TRY_CONVERT(BINARY(8),@parameter_24,1) IS NULL
          OR (@ActionType<>N''RESERVEHOUSINGSWAP'' AND
              (ISNULL(DATALENGTH(@parameter_31),0)<>36 OR TRY_CONVERT(BINARY(8),@parameter_31,1) IS NULL))
          OR DATALENGTH(@parameter_23)>2000
          OR (NULLIF(@parameter_30,N'''') IS NOT NULL AND
              (@ActionType<>N''RESERVEHOUSINGSWAP'' OR @HSRouteTarget IS NULL OR @HSRouteTarget<=0))
            THROW 50001,N''بيانات طلب التبديل أو نسخة السجل غير صحيحة.'',1;
        IF @ActionType=N''RESERVEHOUSINGSWAP''
        BEGIN
            INSERT INTO @Result(IsSuccessful,Message_)
            EXEC Housing.HousingSwapPreparationSP @Action=@ActionType,@ActionID=@HSRouteRequest,
                @VacantTargetBuildingID=@HSRouteTarget,@RowVersionToken=@parameter_24,
                @SwapRowVersionToken=@parameter_31,@Notes=@parameter_23,
                @idaraID_FK=@idaraID,@entryData=@entrydata,@hostName=@hostName;
        END
        ELSE IF @ActionType=N''CANCELHOUSINGSWAP''
        BEGIN
            -- Candidate unified compensation handles both initial and prepared stages.
            -- Until tested, preserve original initial cancellation; do not switch production.
            INSERT INTO @Result(IsSuccessful,Message_)
            EXEC Housing.CancelPreparedHousingSwap @ActionID=@HSRouteRequest,
                @RowVersionToken=@parameter_24,@SwapRowVersionToken=@parameter_31,
                @Notes=@parameter_23,@idaraID_FK=@idaraID,@entryData=@entrydata,@hostName=@hostName;
        END
        ELSE IF @ActionType=N''PREPAREHOUSINGSWAP''
        BEGIN
            IF @HSRouteCutoff IS NULL OR CONVERT(NVARCHAR(10),@HSRouteCutoff,23)<>@parameter_32
                THROW 50001,N''تاريخ القطع غير صحيح.'',1;
            -- Cutoff still requires server-side business validation in the worker.
            INSERT INTO @Result(IsSuccessful,Message_)
            EXEC Housing.PrepareHousingSwapFinancial @ActionID=@HSRouteRequest,
                @RowVersionToken=@parameter_24,@SwapRowVersionToken=@parameter_31,@Cutoff=@HSRouteCutoff,
                @idaraID_FK=@idaraID,@entryData=@entrydata,@hostName=@hostName;
        END
        ELSE IF @ActionType=N''EXECUTEHOUSINGSWAP''
        BEGIN
            -- Action-specific scalar fields; never accept browser-authored JSON.
            -- p33/p34/p43/p44/p45: party 1 detail, period, letter no, letter date, custody.
            -- p46/p47/p48/p49/p50: party 2 equivalents.
            -- Server supplies execution-day dates; delayed handover policy remains blocked.
            DECLARE @HSRoutePartyJson NVARCHAR(MAX), @HSExecutionDay DATE=CONVERT(DATE,GETDATE());
            DECLARE @HSRouteParty TABLE(DetailID BIGINT NULL,AssignPeriodID BIGINT NULL,
                LetterNo NVARCHAR(4000),LetterDateText NVARCHAR(4000),Custody NVARCHAR(4000),
                DetailText NVARCHAR(4000),PeriodText NVARCHAR(4000));
            INSERT @HSRouteParty VALUES
              (TRY_CONVERT(BIGINT,NULLIF(@parameter_33,N'''')),TRY_CONVERT(BIGINT,NULLIF(@parameter_34,N'''')),
               @parameter_43,@parameter_44,@parameter_45,@parameter_33,@parameter_34);
            IF NULLIF(@parameter_46,N'''') IS NOT NULL OR NULLIF(@parameter_47,N'''') IS NOT NULL
               OR NULLIF(@parameter_48,N'''') IS NOT NULL OR NULLIF(@parameter_49,N'''') IS NOT NULL OR NULLIF(@parameter_50,N'''') IS NOT NULL
                INSERT @HSRouteParty VALUES
                (TRY_CONVERT(BIGINT,NULLIF(@parameter_46,N'''')),TRY_CONVERT(BIGINT,NULLIF(@parameter_47,N'''')),
                 @parameter_48,@parameter_49,@parameter_50,@parameter_46,@parameter_47);
            IF EXISTS(SELECT 1 FROM @HSRouteParty WHERE DetailID IS NULL OR DetailID<=0
                OR (NULLIF(PeriodText,N'''') IS NOT NULL AND (AssignPeriodID IS NULL OR AssignPeriodID<=0))
                OR NULLIF(LTRIM(RTRIM(LetterNo)),N'''') IS NULL OR DATALENGTH(LetterNo)>400
                OR TRY_CONVERT(DATE,LetterDateText,23) IS NULL OR DATALENGTH(LetterDateText)<>20
                OR CONVERT(NVARCHAR(10),TRY_CONVERT(DATE,LetterDateText,23),23)<>LetterDateText
                OR TRY_CONVERT(DATE,LetterDateText,23)>@HSExecutionDay)
                OR EXISTS(SELECT DetailID FROM @HSRouteParty GROUP BY DetailID HAVING COUNT(*)>1)
                THROW 50001,N''بيانات أطراف التنفيذ أو الخطابات غير صحيحة.'',1;
            SELECT @HSRoutePartyJson=(SELECT DetailID,AssignPeriodID,LetterNo,
                TRY_CONVERT(DATE,LetterDateText,23) AS LetterDate,Custody,
                @HSExecutionDay AS PhysicalExitDate,@HSExecutionDay AS OccupancyDate
                FROM @HSRouteParty ORDER BY DetailID FOR JSON PATH,INCLUDE_NULL_VALUES);
            -- Preserve deployment blocker until physical handover and document authority are validated.
            THROW 51000,N''لم يعتمد بعد عقد التنفيذ ومحاضر العهدة.'',1;
            INSERT INTO @Result(IsSuccessful,Message_)
            EXEC Housing.ExecuteHousingSwap @ActionID=@HSRouteRequest,
                @RowVersionToken=@parameter_24,@SwapRowVersionToken=@parameter_31,@PartyInputJson=@HSRoutePartyJson,
                @idaraID_FK=@idaraID,@entryData=@entrydata,@hostName=@hostName;
        END;
    END

    IF (SELECT COUNT(*) FROM @Result)<>1
        THROW 50002,N''نتيجة عملية التبديل غير متسقة.'',1;
    SELECT @ok=IsSuccessful,@msg=Message_ FROM @Result;
    GOTO Finish;
END

        ELSE IF @pageName_ = ''HousingSwapRequest''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;

            IF @ActionType IN
            (
                N''INSERTHOUSINGSWAPREQUEST'',
                N''UPDATEHOUSINGSWAPREQUEST'',
                N''CANCELHOUSINGSWAPREQUEST'',
                N''SUBMITHOUSINGSWAPREQUEST''
            )
            BEGIN
               INSERT INTO @Result(IsSuccessful, Message_)
				EXEC [Housing].[HousingSwapRequestSP]
				      @Action                  = @ActionType
				    , @ActionID                = @parameter_01
				    , @residentInfoID          = @parameter_02
				    , @LastActionID            = @parameter_21
				    , @HousingSwapTypeID       = @parameter_05
				    , @RequestedBedrooms       = @parameter_08
				    , @RequestedPreferences    = @parameter_09
				    , @RequestReason           = @parameter_10
				    , @Notes                   = @parameter_23
				    , @RowVersionToken         = @parameter_24
				    , @SecondRootActionID      = @parameter_25
				    , @ConsentReference        = @parameter_26
				    , @ConsentDate             = @parameter_27
				    , @idaraID_FK              = @idaraID
				    , @entryData               = @entrydata
				    , @hostName                = @hostName;
            END
            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 
                @ok = IsSuccessful,
                @msg = Message_
            FROM @Result;

            GOTO Finish;
        END


        ----------------------------------------------------------------
        -- HousingSwapApproval
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''HousingSwapApproval''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;

            IF @ActionType IN
            (
                N''APPROVEHOUSINGSWAPREQUEST'',
                N''REJECTHOUSINGSWAPREQUEST''
            )
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[HousingSwapApprovalSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @DecisionNumber               = @parameter_06
                  , @DecisionDate                 = @parameter_07
                  , @Notes                        = @parameter_23
                  , @RowVersionToken              = @parameter_24
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;
            END
            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 
                @ok = IsSuccessful,
                @msg = Message_
            FROM @Result;

            GOTO Finish;
        END

        ----------------------------------------------------------------
        -- WaitingListByResident
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''WaitingListMoveList''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
              
              IF @ActionType = ''MOVEWAITINGLISTREJECT''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[WaitingListMoveListSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID_FK            = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @buildingActionDecisionNo     = @parameter_06
                  , @buildingActionDecisionDate   = @parameter_07
                  , @Notes                        = @parameter_23
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;
                  
                  
                    SET @SendNotif  = 1;
                    SET @NotifTitle = N''رفض نقل سجلات انتظار لمستفيد  ⚠️'';
                    SET @NotifBody  = N''تم رفض نقل سجلات انتظار لمستفيد من قبل الادارة المرسل اليها اضغط هنا للاطلاع عليه'';
                    SET @NotifUrl   = N''/Housing/WaitingListMoveList'';

                    SET @NotifUserID                 = NULL;
                    SET @NotifDistributorID          = NULL;
                    SET @NotifRoleID                 = NULL;
                    SET @NotifDsdID                  = NULL;
                    SET @NotifIdaraID                = @parameter_09;
                    SET @NotifMenuID                 = 275;
                    SET @NotifPermissionTypeID       = NULL;
                    SET @NotifPermissionTypeIDs      = NULL;
                    SET @NotifStartDate              = NULL;
                    SET @NotifEndDate                = NULL;
               
            END

              ELSE IF @ActionType = ''MOVEWAITINGLISTAPPROVE''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[WaitingListMoveListSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID_FK            = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @buildingActionDecisionNo     = @parameter_06
                  , @buildingActionDecisionDate   = @parameter_07
                  , @Notes                        = @parameter_23
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

                   SET @SendNotif  = 1;
                    SET @NotifTitle = N''قبول نقل سجلات انتظار لمستفيد  ✔'';
                    SET @NotifBody  = N''تم قبول نقل سجلات انتظار للمستفيد صاحب الهوية رقم :''+@parameter_03 +N''من قبل الادارة المرسل اليها'';
                    SET @NotifUrl   = N''/Housing/WaitingListByResident?NID=''+@parameter_03;

                    SET @NotifUserID                 = NULL;
                    SET @NotifDistributorID          = NULL;
                    SET @NotifRoleID                 = NULL;
                    SET @NotifDsdID                  = NULL;
                    SET @NotifIdaraID                = @parameter_09;
                    SET @NotifMenuID                 = 273;
                    SET @NotifPermissionTypeID       = NULL;
                    SET @NotifPermissionTypeIDs      = NULL;
                    SET @NotifStartDate              = NULL;
                    SET @NotifEndDate                = NULL;
                           
               
            END





            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END


        
        ----------------------------------------------------------------
        -- WaitingList
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''WaitingList''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
                             


              IF @ActionType = ''MOVETOASSIGNLIST''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[WaitingListSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID_FK            = @parameter_02
                  , @residentName                 = @parameter_15
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @buildingActionDecisionNo     = @parameter_05
                  , @buildingActionDecisionDate   = @parameter_06
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_12
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;
                  
               
            END

            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END


         ----------------------------------------------------------------
        -- WaitingList
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''OtherWaitingList''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
                             


              IF @ActionType = ''MOVETOOCCUPENTPROCEDURES''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[OtherWaitingListSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID_FK            = @parameter_02
                  , @residentName                 = @parameter_15
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @buildingActionDecisionNo     = @parameter_05
                  , @buildingActionDecisionDate   = @parameter_06
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @buildingDetailsID            = @parameter_20
                  , @Notes                        = @parameter_12
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;
                  
               
            END

            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END



         ----------------------------------------------------------------
        -- Assign
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''Assign''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
                             


              IF @ActionType = ''OPENASSIGNPERIOD''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[AssignSP]
                       @Action              = @ActionType
                     , @Notes               = @parameter_01
                     , @AssignPeriodID      = @parameter_20
                     , @WaitingClassID      = @parameter_21
                     , @idaraID_FK          = @idaraID
                     , @entryData           = @entrydata
                     , @hostName            = @hostName;

            END

            ELSE IF @ActionType = ''CLOSEASSIGNPERIOD''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[AssignSP]
                       @Action              = @ActionType
                     , @Notes               = @parameter_01
                     , @AssignPeriodID      = @parameter_20
                     , @WaitingClassID      = @parameter_21
                     , @idaraID_FK          = @idaraID
                     , @entryData           = @entrydata
                     , @hostName            = @hostName;

            END


            ELSE IF @ActionType = ''ASSIGNHOUSE''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[AssignSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @buildingActionDecisionNo     = @parameter_05
                  , @buildingActionDecisionDate   = @parameter_06
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_12
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;
                  
               
            END

             ELSE IF @ActionType = ''CANCLEASSIGNHOUSE''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[AssignSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @buildingActionDecisionNo     = @parameter_05
                  , @buildingActionDecisionDate   = @parameter_06
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_12
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18

                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @lastActionTypeID             = @parameter_16
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;
                  
               
            END

        ELSE IF @ActionType = ''UPDATEASSIGNHOUSE''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[AssignSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @buildingActionDecisionNo     = @parameter_05
                  , @buildingActionDecisionDate   = @parameter_06
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_12
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18

                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @lastActionTypeID             = @parameter_16
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;
                  
               
            END

            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END


        
         ----------------------------------------------------------------
        -- ASSIGNSTATUS
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''ASSIGNSTATUS''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
                             


              IF @ActionType = ''ENDASSIGNPERIOD''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[AssignStatusSP]
                       @Action              = @ActionType
                     , @Notes               = @parameter_01
                     , @AssignPeriodID      = @parameter_02
                     , @idaraID_FK          = @idaraID
                     , @entryData           = @entrydata
                     , @hostName            = @hostName;

            END



            ELSE IF @ActionType = ''ASSIGNSTATUS''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[AssignStatusSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @buildingActionDecisionNo     = @parameter_05
                  , @buildingActionDecisionDate   = @parameter_06
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_12
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @BuildingActionTypeCases      = @parameter_23
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;
                  
               
            END

            

            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END



        ----------------------------------------------------------------
        -- HousingResident
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''HousingResident''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
                             


              IF @ActionType = ''HOUSINGESRESIDENTSCUSTDY''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[HousingResidentSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @buildingActionDecisionNo     = @parameter_05
                  , @buildingActionDecisionDate   = @parameter_06
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_32
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @BuildingActionTypeCases      = @parameter_23
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;


                  if(cast(@parameter_22 as int) > 0)

                  begin
                  SET @SendNotif  = 1;
                  SET @NotifTitle = N''طلب قراءة عدادات جديد بإنتظار الانهاء ⚡'';
                  SET @NotifBody  = N''طلب قراءة عدادات جديد للمستفيد ''+@parameter_15+N'' وارد بانتظار الانهاء اضغط هنا للاطلاع عليه '';
                  SET @NotifUrl   = N''/ElectronicBillSystem/MeterReadForOccubentAndExit'';
                  
                  
                  SET @NotifUserID                 = NULL;
                  SET @NotifDistributorID          = NULL;
                  SET @NotifRoleID                 = NULL;
                  SET @NotifDsdID                  = NULL;
                  SET @NotifPermissionTypeID       = NULL;
                  SET @NotifPermissionTypeIDs      = NULL;
                  SET @NotifIdaraID                = @idaraID;
                  SET @NotifMenuID                 = 281;
                  SET @NotifStartDate              = NULL;
                  SET @NotifEndDate                = NULL;


                  END

            END



            ELSE IF @ActionType = ''HOUSINGESRESIDENTS''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[HousingResidentSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @buildingActionDecisionNo     = @parameter_05
                  , @buildingActionDecisionDate   = @parameter_06
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_42
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @OccupentLetterNo             = @parameter_23
                  , @OccupentLetterDate           = @parameter_24
                  , @OccupentDate                 = @parameter_25
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;
                  
               
            END


            ELSE IF @ActionType = N''CANCELHOUSINGRESIDENT''
BEGIN
    INSERT INTO @Result (IsSuccessful, Message_)
    EXEC [Housing].[HousingResidentSP]
          @Action                       = @ActionType
        , @ActionID                     = @parameter_01
        , @residentInfoID               = @parameter_02
        , @NationalID                   = @parameter_03
        , @GeneralNo                    = @parameter_04
        , @buildingActionDecisionNo     = @parameter_05
        , @buildingActionDecisionDate   = @parameter_06
        , @WaitingClassID               = @parameter_07
        , @WaitingClassName             = @parameter_08
        , @WaitingOrderTypeID           = @parameter_09
        , @WaitingOrderTypeName         = @parameter_10
        , @waitingClassSequence         = @parameter_11
        , @Notes                        = @parameter_42
        , @WaitingListOrder             = @parameter_14
        , @FullName_A                   = @parameter_15
        , @LastActionTypeID             = @parameter_16
        , @buildingDetailsID            = @parameter_18
        , @AssignPeriodID               = @parameter_20
        , @LastActionID                 = @parameter_21
        , @idaraID_FK                   = @idaraID
        , @entryData                    = @entrydata
        , @hostName                     = @hostName;
END;

            

            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END



        ---------------------------------------------------------------
        -- HousingHistoricalResident 
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''HousingHistoricalResident''
        BEGIN
            IF NOT EXISTS
            (
                SELECT 1 FROM dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            )
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END;

            DELETE FROM @Result;
            IF @ActionType IN
            (
                 N''HISTORICALRESIDENTSTART''
                ,N''HISTORICALRESIDENTCUSTODY''
                ,N''HISTORICALRESIDENTFINALIZE''
                ,N''HISTORICALRESIDENTCANCEL''
            )
            BEGIN
                DECLARE @HistoricalCrudNotes NVARCHAR(4000) =
                    CASE WHEN @ActionType = N''HISTORICALRESIDENTCUSTODY''
                         THEN @parameter_32 ELSE @parameter_42 END;
                DECLARE @HistoricalCrudDate NVARCHAR(4000) =
                    CASE WHEN @ActionType = N''HISTORICALRESIDENTSTART''
                         THEN @parameter_25 ELSE NULL END;

                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[HousingHistoricalResidentSP]
                      @Action = @ActionType
                    , @ActionID = @parameter_01
                    , @residentInfoID = @parameter_02
                    , @NationalID = @parameter_03
                    , @GeneralNo = @parameter_04
                    , @buildingActionDecisionNo = @parameter_05
                    , @buildingActionDecisionDate = @parameter_06
                    , @WaitingClassID = @parameter_07
                    , @WaitingClassName = @parameter_08
                    , @WaitingOrderTypeID = @parameter_09
                    , @WaitingOrderTypeName = @parameter_10
                    , @waitingClassSequence = @parameter_11
                    , @Notes = @HistoricalCrudNotes
                    , @WaitingListOrder = @parameter_14
                    , @FullName_A = @parameter_15
                    , @LastActionTypeID = @parameter_16
                    , @buildingDetailsID = @parameter_18
                    , @AssignPeriodID = @parameter_20
                    , @LastActionID = @parameter_21
                    , @OccupentDate = @HistoricalCrudDate
                    , @idaraID_FK = @idaraID
                    , @entryData = @entrydata
                    , @hostName = @hostName;

                -- Same meter-reading notification pattern as the normal page.
                IF @ActionType = N''HISTORICALRESIDENTCUSTODY''
                   AND TRY_CONVERT(INT,@parameter_22) > 0
                   AND EXISTS (SELECT 1 FROM @Result WHERE IsSuccessful = 1)
                BEGIN
                    SET @SendNotif = 1;
                    SET @NotifTitle = N''طلب قراءة عدادات جديد بإنتظار الانهاء ⚡'';
                    SET @NotifBody = N''طلب قراءة عدادات جديد للمستفيد ''+COALESCE(@parameter_15,N'''')+N'' وارد بانتظار الانهاء اضغط هنا للاطلاع عليه'';
                    SET @NotifUrl = N''/ElectronicBillSystem/MeterReadForOccubentAndExit'';
                    SET @NotifUserID = NULL;
                    SET @NotifDistributorID = NULL;
                    SET @NotifRoleID = NULL;
                    SET @NotifDsdID = NULL;
                    SET @NotifPermissionTypeID = NULL;
                    SET @NotifPermissionTypeIDs = NULL;
                    SET @NotifIdaraID = @idaraID;
                    SET @NotifMenuID = 281;
                    SET @NotifStartDate = NULL;
                    SET @NotifEndDate = NULL;
                END;
            END
            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END;
            SELECT TOP(1) @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END


        ----------------------------------------------------------------
        -- MeterReadForOccubentAndExit
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''MeterReadForOccubentAndExit''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
                             


              IF @ActionType = ''METERREADFOROCCUBENTANDEXIT''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[MeterReadForOccubentAndExitSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @buildingActionDecisionNo     = @parameter_05
                  , @buildingActionDecisionDate   = @parameter_06
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_12
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @meterID                      = @parameter_23
                  , @MeterServiceTypeID           = @parameter_30
                  , @buildingActionRoot           = @parameter_31
                  , @NewMeterReadValue            = @parameter_27  
                  , @ExitDate                     = @parameter_29
                  , @BillsID                      = @parameter_32
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

            END



            ELSE IF @ActionType = ''UPDATEMETERREADFOROCCUBENTANDEXIT''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[MeterReadForOccubentAndExitSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @buildingActionDecisionNo     = @parameter_05
                  , @buildingActionDecisionDate   = @parameter_06
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_12
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @meterID                      = @parameter_23
                  , @NewMeterReadValue            = @parameter_27  
                  , @meterReadID                  = @parameter_28  
                  , @ExitDate                     = @parameter_29
                  , @BillsID                      = @parameter_32
                  , @buildingActionRoot           = @parameter_31
                  , @MeterServiceTypeID           = @parameter_30
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;
                  
               
            END

             ELSE IF @ActionType = ''APPROVEMETERREADFOROCCUBENTANDEXIT''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[MeterReadForOccubentAndExitSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @buildingActionDecisionNo     = @parameter_05
                  , @buildingActionDecisionDate   = @parameter_46
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_12
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @buildingDetailsNo            = @parameter_19
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @meterID                      = @parameter_23
                  , @NewMeterReadValue            = @parameter_27  
                  , @meterReadID                  = @parameter_28  
                  , @ExitDate                     = @parameter_29
                  , @BillsID                      = @parameter_32
                  , @buildingActionRoot           = @parameter_31
                  , @MeterServiceTypeID           = @parameter_30
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;
                  

                  if(@parameter_31 = 1)
                  begin
                   SET @SendNotif  = 1;
                   SET @NotifTitle = N''تم قراءة العدادات ⚡'';
                   SET @NotifBody  = N'' تم قراءة العدادات للمستفيد ''+@parameter_15+N'' اضغط هنا للاطلاع عليه '';
                   SET @NotifUrl   = N''/Housing/HousingResident'';
                   
                   
                   SET @NotifUserID                 = NULL;
                   SET @NotifDistributorID          = NULL;
                   SET @NotifRoleID                 = NULL;
                   SET @NotifDsdID                  = NULL;
                   SET @NotifPermissionTypeID       = NULL;
                   SET @NotifPermissionTypeIDs      = NULL;
                   SET @NotifIdaraID                = @idaraID;
                   SET @NotifMenuID                 = 279;
                   SET @NotifStartDate              = NULL;
                   SET @NotifEndDate                = NULL;
                   END


                   
                  if(@parameter_31 = 2)
                  begin
                   SET @SendNotif  = 1;
                   SET @NotifTitle = N''تم قراءة العدادات ⚡'';
                   SET @NotifBody  = N'' تم قراءة العدادات للمستفيد ''+@parameter_15+N'' اضغط هنا للاطلاع عليه '';
                   SET @NotifUrl   = N''/Housing/HousingExit?NID=''+@parameter_03;
                   
                   
                   SET @NotifUserID                 = NULL;
                   SET @NotifDistributorID          = NULL;
                   SET @NotifRoleID                 = NULL;
                   SET @NotifDsdID                  = NULL;
                   SET @NotifPermissionTypeID       = NULL;
                   SET @NotifPermissionTypeIDs      = NULL;
                   SET @NotifIdaraID                = @idaraID;
                   SET @NotifMenuID                 = 285;
                   SET @NotifStartDate              = NULL;
                   SET @NotifEndDate                = NULL;
                   END
               
            END


            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType1'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END






        ----------------------------------------------------------------
        -- HousingExtend
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''HousingExtend''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
                             


              IF @ActionType = ''HOUSINGEXTEND''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[HousingExtendSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_26
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @buildingDetailsNo            = @parameter_19
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @ExtendLetterDate             = @parameter_22
                  , @ExtendLetterNo               = @parameter_23
                  , @ExtendStartDate              = @parameter_24
                  , @ExtendEndDate                = @parameter_25
                  , @ExtendTypeID                 = @parameter_27
                  , @OccupentDate                 = @parameter_45
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

            END



            ELSE IF @ActionType = ''EDITHOUSINGEXTEND''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[HousingExtendSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_26
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @buildingDetailsNo            = @parameter_19
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @ExtendLetterDate             = @parameter_22
                  , @ExtendLetterNo               = @parameter_23
                  , @ExtendStartDate              = @parameter_24
                  , @ExtendEndDate                = @parameter_25
                  , @ExtendTypeID                 = @parameter_27
                  , @OccupentDate                 = @parameter_45
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

            END
                  
               

               ELSE IF @ActionType = ''CANCELHOUSINGEXTEND''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[HousingExtendSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_26
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @buildingDetailsNo            = @parameter_19
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @ExtendLetterDate             = @parameter_22
                  , @ExtendLetterNo               = @parameter_23
                  , @ExtendStartDate              = @parameter_24
                  , @ExtendEndDate                = @parameter_25
                  , @ExtendTypeID                 = @parameter_27
                  , @OccupentDate                 = @parameter_45
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

            END
                  

            ELSE IF @ActionType = ''SENDHOUSINGEXTENDTOFINANCE''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[HousingExtendSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_26
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @buildingDetailsNo            = @parameter_19
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @ExtendLetterDate             = @parameter_22
                  , @ExtendLetterNo               = @parameter_23
                  , @ExtendStartDate              = @parameter_24
                  , @ExtendEndDate                = @parameter_25
                  , @ExtendTypeID                 = @parameter_27
                  , @OccupentDate                 = @parameter_45
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;




                   SET @SendNotif  = 1;
                   SET @NotifTitle = N''طلب تدقيق مالي جديد بإنتظار الانهاء  💵'';
                   SET @NotifBody  = N''طلب تدقيق مالي جديد للمستفيد ''+@parameter_15+N'' وارد بانتظار الانهاء اضغط هنا للاطلاع عليه '';
                   SET @NotifUrl   = N''/IncomeSystem/FinancialAuditForExtendAndEvictions'';


                   SET @NotifUserID                 = NULL;
                   SET @NotifDistributorID          = NULL;
                   SET @NotifRoleID                 = NULL;
                   SET @NotifDsdID                  = NULL;
                   SET @NotifPermissionTypeID       = NULL;
                   SET @NotifPermissionTypeIDs      = NULL;
                   SET @NotifIdaraID                = @idaraID;
                   SET @NotifMenuID                 = 284;
                   SET @NotifStartDate              = NULL;
                   SET @NotifEndDate                = NULL;

        


            END

             ELSE IF @ActionType = ''ApproveExtend''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[HousingExtendSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_26
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @buildingDetailsNo            = @parameter_19
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @ExtendLetterDate             = @parameter_22
                  , @ExtendLetterNo               = @parameter_23
                  , @ExtendStartDate              = @parameter_24
                  , @ExtendEndDate                = @parameter_25
                  , @ExtendTypeID                 = @parameter_27
                  , @OccupentDate                 = @parameter_45
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

            END
            

            
             ELSE IF @ActionType = ''EXTENDINSURANCE''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[HousingExtendSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_26
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @buildingDetailsNo            = @parameter_19
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @ExtendLetterDate             = @parameter_22
                  , @ExtendLetterNo               = @parameter_23
                  , @ExtendStartDate              = @parameter_24
                  , @ExtendEndDate                = @parameter_25
                  , @ExtendTypeID                 = @parameter_27
                  , @InsuranceAmount              = @parameter_30 
                  , @Remaining                    = @parameter_28 
                  , @InsuranceAmountWithRemaining = @parameter_31 
                  , @ExtendInsuranceNo            = @parameter_33 
                  , @ExtendInsuranceDate          = @parameter_35
                  , @ExtendInsuranceType          = @parameter_27
                  , @ExtendInsuranceNote          = @parameter_26
                  , @ExtendInsuranceTypeID        = @parameter_34
                  , @OccupentDate                 = @parameter_45
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

            END
            

            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END

        ----------------------------------------------------------------
        -- HousingExit
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''HousingExit''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
                             


              IF @ActionType = ''HOUSINGEXIT''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[HousingExitSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_12
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @ExitDate                     = @parameter_44
                  , @OccupentDate                 = @parameter_43
                  , @FinalExitDate                = @parameter_44
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

            END



            ELSE IF @ActionType = ''EDITHOUSINGEXIT''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
               EXEC [Housing].[HousingExitSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_12
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @ExitDate                     = @parameter_44
                  , @LastActionTypeID             = @parameter_16
                  , @OccupentDate                 = @parameter_43
                  , @FinalExitDate                = @parameter_44
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

            END
                  
               

               ELSE IF @ActionType = ''CANCELHOUSINGEXIT''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[HousingExitSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_12
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @ExitDate                     = @parameter_44
                  , @OccupentDate                 = @parameter_43
                  , @FinalExitDate                = @parameter_44
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

            END
                  

            ELSE IF @ActionType = ''SENDHOUSINGEXITTOFINANCE''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[HousingExitSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_12
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @ExitDate                     = @parameter_44
                  , @LastActionTypeID             = @parameter_16
                  , @OccupentDate                 = @parameter_43
                  , @FinalExitDate                = @parameter_44
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;



                   SET @SendNotif  = 1;
                   SET @NotifTitle = N''طلب تدقيق مالي جديد بإنتظار الانهاء  💵'';
                   SET @NotifBody  = N''طلب تدقيق مالي جديد للمستفيد ''+@parameter_15+N'' وارد بانتظار الانهاء اضغط هنا للاطلاع عليه '';
                   SET @NotifUrl   = N''/IncomeSystem/FinancialAuditForExtendAndEvictions'';


                   SET @NotifUserID                 = NULL;
                   SET @NotifDistributorID          = NULL;
                   SET @NotifRoleID                 = NULL;
                   SET @NotifDsdID                  = NULL;
                   SET @NotifPermissionTypeID       = NULL;
                   SET @NotifPermissionTypeIDs      = NULL;
                   SET @NotifIdaraID                = @idaraID;
                   SET @NotifMenuID                 = 284;
                   SET @NotifStartDate              = NULL;
                   SET @NotifEndDate                = NULL;

            END


               ELSE IF @ActionType = ''HOUSINGEXITPENALTYRECORD''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[HousingExitSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_12
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @ExitDate                     = @parameter_44
                  , @PenaltyPrice                 = @parameter_40
                  , @PenaltyReason                = @parameter_31
                  , @BillsID                      = @parameter_41
                  , @OccupentDate                 = @parameter_43
                  , @FinalExitDate                = @parameter_44
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

                  if(cast(@parameter_42 as int) > 0)

                  begin
                   SET @SendNotif  = 1;
                   SET @NotifTitle = N''طلب قراءة عدادات جديد بإنتظار الانهاء ⚡'';
                   SET @NotifBody  = N''طلب قراءة عدادات جديد للمستفيد ''+@parameter_15+N'' وارد بانتظار الانهاء اضغط هنا للاطلاع عليه '';
                   SET @NotifUrl   = N''/ElectronicBillSystem/MeterReadForOccubentAndExit?U=''+@parameter_02;


                   SET @NotifUserID                 = NULL;
                   SET @NotifDistributorID          = NULL;
                   SET @NotifRoleID                 = NULL;
                   SET @NotifDsdID                  = NULL;
                   SET @NotifPermissionTypeID       = NULL;
                   SET @NotifPermissionTypeIDs      = NULL;
                   SET @NotifIdaraID                = @idaraID;
                   SET @NotifMenuID                 = 281;
                   SET @NotifStartDate              = NULL;
                   SET @NotifEndDate                = NULL;

                END

            END

            ELSE IF @ActionType = ''APPROVEHOUSINGEXIT''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[HousingExitSP]
                    @Action                       = @ActionType
                  , @ActionID                     = @parameter_01
                  , @residentInfoID               = @parameter_02
                  , @NationalID                   = @parameter_03
                  , @GeneralNo                    = @parameter_04
                  , @WaitingClassID               = @parameter_07
                  , @WaitingClassName             = @parameter_08
                  , @WaitingOrderTypeID           = @parameter_09
                  , @WaitingOrderTypeName         = @parameter_10
                  , @Notes                        = @parameter_12
                  , @FullName_A                   = @parameter_15
                  , @buildingDetailsID            = @parameter_18
                  , @AssignPeriodID               = @parameter_20
                  , @LastActionID                 = @parameter_21
                  , @ExitDate                     = @parameter_44
                  , @LastActionTypeID             = @parameter_16
                  , @OccupentDate                 = @parameter_43
                  , @FinalExitDate                = @parameter_44
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

            END
            

            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END


          ----------------------------------------------------------------
        -- FinancialAuditForExtendAndEvictions
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''FinancialAuditForExtendAndEvictions''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
                             


              IF @ActionType = ''FINANCIALAUDITFOREXTENDANDEVICTIONS''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[FinancialAuditForExtendAndEvictionsSP]
                    @Action                             = @ActionType
                  , @ActionID                           = @parameter_22
                  , @residentInfoID                     = @parameter_02
                  , @Notes                              = @parameter_11
                  , @buildingDetailsID                  = @parameter_03
                  , @LastActionID                       = @parameter_21
                  , @LastActionTypeID                   = @parameter_16
                  , @LastActionExtendReasonTypeID       = @parameter_40
                  , @occupentDate                       = @parameter_35
                  , @ExitDate                           = @parameter_36
                  , @idaraID_FK                         = @idaraID
                  , @entryData                          = @entrydata
                  , @hostName                           = @hostName;


                  Declare @residentFullNameForFINANCIALAUDITFOREXTENDANDEVICTIONS nvarchar(2000),@residentNIDForFINANCIALAUDITFOREXTENDANDEVICTIONS nvarchar(2000)
                  set @residentFullNameForFINANCIALAUDITFOREXTENDANDEVICTIONS =
                  (
                  select r.FullName_A from Housing.V_GetFullResidentDetails r where r.residentInfoID = @parameter_02
                  )

                  set @residentNIDForFINANCIALAUDITFOREXTENDANDEVICTIONS =
                  (
                  select r.NationalID from Housing.V_GetFullResidentDetails r where r.residentInfoID = @parameter_02
                  )

                  if(@parameter_16 = 57)
                  BEGIN

                   

                SET @SendNotif  = 1;
                SET @NotifTitle = N''انتهاء التدقيق المالي 🎉'';
                SET @NotifBody  = N''انتهى التدقيق المالي للمستفيد ''+@residentFullNameForFINANCIALAUDITFOREXTENDANDEVICTIONS+N'' اضغط هنا لانهاء اجراءات الاخلاء الان '';
                SET @NotifUrl   = N''/Housing/HousingExit?NID=''+@residentNIDForFINANCIALAUDITFOREXTENDANDEVICTIONS;


                SET @NotifUserID                 = NULL;
                SET @NotifDistributorID          = NULL;
                SET @NotifRoleID                 = NULL;
                SET @NotifDsdID                  = NULL;
                SET @NotifPermissionTypeID       = NULL;
                SET @NotifPermissionTypeIDs      = NULL;
                SET @NotifIdaraID                = @idaraID;
                SET @NotifMenuID                 = 285;
                SET @NotifStartDate              = NULL;
                SET @NotifEndDate                = NULL;




                  END



                   if(@parameter_16 = 51)
                  BEGIN

                   

                SET @SendNotif  = 1;
                SET @NotifTitle = N''انتهاء التدقيق المالي 🎉'';
                SET @NotifBody  = N''انتهى التدقيق المالي للمستفيد ''+@residentFullNameForFINANCIALAUDITFOREXTENDANDEVICTIONS+N'' اضغط هنا لانهاء اجراءات الامهال الان '';
                SET @NotifUrl   = N''/Housing/HousingExtend'';


                SET @NotifUserID                 = NULL;
                SET @NotifDistributorID          = NULL;
                SET @NotifRoleID                 = NULL;
                SET @NotifDsdID                  = NULL;
                SET @NotifPermissionTypeID       = NULL;
                SET @NotifPermissionTypeIDs      = NULL;
                SET @NotifIdaraID                = @idaraID;
                SET @NotifMenuID                 = 285;
                SET @NotifStartDate              = NULL;
                SET @NotifEndDate                = NULL;




               END

            END

              ELSE IF @ActionType = ''PAYMENTANDREFUNDFOREXTENDANDEXIT''
            BEGIN
                        INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[FinancialAuditForExtendAndEvictionsSP]
                    @Action                             = @ActionType
                  , @ActionID                           = @parameter_22
                  , @residentInfoID                     = @parameter_02
                  , @Notes                              = null
                  , @buildingDetailsID                  = @parameter_05
                  , @LastActionID                       = @parameter_21
                  , @PaymentType                        = @parameter_12
                  , @PaymentNo                          = @parameter_13
                  , @PaymentDate                        = @parameter_14
                  , @IssueMonth                         = @parameter_31
                  , @IssueYear                          = @parameter_32
                  , @Amount                             = @parameter_09
                  , @BillChargeTypeID_FK                = @parameter_03
                  --, @FromBillChargeTypeID_FK            = @parameter_
                  , @description                        = @parameter_27
                  , @idaraID_FK                         = @idaraID
                  , @entryData                          = @entrydata
                  , @hostName                           = @hostName;

            END


             ELSE IF @ActionType = ''FINANCIALSETTLEMENT''
            BEGIN
                        INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[FinancialAuditForExtendAndEvictionsSP]
                    @Action                             = @ActionType
                  , @ActionID                           = @parameter_22
                  , @residentInfoID                     = @parameter_02
                  , @Notes                              = null
                  , @buildingDetailsID                  = @parameter_05
                  , @LastActionID                       = @parameter_21
                  , @PaymentType                        = @parameter_12
                  , @PaymentNo                          = @parameter_13
                  --, @PaymentDate                        = @parameter_14
                  , @Amount                             = @parameter_39
                  , @FullRemining                       = @parameter_09
                  , @BillChargeTypeID_FK                = @parameter_03
                  , @ToBillChargeTypeID_FK              = @parameter_30
                  , @description                        = @parameter_27
                  , @idaraID_FK                         = @idaraID
                  , @entryData                          = @entrydata
                  , @hostName                           = @hostName;

            END


           

            

            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END



            ----------------------------------------------------------------
        -- FinancialAuditForUser
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''FinancialAuditForUser''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
                             
			DECLARE @FABatchJson NVARCHAR(MAX) =
			    NULLIF(
			        CONCAT(
			            CONVERT(NVARCHAR(MAX), @parameter_49),
			            @parameter_50
			        ),
			        N''''
			    );



               IF @ActionType = ''PAYMENTANDREFUNDFORUSER''
            BEGIN
                        INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[FinancialAuditForUserSP]
                    @Action                             = @ActionType
                  , @ActionID                           = @parameter_22
                  , @residentInfoID                     = @parameter_02
                  , @Notes                              = null
                  , @buildingDetailsID                  = @parameter_05
                  , @LastActionID                       = @parameter_21
                  , @PaymentType                        = @parameter_12
                  , @PaymentNo                          = @parameter_13
                  , @PaymentDate                        = @parameter_14
                  , @IssueMonth                         = @parameter_31
                  , @IssueYear                          = @parameter_32
                  , @Amount                             = @parameter_09
                  , @BillChargeTypeID_FK                = @parameter_03
                  --, @FromBillChargeTypeID_FK            = @parameter_
                  , @description                        = @parameter_27
                  , @idaraID_FK                         = @idaraID
                  , @entryData                          = @entrydata
                  , @hostName                           = @hostName;

            END


             ELSE IF @ActionType = ''FINANCIALSETTLEMENTFORUSER''
            BEGIN
                        INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[FinancialAuditForUserSP]
                    @Action                             = @ActionType
                  , @ActionID                           = @parameter_22
                  , @residentInfoID                     = @parameter_02
                  , @Notes                              = null
                  , @buildingDetailsID                  = @parameter_05
                  , @LastActionID                       = @parameter_21
                  , @PaymentType                        = @parameter_12
                  , @PaymentNo                          = @parameter_13
                  --, @PaymentDate                        = @parameter_14
                  , @Amount                             = @parameter_39
                  , @FullRemining                       = @parameter_09
                  , @BillChargeTypeID_FK                = @parameter_03
                  , @ToBillChargeTypeID_FK              = @parameter_30
                  , @description                        = @parameter_27
                  , @idaraID_FK                         = @idaraID
                  , @entryData                          = @entrydata
                  , @hostName                           = @hostName;

            END


           
           ELSE IF @ActionType = N''INSERTGENERALBALANCEREFUND''
         BEGIN
             INSERT INTO @Result(IsSuccessful, Message_)
             EXEC Housing.FinancialAuditForUserSP
                   @Action              = @ActionType
                 , @residentInfoID      = @parameter_01
                 , @BillChargeTypeID_FK = @parameter_02
                 , @GeneralPaymentID    = @parameter_03
                 , @Amount              = @parameter_04
                 , @PaymentDate         = @parameter_05
                 , @PaymentNo           = @parameter_06
                 , @description         = @parameter_07
                 , @GeneralRequestKey   = @parameter_08
				 , @GeneralRefundItemsJson = @FABatchJson
                 , @idaraID_FK          = @idaraID
                 , @entryData           = @entrydata
                 , @hostName            = @hostName;
         END

         ELSE IF @ActionType = N''CANCELGENERALBALANCEREFUND''
         BEGIN
    INSERT INTO @Result(IsSuccessful, Message_)
    EXEC Housing.FinancialAuditForUserSP
         @Action = @ActionType,
         @ActionID = @parameter_22,
		 @GeneralCancelRefundIdsJson = @FABatchJson,
         @Amount = N''0'',
         @description = @parameter_07,
         @idaraID_FK = @idaraID,
         @entryData = @entrydata,
         @hostName = @hostName;
END
            
            ELSE IF @ActionType = N''LINKGENERALBALANCETOBUILDING''
         BEGIN
    INSERT INTO @Result(IsSuccessful, Message_)
    EXEC Housing.FinancialAuditForUserSP
          @Action              = @ActionType
        , @residentInfoID      = @parameter_01
        , @BillChargeTypeID_FK = @parameter_02
        , @GeneralPaymentID    = @parameter_03
        , @Amount              = @parameter_04
        , @PaymentDate         = @parameter_05
        , @PaymentNo           = @parameter_06
        , @description         = @parameter_07
        , @GeneralRequestKey   = @parameter_08
		, @GeneralLinkItemsJson = @FABatchJson
        , @buildingDetailsID   = @parameter_09
        , @idaraID_FK          = @idaraID
        , @entryData           = @entrydata
        , @hostName            = @hostName;
END


ELSE IF @ActionType = N''CANCELGENERALBALANCEBUILDINGALLOCATION''
BEGIN
    INSERT INTO @Result(IsSuccessful, Message_)
    EXEC Housing.FinancialAuditForUserSP
          @Action           = @ActionType
        , @GeneralPaymentID = @parameter_22
        , @Amount = N''0''
        , @description      = @parameter_07
        , @idaraID_FK       = @idaraID
        , @entryData        = @entrydata
        , @hostName         = @hostName;
END

            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END

       ----------------------------------------------------------------
        -- MonthlyBillingMonitor
        ----------------------------------------------------------------
       ELSE IF @pageName_ = N''MonthlyBillingMonitor''
        BEGIN
            IF (SELECT COUNT(*) FROM dbo.V_GetListUserPermission v
                WHERE v.userID=@entrydata AND v.menuName_E=@pageName_
                  AND v.permissionTypeName_E=@ActionType) <= 0
            BEGIN
                SET @ok=0; SET @msg=N''عفوا لاتملك صلاحية لهذه العملية''; GOTO Finish;
            END;

            DELETE FROM @Result;
            IF @ActionType=N''RETRYMONTHLYBILLING''
            BEGIN
                DECLARE @MonthlyBillingRunID_VALUE BIGINT=TRY_CONVERT(BIGINT,@parameter_01);
                INSERT @Result(IsSuccessful,Message_)
                EXEC Housing.MonthlyBillingMonitorSP
                     @Action=@ActionType
                    ,@MonthlyBillingRunID=@MonthlyBillingRunID_VALUE
                    ,@IdaraID=@idaraID
                    ,@EntryData=@entrydata
                    ,@HostName=@hostName;
            END
            ELSE
            BEGIN
                SET @ok=0; SET @msg=N''نوع العملية المطلوبة غير معروف. ActionType''; GOTO Finish;
            END;
            SELECT TOP(1) @ok=IsSuccessful,@msg=Message_ FROM @Result;
            GOTO Finish;
        END

       ----------------------------------------------------------------
       -- DeductListReport
       ----------------------------------------------------------------
        ELSE IF @pageName_ = N''DeductListReport''
        BEGIN
            IF (SELECT COUNT(*) FROM dbo.V_GetListUserPermission v
                WHERE v.userID=@entrydata AND v.menuName_E=@pageName_
                  AND v.permissionTypeName_E=@ActionType) <= 0
            BEGIN
                SET @ok=0; SET @msg=N''عفوا لاتملك صلاحية لهذه العملية''; GOTO Finish;
            END;
            DELETE FROM @Result;
            DECLARE @DeductReportID_VALUE BIGINT=TRY_CONVERT(BIGINT,@parameter_01);
            DECLARE @DeductReportYear_VALUE INT=TRY_CONVERT(INT,@parameter_02);
            DECLARE @DeductReportMonth_VALUE INT=TRY_CONVERT(INT,@parameter_03);
            DECLARE @DeductReportService_VALUE INT=TRY_CONVERT(INT,@parameter_05);
            DECLARE @DeductReportExternalReferenceDate_VALUE DATE=TRY_CONVERT(DATE,@parameter_09);
            INSERT @Result(IsSuccessful,Message_)
            EXEC Housing.DeductListReportSP
                 @Action=@ActionType,@ReportID=@DeductReportID_VALUE
                ,@Year=@DeductReportYear_VALUE,@Month=@DeductReportMonth_VALUE
                ,@BillingType=@parameter_04,@ServiceID=@DeductReportService_VALUE
                ,@CalculationMethod=@parameter_06,@ReportNo=@parameter_07
                ,@ExternalReferenceNo=@parameter_08,@ExternalReferenceDate=@DeductReportExternalReferenceDate_VALUE,@Notes=@parameter_09
                ,@IdaraID=@idaraID,@EntryData=@entrydata,@HostName=@hostName;
            SELECT TOP(1) @ok=IsSuccessful,@msg=Message_ FROM @Result;
            GOTO Finish;
        END

       ----------------------------------------------------------------
        -- Meters
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''Meters''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
                             


              IF @ActionType = ''INSERTNEWMETERTYPE''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[MetersSP]
                     @Action                               = @ActionType
                    ,@meterID                              = null
                    ,@meterTypeID_FK                       = null
                    ,@meterNo                              = null
                    ,@meterName_A                          = null
                    ,@meterName_E                          = null
                    ,@meterDescription                     = null
                    ,@meterStartDate                       = null
                    ,@meterEndDate                         = null
                    ,@meterServiceTypeID                   = @parameter_09
                    ,@meterTypeName_A                      = @parameter_10
                    ,@meterTypeName_E                      = @parameter_11
                    ,@meterTypeConversionFactor            = @parameter_13
                    ,@meterMaxRead                         = @parameter_14
                    ,@meterTypeStartDate                   = @parameter_15
                    ,@meterTypeEndDate                     = @parameter_16
                    ,@meterServicePrice                    = @parameter_17
                    ,@MeterCalculateTypeID                 = @parameter_20
                    ,@MeterTypeFixedAmount                 = @parameter_30
                    ,@meterTypeDescription                 = @parameter_18
                    ,@MeterNote                            = null        
                    ,@IdaraId_FK                           = @idaraID
                    ,@entryData                            = @entrydata
                    ,@hostName                             = @hostName;
                                                           
                                                           
                                                           
            END



            ELSE IF @ActionType = ''UPDATENEWMETERTYPE''
            BEGIN 
            
                     INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[MetersSP]
                     @Action                               = @ActionType
                    ,@meterID                              = null
                    ,@meterTypeID_FK                       = @parameter_01
                    ,@meterNo                              = null
                    ,@meterName_A                          = null
                    ,@meterName_E                          = null
                    ,@meterDescription                     = null
                    ,@meterStartDate                       = null
                    ,@meterEndDate                         = null
                    ,@meterServiceTypeID                   = @parameter_02
                    ,@meterTypeName_A                      = @parameter_03
                    ,@meterTypeName_E                      = @parameter_04
                    ,@meterTypeConversionFactor            = @parameter_06
                    ,@meterMaxRead                         = @parameter_07
                    ,@meterTypeStartDate                   = @parameter_08
                    ,@meterTypeEndDate                     = @parameter_09
                    ,@meterServicePrice                    = @parameter_15
                    ,@meterTypeDescription                 = @parameter_18
                    ,@MeterCalculateTypeID                 = @parameter_22
                    ,@MeterTypeFixedAmount                 = @parameter_30
                    ,@MeterNote                            = null        
                    ,@IdaraId_FK                           = @idaraID
                    ,@entryData                            = @entrydata
                    ,@hostName                             = @hostName;
                                                           

            END
                  
               

                ELSE IF @ActionType = ''DELETENEWMETERTYPE''
            BEGIN 
            
                     INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[MetersSP]
                     @Action                               = @ActionType
                    ,@meterTypeID_FK                       = @parameter_01
                    ,@Notes							       = @parameter_18
                    ,@IdaraId_FK                           = @idaraID
                    ,@entryData                            = @entrydata
                    ,@hostName                             = @hostName;
                                                           

            END
                  

             ELSE IF @ActionType = ''INSERTNEWMETER''
            BEGIN 
            
                     INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[MetersSP]
                     @Action                               = @ActionType
                    ,@meterID                              = null
                    ,@meterTypeID_FK                       = @parameter_02
                    ,@meterNo                              = @parameter_03
                    ,@meterName_A                          = @parameter_04
                    ,@meterName_E                          = @parameter_05
                    ,@meterDescription                     = @parameter_06
                    ,@meterStartDate                       = @parameter_07
                    --,@meterEndDate                         = null
                    ,@meterServiceTypeID                   = @parameter_40
                    ,@meterTypeName_A                      = null
                    ,@meterTypeName_E                      = null
                    ,@meterTypeConversionFactor            = null
                    ,@meterMaxRead                         = null
                    --,@meterTypeStartDate                   = null
                    --,@meterTypeEndDate                     = null
                    ,@meterServicePrice                    = null
                    ,@meterTypeDescription                 = null
                    ,@MeterNote                            = null
                    ,@Notes                                = null
                    ,@meterReadValue                       = @parameter_24
                    ,@IdaraId_FK                           = @idaraID
                    ,@entryData                            = @entrydata
                    ,@hostName                             = @hostName;
                                                           

            END

               ELSE IF @ActionType = ''EDITNEWMETER''
            BEGIN 
            
                     INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[MetersSP]
                     @Action                               = @ActionType
                    ,@meterID                              = @parameter_01
                    ,@meterTypeID_FK                       = @parameter_02
                    ,@meterNo                              = @parameter_03
                    ,@meterName_A                          = @parameter_04
                    ,@meterName_E                          = @parameter_05
                    ,@meterDescription                     = @parameter_06
                    ,@meterStartDate                       = @parameter_07
                    --,@meterEndDate                         = null
                    ,@meterServiceTypeID                   = @parameter_40
                    ,@meterTypeName_A                      = null
                    ,@meterTypeName_E                      = null
                    ,@meterTypeConversionFactor            = null
                    ,@meterMaxRead                         = null
                    --,@meterTypeStartDate                   = null
                    --,@meterTypeEndDate                     = null
                    ,@meterServicePrice                    = null
                    ,@meterTypeDescription                 = null
                    ,@MeterNote                            = null
                    ,@Notes                                = null
                    ,@meterReadValue                       = @parameter_24
                    ,@IdaraId_FK                           = @idaraID
                    ,@entryData                            = @entrydata
                    ,@hostName                             = @hostName;
                                                           

            END


                ELSE IF @ActionType = ''DELETENEWMETER''
            BEGIN 
            
                     INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[MetersSP]
                     @Action                               = @ActionType
                    ,@meterID                              = @parameter_01
                    ,@Notes                                = @parameter_45
                    ,@IdaraId_FK                           = @idaraID
                    ,@entryData                            = @entrydata
                    ,@hostName                             = @hostName;
                                                           

            END

            
                ELSE IF @ActionType = ''LINKMETERTOBUILDINGS''
            BEGIN 
            
                     INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[MetersSP]
                     @Action                               = @ActionType
                    ,@meterID                              = @parameter_04
                    ,@buildingDetailsID_FK                 = @parameter_03
                    ,@Notes                                = @parameter_45
                    ,@meterReadValue                       = @parameter_24
                    ,@meterStartDate                       = @parameter_49
                    ,@IdaraId_FK                           = @idaraID
                    ,@entryData                            = @entrydata
                    ,@hostName                             = @hostName;
                                                           

            END

              ELSE IF @ActionType = ''UNLINKMETERTOBUILDINGS''
            BEGIN 
            
                     INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[MetersSP]
                     @Action                               = @ActionType
                    ,@meterForBuildingID                   = @parameter_01
                    ,@Notes                                = @parameter_45
                    ,@meterID                              = @parameter_02
                    ,@buildingDetailsID_FK                 = @parameter_03
                    ,@meterReadValue                       = @parameter_24
                    ,@buildingDetailsNo1                   = @parameter_10
                    ,@meterEndDate                         = @parameter_49
                    ,@AbnormalReadConfirmed                = @parameter_50
                    ,@IdaraId_FK                           = @idaraID
                    ,@entryData                            = @entrydata
                    ,@hostName                             = @hostName;
                                                           

            END

            

            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END




       ----------------------------------------------------------------
        -- AllMeterRead
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''AllMeterRead''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
                             


              IF @ActionType = ''OPENMETERREADPERIOD''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[AllMeterReadSP]
                     @Action                               = @ActionType
                    ,@MeterServiceTypeID                  = @parameter_01   
                    ,@IdaraId_FK                           = @idaraID
                    ,@entryData                            = @entrydata
                    ,@hostName                             = @hostName;
                                                           
                                                           
                                                           
            END



            ELSE IF @ActionType = ''CLOSEMETERREADPERIOD''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[AllMeterReadSP]
                     @Action                               = @ActionType
                    ,@MeterServiceTypeID                   = @parameter_02
                    ,@billPeriodID                         = @parameter_01
                    ,@IdaraId_FK                           = @idaraID
                    ,@entryData                            = @entrydata
                    ,@hostName                             = @hostName;
                                                           
                                                           
                                                           
            END
                  
               

                ELSE IF @ActionType in( ''READELECTRICITYMETER'',''READWATERMETER'',''READGASMETER'')
            BEGIN 
            
                     INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[AllMeterReadSP]
                     @Action                               = @ActionType
                    ,@MeterServiceTypeID                   = @parameter_01
                    ,@meterID                              = @parameter_02
                    ,@billPeriodID                         = @parameter_03
                    ,@meterReadValue                       = @parameter_04
                    ,@IdaraId_FK                           = @idaraID
                    ,@entryData                            = @entrydata
                    ,@hostName                             = @hostName;
                                                           

            END
                  

             ELSE IF @ActionType in(N''EDITELECTRICITYMETER'',N''EDITWATERMETER'',N''EDITGASMETER'')
            BEGIN 
            
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[AllMeterReadSP]
                     @Action                               = @ActionType
                    ,@MeterServiceTypeID                   = @parameter_41
                    ,@meterID                              = @parameter_05
                    ,@billPeriodID                         = @parameter_39
                    ,@meterReadValue                       = @parameter_10
                    ,@billsID                              = @parameter_01
                    ,@MeterReadID                          = @parameter_09
                    ,@IdaraId_FK                           = @idaraID
                    ,@entryData                            = @entrydata
                    ,@hostName                             = @hostName;

            END


              ELSE IF @ActionType in(N''DELETEELECTRICITYMETER'',N''DELETEWATERMETER'',N''DELETEGASMETER'')
            BEGIN 
            
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[AllMeterReadSP]
                     @Action                               = @ActionType
                    ,@MeterServiceTypeID                   = @parameter_41
                    ,@meterID                              = @parameter_05
                    ,@billPeriodID                         = @parameter_39
                    ,@meterReadValue                       = @parameter_10
                    ,@billsID                              = @parameter_01
                    ,@MeterReadID                          = @parameter_09
                    ,@IdaraId_FK                           = @idaraID
                    ,@entryData                            = @entrydata
                    ,@hostName                             = @hostName;

            END



            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END






        ----------------------------------------------------------------
        -- HousingHandover
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''HousingHandover''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  --AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
                             


              IF @ActionType = ''HousingHandoverAction''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[HousingHandoverSP]
                    @Action                       = @ActionType
                  , @buildingDetailsID            = @parameter_01
                  , @buildingDetailsNo            = @parameter_02
                  , @LastActionTypeID             = @parameter_10
                  , @NextActionTypeID             = @parameter_07
                  , @LastActionID                 = @parameter_12
                  , @Notes                        = @parameter_11
                  , @idaraID_FK                   = @idaraID
                  , @entryData                    = @entrydata
                  , @hostName                     = @hostName;

            END

            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType1'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END

         ----------------------------------------------------------------
        -- MeterServiceTypeFixedAmount
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''MeterServiceTypeFixedAmount''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
                             


              IF @ActionType = ''INSERTSERVICEFIXEDAMOUNT''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[MeterServiceTypeFixedAmountSP]
                     @Action                               = @ActionType
                    ,@MeterServiceTypeFixedAmountID        = @parameter_01
                    ,@MeterServiceTypeID_FK                = @parameter_02
                    ,@FixedAmount                          = @parameter_03
                    ,@MeterServiceTypeFixedAmountStartDate = @parameter_04
                    ,@IdaraId_FK                           = @idaraID
                    ,@entryData                            = @entrydata
                    ,@hostName                             = @hostName;
                                 
                                                           
                                                           
                                                           
            END



            ELSE IF @ActionType = ''EDITSERVICEFIXEDAMOUNT''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[MeterServiceTypeFixedAmountSP]
                     @Action                               = @ActionType
                    ,@MeterServiceTypeFixedAmountID        = @parameter_01
                    ,@MeterServiceTypeID_FK                = @parameter_02
                    ,@FixedAmount                          = @parameter_03
                    ,@MeterServiceTypeFixedAmountStartDate = @parameter_04
                    ,@IdaraId_FK                           = @idaraID
                    ,@entryData                            = @entrydata
                    ,@hostName                             = @hostName;
                                                           
                                                           
                                                           
            END
                  
               

                ELSE IF @ActionType =''DELETESERVICEFIXEDAMOUNT''
            BEGIN 
            
                     INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[MeterServiceTypeFixedAmountSP]
                     @Action                               = @ActionType
                    ,@MeterServiceTypeFixedAmountID        = @parameter_01
                    ,@MeterServiceTypeID_FK                = @parameter_02
                    ,@FixedAmount                          = @parameter_03
                    ,@MeterServiceTypeFixedAmountStartDate = @parameter_04
                    ,@IdaraId_FK                           = @idaraID
                    ,@entryData                            = @entrydata
                    ,@hostName                             = @hostName;
                                 
                                                           

            END
                  


            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END



          ----------------------------------------------------------------
        -- RentExemption
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''RentExemption''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
                             


              IF @ActionType = ''ADDRENTEXEMPTION''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[RentExemptionSP]
                     @Action                            = @ActionType
                    ,@residentRentExemptionID           = null
                    ,@residentRentExemptionTypeID_FK    = @parameter_02
                    ,@residentInfoID_FK                 = @parameter_03
                    ,@residentRentExemptionStartDate    = @parameter_05
                    ,@residentRentExemptionEndDate      = @parameter_06
                    ,@residentRentExemptionDescription  = @parameter_27
                    ,@residentRentExemptionLetterNo     = @parameter_14
                    ,@residentRentExemptionLetterDate   = @parameter_15
                    ,@buildingDetailsID_FK              = @parameter_16
                    ,@buildingDetailsNo                 = @parameter_17
                    ,@idaraID_FK                        = @idaraID
                    ,@entryData                         = @entrydata
                    ,@hostName                          = @hostName;
                                                                             
            END



            ELSE IF @ActionType = ''EDITRENTEXEMPTION''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[RentExemptionSP]
                     @Action                            = @ActionType
                    ,@residentRentExemptionID           = @parameter_01
                    ,@residentRentExemptionTypeID_FK    = @parameter_02
                    ,@residentInfoID_FK                 = @parameter_03
                    ,@residentRentExemptionStartDate    = @parameter_05
                    ,@residentRentExemptionEndDate      = @parameter_06
                    ,@residentRentExemptionDescription  = @parameter_27
                    ,@residentRentExemptionLetterNo     = @parameter_14
                    ,@residentRentExemptionLetterDate   = @parameter_15
                    ,@buildingDetailsID_FK              = @parameter_16
                    ,@buildingDetailsNo                 = @parameter_17
                    ,@idaraID_FK                        = @idaraID
                    ,@entryData                         = @entrydata
                    ,@hostName                          = @hostName;
                    
             END

                ELSE IF @ActionType =''DELETERENTEXEMPTION''
            BEGIN 
            
                     INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[RentExemptionSP]
                     @Action                            = @ActionType
                    ,@residentRentExemptionID           = @parameter_01
                    ,@residentRentExemptionTypeID_FK    = @parameter_02
                    ,@residentInfoID_FK                 = @parameter_03
                    ,@residentRentExemptionStartDate    = @parameter_05
                    ,@residentRentExemptionEndDate      = @parameter_06
                    ,@residentRentExemptionDescription  = @parameter_27
                    ,@residentRentExemptionLetterNo     = @parameter_14
                    ,@residentRentExemptionLetterDate   = @parameter_15
                    ,@buildingDetailsID_FK              = @parameter_16
                    ,@buildingDetailsNo                 = @parameter_17
                    ,@idaraID_FK                        = @idaraID
                    ,@entryData                         = @entrydata
                    ,@hostName                          = @hostName;
                                 
                                                           

            END
                  


            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END




         ----------------------------------------------------------------
        -- OtherWaitingListManagment
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''OtherWaitingListManagment''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
                             


              IF @ActionType = ''INSERTOTHERWAITINGLIST''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[OtherWaitingListManagmentSP]
                     @Action                            = @ActionType
                    ,@waitingClassID                    = null
                    ,@waitingClassName_A                = @parameter_01
                    ,@waitingClassName_E                = @parameter_02
                    ,@waitingClassDescription           = @parameter_10
                    ,@idaraID_FK                        = @idaraID
                    ,@entryData                         = @entrydata
                    ,@hostName                          = @hostName;
                                                                             
            END



            ELSE IF @ActionType = ''UPDATEOTHERWAITINGLIST''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[OtherWaitingListManagmentSP]
                     @Action                            = @ActionType
                    ,@waitingClassID                    = @parameter_01
                    ,@waitingClassName_A                = @parameter_02
                    ,@waitingClassName_E                = @parameter_03
                    ,@UpdatedWhy                        = @parameter_10
                    ,@idaraID_FK                        = @idaraID
                    ,@entryData                         = @entrydata
                    ,@hostName                          = @hostName;
                    
             END

                ELSE IF @ActionType =''DELETEOTHERWAITINGLIST''
            BEGIN 
            
                     INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[OtherWaitingListManagmentSP]
                     @Action                            = @ActionType
                    ,@waitingClassID                    = @parameter_01
                    ,@waitingClassName_A                = @parameter_02
                    ,@waitingClassName_E                = @parameter_03
                    ,@CancelWhy                         = @parameter_10
                    ,@idaraID_FK                        = @idaraID
                    ,@entryData                         = @entrydata
                    ,@hostName                          = @hostName;
                                 
                                                           

            END
                  


            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END


          ----------------------------------------------------------------
        -- ExtendInsurance
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''ExtendInsurance''
        BEGIN
            IF (
                SELECT COUNT(*)
                FROM  dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;
                             


              IF @ActionType = ''APPROVEEXTENDINSURANCE''
            BEGIN
                      INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[ExtendInsuranceSP]
                     @Action                            = @ActionType
                    ,@ExtendInsuranceID                 = @parameter_01
                    ,@residentInfoID_FK                 = @parameter_03
                    ,@generalNo_FK                      = @parameter_04
                    ,@NationalID                        = @parameter_05
                    ,@unitID                            = @parameter_32
                    ,@FullName                          = @parameter_06
                    ,@buildingDetailsID                 = @parameter_09
                    ,@InsuranceAmountWithRemaining      = @parameter_13
                    ,@ExtendInsuranceIncomeNo           = @parameter_40
                    ,@ExtendInsuranceIncomeDate         = @parameter_41
                    ,@ExtendInsuranceApprovedNote       = @parameter_42
                    ,@idaraID_FK                        = @idaraID
                    ,@entryData                         = @entrydata
                    ,@hostName                          = @hostName;
                                                                             
            END



            ELSE IF @ActionType = ''EDITRENTEXEMPTION''
            BEGIN
                       INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [Housing].[ExtendInsuranceSP]
                     @Action                            = @ActionType
                    ,@ExtendInsuranceID                 = @parameter_01
                    ,@residentInfoID_FK                 = @parameter_03
                    ,@generalNo_FK                      = @parameter_04
                    ,@NationalID                        = @parameter_05
                    ,@unitID                            = @parameter_32
                    ,@FullName                          = @parameter_06
                    ,@buildingDetailsID                 = @parameter_09
                    ,@InsuranceAmountWithRemaining      = @parameter_13
                    ,@ExtendInsuranceIncomeNo           = @parameter_40
                    ,@ExtendInsuranceIncomeDate         = @parameter_41
                    ,@ExtendInsuranceApprovedNote       = @parameter_42
                    ,@idaraID_FK                        = @idaraID
                    ,@entryData                         = @entrydata
                    ,@hostName                          = @hostName;
                    
             END

              


            ELSE
            BEGIN
                SET @ok = 0;
                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END




        
----------------------------------------------------------------
-- HousingUnallocatedPaymentsReview
----------------------------------------------------------------
ELSE IF @pageName_ = N''HousingUnallocatedPaymentsReview''
BEGIN

    IF (
        SELECT COUNT(*)
        FROM dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = N''INSERTUNALLOCATEDPAYMENTREFUND''
    BEGIN

        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [Housing].[HousingUnallocatedPaymentsReviewSP]
              @Action            = @ActionType
            , @residentInfoID    = @parameter_01
            , @BillChargeTypeID  = @parameter_02
            , @RefundAmount      = @parameter_03
            , @RefundDate        = @parameter_04
            , @RefundReference   = @parameter_05
            , @RefundDetails     = @parameter_06
            , @BillPaymentTypeID = @parameter_07
            , @RequestKey        = @parameter_08
            , @idaraID_FK        = @idaraID
            , @entryData         = @entrydata
            , @hostName          = @hostName;

    END

    
    ELSE IF @ActionType = N''CANCELUNALLOCATEDPAYMENTREFUND''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [Housing].[HousingUnallocatedPaymentsReviewSP]
              @Action             = @ActionType
            , @RefundID           = @parameter_01
            , @CancellationReason = @parameter_02
            , @idaraID_FK         = @idaraID
            , @entryData          = @entrydata
            , @hostName           = @hostName;
    END

    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP (1)
        @ok = IsSuccessful,
        @msg = Message_
    FROM @Result;

    GOTO Finish;

END


        ----------------------------------------------------------------
          --نظام الدعم الفني للموقع 
----------------------------------------------------------------

       ----------------------------------------------------------------
        -- SupportMyTickets
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''SupportMyTickets''
        BEGIN
            IF (
                SELECT COUNT(*) FROM dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata AND v.menuName_E = @pageName_ AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0; SET @msg = N''عفوا لاتملك صلاحية لهذه العملية''; GOTO Finish;
            END

            DELETE FROM @Result;

            IF @ActionType = ''SMT_CREATE_TICKET''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [support].[SupportMyTicketsSP]
                      @Action             = @ActionType
                    , @ticketTypeID       = @parameter_01
                    , @priorityID         = @parameter_02
                    , @ticketTitle        = @parameter_03
                    , @ticketDescription  = @parameter_04
                    , @affectedPageName   = @parameter_05
                    , @affectedPageUrl    = @parameter_06
                    , @affectedActionName = @parameter_07
                    , @errorDetails       = @parameter_08
                    , @entryData          = @entrydata
                    , @hostName           = @hostName;
            END
            ELSE
            BEGIN
                SET @ok = 0; SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType''; GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END

        ----------------------------------------------------------------
        -- SupportTicketDetails
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''SupportPhoneTickets''
        BEGIN
            IF (
                SELECT COUNT(*) FROM dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata AND v.menuName_E = @pageName_ AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0; SET @msg = N''عفوا لاتملك صلاحية لهذه العملية''; GOTO Finish;
            END

            DELETE FROM @Result;

            IF @ActionType = ''SPT_CREATE_TICKET''
            BEGIN
                INSERT INTO @Result(IsSuccessful, Message_)
                EXEC [support].[SupportPhoneTicketsSP]
                      @Action             = @ActionType
                    , @ticketTypeID       = @parameter_01
                    , @priorityID         = @parameter_02
                    , @ticketTitle        = @parameter_03
                    , @ticketDescription  = @parameter_04
                    , @affectedPageName   = @parameter_05
                    , @affectedPageUrl    = @parameter_06
                    , @affectedActionName = @parameter_07
                    , @errorDetails       = @parameter_08
                    , @callerUserID       = @parameter_09
                    , @entryData          = @entrydata
                    , @hostName           = @hostName;
            END
            ELSE
            BEGIN
                SET @ok = 0; SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType''; GOTO Finish;
            END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END

        ----------------------------------------------------------------
        -- SupportTicketDetails
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''SupportTicketDetails''
        BEGIN
            IF (
                SELECT COUNT(*) FROM dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata AND v.menuName_E = @pageName_ AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0; SET @msg = N''عفوا لاتملك صلاحية لهذه العملية''; GOTO Finish;
            END

            IF @ActionType NOT IN (N''STD_ADD_REPLY'', N''STD_CHANGE_STATUS'', N''STD_ASSIGN'', N''STD_ADD_TASK'', N''STD_UPDATE_TASK_STATUS'')
            BEGIN
                SET @ok = 0; SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType''; GOTO Finish;
            END

            DELETE FROM @Result;

            INSERT INTO @Result(IsSuccessful, Message_)
            EXEC [support].[SupportTicketDetailsSP]
                  @Action               = @ActionType
                , @ticketID             = @parameter_01
                , @replyText            = @parameter_02
                , @isInternal           = @parameter_03
                , @statusID             = @parameter_04
                , @assignToTeamMemberID = @parameter_05
                , @assignmentNote       = @parameter_06
                , @taskTitle            = @parameter_07
                , @taskDescription      = @parameter_08
                , @taskPriorityID       = @parameter_09
                , @taskAssignToMemberID = @parameter_10
                , @taskDueDate          = @parameter_11
                , @taskID               = @parameter_12
                , @taskStatusID         = @parameter_13
                , @entryData            = @entrydata
                , @hostName             = @hostName;

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END

        ----------------------------------------------------------------
        -- SupportInbox
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''SupportInbox''
        BEGIN
            IF (
                SELECT COUNT(*) FROM dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata AND v.menuName_E = @pageName_ AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0; SET @msg = N''عفوا لاتملك صلاحية لهذه العملية''; GOTO Finish;
            END

            IF @ActionType NOT IN (N''SIN_ASSIGN'', N''SIN_CHANGE_STATUS'', N''SIN_BULK_ASSIGN'')
            BEGIN
                SET @ok = 0; SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType''; GOTO Finish;
            END

            DELETE FROM @Result;

            INSERT INTO @Result(IsSuccessful, Message_)
            EXEC [support].[SupportInboxSP]
                  @Action               = @ActionType
                , @ticketID             = @parameter_01
                , @statusID             = @parameter_02
                , @assignToTeamMemberID = @parameter_03
                , @assignmentNote       = @parameter_04
                , @ticketIDsCsv         = @parameter_05
                , @entryData            = @entrydata
                , @hostName             = @hostName;

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END

        ----------------------------------------------------------------
        -- SupportTeamManagement
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''SupportTeamManagement''
        BEGIN
            IF (
                SELECT COUNT(*) FROM dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata AND v.menuName_E = @pageName_ AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0; SET @msg = N''عفوا لاتملك صلاحية لهذه العملية''; GOTO Finish;
            END

            IF @ActionType NOT IN (N''STM_ADD_MEMBER'', N''STM_UPDATE_MEMBER'', N''STM_DEACTIVATE_MEMBER'', N''STM_ADD_MEMBER_ROLE'', N''STM_REMOVE_MEMBER_ROLE'')
            BEGIN
                SET @ok = 0; SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType''; GOTO Finish;
            END

            DELETE FROM @Result;

            INSERT INTO @Result(IsSuccessful, Message_)
            EXEC [support].[SupportTeamManagementSP]
                  @Action            = @ActionType
                , @teamMemberID      = @parameter_01
                , @userID            = @parameter_02
                , @canReceiveTickets = @parameter_03
                , @canAssignTickets  = @parameter_04
                , @memberActive      = @parameter_05
                , @teamMemberRoleID  = @parameter_06
                , @roleID            = @parameter_07
                , @entryData         = @entrydata
                , @hostName          = @hostName;

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END



----------------------------------------------------------------
           --الطلبات
----------------------------------------------------------------






        ----------------------------------------------------------------
        -- Tickets: TicketList (every ticket action)
        ----------------------------------------------------------------
        ELSE IF @pageName_ = ''TicketList''
        BEGIN
            IF (
                SELECT COUNT(*) FROM dbo.V_GetListUserPermission v
                WHERE v.userID = @entrydata
                  AND v.menuName_E = @pageName_
                  AND v.permissionTypeName_E = @ActionType
            ) <= 0
            BEGIN
                SET @ok = 0;
                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                GOTO Finish;
            END

            DELETE FROM @Result;

                        IF @ActionType = ''INSERT_TICKET''
                        BEGIN
                                INSERT INTO @Result(IsSuccessful, Message_)
                                EXEC [Tickets].[TicketSP]
                                            @Action                         = @ActionType
                                        , @ticketClassID_FK               = @parameter_01
                                        , @requesterTypeID_FK             = @parameter_02
                                        , @requesterUserID_FK             = @parameter_03
                                        , @requesterResidentID_FK         = @parameter_04
                                        , @serviceID_FK                   = @parameter_05
                                        , @title_A                        = @parameter_06
                                        , @description_A                  = @parameter_07
                                        , @suggestedPriorityID_FK         = @parameter_08
                                        , @currentDSDID_FK                = @parameter_09
                                        , @currentQueueDistributorID_FK   = @parameter_10
                                        , @assignedUserID_FK              = @parameter_11
                                        , @locationBuildingNo             = @parameter_12
                                        , @locationUnitNo                 = @parameter_13
                                        , @locationArea_A                 = @parameter_14
                                        , @requiresQualityReview          = @parameter_15
                                        , @isOtherService                 = @parameter_16
                                        , @ticketReasonID_FK              = @parameter_17
                                        , @reporterName                   = @parameter_18
                                        , @reporterPhone                  = @parameter_19
                                        , @isUrgent                       = @parameter_20
                                        , @idaraID_FK                     = @idaraID
                                        , @entryData                      = @entrydata
                                        , @hostName                       = @hostName
                                        , @performerUserID                = @entrydata;
                        END
                        ELSE IF @ActionType = ''CREATE_CHILD_TICKET''
                        BEGIN
                                INSERT INTO @Result(IsSuccessful, Message_)
                                EXEC [Tickets].[TicketSP]
                                            @Action                         = @ActionType
                                        , @parentTicketID_FK              = @parameter_01
                                        , @serviceID_FK                   = @parameter_02
                                        , @ticketClassID_FK               = @parameter_03
                                        , @requesterTypeID_FK             = @parameter_04
                                        , @title_A                        = @parameter_07
                                        , @description_A                  = @parameter_08
                                        , @suggestedPriorityID_FK         = @parameter_09
                                        , @currentDSDID_FK                = @parameter_10
                                        , @idaraID_FK                     = @idaraID
                                        , @entryData                      = @entrydata
                                        , @hostName                       = @hostName
                                        , @performerUserID                = @entrydata;
                        END
                        ELSE IF @ActionType = ''ROUTE_TICKET''
                        BEGIN
                                INSERT INTO @Result(IsSuccessful, Message_)
                                EXEC [Tickets].[TicketSP]
                                            @Action                         = @ActionType
                                        , @ticketID                       = @parameter_01
                                        , @currentDSDID_FK                = @parameter_03
                                        , @idaraID_FK                     = @idaraID
                                        , @entryData                      = @entrydata
                                        , @hostName                       = @hostName
                                        , @performerUserID                = @entrydata;
                        END
                        ELSE IF @ActionType = ''ASSIGN_TICKET''
                        BEGIN
                                INSERT INTO @Result(IsSuccessful, Message_)
                                EXEC [Tickets].[TicketSP]
                                            @Action                         = @ActionType
                                        , @ticketID                       = @parameter_01
                                        , @assignedUserID_FK              = @parameter_02
                                        , @idaraID_FK                     = @idaraID
                                        , @entryData                      = @entrydata
                                        , @hostName                       = @hostName
                                        , @performerUserID                = @entrydata;
                        END
                        ELSE IF @ActionType = ''REASSIGN_TICKET''
                        BEGIN
                            INSERT INTO @Result(IsSuccessful, Message_)
                            EXEC [Tickets].[TicketSP]
                                    @Action                         = @ActionType
                                , @ticketID                       = @parameter_01
                                , @assignedUserID_FK              = @parameter_02
                                , @currentDSDID_FK                = @parameter_03
                                , @idaraID_FK                     = @idaraID
                                , @entryData                      = @entrydata
                                , @hostName                       = @hostName
                                , @performerUserID                = @entrydata;
                        END
                                ELSE IF @ActionType = ''UPDATE_PRIORITY''
                                BEGIN
                                    INSERT INTO @Result(IsSuccessful, Message_)
                                    EXEC [Tickets].[TicketSP]
                                            @Action                         = @ActionType
                                        , @ticketID                       = @parameter_01
                                        , @suggestedPriorityID_FK         = @parameter_02
                                        , @notes_A                        = @parameter_03
                                        , @idaraID_FK                     = @idaraID
                                        , @entryData                      = @entrydata
                                        , @hostName                       = @hostName
                                        , @performerUserID                = @entrydata;
                                END
                        ELSE IF @ActionType IN (''START_WORK'', ''RESOLVE_TICKET'', ''RESUME_TICKET'', ''CLOSE_TICKET'', ''REOPEN_TICKET'', ''REJECT_TICKET'')
                        BEGIN
                                INSERT INTO @Result(IsSuccessful, Message_)
                                EXEC [Tickets].[TicketSP]
                                            @Action                         = @ActionType
                                        , @ticketID                       = @parameter_01
                                        , @notes_A                        = @parameter_02
                                        , @idaraID_FK                     = @idaraID
                                        , @entryData                      = @entrydata
                                        , @hostName                       = @hostName
                                        , @performerUserID                = @entrydata;
                        END
                        ELSE IF @ActionType = ''PAUSE_TICKET''
                        BEGIN
                                INSERT INTO @Result(IsSuccessful, Message_)
                                EXEC [Tickets].[TicketSP]
                                            @Action                         = @ActionType
                                        , @ticketID                       = @parameter_01
                                        , @pauseReasonID_FK               = @parameter_02
                                        , @notes_A                        = @parameter_03
                                        , @idaraID_FK                     = @idaraID
                                        , @entryData                      = @entrydata
                                        , @hostName                       = @hostName
                                        , @performerUserID                = @entrydata;
                        END
                                ELSE IF @ActionType = ''REQUEST_CLARIFICATION''
                                BEGIN
                                    INSERT INTO @Result(IsSuccessful, Message_)
                                    EXEC [Tickets].[TicketSP]
                                            @Action                         = @ActionType
                                        , @ticketID                       = @parameter_01
                                        , @requestedFromUserID            = @parameter_02
                                        , @requestedFromDSDID_FK          = @parameter_03
                                        , @clarificationReasonID_FK       = @parameter_04
                                        , @notes_A                        = @parameter_05
                                        , @idaraID_FK                     = @idaraID
                                        , @entryData                      = @entrydata
                                        , @hostName                       = @hostName
                                        , @performerUserID                = @entrydata;
                                END
                                ELSE IF @ActionType = ''RESPOND_CLARIFICATION''
                                BEGIN
                                    INSERT INTO @Result(IsSuccessful, Message_)
                                    EXEC [Tickets].[TicketSP]
                                            @Action                         = @ActionType
                                        , @clarificationRequestID         = @parameter_01
                                        , @notes_A                        = @parameter_02
                                        , @idaraID_FK                     = @idaraID
                                        , @entryData                      = @entrydata
                                        , @hostName                       = @hostName
                                        , @performerUserID                = @entrydata;
                                END
                        ELSE IF @ActionType = ''RAISE_ARBITRATION''
                        BEGIN
                                INSERT INTO @Result(IsSuccessful, Message_)
                                EXEC [Tickets].[TicketSP]
                                            @Action                         = @ActionType
                                        , @ticketID                       = @parameter_01
                                        , @arbitrationReasonID_FK         = @parameter_02
                                        , @notes_A                        = @parameter_04
                                        , @idaraID_FK                     = @idaraID
                                        , @entryData                      = @entrydata
                                        , @hostName                       = @hostName
                                        , @performerUserID                = @entrydata;
                        END
                        ELSE IF @ActionType = ''SUBMIT_QUALITY_REVIEW''
                        BEGIN
                                INSERT INTO @Result(IsSuccessful, Message_)
                                EXEC [Tickets].[TicketSP]
                                            @Action                         = @ActionType
                                        , @ticketID                       = @parameter_01
                                        , @qualityReviewResultID_FK       = @parameter_02
                                        , @reviewScope                    = @parameter_03
                                        , @reviewNotes                    = @parameter_04
                                        , @idaraID_FK                     = @idaraID
                                        , @entryData                      = @entrydata
                                        , @hostName                       = @hostName
                                        , @performerUserID                = @entrydata;
                        END
                        ELSE IF @ActionType = ''FINALIZE_QUALITY_REVIEW''
                        BEGIN
                                INSERT INTO @Result(IsSuccessful, Message_)
                                EXEC [Tickets].[TicketSP]
                                            @Action                         = @ActionType
                                        , @ticketID                       = @parameter_01
                                        , @reviewNotes                    = @parameter_02
                                        , @idaraID_FK                     = @idaraID
                                        , @entryData                      = @entrydata
                                        , @hostName                       = @hostName
                                        , @performerUserID                = @entrydata;
                        END
                        ELSE IF @ActionType = ''UPLOAD_ATTACHMENT''
                        BEGIN
                                INSERT INTO @Result(IsSuccessful, Message_)
                                EXEC [Tickets].[TicketSP]
                                            @Action                         = @ActionType
                                        , @ticketID                       = @parameter_01
                                        , @fileName                       = @parameter_02
                                        , @storedFileName                 = @parameter_03
                                        , @filePath                       = @parameter_04
                                        , @fileSizeBytes                  = @parameter_05
                                        , @contentType                    = @parameter_06
                                        , @attachmentType                 = @parameter_07
                                        , @idaraID_FK                     = @idaraID
                                        , @entryData                      = @entrydata
                                        , @hostName                       = @hostName
                                        , @performerUserID                = @entrydata;
                        END
                        ELSE
                        BEGIN
                                SET @ok = 0;
                                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                                GOTO Finish;
                        END

            SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
            GOTO Finish;
        END

                ----------------------------------------------------------------
                -- Tickets: TicketAdmin (settings tabs, services, arbitration decisions)
                -- ActionType = permission name (INSERTTICKETCLASS, INSERTSERVICE, DECIDE_ARBITRATION ...).
                -- TicketAdminSP / ServiceSP use INSERT_xxx action names, so the ''_'' is added back
                -- only when calling them, after the standard permission check.
                ----------------------------------------------------------------
                ELSE IF @pageName_ = ''TicketAdmin''
                BEGIN
                        IF (
                                SELECT COUNT(*) FROM dbo.V_GetListUserPermission v
                                WHERE v.userID = @entrydata
                                    AND v.menuName_E = @pageName_
                                    AND v.permissionTypeName_E = @ActionType
                        ) <= 0
                        BEGIN
                                SET @ok = 0;
                                SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
                                GOTO Finish;
                        END

                        DELETE FROM @Result;

                        IF @ActionType = ''DECIDE_ARBITRATION''
                        BEGIN
                                INSERT INTO @Result(IsSuccessful, Message_)
                                EXEC [Tickets].[TicketSP]
                                          @Action                 = @ActionType
                                        , @arbitrationCaseID      = @parameter_01
                                        , @decisionType           = @parameter_02
                                        , @decisionTargetDSDID_FK = @parameter_03
                                        , @decisionNotes          = @parameter_04
                                        , @idaraID_FK             = @idaraID
                                        , @entryData              = @entrydata
                                        , @hostName               = @hostName
                                        , @performerUserID        = @entrydata;
                        END
                        ELSE IF @ActionType = ''CANCEL_ARBITRATION''
                        BEGIN
                                INSERT INTO @Result(IsSuccessful, Message_)
                                EXEC [Tickets].[TicketSP]
                                          @Action                 = @ActionType
                                        , @arbitrationCaseID      = @parameter_01
                                        , @decisionNotes          = @parameter_02
                                        , @idaraID_FK             = @idaraID
                                        , @entryData              = @entrydata
                                        , @hostName               = @hostName
                                        , @performerUserID        = @entrydata;
                        END
                        ELSE IF @ActionType IN (''INSERTSERVICE'', ''UPDATESERVICE'', ''DELETESERVICE'')
                        BEGIN
                                -- Responsible unit chosen in the service form: section (p13), else branch (p12), else department (p11).
                                DECLARE @ServiceTargetDSDID INT = COALESCE(
                                      TRY_CAST(NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(@parameter_13)), N''''), N''-99999''), N''-1'') AS INT)
                                    , TRY_CAST(NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(@parameter_12)), N''''), N''-99999''), N''-1'') AS INT)
                                    , TRY_CAST(NULLIF(NULLIF(NULLIF(LTRIM(RTRIM(@parameter_11)), N''''), N''-99999''), N''-1'') AS INT));
                                DECLARE @ServiceSpAction NVARCHAR(50) = STUFF(@ActionType, 7, 0, N''_''); -- INSERTSERVICE -> INSERT_SERVICE

                                IF @ActionType = ''DELETESERVICE''
                                BEGIN
                                        INSERT INTO @Result(IsSuccessful, Message_)
                                        EXEC [Tickets].[ServiceSP]
                                                  @Action     = @ServiceSpAction
                                                , @idaraID_FK = @idaraID
                                                , @serviceID  = @parameter_01
                                                , @entryData  = @entrydata
                                                , @hostName   = @hostName;
                                END
                                ELSE IF @ActionType = ''INSERTSERVICE''
                                BEGIN
                                        INSERT INTO @Result(IsSuccessful, Message_)
                                        EXEC [Tickets].[ServiceSP]
                                                  @Action                = @ServiceSpAction
                                                , @idaraID_FK            = @idaraID
                                                , @serviceCode           = @parameter_02
                                                , @serviceName_A         = @parameter_03
                                                , @serviceName_E         = @parameter_04
                                                , @serviceDesc           = @parameter_05
                                                , @ticketClassID_FK      = @parameter_06
                                                , @defaultPriorityID_FK  = @parameter_07
                                                , @requiresLocation      = @parameter_08
                                                , @allowsChildTickets    = @parameter_09
                                                , @requiresQualityReview = @parameter_10
                                                , @targetDSDID_FK        = @ServiceTargetDSDID
                                                , @entryData             = @entrydata
                                                , @hostName              = @hostName;
                                END
                                ELSE
                                BEGIN
                                        INSERT INTO @Result(IsSuccessful, Message_)
                                        EXEC [Tickets].[ServiceSP]
                                                  @Action                = @ServiceSpAction
                                                , @idaraID_FK            = @idaraID
                                                , @serviceID             = @parameter_01
                                                , @serviceCode           = @parameter_02
                                                , @serviceName_A         = @parameter_03
                                                , @serviceName_E         = @parameter_04
                                                , @serviceDesc           = @parameter_05
                                                , @ticketClassID_FK      = @parameter_06
                                                , @defaultPriorityID_FK  = @parameter_07
                                                , @requiresLocation      = @parameter_08
                                                , @allowsChildTickets    = @parameter_09
                                                , @requiresQualityReview = @parameter_10
                                                , @targetDSDID_FK        = @ServiceTargetDSDID
                                                , @entryData             = @entrydata
                                                , @hostName              = @hostName;
                                END
                        END
                        ELSE IF @ActionType IN (
                                  ''INSERTTICKETCLASS'', ''UPDATETICKETCLASS'', ''DELETETICKETCLASS''
                                , ''INSERTPRIORITY'', ''UPDATEPRIORITY'', ''DELETEPRIORITY''
                                , ''INSERTTICKETSTATUS'', ''UPDATETICKETSTATUS'', ''DELETETICKETSTATUS''
                                , ''INSERTPAUSEREASON'', ''UPDATEPAUSEREASON'', ''DELETEPAUSEREASON''
                                , ''INSERTARBITRATIONREASON'', ''UPDATEARBITRATIONREASON'', ''DELETEARBITRATIONREASON''
                                , ''INSERTQUALITYREVIEWRESULT'', ''UPDATEQUALITYREVIEWRESULT'', ''DELETEQUALITYREVIEWRESULT'')
                        BEGIN
                                DECLARE @AdminSpAction NVARCHAR(50) = STUFF(@ActionType, 7, 0, N''_''); -- INSERTTICKETCLASS -> INSERT_TICKETCLASS

                                INSERT INTO @Result(IsSuccessful, Message_)
                                EXEC [Tickets].[TicketAdminSP]
                                          @Action      = @AdminSpAction
                                        , @recordID    = @parameter_01
                                        , @code        = @parameter_02
                                        , @name_A      = @parameter_03
                                        , @name_E      = @parameter_04
                                        , @desc        = @parameter_05
                                        , @level       = @parameter_06
                                        , @idaraID_FK  = @idaraID
                                        , @entryData   = @entrydata
                                        , @hostName    = @hostName;
                        END
                        ELSE
                        BEGIN
                                SET @ok = 0;
                                SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
                                GOTO Finish;
                        END

                        SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
                        GOTO Finish;
                END



----------------------------------------------------------------
          --العربات 
----------------------------------------------------------------
        ----------------------------------------------------------------
-- Custody_Close
----------------------------------------------------------------
ELSE IF @pageName_ = ''Custody_Close''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[Custody_Close_SP]
              @vehicleWithUsersID = @parameter_01
            , @endDate            = @parameter_02
            , @note               = @parameter_03
            , @entryData          = @entrydata
            , @hostName           = @hostName
            , @idaraID_FK         = @idaraID;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- Custody_Create
----------------------------------------------------------------
ELSE IF @pageName_ = ''Custody_Create''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    DECLARE @Result_CustodyCreate TABLE
    (
          IsSuccessful       INT
        , Message_           NVARCHAR(4000)
        , vehicleWithUsersID INT
    );

    IF @ActionType = ''INSERT''
    BEGIN
        INSERT INTO @Result_CustodyCreate(IsSuccessful, Message_, vehicleWithUsersID)
        EXEC [VIC].[Custody_Create_SP]
              @chassisNumber = @parameter_01
            , @userID_FK      = @parameter_02
            , @startDate      = @parameter_03
            , @note           = @parameter_04
            , @entryData      = @entrydata
            , @hostName       = @hostName
            , @idaraID_FK     = @idaraID;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result_CustodyCreate;
    GOTO Finish;
END

----------------------------------------------------------------
-- Custody_Transfer
----------------------------------------------------------------
ELSE IF @pageName_ = ''Custody_Transfer''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    DECLARE @Result_CustodyTransfer TABLE
    (
          IsSuccessful             INT
        , Message_                 NVARCHAR(4000)
        , ClosedVehicleWithUsersID INT
        , NewVehicleWithUsersID    INT
    );

    IF @ActionType = ''INSERT''
    BEGIN
        INSERT INTO @Result_CustodyTransfer(IsSuccessful, Message_, ClosedVehicleWithUsersID, NewVehicleWithUsersID)
        EXEC [VIC].[Custody_Transfer_SP]
              @chassisNumber = @parameter_01
            , @toUserID_FK    = @parameter_02
            , @transferDate   = @parameter_03
            , @note           = @parameter_04
            , @entryData      = @entrydata
            , @hostName       = @hostName
            , @idaraID_FK     = @idaraID;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result_CustodyTransfer;
    GOTO Finish;
END

----------------------------------------------------------------
-- Handover_Create
----------------------------------------------------------------
ELSE IF @pageName_ = ''Handover_Create''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''INSERT''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[Handover_Create_SP]
              @requestID      = @parameter_01
            , @handoverTypeID = @parameter_02
            , @handoverDate   = @parameter_03
            , @note           = @parameter_04
            , @idaraID_FK     = @idaraID
            , @entryData      = @entrydata
            , @hostName       = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- HandoverType
----------------------------------------------------------------
ELSE IF @pageName_ = ''HandoverType''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''INSERT''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[HandoverType_Upsert_SP]
              @handoverTypeID     = NULL
            , @handoverTypeName_A = @parameter_01
            , @handoverTypeName_E = @parameter_02
            , @active             = @parameter_03
            , @entryData          = @entrydata
            , @hostName           = @hostName;
    END
    ELSE IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[HandoverType_Upsert_SP]
              @handoverTypeID     = @parameter_01
            , @handoverTypeName_A = @parameter_02
            , @handoverTypeName_E = @parameter_03
            , @active             = @parameter_04
            , @entryData          = @entrydata
            , @hostName           = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- MaintenanceDetails_Delete
----------------------------------------------------------------
ELSE IF @pageName_ = ''MaintenanceDetails_Delete''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''DELETE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[MaintenanceDetails_Delete_SP]
              @maintDetailesID = @parameter_01
            , @idaraID_FK      = @idaraID
            , @entryData       = @entrydata
            , @hostName        = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- MaintenanceTemplate_Delete
----------------------------------------------------------------
ELSE IF @pageName_ = ''MaintenanceTemplate_Delete''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''DELETE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[MaintenanceTemplate_Delete_SP]
              @TemplateID = @parameter_01
            , @entryData  = @entrydata
            , @hostName   = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END
----------------------------------------------------------------
-- MaintenanceTemplate_Upsert
----------------------------------------------------------------
ELSE IF @pageName_ = ''MaintenanceTemplate_Upsert''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''INSERT''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[MaintenanceTemplate_Upsert_SP]
              @TemplateID        = NULL
            , @MaintOrdTypeID_FK = @parameter_01
            , @typesID_FK        = @parameter_02
            , @TemplateOrder     = @parameter_03
            , @active            = @parameter_04
            , @entryData         = @entrydata
            , @hostName          = @hostName;
    END
    ELSE IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[MaintenanceTemplate_Upsert_SP]
              @TemplateID        = @parameter_01
            , @MaintOrdTypeID_FK = @parameter_02
            , @typesID_FK        = @parameter_03
            , @TemplateOrder     = @parameter_04
            , @active            = @parameter_05
            , @entryData         = @entrydata
            , @hostName          = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- MaintenanceDetails_Upsert
----------------------------------------------------------------
ELSE IF @pageName_ = ''MaintenanceDetails_Upsert''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''INSERT''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[MaintenanceDetails_Upsert_SP]
              @maintDetailesID  = NULL
            , @maintOrdID       = @parameter_01
            , @typesID          = @parameter_02
            , @supportID        = @parameter_03
            , @checkStatus      = @parameter_04
            , @actionState      = @parameter_05
            , @correctiveAction = @parameter_06
            , @fsn              = @parameter_07
            , @maintLevel       = @parameter_08
            , @currentDate      = @parameter_09
            , @notes            = @parameter_10
            , @idaraID_FK       = @idaraID
            , @entryData        = @entrydata
            , @hostName         = @hostName;
    END
    ELSE IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[MaintenanceDetails_Upsert_SP]
              @maintDetailesID  = @parameter_01
            , @maintOrdID       = @parameter_02
            , @typesID          = @parameter_03
            , @supportID        = @parameter_04
            , @checkStatus      = @parameter_05
            , @actionState      = @parameter_06
            , @correctiveAction = @parameter_07
            , @fsn              = @parameter_08
            , @maintLevel       = @parameter_09
            , @currentDate      = @parameter_10
            , @notes            = @parameter_11
            , @idaraID_FK       = @idaraID
            , @entryData        = @entrydata
            , @hostName         = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- MaintenanceOrder_Close
----------------------------------------------------------------
ELSE IF @pageName_ = ''MaintenanceOrder_Close''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[MaintenanceOrder_Close_SP]
              @maintOrdID = @parameter_01
            , @endDate    = @parameter_02
            , @idaraID_FK = @idaraID
            , @entryData  = @entrydata
            , @hostName   = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- MaintenanceOrder_Upsert
----------------------------------------------------------------
ELSE IF @pageName_ = ''MaintenanceOrder_Upsert''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''INSERT''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[MaintenanceOrder_Upsert_SP]
              @maintOrdID     = NULL
            , @maintOrdTypeID = @parameter_01
            , @chassisNumber  = @parameter_02
            , @startDate      = @parameter_03
            , @endDate        = @parameter_04
            , @desc           = @parameter_05
            , @active         = @parameter_06
            , @idaraID_FK     = @idaraID
            , @entryData      = @entrydata
            , @hostName       = @hostName;
    END
    ELSE IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[MaintenanceOrder_Upsert_SP]
              @maintOrdID     = @parameter_01
            , @maintOrdTypeID = @parameter_02
            , @chassisNumber  = @parameter_03
            , @startDate      = @parameter_04
            , @endDate        = @parameter_05
            , @desc           = @parameter_06
            , @active         = @parameter_07
            , @idaraID_FK     = @idaraID
            , @entryData      = @entrydata
            , @hostName       = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END
----------------------------------------------------------------
-- MaintenancePlan_AutoGenerate
----------------------------------------------------------------
ELSE IF @pageName_ = ''MaintenancePlan_AutoGenerate''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''INSERT''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[MaintenancePlan_AutoGenerate_SP]
              @idaraID_FK = @idaraID
            , @entryData  = @entrydata
            , @hostName   = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END
----------------------------------------------------------------
-- MaintenancePlan_SetActive
----------------------------------------------------------------
ELSE IF @pageName_ = ''MaintenancePlan_SetActive''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[MaintenancePlan_SetActive_SP]
              @planID      = @parameter_01
            , @active      = @parameter_02
            , @idaraID_FK  = @idaraID
            , @entryData   = @entrydata
            , @hostName    = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END
----------------------------------------------------------------
-- MaintenancePlan_Upsert
----------------------------------------------------------------
ELSE IF @pageName_ = ''MaintenancePlan_Upsert''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''INSERT''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[MaintenancePlan_Upsert_SP]
              @planID        = NULL
            , @chassisNumber = @parameter_01
            , @periodMonths  = @parameter_02
            , @nextDueDate   = @parameter_03
            , @active        = @parameter_04
            , @idaraID_FK    = @idaraID
            , @entryData     = @entrydata
            , @hostName      = @hostName;
    END
    ELSE IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[MaintenancePlan_Upsert_SP]
              @planID        = @parameter_01
            , @chassisNumber = @parameter_02
            , @periodMonths  = @parameter_03
            , @nextDueDate   = @parameter_04
            , @active        = @parameter_05
            , @idaraID_FK    = @idaraID
            , @entryData     = @entrydata
            , @hostName      = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- Scrap_Action
----------------------------------------------------------------
ELSE IF @pageName_ = ''Scrap_Action''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType IN (''APPROVE'', ''CANCEL'')
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[Scrap_Action_SP]
              @Action         = @ActionType
            , @ScrapID        = @parameter_01
            , @idaraID_FK     = @idaraID
            , @actionByUserID = @parameter_02
            , @actionNote     = @parameter_03
            , @entryData      = @entrydata
            , @hostName       = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- Scrap_Upsert
----------------------------------------------------------------
ELSE IF @pageName_ = ''Scrap_Upsert''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DECLARE @Result_ScrapUpsert TABLE
    (
          IsSuccessful INT
        , Message_     NVARCHAR(4000)
        , ScrapID      BIGINT
    );

    IF @ActionType = ''INSERT''
    BEGIN
        INSERT INTO @Result_ScrapUpsert(IsSuccessful, Message_, ScrapID)
        EXEC [VIC].[Scrap_Upsert_SP]
              @ScrapID        = NULL
            , @chassisNumber  = @parameter_01
            , @idaraID_FK     = @idaraID
            , @ScrapDate      = @parameter_02
            , @ScrapTypeID_FK = @parameter_03
            , @RefNo          = @parameter_04
            , @Reason         = @parameter_05
            , @Note           = @parameter_06
            , @Notes          = @parameter_07
            , @entryData      = @entrydata
            , @hostName       = @hostName;
    END
    ELSE IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result_ScrapUpsert(IsSuccessful, Message_, ScrapID)
        EXEC [VIC].[Scrap_Upsert_SP]
              @ScrapID        = @parameter_01
            , @chassisNumber  = @parameter_02
            , @idaraID_FK     = @idaraID
            , @ScrapDate      = @parameter_03
            , @ScrapTypeID_FK = @parameter_04
            , @RefNo          = @parameter_05
            , @Reason         = @parameter_06
            , @Note           = @parameter_07
            , @Notes          = @parameter_08
            , @entryData      = @entrydata
            , @hostName       = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_
    FROM @Result_ScrapUpsert;

    GOTO Finish;
END


----------------------------------------------------------------
-- TransferRequest_Approve
----------------------------------------------------------------
ELSE IF @pageName_ = ''TransferRequest_Approve''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[TransferRequest_Approve_SP]
              @requestID  = @parameter_01
            , @actionBy   = @parameter_02
            , @note       = @parameter_03
            , @hostName   = @hostName
            , @idaraID_FK = @idaraID;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- TransferRequest_Cancel
----------------------------------------------------------------
ELSE IF @pageName_ = ''TransferRequest_Cancel''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''DELETE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[TransferRequest_Cancel_SP]
              @requestID  = @parameter_01
            , @actionBy   = @parameter_02
            , @note       = @parameter_03
            , @hostName   = @hostName
            , @idaraID_FK = @idaraID;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- TransferRequest_Close
----------------------------------------------------------------
ELSE IF @pageName_ = ''TransferRequest_Close''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''CLOSE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[TransferRequest_Close_SP]
              @requestID  = @parameter_01
            , @actionBy   = @parameter_02
            , @note       = @parameter_03
            , @hostName   = @hostName
            , @idaraID_FK = @idaraID;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- TransferRequest_Create
----------------------------------------------------------------
----------------------------------------------------------------
-- TransferRequest_Create
----------------------------------------------------------------
ELSE IF @pageName_ = ''TransferRequest_Create''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    DECLARE @Result_TransferRequest_Create TABLE
    (
          IsSuccessful INT
        , Message_     NVARCHAR(4000)
        , RequestID    INT
    );

    IF @ActionType = ''INSERT''
    BEGIN
        INSERT INTO @Result_TransferRequest_Create(IsSuccessful, Message_, RequestID)
        EXEC [VIC].[TransferRequest_Create_SP]
              @requestTypeID = @parameter_01
            , @chassisNumber = @parameter_02
            , @fromUserID    = @parameter_03
            , @toUserID      = @parameter_04
            , @deptID        = @parameter_05
            , @createByUser  = @parameter_06
            , @note          = @parameter_07
            , @idaraID_FK    = @idaraID
            , @entryData     = @entrydata
            , @hostName      = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result_TransferRequest_Create;
    GOTO Finish;
END

----------------------------------------------------------------
-- TransferRequest_Execute
----------------------------------------------------------------
ELSE IF @pageName_ = ''TransferRequest_Execute''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    DECLARE @Result_TransferRequest_Execute TABLE
    (
          IsSuccessful       INT
        , Message_           NVARCHAR(4000)
        , vehicleWithUsersID INT
    );

    IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result_TransferRequest_Execute(IsSuccessful, Message_, vehicleWithUsersID)
        EXEC [VIC].[TransferRequest_Execute_SP]
              @requestID  = @parameter_01
            , @entryData  = @entrydata
            , @hostName   = @hostName
            , @idaraID_FK = @idaraID
            , @note       = @parameter_02;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result_TransferRequest_Execute;
    GOTO Finish;
END

----------------------------------------------------------------
-- TransferRequest_Reject
----------------------------------------------------------------
ELSE IF @pageName_ = ''TransferRequest_Reject''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[TransferRequest_Reject_SP]
              @requestID  = @parameter_01
            , @actionBy   = @parameter_02
            , @note       = @parameter_03
            , @hostName   = @hostName
            , @idaraID_FK = @idaraID;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- TransferRequestType
----------------------------------------------------------------
ELSE IF @pageName_ = ''TransferRequestType''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''INSERT''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[TransferRequestType_Upsert_SP]
              @vehicleTransferRequestTypeID = NULL
            , @nameA                        = @parameter_01
            , @nameE                        = @parameter_02
            , @active                       = @parameter_03;
    END
    ELSE IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[TransferRequestType_Upsert_SP]
              @vehicleTransferRequestTypeID = @parameter_01
            , @nameA                        = @parameter_02
            , @nameE                        = @parameter_03
            , @active                       = @parameter_04;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- TypesRoot_Upsert
----------------------------------------------------------------
ELSE IF @pageName_ = ''TypesRoot_Upsert''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''INSERT''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[TypesRoot_Upsert_SP]
              @typesID            = NULL
            , @typesName_A        = @parameter_01
            , @typesName_E        = @parameter_02
            , @typesDesc          = @parameter_03
            , @typesActive        = @parameter_04
            , @typesStartDate     = @parameter_05
            , @typesEndDate       = @parameter_06
            , @typesRoot_ParentID = @parameter_07
            , @entryData          = @entrydata
            , @hostName           = @hostName;
    END
    ELSE IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[TypesRoot_Upsert_SP]
              @typesID            = @parameter_01
            , @typesName_A        = @parameter_02
            , @typesName_E        = @parameter_03
            , @typesDesc          = @parameter_04
            , @typesActive        = @parameter_05
            , @typesStartDate     = @parameter_06
            , @typesEndDate       = @parameter_07
            , @typesRoot_ParentID = @parameter_08
            , @entryData          = @entrydata
            , @hostName           = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- Vehicle_Upsert
----------------------------------------------------------------
ELSE IF @pageName_ = ''Vehicle_Upsert''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    -- ملاحظة: VIC.Vehicle_Upsert_SP يرجّع 3 أعمدة (IsSuccessful, Message_, chassisNumber)
    DECLARE @Result_VehicleUpsert TABLE
    (
          IsSuccessful  INT
        , Message_      NVARCHAR(4000)
        , chassisNumber NVARCHAR(100)
    );

    IF @ActionType = ''INSERT''
    BEGIN
        INSERT INTO @Result_VehicleUpsert(IsSuccessful, Message_, chassisNumber)
        EXEC [VIC].[Vehicle_Upsert_SP]
              @UsersID               = @entrydata
            , @MenuLink              = NULL
            , @SkipPermission        = 1
            , @chassisNumber         = @parameter_01
            , @ownerID_FK            = @parameter_02
            , @ManufacturerNameID_FK = @parameter_03
            , @vehicleModelID_FK     = @parameter_04
            , @vehicleClassID_FK     = @parameter_05
            , @TypeOfUseID_FK        = @parameter_06
            , @vehicleColorID_FK     = @parameter_07
            , @countryMadeID_FK      = @parameter_08
            , @regstritionTypeID_FK  = @parameter_09
            , @regionID_FK           = @parameter_10
            , @fuelTypeID_FK         = @parameter_11
            , @vehicleTypeID_FK      = @parameter_12
            , @yearModel             = @parameter_13
            , @capacity              = @parameter_14
            , @serialNumber          = @parameter_15
            , @plateLetters          = @parameter_16
            , @plateNumbers          = @parameter_17
            , @armyNumber            = @parameter_18
            , @vehicleNote           = @parameter_19
            , @idaraID_FK            = @idaraID
            , @entryData             = @entrydata
            , @hostName              = @hostName;
    END
    ELSE IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result_VehicleUpsert(IsSuccessful, Message_, chassisNumber)
        EXEC [VIC].[Vehicle_Upsert_SP]
              @UsersID               = @entrydata
            , @MenuLink              = NULL
            , @SkipPermission        = 1
            , @chassisNumber         = @parameter_01
            , @ownerID_FK            = @parameter_02
            , @ManufacturerNameID_FK = @parameter_03
            , @vehicleModelID_FK     = @parameter_04
            , @vehicleClassID_FK     = @parameter_05
            , @TypeOfUseID_FK        = @parameter_06
            , @vehicleColorID_FK     = @parameter_07
            , @countryMadeID_FK      = @parameter_08
            , @regstritionTypeID_FK  = @parameter_09
            , @regionID_FK           = @parameter_10
            , @fuelTypeID_FK         = @parameter_11
            , @vehicleTypeID_FK      = @parameter_12
            , @yearModel             = @parameter_13
            , @capacity              = @parameter_14
            , @serialNumber          = @parameter_15
            , @plateLetters          = @parameter_16
            , @plateNumbers          = @parameter_17
            , @armyNumber            = @parameter_18
            , @vehicleNote           = @parameter_19
            , @idaraID_FK            = @idaraID
            , @entryData             = @entrydata
            , @hostName              = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result_VehicleUpsert;
    GOTO Finish;
END

----------------------------------------------------------------
-- VehicleDocument_Upsert
----------------------------------------------------------------
ELSE IF @pageName_ = ''VehicleDocument_Upsert''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    -- ملاحظة: VIC.VehicleDocument_Upsert_SP يرجّع 3 أعمدة (IsSuccessful, Message_, vehicleDocumentID)
    DECLARE @Result_VehicleDocument TABLE
    (
          IsSuccessful      INT
        , Message_          NVARCHAR(4000)
        , vehicleDocumentID INT
    );

    IF @ActionType = ''INSERT''
    BEGIN
        INSERT INTO @Result_VehicleDocument(IsSuccessful, Message_, vehicleDocumentID)
        EXEC [VIC].[VehicleDocument_Upsert_SP]
              @vehicleDocumentID     = NULL
            , @chassisNumber         = @parameter_01
            , @vehicleDocumentTypeID = @parameter_02
            , @vehicleDocumentNo     = @parameter_03
            , @StartDate             = @parameter_04
            , @EndDate               = @parameter_05
            , @idaraID_FK            = @idaraID
            , @entryData             = @entrydata
            , @hostName              = @hostName;
    END
    ELSE IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result_VehicleDocument(IsSuccessful, Message_, vehicleDocumentID)
        EXEC [VIC].[VehicleDocument_Upsert_SP]
              @vehicleDocumentID     = @parameter_01
            , @chassisNumber         = @parameter_02
            , @vehicleDocumentTypeID = @parameter_03
            , @vehicleDocumentNo     = @parameter_04
            , @StartDate             = @parameter_05
            , @EndDate               = @parameter_06
            , @idaraID_FK            = @idaraID
            , @entryData             = @entrydata
            , @hostName              = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result_VehicleDocument;
    GOTO Finish;
END

----------------------------------------------------------------
-- VehicleDocumentType_Upsert
----------------------------------------------------------------
ELSE IF @pageName_ = ''VehicleDocumentType_Upsert''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    -- ملاحظة: VIC.VehicleDocumentType_Upsert_SP يرجّع 3 أعمدة (IsSuccessful, Message_, vehicleDocumentTypeID)
    DECLARE @Result_VehicleDocumentType TABLE
    (
          IsSuccessful           INT
        , Message_               NVARCHAR(4000)
        , vehicleDocumentTypeID  INT
    );

    IF @ActionType = ''INSERT''
    BEGIN
        INSERT INTO @Result_VehicleDocumentType(IsSuccessful, Message_, vehicleDocumentTypeID)
        EXEC [VIC].[VehicleDocumentType_Upsert_SP]
              @vehicleDocumentTypeID = NULL
            , @NameA                 = @parameter_01
            , @NameE                 = @parameter_02
            , @Active                = @parameter_03
            , @entryData             = @entrydata
            , @hostName              = @hostName;
    END
    ELSE IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result_VehicleDocumentType(IsSuccessful, Message_, vehicleDocumentTypeID)
        EXEC [VIC].[VehicleDocumentType_Upsert_SP]
              @vehicleDocumentTypeID = @parameter_01
            , @NameA                 = @parameter_02
            , @NameE                 = @parameter_03
            , @Active                = @parameter_04
            , @entryData             = @entrydata
            , @hostName              = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result_VehicleDocumentType;
    GOTO Finish;
END

----------------------------------------------------------------
-- VehicleInsurance_SetActive
----------------------------------------------------------------
ELSE IF @pageName_ = ''VehicleInsurance_SetActive''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''SETACTIVE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[VehicleInsurance_SetActive_SP]
              @VehicleInsuranceID = @parameter_01
            , @active             = @parameter_02
            , @idaraID_FK          = @idaraID
            , @entryData           = @entrydata
            , @hostName            = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- VehicleInsurance_Upsert
----------------------------------------------------------------
ELSE IF @pageName_ = ''VehicleInsurance_Upsert''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''UPSERT''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[VehicleInsurance_Upsert_SP]
              @VehicleInsuranceID = @parameter_01
            , @chassisNumber      = @parameter_02
            , @OperationTypeID    = @parameter_03
            , @InsuranceTypeID    = @parameter_04
            , @Source             = @parameter_05
            , @StartInsurance     = @parameter_06
            , @EndInsurance       = @parameter_07
            , @Amount             = @parameter_08
            , @Note               = @parameter_09
            , @active             = @parameter_10
            , @idaraID_FK          = @idaraID
            , @entryData           = @entrydata
            , @hostName            = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- VehicleScrap_Approve
----------------------------------------------------------------
ELSE IF @pageName_ = ''VehicleScrap_Approve''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''APPROVE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[VehicleScrap_Approve_SP]
              @ScrapID          = @parameter_01
            , @ApprovedByUserID = @parameter_02
            , @ApprovedDate     = @parameter_03
            , @entryData        = @entrydata
            , @hostName         = @hostName
            , @idaraID_FK        = @idaraID;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END

----------------------------------------------------------------
-- Violation_SetPayment
----------------------------------------------------------------
ELSE IF @pageName_ = ''Violation_SetPayment''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''PAYMENT''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[Violation_SetPayment_SP]
              @violationID  = @parameter_01
            , @PaymentDate  = @parameter_02
            , @entryPayment = @entrydata
            , @hostName     = @hostName
            , @idaraID_FK   = @idaraID;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1
          @ok  = IsSuccessful
        , @msg = Message_
    FROM @Result;

    GOTO Finish;
END
----------------------------------------------------------------
-- Violation_Upsert
----------------------------------------------------------------
ELSE IF @pageName_ = ''Violation_Upsert''
BEGIN
    IF (
        SELECT COUNT(*)
        FROM DATACORE.dbo.V_GetListUserPermission v
        WHERE v.userID = @entrydata
          AND v.menuName_E = @pageName_
          AND v.permissionTypeName_E = @ActionType
    ) <= 0
    BEGIN
        SET @ok = 0;
        SET @msg = N''عفوا لاتملك صلاحية لهذه العملية'';
        GOTO Finish;
    END

    DELETE FROM @Result;

    IF @ActionType = ''INSERT''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[Violation_Upsert_SP]
              @violationID       = NULL
            , @violationTypeID   = @parameter_01
            , @chassisNumber     = @parameter_02
            , @violationDate     = @parameter_03
            , @violationPrice    = @parameter_04
            , @violationLocation = @parameter_05
            , @idaraID_FK        = @idaraID
            , @entryData         = @entrydata
            , @hostName          = @hostName;
    END
    ELSE IF @ActionType = ''UPDATE''
    BEGIN
        INSERT INTO @Result(IsSuccessful, Message_)
        EXEC [VIC].[Violation_Upsert_SP]
              @violationID       = @parameter_01
            , @violationTypeID   = @parameter_02
            , @chassisNumber     = @parameter_03
            , @violationDate     = @parameter_04
            , @violationPrice    = @parameter_05
            , @violationLocation = @parameter_06
            , @idaraID_FK        = @idaraID
            , @entryData         = @entrydata
            , @hostName          = @hostName;
    END
    ELSE
    BEGIN
        SET @ok = 0;
        SET @msg = N''نوع العملية المطلوبة غير معروف. ActionType'';
        GOTO Finish;
    END

    SELECT TOP 1 @ok = IsSuccessful, @msg = Message_ FROM @Result;
    GOTO Finish;
END
















        ----------------------------------------------------------------
        -- DO NOT TOUCH BELOW THIS LINE
        ----------------------------------------------------------------



         ----------------------------------------------------------------
        -- DO NOT TOUCH
        ----------------------------------------------------------------

         
        ELSE
        BEGIN
            SET @ok = 0;
            SET @msg = N''الصفحة المرسلة مقيدة. PageName'';
            GOTO Finish;
        END

Finish:
        IF ISNULL(@ok,0) = 0
        BEGIN
            IF @tc = 0 AND XACT_STATE() = 1 ROLLBACK;
            SELECT 0 AS IsSuccessful, ISNULL(@msg, N''فشل تنفيذ العملية'') AS Message_;
            RETURN;
        END

        IF @tc = 0 AND XACT_STATE() = 1 COMMIT;

        IF @SendNotif = 1
        BEGIN
            BEGIN TRY
                EXEC dbo.Notifications_Create
                      @Title             = @NotifTitle
                    , @Body              = @NotifBody
                    , @Url               = @NotifUrl
                    , @StartDate         = @NotifStartDate
                    , @EndDate           = @NotifEndDate
                    , @UserID            = @NotifUserID
                    , @DistributorID     = @NotifDistributorID
                    , @RoleID            = @NotifRoleID
                    , @DsdID             = @NotifDsdID
                    , @PermissionTypeID  = @NotifPermissionTypeID
                    , @PermissionTypeIDs = @NotifPermissionTypeIDs
                    , @IdaraID           = @NotifIdaraID
                    , @MenuID            = @NotifMenuID
                    , @entryData         = @entrydata
                    , @hostName          = @hostName;
            END TRY
            BEGIN CATCH
            --    SELECT 0 AS IsSuccessful, ISNULL(@msg, N''فشل تنفيذ الاشعار'') AS Message_;
            --RETURN;
                -- تجاهل فشل الإشعار
            END CATCH
        END

        SELECT 1 AS IsSuccessful, @msg AS Message_;
        RETURN;

    END TRY
    BEGIN CATCH
        DECLARE @ErrMsg NVARCHAR(4000) = ERROR_MESSAGE();
        DECLARE @ErrNumber INT = ERROR_NUMBER();
        DECLARE @ErrSeverity INT = ERROR_SEVERITY();
        DECLARE @ErrState INT = ERROR_STATE();
        DECLARE @IdCatch BIGINT = NULL;

        IF @tc = 0 AND XACT_STATE() <> 0
            ROLLBACK;

        ----------------------------------------------------------------
        -- ✅ أخطاء العميل (Business) لا نسجلها
        -- (أي رقم بين 50001 و 50999)
        ----------------------------------------------------------------
        IF @ErrNumber BETWEEN 50001 AND 50999
        BEGIN
            SELECT 0 AS IsSuccessful, @ErrMsg AS Message_;
            RETURN;
        END

        ----------------------------------------------------------------
        -- ✅ أخطاء برمجية/غير متوقعة: نسجلها ونرجع رمز
        ----------------------------------------------------------------
        BEGIN TRY
            INSERT INTO  dbo.ErrorLog
            (
                  ERROR_MESSAGE_
                , ERROR_SEVERITY_
                , ERROR_STATE_
                , SP_NAME
                , entryData
                , hostName
            )
            VALUES
            (
                  @ErrMsg
                , @ErrSeverity
                , @ErrState
                , N''[dbo].[Masters_CRUD]''
                , @entrydata
                , @hostName
            );

            SET @IdCatch = SCOPE_IDENTITY();
        END TRY
        BEGIN CATCH
            SET @IdCatch = NULL;
        END CATCH

        IF @IdCatch IS NOT NULL
            SELECT 0 AS IsSuccessful,
                   N''حصل خطأ غير معروف رمز الخطأ : '' + CAST(@IdCatch AS NVARCHAR(200)) AS Message_;
        ELSE
            SELECT 0 AS IsSuccessful,
                   N''حصل خطأ غير معروف ولم يتم تسجيله في ErrorLog'' AS Message_;
    END CATCH
END';
 PRINT N'DEFINITION_ACCEPTED: dbo.Masters_CRUD';
 SET @CurrentObject=N'Housing.HousingSwapPreparationSP';
 EXEC sys.sp_refreshsqlmodule N'Housing.HousingSwapPreparationSP';
 PRINT N'METADATA_REFRESH_ACCEPTED: Housing.HousingSwapPreparationSP';
 SET @CurrentObject=N'Housing.HousingSwapMeterReadSP';
 EXEC sys.sp_refreshsqlmodule N'Housing.HousingSwapMeterReadSP';
 PRINT N'METADATA_REFRESH_ACCEPTED: Housing.HousingSwapMeterReadSP';
 SET @CurrentObject=N'Housing.GenerateHousingSwapHistoricalServiceBills';
 EXEC sys.sp_refreshsqlmodule N'Housing.GenerateHousingSwapHistoricalServiceBills';
 PRINT N'METADATA_REFRESH_ACCEPTED: Housing.GenerateHousingSwapHistoricalServiceBills';
 SET @CurrentObject=N'Housing.GenerateHousingSwapServiceBills';
 EXEC sys.sp_refreshsqlmodule N'Housing.GenerateHousingSwapServiceBills';
 PRINT N'METADATA_REFRESH_ACCEPTED: Housing.GenerateHousingSwapServiceBills';
 SET @CurrentObject=N'Housing.PrepareHousingSwapFinancial';
 EXEC sys.sp_refreshsqlmodule N'Housing.PrepareHousingSwapFinancial';
 PRINT N'METADATA_REFRESH_ACCEPTED: Housing.PrepareHousingSwapFinancial';
 SET @CurrentObject=N'Housing.ExecuteHousingSwap';
 EXEC sys.sp_refreshsqlmodule N'Housing.ExecuteHousingSwap';
 PRINT N'METADATA_REFRESH_ACCEPTED: Housing.ExecuteHousingSwap';
 SET @CurrentObject=N'Housing.CancelPreparedHousingSwap';
 EXEC sys.sp_refreshsqlmodule N'Housing.CancelPreparedHousingSwap';
 PRINT N'METADATA_REFRESH_ACCEPTED: Housing.CancelPreparedHousingSwap';
 SET @CurrentObject=N'Housing.HousingSwapRequestDL';
 EXEC sys.sp_refreshsqlmodule N'Housing.HousingSwapRequestDL';
 PRINT N'METADATA_REFRESH_ACCEPTED: Housing.HousingSwapRequestDL';
 SET @CurrentObject=N'dbo.Masters_CRUD';
 EXEC sys.sp_refreshsqlmodule N'dbo.Masters_CRUD';
 PRINT N'METADATA_REFRESH_ACCEPTED: dbo.Masters_CRUD';
 ROLLBACK TRANSACTION;
 SELECT N'PASS_DEFINITION_REFRESH_ONLY' AS Result,DB_NAME() AS TestDatabase,@@TRANCOUNT AS OpenTransactions,N'لم يتم تشغيل الإجراءات أو اختبار منطقها المالي' AS Scope;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 SELECT N'FAIL' AS Result,@CurrentObject AS FailedObject,ERROR_NUMBER() AS ErrorNumber,ERROR_LINE() AS ErrorLine,ERROR_MESSAGE() AS ErrorMessage,@@TRANCOUNT AS OpenTransactions;
 THROW;
END CATCH;
