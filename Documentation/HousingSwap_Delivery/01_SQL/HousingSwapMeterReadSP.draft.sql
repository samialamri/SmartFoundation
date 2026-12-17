-- DRAFT ONLY: page ownership / three action permissions require review.
-- Baseline: organization eb3932bc71caf71161502186da332d0f32a3a8db.
-- Capture only; do not create MeterRead, Bills or BuildingAction here.
-- Financial preparation must materialize approved outgoing reads atomically.
THROW 51000,N'مسودة قراءات التبديل؛ لا تنفذ منفردة.',1;
/*
CREATE PROCEDURE [Housing].[HousingSwapMeterReadSP]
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
        THROW 50001,N'تتطلب العملية معاملة بوابة النظام.',1;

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
    IF @Action IS NULL OR @Action NOT IN(N'INSERTHOUSINGSWAPMETERREAD',N'UPDATEHOUSINGSWAPMETERREAD',N'APPROVEHOUSINGSWAPMETERREAD')
        THROW 50001,N'نوع العملية المطلوبة غير معروف.',1;
    IF @IdaraID IS NULL OR @IdaraID<=0 OR @ActorID IS NULL OR @ActorID<=0
        OR @ActionID IS NULL OR @ActionID<=0 OR @ReservationID IS NULL OR @ReservationID<=0 OR @meterID IS NULL OR @meterID<=0
        OR @RequestRV IS NULL OR @SwapRV IS NULL
        OR ISNULL(DATALENGTH(@RowVersionToken),0)<>36 OR ISNULL(DATALENGTH(@SwapRowVersionToken),0)<>36
        THROW 50001,N'بيانات طلب التبديل غير صحيحة.',1;

    IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UsersDetails ud ON ud.usersID_FK=u.usersID
        WHERE u.usersID=@ActorID AND u.usersActive=1 AND ud.userActive=1 AND ud.IdaraID=@IdaraID)
        THROW 50001,N'المستخدم لا يتبع للإدارة الحالية.',1;
    -- Candidate permissions, no grants or gateway registration in this file.
    IF NOT EXISTS(SELECT 1 FROM dbo.V_GetListUserPermission v
        JOIN dbo.ft_UserPagePermissions(@ActorID,N'HousingSwapRequest') p ON p.permissionTypeName_E=v.permissionTypeName_E
        WHERE v.userID=@ActorID AND v.menuName_E=N'HousingSwapRequest' AND v.permissionTypeName_E=@Action
        AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK=@IdaraID)
        AND CAST(v.permissionStartDate AS DATE)<=CAST(GETDATE() AS DATE)
        AND (v.permissionEndDate IS NULL OR CAST(v.permissionEndDate AS DATE)>CAST(GETDATE() AS DATE)))
        THROW 50001,N'عفوا لاتملك صلاحية لهذه العملية.',1;

    EXEC @LockResult=sys.sp_getapplock @Resource=N'Housing.HousingSwapRequest:Participants',
        @LockMode=N'Exclusive',@LockOwner=N'Transaction',@LockTimeout=10000;
    IF @LockResult<0 THROW 50001,N'تعذر قفل طلب التبديل.',1;
    SELECT @SwapID=s.housingSwapID,@BuildingID=r.buildingDetailsID_FK,@ReservedAt=r.reservedAt
    FROM Housing.HousingSwapRequest q WITH(UPDLOCK,HOLDLOCK)
    JOIN Housing.HousingSwap s WITH(UPDLOCK,HOLDLOCK) ON s.housingSwapRequestID_FK=q.housingSwapRequestID
    JOIN Housing.HousingSwapBuildingReservation r WITH(UPDLOCK,HOLDLOCK) ON r.housingSwapID_FK=s.housingSwapID
    WHERE q.housingSwapRequestID=@ActionID AND q.IdaraID=@IdaraID AND q.IsClosed=0
      AND q.housingSwapRequestStatusID_FK=5 AND q.rowVersion=@RequestRV
      AND s.IdaraID=@IdaraID AND s.IsClosed=0 AND s.housingSwapStatusID_FK=1 AND s.rowVersion=@SwapRV
      AND r.housingSwapBuildingReservationID=@ReservationID AND r.IdaraID=@IdaraID AND r.IsReleased=0;
    IF @SwapID IS NULL THROW 50001,N'الحجز غير صالح أو تغيرت بياناته.',1;
    SET @Now=SYSDATETIME();
    SET @EffectiveDate=CONVERT(DATE,@Now);
    IF @ReservedAt>@Now THROW 50001,N'تاريخ الحجز غير صحيح.',1;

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
    IF @MaxRead IS NULL OR @MaxRead<=0 THROW 50001,N'العداد غير مؤهل أو حده الأعلى غير معرف.',1;
    -- Reject ambiguous active attachments, rather than choose one.
    IF (SELECT COUNT(*) FROM Housing.MeterForBuilding l WITH(UPDLOCK,HOLDLOCK)
        WHERE l.meterID_FK=@meterID AND l.meterForBuildingActive=1
        AND (l.meterForBuildingStartDate IS NULL OR CONVERT(DATE,l.meterForBuildingStartDate)<=@EffectiveDate)
        AND (l.meterForBuildingEndDate IS NULL OR CONVERT(DATE,l.meterForBuildingEndDate)>=@EffectiveDate))<>1
        THROW 50001,N'ارتباط العداد غير فريد.',1;

    SELECT TOP(1) @BaselineID=meterReadID,@BaselineDate=dateOfRead
    FROM Housing.MeterRead WITH(UPDLOCK,HOLDLOCK)
    WHERE meterID_FK=@meterID AND meterReadActive=1
    ORDER BY COALESCE(dateOfRead,entryDate) DESC,meterReadID DESC;
    IF @BaselineID IS NOT NULL AND NOT EXISTS(SELECT 1 FROM Housing.MeterRead
        WHERE meterReadID=@BaselineID AND IdaraID_FK=@IdaraID AND buildingDetailsID=@BuildingID
          AND dateOfRead IS NOT NULL AND dateOfRead<=@Now AND meterReadValue BETWEEN 0 AND @MaxRead)
        THROW 50001,N'القراءة المرجعية غير صالحة؛ يلزم مراجعتها.',1;
    SELECT @ReadID=housingSwapMeterReadID,@CurrentRV=rowVersion,@PriorBaselineID=baselineMeterReadID_FK,
           @PriorValue=meterReadValue,@PriorDate=dateOfRead,@ApprovedAt=approvedAt,
           @ExitReadID=exitMeterReadID_FK,@OccupancyReadID=occupancyMeterReadID_FK
    FROM Housing.HousingSwapMeterRead WITH(UPDLOCK,HOLDLOCK)
    WHERE housingSwapBuildingReservationID_FK=@ReservationID AND meterID_FK=@meterID AND IsActive=1;
    IF @ReadID IS NOT NULL AND NOT EXISTS(SELECT 1 FROM Housing.HousingSwapMeterRead WHERE housingSwapMeterReadID=@ReadID AND IdaraID=@IdaraID)
        THROW 50001,N'نطاق القراءة غير صحيح.',1;

    IF @Action=N'INSERTHOUSINGSWAPMETERREAD'
    BEGIN
        IF @ReadID IS NOT NULL OR NULLIF(@MeterReadRowVersionToken,N'') IS NOT NULL
            THROW 50001,N'توجد قراءة مسجلة مسبقا.',1;
    END
    ELSE
    BEGIN
        IF @ReadID IS NULL OR @ReadRV IS NULL OR ISNULL(DATALENGTH(@MeterReadRowVersionToken),0)<>36 OR @CurrentRV<>@ReadRV
            THROW 50001,N'تغيرت القراءة؛ حدث الصفحة.',1;
        IF @ApprovedAt IS NOT NULL OR @ExitReadID IS NOT NULL OR @OccupancyReadID IS NOT NULL
            THROW 50001,N'لا يمكن تعديل قراءة معتمدة أو مرتبطة.',1;
        IF ISNULL(@PriorBaselineID,-1)<>ISNULL(@BaselineID,-1)
            THROW 50001,N'تغيرت القراءة المرجعية؛ يلزم مراجعة مالية.',1;
    END;

    IF @Action IN(N'INSERTHOUSINGSWAPMETERREAD',N'UPDATEHOUSINGSWAPMETERREAD')
    BEGIN
        IF NULLIF(LTRIM(RTRIM(@NewMeterReadValue)),N'') IS NULL OR @ReadValue IS NULL OR @ReadValue<0 OR @ReadValue>@MaxRead
            THROW 50001,N'يجب إدخال قراءة صحيحة ضمن الحد الأعلى للعداد.',1;
        IF @Action=N'UPDATEHOUSINGSWAPMETERREAD'
        BEGIN
            IF NULLIF(LTRIM(RTRIM(@Notes)),N'') IS NULL THROW 50001,N'سبب تعديل القراءة مطلوب.',1;
            UPDATE Housing.HousingSwapMeterRead
            SET IsActive=0,canceledAt=@Now,canceledBy=@entryData,cancelReason=@Notes
            WHERE housingSwapMeterReadID=@ReadID AND rowVersion=@ReadRV AND IsActive=1 AND approvedAt IS NULL;
            IF @@ROWCOUNT<>1 THROW 50002,N'تعذر حفظ نسخة القراءة السابقة.',1;
        END;
        SELECT @NextVersion=ISNULL(MAX(ReadVersion),0)+1 FROM Housing.HousingSwapMeterRead WITH(UPDLOCK,HOLDLOCK)
        WHERE housingSwapBuildingReservationID_FK=@ReservationID AND meterID_FK=@meterID;
        INSERT Housing.HousingSwapMeterRead(housingSwapBuildingReservationID_FK,meterID_FK,ReadVersion,baselineMeterReadID_FK,meterReadValue,dateOfRead,IdaraID,entryDate,entryData,hostName)
        VALUES(@ReservationID,@meterID,@NextVersion,@BaselineID,@ReadValue,@Now,@IdaraID,@Now,@entryData,@hostName);
        IF @@ROWCOUNT<>1 THROW 50002,N'تعذر تسجيل القراءة.',1;
    END
    ELSE
    BEGIN
        IF @PriorValue IS NULL OR @PriorValue<0 OR @PriorValue>@MaxRead OR @PriorDate<@ReservedAt OR @PriorDate>@Now
            OR (@BaselineDate IS NOT NULL AND @BaselineDate>@PriorDate)
            THROW 50001,N'القراءة المسجلة غير مؤهلة للاعتماد.',1;
        UPDATE Housing.HousingSwapMeterRead SET approvedAt=@Now,approvedBy=@entryData
        WHERE housingSwapMeterReadID=@ReadID AND rowVersion=@ReadRV AND IsActive=1 AND approvedAt IS NULL;
        IF @@ROWCOUNT<>1 THROW 50002,N'تعذر اعتماد القراءة.',1;
    END;
    -- Pending: standard AuditLog integration, capture timestamp policy,
    -- baseline required for outgoing homes, rollover, and shared billing writer locks.
    -- No invoice or resident action is written in this candidate.
    SELECT 1 AS IsSuccessful,N'تم حفظ إجراء قراءة عداد التبديل بنجاح' AS Message_;
END;
*/
