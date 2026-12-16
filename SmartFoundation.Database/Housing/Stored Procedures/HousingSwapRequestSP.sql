CREATE PROCEDURE [Housing].[HousingSwapRequestSP]
(
      @Action                   NVARCHAR(200)
    , @ActionID                 BIGINT         = NULL
    , @residentInfoID           NVARCHAR(100)  = NULL
    , @LastActionID             NVARCHAR(1000) = NULL
    , @HousingSwapTypeID        NVARCHAR(1000) = NULL
    , @RequestedBedrooms        NVARCHAR(1000) = NULL
    , @RequestedPreferences     NVARCHAR(1000) = NULL
    , @RequestReason            NVARCHAR(1000) = NULL
    , @Notes                    NVARCHAR(1000) = NULL
    , @RowVersionToken          NVARCHAR(100)  = NULL
    , @idaraID_FK               NVARCHAR(10)   = NULL
    , @entryData                NVARCHAR(20)   = NULL
    , @hostName                 NVARCHAR(200)  = NULL
    , @SecondRootActionID       NVARCHAR(1000) = NULL
    , @ConsentReference         NVARCHAR(1000) = NULL
    , @ConsentDate              NVARCHAR(1000) = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @tc INT = @@TRANCOUNT;
    DECLARE @NewID BIGINT = NULL, @Note NVARCHAR(MAX) = NULL;
    DECLARE @IdaraID_INT INT = TRY_CONVERT(INT, NULLIF(@idaraID_FK, N''));
    DECLARE @UserID BIGINT = TRY_CONVERT(BIGINT, NULLIF(@entryData, N''));
    DECLARE @ResidentID BIGINT, @RootID BIGINT, @OccupancyID BIGINT, @BuildingID BIGINT;
    DECLARE @OldStatus INT, @NewStatus INT, @IsClosed BIT, @Message NVARCHAR(4000);
    DECLARE @LockResult INT, @LockName NVARCHAR(255), @Now DATETIME = GETDATE();
    DECLARE @ExpectedVersion BINARY(8) = TRY_CONVERT(BINARY(8), @RowVersionToken, 1);
    DECLARE @DecisionNoValue NVARCHAR(100) = NULL, @DecisionDateValue DATE = NULL;
    DECLARE @TypeID INT = TRY_CONVERT(INT, NULLIF(@HousingSwapTypeID, N''));
    DECLARE @Bedrooms INT = TRY_CONVERT(INT, NULLIF(@RequestedBedrooms, N''));
    DECLARE @SecondResidentID BIGINT, @SecondRootID BIGINT, @SecondOccupancyID BIGINT, @SecondBuildingID BIGINT;
    DECLARE @OldSecondResidentID BIGINT, @StoredTypeID INT;
    DECLARE @SelectedSecondResidentID BIGINT;
    DECLARE @ConsentDateValue DATE, @ConsentReferenceValue NVARCHAR(200);
    DECLARE @EffectiveTypeID INT;
    DECLARE @SelectedSecondRoot BIGINT = TRY_CONVERT(BIGINT,NULLIF(@SecondRootActionID,N''));


    BEGIN TRY
        IF @tc = 0 BEGIN TRAN;

        ----------------------------------------------------------------
        -- Business validations => THROW 50001
        ----------------------------------------------------------------
        IF @Action IS NULL OR @Action NOT IN (N'INSERTHOUSINGSWAPREQUEST', N'UPDATEHOUSINGSWAPREQUEST', N'CANCELHOUSINGSWAPREQUEST', N'SUBMITHOUSINGSWAPREQUEST')
            THROW 50001, N'العملية غير مسجلة.', 1;
        IF @IdaraID_INT IS NULL OR @IdaraID_INT <= 0 OR @UserID IS NULL
            THROW 50001, N'بيانات المستخدم أو الإدارة غير صحيحة.', 1;

        IF NOT EXISTS
        (
            SELECT 1 FROM dbo.Users u
            INNER JOIN dbo.UsersDetails ud ON ud.usersID_FK = u.usersID
            WHERE u.usersID = @UserID AND u.usersActive = 1
              AND ud.userActive = 1 AND ud.IdaraID = @IdaraID_INT
        )
            THROW 50001, N'المستخدم لا يتبع للإدارة الحالية.', 1;

        IF NOT EXISTS
        (
            SELECT 1 FROM dbo.V_GetListUserPermission v
            INNER JOIN dbo.ft_UserPagePermissions(@UserID, N'HousingSwapRequest') p
                ON p.permissionTypeName_E = v.permissionTypeName_E
            WHERE v.userID = @UserID AND v.menuName_E = N'HousingSwapRequest'
              AND v.permissionTypeName_E = @Action
              AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK = @IdaraID_INT)
              AND CAST(v.permissionStartDate AS DATE) <= CAST(GETDATE() AS DATE)
              AND (v.permissionEndDate IS NULL OR CAST(v.permissionEndDate AS DATE) > CAST(GETDATE() AS DATE))
        )
            THROW 50001, N'عفوا لاتملك صلاحية لهذه العملية.', 1;

        -- Serialize request changes across both roles and administrations.
        EXEC @LockResult = sys.sp_getapplock @Resource = N'Housing.HousingSwapRequest:Participants',
             @LockMode = N'Exclusive', @LockOwner = N'Transaction', @LockTimeout = 10000;
        IF @LockResult < 0
            THROW 50001, N'تجري معالجة طلب تبديل آخر؛ يرجى إعادة المحاولة.', 1;

        IF @Action = N'INSERTHOUSINGSWAPREQUEST'
        BEGIN
            SET @RootID = @ActionID;
            SELECT @ResidentID = ba.residentInfoID_FK
            FROM Housing.BuildingAction ba
            WHERE ba.buildingActionID = @RootID AND ba.IdaraId_FK = @IdaraID_INT
              AND ba.buildingActionActive = 1 AND ba.buildingActionTypeID_FK IN (1,7,25);
        END
        ELSE
        BEGIN
            SELECT @ResidentID = r.residentInfoID_FK, @OldSecondResidentID = r.secondResidentInfoID_FK
            FROM Housing.HousingSwapRequest r
            WHERE r.housingSwapRequestID = @ActionID AND r.IdaraID = @IdaraID_INT;
        END;
        IF @ResidentID IS NULL
            THROW 50001, N'السجل غير موجود أو لا يتبع لإدارتك.', 1;

        IF @Action IN (N'INSERTHOUSINGSWAPREQUEST', N'UPDATEHOUSINGSWAPREQUEST') AND @TypeID = 2
        BEGIN
            SELECT @SecondResidentID = ba.residentInfoID_FK
            FROM Housing.BuildingAction ba
            WHERE ba.buildingActionID = @SelectedSecondRoot AND ba.IdaraId_FK = @IdaraID_INT
              AND ba.buildingActionActive = 1 AND ba.buildingActionTypeID_FK IN (1,7,25);
            IF @SecondResidentID IS NULL OR @SecondResidentID = @ResidentID
                THROW 50001, N'اختر ساكناً آخر مؤهلاً للتبديل.', 1;
            SET @SelectedSecondResidentID = @SecondResidentID;
        END;
        -- Same resident lock as AssignSP; acquire distinct IDs in ascending order.
        DECLARE @ParticipantLocks TABLE (ResidentID BIGINT PRIMARY KEY);
        INSERT INTO @ParticipantLocks(ResidentID)
        SELECT DISTINCT ResidentID FROM (VALUES (@ResidentID), (@OldSecondResidentID), (@SecondResidentID)) p(ResidentID)
        WHERE ResidentID IS NOT NULL;
        DECLARE @LockResidentID BIGINT;
        WHILE EXISTS (SELECT 1 FROM @ParticipantLocks)
        BEGIN
            SELECT @LockResidentID = MIN(ResidentID) FROM @ParticipantLocks;
            SET @LockName = CONCAT(N'Housing.ResidentHousing:', @LockResidentID);
            EXEC @LockResult = sys.sp_getapplock @Resource = @LockName,
                 @LockMode = N'Exclusive', @LockOwner = N'Transaction', @LockTimeout = 10000;
            IF @LockResult < 0
                THROW 50001, N'تجري معالجة سكنية أخرى لأحد المستفيدين؛ يرجى إعادة المحاولة.', 1;
            DELETE FROM @ParticipantLocks WHERE ResidentID = @LockResidentID;
        END;
        IF @Action <> N'INSERTHOUSINGSWAPREQUEST'
        BEGIN
            SELECT @NewID = r.housingSwapRequestID, @OldStatus = r.housingSwapRequestStatusID_FK,
                   @RootID = r.rootActionID_FK, @OccupancyID = r.sourceOccupancyActionID_FK,
                                      @BuildingID = r.sourceBuildingDetailsID_FK,
                   @StoredTypeID = r.housingSwapTypeID_FK,
                   @SecondResidentID = r.secondResidentInfoID_FK,
                   @SecondRootID = r.secondRootActionID_FK,
                   @SecondOccupancyID = r.secondOccupancyActionID_FK,
                   @SecondBuildingID = r.secondBuildingDetailsID_FK,
                   @ConsentDateValue = r.consentDate, @ConsentReferenceValue = r.consentReference
            FROM Housing.HousingSwapRequest r WITH (UPDLOCK, HOLDLOCK)
            WHERE r.housingSwapRequestID = @ActionID AND r.IdaraID = @IdaraID_INT
              AND r.residentInfoID_FK = @ResidentID AND r.IsClosed = 0
              AND r.rowVersion = @ExpectedVersion;
            IF @NewID IS NULL OR @RowVersionToken IS NULL OR LEN(@RowVersionToken) <> 18
                THROW 50001, N'الطلب مغلق أو تغيرت بياناته؛ حدّث الصفحة.', 1;
        END;

        IF @Action = N'INSERTHOUSINGSWAPREQUEST'
        BEGIN
            IF TRY_CONVERT(BIGINT,@residentInfoID) IS NULL OR TRY_CONVERT(BIGINT,@residentInfoID) <> @ResidentID
                THROW 50001, N'بيانات المستفيد لا تطابق سجل الانتظار.', 1;
            SELECT @OccupancyID = w.LastActionID, @BuildingID = w.buildingDetailsID
            FROM Housing.V_Occupant w
            WHERE w.ActionID = @RootID AND w.residentInfoID = @ResidentID
              AND w.IdaraId = @IdaraID_INT AND w.LastActionIdaraID = @IdaraID_INT
              AND w.LastActionTypeID = 2 AND w.LastActionID = TRY_CONVERT(BIGINT,@LastActionID);
            IF EXISTS (SELECT 1 FROM Housing.HousingSwapRequest WITH (UPDLOCK,HOLDLOCK) WHERE residentInfoID_FK = @ResidentID AND IsClosed = 0)
                THROW 50001, N'للمستفيد طلب تبديل نشط مسبقاً.', 1;
        END;
        IF @Action IN (N'INSERTHOUSINGSWAPREQUEST',N'UPDATEHOUSINGSWAPREQUEST')
        BEGIN
            SET @EffectiveTypeID = @TypeID;
            IF @TypeID NOT IN (1,2) OR @TypeID IS NULL
                THROW 50001, N'نوع التبديل غير صحيح.', 1;
            IF @Action = N'UPDATEHOUSINGSWAPREQUEST' AND @OldStatus <> 1
                THROW 50001, N'لا يمكن تعديل الطلب بعد رفعه للموافقة.', 1;
            IF @TypeID = 2
            BEGIN
                SET @SecondResidentID = NULL;
                SET @SecondRootID = @SelectedSecondRoot;
                SET @SecondOccupancyID = NULL;
                SET @SecondBuildingID = NULL;
                SELECT @SecondResidentID = w.residentInfoID, @SecondOccupancyID = w.LastActionID,
                       @SecondBuildingID = w.buildingDetailsID
                FROM Housing.V_Occupant w
                WHERE w.ActionID = @SelectedSecondRoot AND w.IdaraId = @IdaraID_INT
                  AND w.LastActionIdaraID = @IdaraID_INT AND w.ResidentIdaraID = @IdaraID_INT
                  AND w.LastActionTypeID = 2;
                IF @SecondResidentID IS NULL OR @SecondResidentID <> @SelectedSecondResidentID OR NOT EXISTS (SELECT 1 FROM Housing.BuildingAction ba
                    WHERE ba.buildingActionID = @SecondRootID AND ba.residentInfoID_FK = @SecondResidentID
                    AND ba.IdaraId_FK = @IdaraID_INT AND ba.buildingActionActive = 1 AND ba.buildingActionTypeID_FK IN (1,7,25))
                    THROW 50001, N'الطرف الثاني غير مؤهل للتبديل.', 1;
                -- Optional joint consent documentation; enter both fields or neither.
                IF LEN(LTRIM(RTRIM(@ConsentReference))) > 200
                    THROW 50001, N'مرجع الموافقة يتجاوز الطول المسموح.', 1;
                SET @ConsentReferenceValue = NULLIF(LTRIM(RTRIM(@ConsentReference)),N'');
                SET @ConsentDateValue = TRY_CONVERT(DATE,NULLIF(@ConsentDate,N''),23);
                IF (NULLIF(LTRIM(RTRIM(@ConsentDate)),N'') IS NOT NULL AND @ConsentDateValue IS NULL)
                   OR (@ConsentDateValue IS NULL AND @ConsentReferenceValue IS NOT NULL)
                   OR (@ConsentDateValue IS NOT NULL AND @ConsentReferenceValue IS NULL)
                    THROW 50001, N'أدخل مرجع وتاريخ الموافقة المشتركة معاً بصورة صحيحة.', 1;
                SET @Bedrooms = NULL;
                SET @RequestedPreferences = NULL;
            END
            ELSE
            BEGIN
                SET @SecondResidentID = NULL; SET @SecondRootID = NULL;
                SET @SecondOccupancyID = NULL; SET @SecondBuildingID = NULL;
                SET @ConsentDateValue = NULL; SET @ConsentReferenceValue = NULL;
            END;
        END
        ELSE
            SET @EffectiveTypeID = @StoredTypeID;
        

        IF @Action <> N'CANCELHOUSINGSWAPREQUEST'
        BEGIN
            IF NOT EXISTS
            (
                SELECT 1 FROM Housing.V_Occupant w
                INNER JOIN Housing.ResidentInfo ri ON ri.residentInfoID = w.residentInfoID AND ri.residentInfoActive = 1
                INNER JOIN Housing.BuildingDetails b ON b.buildingDetailsID = w.buildingDetailsID
                WHERE w.ActionID = @RootID AND w.residentInfoID = @ResidentID
                  AND w.IdaraId = @IdaraID_INT AND w.LastActionIdaraID = @IdaraID_INT
                  AND w.ResidentIdaraID = @IdaraID_INT AND w.LastActionTypeID = 2
                  AND w.LastActionID = @OccupancyID AND w.buildingDetailsID = @BuildingID
                  AND w.OccupentDate IS NOT NULL AND w.ExitDate IS NULL
                  AND b.IdaraId_FK = @IdaraID_INT AND b.buildingDetailsActive = 1
            )
                THROW 50001, N'المستفيد ليس ساكناً فعلياً أو تغيرت حالة إشغاله؛ حدّث الصفحة.', 1;
            IF EXISTS
            (
                SELECT 1 FROM Housing.HousingSwapRequest r WITH (UPDLOCK, HOLDLOCK)
                WHERE r.IsClosed = 0 AND (@NewID IS NULL OR r.housingSwapRequestID <> @NewID)
                  AND (r.residentInfoID_FK IN (@ResidentID,@SecondResidentID)
                    OR r.secondResidentInfoID_FK IN (@ResidentID,@SecondResidentID))
            )
                THROW 50001, N'أحد المستفيدين مرتبط بطلب تبديل نشط آخر.', 1;
            IF EXISTS (SELECT 1 FROM Housing.HousingSwapDetails
                       WHERE residentInfoID_FK IN (@ResidentID,@SecondResidentID) AND IsReleased = 0)
                THROW 50001, N'أحد المستفيدين مرتبط بمعاملة تبديل نشطة.', 1;
            IF @EffectiveTypeID = 2
            BEGIN
                IF @SecondResidentID IS NULL OR @SecondRootID IS NULL OR @SecondOccupancyID IS NULL
                   OR @SecondBuildingID IS NULL OR @SecondResidentID = @ResidentID OR @SecondBuildingID = @BuildingID
                   OR @SecondRootID = @RootID OR @SecondOccupancyID = @OccupancyID
                    THROW 50001, N'بيانات الطرف الثاني غير صحيحة أو المنزلان متطابقان.', 1;
                IF NOT EXISTS
                (
                    SELECT 1 FROM Housing.V_Occupant w
                    INNER JOIN Housing.ResidentInfo ri ON ri.residentInfoID = w.residentInfoID AND ri.residentInfoActive = 1
                    INNER JOIN Housing.BuildingDetails b ON b.buildingDetailsID = w.buildingDetailsID
                    WHERE w.ActionID = @SecondRootID AND w.residentInfoID = @SecondResidentID
                      AND w.IdaraId = @IdaraID_INT AND w.LastActionIdaraID = @IdaraID_INT
                      AND w.ResidentIdaraID = @IdaraID_INT AND w.LastActionTypeID = 2
                      AND w.LastActionID = @SecondOccupancyID AND w.buildingDetailsID = @SecondBuildingID
                      AND w.OccupentDate IS NOT NULL AND w.ExitDate IS NULL
                      AND b.IdaraId_FK = @IdaraID_INT AND b.buildingDetailsActive = 1
                )
                    THROW 50001, N'الطرف الثاني ليس ساكناً فعلياً أو تغيرت حالة إشغاله؛ حدّث الصفحة.', 1;
                -- Joint consent reference and date are optional.
                IF @ConsentDateValue > CAST(@Now AS DATE)
                    THROW 50001, N'تاريخ الموافقة المشتركة غير صحيح.', 1;
            END;
        END;

        IF @Action IN (N'INSERTHOUSINGSWAPREQUEST',N'UPDATEHOUSINGSWAPREQUEST')
        BEGIN
            IF NOT EXISTS (SELECT 1 FROM Housing.HousingSwapType WHERE housingSwapTypeID = @TypeID AND housingSwapTypeActive = 1 AND (IdaraID IS NULL OR IdaraID = @IdaraID_INT))
                THROW 50001, N'نوع التبديل غير صحيح.', 1;
            IF @TypeID = 1 AND NULLIF(LTRIM(RTRIM(@RequestedBedrooms)),N'') IS NOT NULL AND (@Bedrooms IS NULL OR @Bedrooms <= 0)
                THROW 50001, N'عدد غرف النوم غير صحيح.', 1;
        END;

        ----------------------------------------------------------------
        -- INSERTHOUSINGSWAPREQUEST
        ----------------------------------------------------------------
        IF @Action = N'INSERTHOUSINGSWAPREQUEST'
        BEGIN
            SET @NewStatus = 1;
            INSERT INTO Housing.HousingSwapRequest
            (residentInfoID_FK, sourceBuildingDetailsID_FK, sourceOccupancyActionID_FK,
             rootActionID_FK, housingSwapTypeID_FK, housingSwapRequestStatusID_FK, IsClosed,
             requestedBedrooms, requestedPreferences, requestReason, IdaraID, entryDate, entryData, hostName,
             secondResidentInfoID_FK, secondRootActionID_FK, secondOccupancyActionID_FK,
             secondBuildingDetailsID_FK, consentDate, consentReference)
            VALUES (@ResidentID,@BuildingID,@OccupancyID,@RootID,@TypeID,@NewStatus,0,
                    @Bedrooms,@RequestedPreferences,@RequestReason,@IdaraID_INT,@Now,@entryData,@hostName,
                    @SecondResidentID,@SecondRootID,@SecondOccupancyID,@SecondBuildingID,
                    @ConsentDateValue,@ConsentReferenceValue);
            IF @@ROWCOUNT <> 1 THROW 50002, N'حصل خطأ في تسجيل طلب التبديل.', 1;
            SET @NewID = SCOPE_IDENTITY();
            IF @NewID IS NULL OR @NewID <= 0 THROW 50002, N'حصل خطأ في معرف الطلب.', 1;
            SET @Message = N'تم تسجيل طلب تبديل السكن بنجاح';
        END
        ----------------------------------------------------------------
        -- UPDATEHOUSINGSWAPREQUEST
        ----------------------------------------------------------------
        ELSE IF @Action = N'UPDATEHOUSINGSWAPREQUEST'
        BEGIN
            IF @OldStatus <> 1 THROW 50001, N'لا يمكن تعديل الطلب بعد رفعه للموافقة.', 1;
            SET @NewStatus = 1;
            UPDATE Housing.HousingSwapRequest
            SET housingSwapTypeID_FK = @TypeID, requestedBedrooms = @Bedrooms,
                requestedPreferences = @RequestedPreferences, requestReason = @RequestReason,
                secondResidentInfoID_FK = @SecondResidentID, secondRootActionID_FK = @SecondRootID,
                secondOccupancyActionID_FK = @SecondOccupancyID, secondBuildingDetailsID_FK = @SecondBuildingID,
                consentDate = @ConsentDateValue, consentReference = @ConsentReferenceValue
            WHERE housingSwapRequestID = @NewID;
            IF @@ROWCOUNT <> 1 THROW 50002, N'حصل خطأ في تعديل الطلب.', 1;
            SET @Message = N'تم تعديل طلب تبديل السكن بنجاح';
        END
        ELSE IF @Action = N'SUBMITHOUSINGSWAPREQUEST'
        BEGIN
            IF @OldStatus <> 1 THROW 50001, N'لا يمكن رفع الطلب في حالته الحالية.', 1;
            SET @NewStatus = 2;
            SET @Message = N'تم رفع الطلب للموافقة بنجاح';
        END
        ELSE IF @Action = N'CANCELHOUSINGSWAPREQUEST'
        BEGIN
            IF @OldStatus NOT IN (1,2,3,4) OR EXISTS
               (SELECT 1 FROM Housing.HousingSwapDetails WHERE housingSwapRequestID_FK = @NewID AND IsReleased = 0)
               OR EXISTS (SELECT 1 FROM Housing.HousingSwap WHERE housingSwapRequestID_FK = @NewID AND IsClosed = 0)
                THROW 50001, N'لا يمكن إلغاء الطلب في حالته الحالية.', 1;
            IF NULLIF(LTRIM(RTRIM(@Notes)),N'') IS NULL THROW 50001, N'سبب الإلغاء مطلوب.', 1;
            SET @NewStatus = 8;
            SET @Message = N'تم إلغاء طلب تبديل السكن بنجاح';
        END;

        SELECT @IsClosed = IsClosed FROM Housing.HousingSwapRequestStatus
        WHERE housingSwapRequestStatusID = @NewStatus AND housingSwapRequestStatusActive = 1
          AND (IdaraID IS NULL OR IdaraID = @IdaraID_INT);
        IF @IsClosed IS NULL THROW 50002, N'حالة الطلب غير معرفة أو غير نشطة.', 1;
        IF @OldStatus IS NOT NULL AND @OldStatus <> @NewStatus
        BEGIN
            UPDATE Housing.HousingSwapRequest
            SET housingSwapRequestStatusID_FK = @NewStatus, IsClosed = @IsClosed,
                closedAt = CASE WHEN @IsClosed = 1 THEN @Now ELSE NULL END,
                closeReason = CASE WHEN @IsClosed = 1 THEN @Notes ELSE NULL END,
                decisionNumber = CASE WHEN @NewStatus = 3 THEN @DecisionNoValue ELSE decisionNumber END,
                decisionDate = CASE WHEN @NewStatus = 3 THEN @DecisionDateValue ELSE decisionDate END,
                approvedByUsersID_FK = CASE WHEN @NewStatus = 3 THEN @UserID ELSE approvedByUsersID_FK END,
                approvedAt = CASE WHEN @NewStatus = 3 THEN @Now ELSE approvedAt END
            WHERE housingSwapRequestID = @NewID AND housingSwapRequestStatusID_FK = @OldStatus;
            IF @@ROWCOUNT <> 1 THROW 50002, N'حصل خطأ في تحديث حالة الطلب.', 1;
        END;

        INSERT INTO Housing.HousingSwapRequestHistory
        (housingSwapRequestID_FK, previousStatusID_FK, newStatusID_FK, performedByUsersID_FK,
         reason, decisionNumber, decisionDate, relatedActionID_FK, IdaraID, entryDate, entryData, hostName)
        VALUES (@NewID,@OldStatus,@NewStatus,@UserID,@Notes,@DecisionNoValue,@DecisionDateValue,
                @OccupancyID,@IdaraID_INT,@Now,@entryData,@hostName);
        IF @@ROWCOUNT <> 1 THROW 50002, N'حصل خطأ في تسجيل تاريخ الطلب.', 1;

        SET @Note = (SELECT @NewID AS housingSwapRequestID, @ResidentID AS residentInfoID_FK,
                    @SecondResidentID AS secondResidentInfoID_FK, @OldSecondResidentID AS previousSecondResidentInfoID_FK,
                    @SecondRootID AS secondRootActionID_FK, @SecondOccupancyID AS secondOccupancyActionID_FK,
                    @SecondBuildingID AS secondBuildingDetailsID_FK,
                    @ConsentDateValue AS consentDate, @ConsentReferenceValue AS consentReference,
                    @OldStatus AS previousStatusID, @NewStatus AS newStatusID,
                    @IdaraID_INT AS IdaraID, @entryData AS entryData, @hostName AS hostName,
                    @Notes AS Notes FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES);
        INSERT INTO dbo.AuditLog (TableName, ActionType, RecordID, PerformedBy, Notes)
        VALUES (N'[Housing].[HousingSwapRequest]', @Action, @NewID, @entryData, @Note);

        IF @tc = 0 COMMIT;
        SELECT 1 AS IsSuccessful, @Message AS Message_;
        RETURN;
    END TRY
    BEGIN CATCH
        IF @tc = 0 AND XACT_STATE() <> 0 ROLLBACK;
        ;THROW;
    END CATCH
END;