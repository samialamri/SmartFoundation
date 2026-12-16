CREATE   PROCEDURE [dbo].[UsersSP] 
(
      @Action                                NVARCHAR(200)
    , @usersID                               NVARCHAR(200)   = NULL
    , @nationalID                            NVARCHAR(200)   = NULL
    , @GeneralNo                             NVARCHAR(200)   = NULL
    , @firstName_A                           NVARCHAR(200)   = NULL
    , @secondName_A                          NVARCHAR(200)   = NULL
    , @thirdName_A                           NVARCHAR(200)   = NULL
    , @forthName_A                           NVARCHAR(200)   = NULL
    , @lastName_A                            NVARCHAR(200)   = NULL
    , @firstName_E                           NVARCHAR(200)   = NULL
    , @secondName_E                          NVARCHAR(200)   = NULL
    , @thirdName_E                           NVARCHAR(200)   = NULL
    , @forthName_E                           NVARCHAR(200)   = NULL
    , @lastName_E                            NVARCHAR(200)   = NULL
    , @UsersAuthTypeID                       NVARCHAR(200)   = NULL
    , @ActiveStatus                          NVARCHAR(200)   = NULL
    , @userTypeID_FK                         NVARCHAR(200)   = NULL
    , @IdaraID                               NVARCHAR(200)   = NULL
    , @nationalIDIssueDate                   NVARCHAR(200)   = NULL
    , @dateOfBirth                           NVARCHAR(200)   = NULL
    , @genderID_FK                           NVARCHAR(200)   = NULL
    , @nationalityID_FK                      NVARCHAR(200)   = NULL
    , @religionID_FK                         NVARCHAR(200)   = NULL
    , @maritalStatusID_FK                    NVARCHAR(200)   = NULL
    , @educationID_FK                        NVARCHAR(100)   = NULL
    , @userNote                              NVARCHAR(1000)  = NULL
    , @distributorID                         NVARCHAR(1000)  = NULL
    , @TemporaryPassword                     NVARCHAR(200)   = NULL
    , @idaraID_FK                            NVARCHAR(10)    = NULL
    , @entryData                             NVARCHAR(20)    = NULL
    , @hostName                              NVARCHAR(200)   = NULL
	, @ShowFullDashboard NVARCHAR(10) = NULL
)


AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @tc INT = @@TRANCOUNT;

    DECLARE 
          @NewID BIGINT = NULL
        , @Note  NVARCHAR(MAX) = NULL;

    -- تحويلات رقمية آمنة
    DECLARE @IdaraID_INT INT = TRY_CONVERT(INT, NULLIF(@idaraID_FK, ''));

    DECLARE @martialStatusID_FK_INT    INT = TRY_CONVERT(INT, NULLIF(LTRIM(RTRIM(@maritalStatusID_FK)), ''));
    DECLARE @nationalityID_FK_INT BIGINT = TRY_CONVERT(BIGINT, NULLIF(LTRIM(RTRIM(@nationalityID_FK)), ''));
    DECLARE @genderID_FK_INT INT = TRY_CONVERT(INT, NULLIF(LTRIM(RTRIM(@genderID_FK)), ''));

    DECLARE @nationalIDIssueDate_DT date,
        @dateOfBirth_DT date;

-- حاول التحويل (أفضل شيء توقع ISO: 2026-02-13)
SET @nationalIDIssueDate_DT = TRY_CONVERT(date, @nationalIDIssueDate, 23);
SET @dateOfBirth_DT         = TRY_CONVERT(date, @dateOfBirth, 23);




    BEGIN TRY
        -- Transaction-safe
        IF @tc = 0
            BEGIN TRAN;

        ----------------------------------------------------------------
        -- Business validations => THROW 50001
        ----------------------------------------------------------------
        IF NULLIF(LTRIM(RTRIM(@Action)), N'') IS NULL
        BEGIN
            ;THROW 50001, N'العملية مطلوبة', 1;
        END

		----------------------------------------------------------------
        -- UPDATEHOUSINGDASHBOARDSCOPE
        ----------------------------------------------------------------

		IF @Action = N'UPDATEHOUSINGDASHBOARDSCOPE'
BEGIN
    DECLARE @ScopeTargetID BIGINT =
        TRY_CONVERT(BIGINT, @usersID);

    DECLARE @ScopeNewValue BIT;
    DECLARE @ScopeOldValue BIT;
    DECLARE @ScopeDetailsID BIGINT;
    DECLARE @ScopeNewDetailsID BIGINT;
    DECLARE @ScopeChangedAt DATETIME;
    DECLARE @ScopeLockedUserID BIGINT;

    -- التحقق من صلاحية منفذ العملية
    IF NOT EXISTS
    (
        SELECT 1
        FROM dbo.V_GetListUserPermission v
        WHERE v.userID = TRY_CONVERT(BIGINT, @entryData)
          AND v.menuName_E = N'Users'
          AND v.permissionTypeName_E =
              N'UPDATEHOUSINGDASHBOARDSCOPE'
    )
    BEGIN
        ;THROW 50001,
            N'عفوا لاتملك صلاحية تعديل نطاق الشاشة التفاعلية', 1;
    END;

    -- التحقق من القيمة المدخلة
    IF @ShowFullDashboard IS NULL
       OR @ShowFullDashboard NOT IN (N'0', N'1')
    BEGIN
        ;THROW 50001, N'نطاق العرض غير صحيح', 1;
    END;

    SET @ScopeNewValue = CONVERT(BIT, @ShowFullDashboard);

    IF NULLIF(LTRIM(RTRIM(@userNote)), N'') IS NULL
    BEGIN
        ;THROW 50001, N'سبب تغيير نطاق العرض مطلوب', 1;
    END;

    -- قفل سجل المستخدم أولاً لمزامنة التعديل مع UPDATEUSERS
    SELECT @ScopeLockedUserID = u.usersID
    FROM dbo.Users u WITH (UPDLOCK, HOLDLOCK)
    WHERE u.usersID = @ScopeTargetID
      AND u.usersActive = 1;

    IF @ScopeLockedUserID IS NULL
    BEGIN
        ;THROW 50001, N'المستخدم غير موجود أو غير نشط', 1;
    END;

    -- التحقق من المستخدم المستهدف
    SELECT
        @ScopeDetailsID = ud.usersDetailsID,
        @ScopeOldValue = ISNULL(ud.ShowFullDashboard, 0)
    FROM dbo.UsersDetails ud WITH (UPDLOCK, HOLDLOCK)
    INNER JOIN dbo.Users u
        ON u.usersID = ud.usersID_FK
    WHERE ud.usersID_FK = @ScopeTargetID
      AND ud.userActive = 1
      AND u.usersActive = 1;

    IF @ScopeDetailsID IS NULL
    BEGIN
        ;THROW 50001, N'المستخدم غير موجود أو غير نشط', 1;
    END;

    -- منع تجاوز نطاق إدارة منفذ العملية
    IF NOT EXISTS
    (
        SELECT 1
        FROM dbo.UsersDetails actor
        INNER JOIN dbo.Users u
            ON u.usersID = actor.usersID_FK
        INNER JOIN dbo.UsersDetails target
            ON target.usersDetailsID = @ScopeDetailsID
        WHERE actor.usersID_FK =
              TRY_CONVERT(BIGINT, @entryData)
          AND actor.userActive = 1
          AND u.usersActive = 1
          AND actor.IdaraID = @IdaraID_INT
          AND
          (
              actor.usersAuthTypeID_FK = 1
              OR actor.IdaraID = target.IdaraID
          )
    )
    BEGIN
        ;THROW 50001, N'غير مصرح بتعديل نطاق هذا المستخدم', 1;
    END;

    IF @ScopeOldValue = @ScopeNewValue
    BEGIN
        IF @tc = 0
            COMMIT TRANSACTION;

        SELECT 1 AS IsSuccessful,
               N'نطاق العرض مطابق للقيمة الحالية' AS Message_;
        RETURN;
    END;

    -- إغلاق السجل الحالي مع الاحتفاظ بقيمة النطاق التاريخية
    SET @ScopeChangedAt = GETDATE();

    UPDATE dbo.UsersDetails
    SET userActive = 0,
        UDendDate = @ScopeChangedAt,
        canceldBy = @entryData,
        canceldWhy = @userNote
    WHERE usersDetailsID = @ScopeDetailsID
      AND userActive = 1;

    IF @@ROWCOUNT <> 1
    BEGIN
        ;THROW 50002, N'تعذر إغلاق سجل تفاصيل المستخدم السابق', 1;
    END;

    -- نسخ جميع بيانات التفاصيل، وتغيير النطاق وبيانات إنشاء السجل فقط
    INSERT INTO dbo.UsersDetails
    (
          usersID_FK, GeneralNo, userTypeID_FK
        , firstName_A, secondName_A, thirdName_A, forthName_A, lastName_A
        , firstName_E, secondName_E, thirdName_E, forthName_E, lastName_E
        , nationalIDIssueDate, nationalIDExpiryDate, nationalIDIssuePlaceCityID_FK
        , dateOfBirth, birthPlaceCityID_FK, genderID_FK, nationalityID_FK
        , religionID_FK, bloodID_FK, maritalStatusID_FK, educationID_FK
        , userActive, userNote, usersAuthTypeID_FK, UDendDate
        , canceldBy, canceldWhy, ShowFullDashboard, IdaraID
        , entryDate, entryData, hostName
    )
    SELECT
          src.usersID_FK, src.GeneralNo, src.userTypeID_FK
        , src.firstName_A, src.secondName_A, src.thirdName_A, src.forthName_A, src.lastName_A
        , src.firstName_E, src.secondName_E, src.thirdName_E, src.forthName_E, src.lastName_E
        , src.nationalIDIssueDate, src.nationalIDExpiryDate, src.nationalIDIssuePlaceCityID_FK
        , src.dateOfBirth, src.birthPlaceCityID_FK, src.genderID_FK, src.nationalityID_FK
        , src.religionID_FK, src.bloodID_FK, src.maritalStatusID_FK, src.educationID_FK
        , 1, src.userNote, src.usersAuthTypeID_FK, NULL
        , NULL, NULL, @ScopeNewValue, src.IdaraID
        , @ScopeChangedAt, @entryData, @hostName
    FROM dbo.UsersDetails src
    WHERE src.usersDetailsID = @ScopeDetailsID
      AND src.userActive = 0;

    IF @@ROWCOUNT <> 1
    BEGIN
        ;THROW 50002, N'تعذر إنشاء سجل تفاصيل المستخدم الجديد', 1;
    END;

    SET @ScopeNewDetailsID = CONVERT(BIGINT, SCOPE_IDENTITY());

    IF @ScopeNewDetailsID IS NULL OR @ScopeNewDetailsID <= 0
    BEGIN
        ;THROW 50002, N'تعذر تحديد معرف سجل التفاصيل الجديد', 1;
    END;

    -- تسجيل القيمة السابقة والجديدة
    SET @Note =
    (
        SELECT
            @ScopeTargetID AS usersID,
            @ScopeDetailsID AS OldUsersDetailsID,
            @ScopeNewDetailsID AS NewUsersDetailsID,
            @ScopeOldValue AS OldShowFullDashboard,
            @ScopeNewValue AS NewShowFullDashboard,
            @userNote AS ChangeReason,
            @hostName AS HostName
        FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
    );

    INSERT INTO dbo.AuditLog
    (
        TableName,
        ActionType,
        RecordID,
        PerformedBy,
        Notes
    )
    VALUES
    (
        N'[dbo].[UsersDetails]',
        N'UPDATEHOUSINGDASHBOARDSCOPE',
        @ScopeNewDetailsID,
        @entryData,
        @Note
    );

    IF @tc = 0
        COMMIT TRANSACTION;

    SELECT 1 AS IsSuccessful,
           N'تم تحديث نطاق الشاشة التفاعلية بنجاح'
           AS Message_;

    RETURN;
END;

        ----------------------------------------------------------------
        -- INSERTUSER
        ----------------------------------------------------------------
        IF @Action = N'INSERTUSERS'
        BEGIN

        IF @nationalIDIssueDate_DT IS NULL
BEGIN
    ;THROW 50001, N'صيغة تاريخ إصدار الهوية غير صحيحة. استخدم YYYY-MM-DD', 1;
END

IF @dateOfBirth_DT IS NULL
BEGIN
    ;THROW 50001, N'صيغة تاريخ الميلاد غير صحيحة. استخدم YYYY-MM-DD', 1;
END


            IF NULLIF(LTRIM(RTRIM(@NationalID)), N'') IS NULL
        BEGIN
            ;THROW 50001, N'رقم الهوية مطلوب', 1;
        END

                      IF NULLIF(LTRIM(RTRIM(@GeneralNo)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'الرقم العام مطلوب', 1;
            END




         IF (select count(*) 
                from dbo.Users ri
                where ri.usersActive = 1 AND RI.nationalID = @nationalID
                ) > 0
        BEGIN
            ;THROW 50001, N'رقم الهوية مستخدم مسبقا', 1;
        END


          IF (select count(*) 
                from dbo.Users ri
                inner join dbo.UsersDetails rd on ri.usersID = rd.usersID_FK
                where ri.usersActive = 1 and rd.userActive = 1 and rd.GeneralNo = @generalNo
                ) > 0
        BEGIN
            ;THROW 50001, N'الرقم العام مستخدم مسبقا', 1;
        END


        if(@nationalityID_FK_INT = 1)
        Begin
        IF TRY_CONVERT(BIGINT, @NationalID) IS NULL
        BEGIN
            ;THROW 50001, N'رقم الهوية الوطنية يجب أن يكون أرقام فقط', 1;
        END

        IF LEN(@NationalID) <> 10
        BEGIN
            ;THROW 50001, N'رقم الهوية الوطنية يجب أن يكون 10 أرقام', 1;
        END
        
        IF LEFT(@NationalID, 1) <> N'1'
        BEGIN
            ;THROW 50001, N'رقم الهوية الوطنية يجب أن يبدأ بالرقم 1', 1;
        END
        END



         IF (
            (NULLIF(LTRIM(RTRIM(@firstName_A)), N'') IS NULL) 
         OR (NULLIF(LTRIM(RTRIM(@secondName_A)), N'') IS NULL)
         OR (NULLIF(LTRIM(RTRIM(@thirdName_A)), N'') IS NULL)
         OR (NULLIF(LTRIM(RTRIM(@lastName_A)), N'') IS NULL)
         )
        BEGIN
            ;THROW 50001, N'الاسم العربي الرباعي مطلوب', 1;
        END





              IF NULLIF(LTRIM(RTRIM(@UsersAuthTypeID)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع الصلاحية مطلوب', 1;
            END




              IF NULLIF(LTRIM(RTRIM(@userTypeID_FK)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع المستخدم مطلوب', 1;
            END

              IF NULLIF(LTRIM(RTRIM(@IdaraID)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'اسم الادارة مطلوب', 1;
            END

              IF NULLIF(LTRIM(RTRIM(@nationalIDIssueDate)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'تاريخ اصدار الهوية مطلوب', 1;
            END

             IF NULLIF(LTRIM(RTRIM(@dateOfBirth)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'تاريخ الميلاد مطلوب', 1;
            END

             IF NULLIF(LTRIM(RTRIM(@genderID_FK)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع الجنس مطلوب', 1;
            END

             IF NULLIF(LTRIM(RTRIM(@religionID_FK)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع الديانة مطلوب', 1;
            END

             IF NULLIF(LTRIM(RTRIM(@maritalStatusID_FK)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع الحالة الاجتماعية مطلوب', 1;
            END

            IF NULLIF(LTRIM(RTRIM(@educationID_FK)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع الدرجة العلمية مطلوب', 1;
            END


            IF EXISTS
            (
                SELECT 1
                FROM  dbo.Users c
                WHERE c.nationalID = @nationalID
                  AND c.usersActive = 1
            )
            BEGIN
                ;THROW 50001, N'المستخدم مضاف مسبقا', 1;
            END


            INSERT INTO  dbo.Users
            (
                  nationalID
                , nationalIDTypeID_FK
                , usersStartDate
                , usersActive
                , entryData
                , hostName
            )
            VALUES
            (
                  @nationalID
                , 1
                , GETDATE()
                , 1
                , @entryData
                , @hostName
            );

            IF @@ROWCOUNT = 0
            BEGIN
                ;THROW 50002, N'حصل خطأ في اضافة المستفيد', 1; -- برمجي
            END
            SET @NewID = SCOPE_IDENTITY();

            
            IF @NewID IS NULL OR @NewID <= 0
            BEGIN
                ;THROW 50002, N'حصل خطأ في اضافة البيانات - Identity', 1; -- برمجي
            END
            SET @Note = N'{'
                + N'"usersID": "'           + ISNULL(CONVERT(NVARCHAR(MAX), @NewID), '') + N'"'
                + N'"nationalID": "'           + ISNULL(CONVERT(NVARCHAR(MAX), @nationalID), '') + N'"'
                + N',"nationalIDTypeID_FK": "'      + ISNULL(CONVERT(NVARCHAR(MAX), 1), '') + N'"'
                + N',"usersStartDate": "'      + ISNULL(CONVERT(NVARCHAR(MAX), GETDATE(),23), '') + N'"'
                + N',"usersActive": "1"'
                + N',"entryData": "'                + ISNULL(CONVERT(NVARCHAR(MAX), @entryData), '') + N'"'
                + N',"hostName": "'                 + ISNULL(CONVERT(NVARCHAR(MAX), @hostName), '') + N'"'
                + N'}';

            INSERT INTO  dbo.AuditLog
            (
                  TableName
                , ActionType
                , RecordID
                , PerformedBy
                , Notes
            )
            VALUES
            (
                  N'[dbo].[UsersSP]'
                , N'INSERTUSER'
                , ISNULL(@NewID, 0)
                , @entryData
                , @Note
            );



            INSERT INTO  dbo.UsersDetails
            (
                 [usersID_FK]
                ,[GeneralNo]
                ,[userTypeID_FK]
                ,[firstName_A]
                ,[secondName_A]
                ,[thirdName_A]
                ,[forthName_A]
                ,[lastName_A]
                ,[firstName_E]
                ,[secondName_E]
                ,[thirdName_E]
                ,[forthName_E]
                ,[lastName_E]
                ,[nationalIDIssueDate]
                ,[dateOfBirth]
                ,[genderID_FK]
                ,[nationalityID_FK]
                ,[religionID_FK]
                ,[maritalStatusID_FK]
                ,[educationID_FK]
                ,[userActive]
                ,[userNote]
                ,[usersAuthTypeID_FK]
                ,[IdaraID]
                ,[entryData]
                ,hostName
            )
            VALUES
            (
                  @NewID
                , @GeneralNo
                , @userTypeID_FK 
                , @firstName_A                
                , @secondName_A               
                , @thirdName_A                
                , @forthName_A                
                , @lastName_A                 
                , @firstName_E                
                , @secondName_E               
                , @thirdName_E                
                , @forthName_E                
                , @lastName_E  
                , @nationalIDIssueDate_DT               
                , @dateOfBirth_DT                
                , @genderID_FK                
                , @nationalityID_FK           
                , @religionID_FK              
                , @maritalStatusID_FK         
                , @educationID_FK   
                , 1
                , @userNote                   
                , @UsersAuthTypeID                               
                , @IdaraID
                , @entryData
                , @hostName
            );

             

            DECLARE @NewID1 BIGINT,@Note1 NVARCHAR(MAX)
            SET @NewID1 = SCOPE_IDENTITY();
            IF @NewID1 IS NULL OR @NewID1 <= 0
            BEGIN
                ;THROW 50002, N'حصل خطأ في اضافة البيانات - NewID1', 1; -- برمجي
            END
            SET @Note1 = N'{'
                + N'"usersID_FK": "'           + ISNULL(CONVERT(NVARCHAR(MAX), @NewID), '') + N'"'
                + N',"GeneralNo": "'      + ISNULL(CONVERT(NVARCHAR(MAX), @GeneralNo), '') + N'"'
                + N',"userTypeID_FK": "'      + ISNULL(CONVERT(NVARCHAR(MAX), @userTypeID_FK), '') + N'"'
                + N',"firstName_A": "' + ISNULL(CONVERT(NVARCHAR(MAX), @firstName_A), '') + N'"'
                + N',"secondName_A": "' + ISNULL(CONVERT(NVARCHAR(MAX), @secondName_A), '') + N'"'
                + N',"thirdName_A": "' + ISNULL(CONVERT(NVARCHAR(MAX), @thirdName_A), '') + N'"'
                + N',"forthName_A": "' + ISNULL(CONVERT(NVARCHAR(MAX), @forthName_A), '') + N'"'
                + N',"lastName_A": "' + ISNULL(CONVERT(NVARCHAR(MAX), @lastName_A), '') + N'"'
                + N',"firstName_E": "' + ISNULL(CONVERT(NVARCHAR(MAX), @firstName_E), '') + N'"'
                + N',"secondName_E": "' + ISNULL(CONVERT(NVARCHAR(MAX), @secondName_E), '') + N'"'
                + N',"thirdName_E": "' + ISNULL(CONVERT(NVARCHAR(MAX), @thirdName_E), '') + N'"'
                + N',"forthName_E": "' + ISNULL(CONVERT(NVARCHAR(MAX), @forthName_E), '') + N'"'
                + N',"lastName_E": "' + ISNULL(CONVERT(NVARCHAR(MAX), @lastName_E), '') + N'"'
                + N',"nationalIDIssueDate": "' + ISNULL(CONVERT(NVARCHAR(MAX), @nationalIDIssueDate), '') + N'"'
                + N',"dateOfBirth": "' + ISNULL(CONVERT(NVARCHAR(MAX), @dateOfBirth), '') + N'"'
                + N',"genderID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @genderID_FK), '') + N'"'
                + N',"nationalityID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @nationalityID_FK), '') + N'"'
                + N',"religionID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @religionID_FK), '') + N'"'
                + N',"maritalStatusID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @maritalStatusID_FK), '') + N'"'
                + N',"educationID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @educationID_FK), '') + N'"'
                + N',"userActive": "1"'
                + N',"userNote": "' + ISNULL(CONVERT(NVARCHAR(MAX), @userNote), '') + N'"'
                + N',"usersAuthTypeID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @UsersAuthTypeID), '') + N'"'
                + N',"IdaraID": "'               + ISNULL(CONVERT(NVARCHAR(MAX), @idaraID_FK), '') + N'"'
                + N',"entryData": "'                + ISNULL(CONVERT(NVARCHAR(MAX), @entryData), '') + N'"'
                + N',"hostName": "'                 + ISNULL(CONVERT(NVARCHAR(MAX), @hostName), '') + N'"'
                + N'}';

            INSERT INTO  dbo.AuditLog
            (
                  TableName
                , ActionType
                , RecordID
                , PerformedBy
                , Notes
            )
            VALUES
            (
                  N'[dbo].[UsersSP]'
                , N'INSERTUSER'
                , ISNULL(@NewID1, 0)
                , @entryData
                , @Note1
            );


            UPDATE ud
                SET ud.UDActive = 0,ud.UDEndDate = GETDATE(),ud.CanceldBy = cast(@entryData as nvarchar(50))+','+convert(nvarchar(10),GETDATE(),23)
                FROM dbo.Distributor d
                INNER JOIN dbo.UserDistributor ud 
                    ON ud.distributorID_FK = d.distributorID
                   AND d.distributorType_FK = 1
                WHERE ud.userID_FK = @usersID;


                
            
            INSERT INTO  dbo.UserDistributor
            (
                  userID_FK
                , distributorID_FK
                , UDStartDate
                , UDActive
                , entryData
                , hostName
            )
            VALUES
            (
                  @NewID
                , @distributorID
                , GETDATE()
                , 1
                , @entryData
                , @hostName
            );

            IF @@ROWCOUNT = 0
            BEGIN
                ;THROW 50002, N'حصل خطأ في اضافة المستفيد', 1; -- برمجي
            END

            DECLARE @NewID20 BIGINT,@Note20 NVARCHAR(MAX)
            SET @NewID20 = SCOPE_IDENTITY();

            
            IF @NewID20 IS NULL OR @NewID20 <= 0
            BEGIN
                ;THROW 50002, N'حصل خطأ في اضافة البيانات - Identity', 1; -- برمجي
            END
            SET @Note20 = N'{'
                + N'"userID_FK": "'           + ISNULL(CONVERT(NVARCHAR(MAX), @NewID), '') + N'"'
                + N'"distributorID_FK": "'           + ISNULL(CONVERT(NVARCHAR(MAX), @nationalID), '') + N'"'
                + N',"UDStartDate": "'      + ISNULL(CONVERT(NVARCHAR(MAX), GETDATE(),23), '') + N'"'
                + N',"usersActive": "1"'
                + N',"entryData": "'                + ISNULL(CONVERT(NVARCHAR(MAX), @entryData), '') + N'"'
                + N',"hostName": "'                 + ISNULL(CONVERT(NVARCHAR(MAX), @hostName), '') + N'"'
                + N'}';

            INSERT INTO  dbo.AuditLog
            (
                  TableName
                , ActionType
                , RecordID
                , PerformedBy
                , Notes
            )
            VALUES
            (
                  N'[dbo].[UsersSP]'
                , N'INSERTUSER'
                , ISNULL(@NewID20, 0)
                , @entryData
                , @Note20
            );


            ---------------------------------------------------------
-- تعيين كلمة المرور الافتراضية بعد اكتمال الإدخال
---------------------------------------------------------
           DECLARE @PwdOK BIT, @PwdMsg NVARCHAR(4000);

EXEC dbo.SetUserPassword
      @NationalID    = @NationalID
    , @PlainPassword = @TemporaryPassword
    , @entryData     = @entryData
    , @hostName      = @hostName
    , @IsSuccessful  = @PwdOK OUTPUT
    , @Message_      = @PwdMsg OUTPUT;

IF ISNULL(@PwdOK, 0) = 0
BEGIN
    SET @PwdMsg = ISNULL(@PwdMsg, N'فشل تعيين كلمة المرور الافتراضية');
    ;THROW 50002, @PwdMsg, 1;
END


            SELECT 1 AS IsSuccessful, N'تم اضافة البيانات بنجاح' AS Message_;
            RETURN;
        END

        ----------------------------------------------------------------
        -- UPDATE
        ----------------------------------------------------------------
                    IF @Action = N'UPDATEUSERS'
                BEGIN
            
                    IF @nationalIDIssueDate_DT IS NULL
            BEGIN
                ;THROW 50001, N'صيغة تاريخ إصدار الهوية غير صحيحة. استخدم YYYY-MM-DD', 1;
            END
            
            IF @dateOfBirth_DT IS NULL
            BEGIN
                ;THROW 50001, N'صيغة تاريخ الميلاد غير صحيحة. استخدم YYYY-MM-DD', 1;
            END


            IF NULLIF(LTRIM(RTRIM(@NationalID)), N'') IS NULL
        BEGIN
            ;THROW 50001, N'رقم الهوية مطلوب', 1;
        END

                      IF NULLIF(LTRIM(RTRIM(@GeneralNo)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'الرقم العام مطلوب', 1;
            END




         IF (select count(*) 
                from dbo.Users ri
                where ri.usersActive = 1 AND RI.nationalID = @nationalID AND RI.usersID <> @usersID
                ) > 0
        BEGIN
            ;THROW 50001, N'رقم الهوية مستخدم مسبقا', 1;
        END


          IF (select count(*) 
                from dbo.Users ri
                inner join dbo.UsersDetails rd on ri.usersID = rd.usersID_FK
                where ri.usersActive = 1 and rd.userActive = 1 and rd.GeneralNo = @generalNo AND RI.usersID <> @usersID
                ) > 0
        BEGIN
            ;THROW 50001, N'الرقم العام مستخدم مسبقا', 1;
        END


        if(@nationalityID_FK_INT = 1)
        Begin
        IF TRY_CONVERT(BIGINT, @NationalID) IS NULL
        BEGIN
            ;THROW 50001, N'رقم الهوية الوطنية يجب أن يكون أرقام فقط', 1;
        END

        IF LEN(@NationalID) <> 10
        BEGIN
            ;THROW 50001, N'رقم الهوية الوطنية يجب أن يكون 10 أرقام', 1;
        END
        
        IF LEFT(@NationalID, 1) <> N'1'
        BEGIN
            ;THROW 50001, N'رقم الهوية الوطنية يجب أن يبدأ بالرقم 1', 1;
        END
        END



         IF (
            (NULLIF(LTRIM(RTRIM(@firstName_A)), N'') IS NULL) 
         OR (NULLIF(LTRIM(RTRIM(@secondName_A)), N'') IS NULL)
         OR (NULLIF(LTRIM(RTRIM(@thirdName_A)), N'') IS NULL)
         OR (NULLIF(LTRIM(RTRIM(@lastName_A)), N'') IS NULL)
         )
        BEGIN
            ;THROW 50001, N'الاسم العربي الرباعي مطلوب', 1;
        END





              IF NULLIF(LTRIM(RTRIM(@UsersAuthTypeID)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع الصلاحية مطلوب', 1;
            END




              IF NULLIF(LTRIM(RTRIM(@userTypeID_FK)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع المستخدم مطلوب', 1;
            END

              IF NULLIF(LTRIM(RTRIM(@IdaraID)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'اسم الادارة مطلوب', 1;
            END

              IF NULLIF(LTRIM(RTRIM(@nationalIDIssueDate)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'تاريخ اصدار الهوية مطلوب', 1;
            END

             IF NULLIF(LTRIM(RTRIM(@dateOfBirth)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'تاريخ الميلاد مطلوب', 1;
            END

             IF NULLIF(LTRIM(RTRIM(@genderID_FK)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع الجنس مطلوب', 1;
            END

             IF NULLIF(LTRIM(RTRIM(@religionID_FK)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع الديانة مطلوب', 1;
            END

             IF NULLIF(LTRIM(RTRIM(@maritalStatusID_FK)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع الحالة الاجتماعية مطلوب', 1;
            END

            IF NULLIF(LTRIM(RTRIM(@educationID_FK)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع الدرجة العلمية مطلوب', 1;
            END


            IF EXISTS
            (
                SELECT 1
                FROM  dbo.Users c
                WHERE c.nationalID = @nationalID
                  AND c.usersActive = 1 and c.usersID <> @usersID
            )
            BEGIN
                ;THROW 50001, N'المستخدم مضاف مسبقا', 1;
            END


            UPDATE  dbo.Users SET 
            
                  nationalID = @nationalID,
                  updatedby = updatedby +','+cast(@entryData as nvarchar),
                  updatedDate = updatedDate+','+cast(GETDATE() as nvarchar)

                  where usersID = @usersID
               

            IF @@ROWCOUNT = 0
            BEGIN
                ;THROW 50002, N'حصل خطأ في تعديل المستفيد', 1; -- برمجي
            END
           
            SET @Note = N'{'
                + N'"usersID": "'           + ISNULL(CONVERT(NVARCHAR(MAX), @usersID), '') + N'"'
                + N'"nationalID": "'           + ISNULL(CONVERT(NVARCHAR(MAX), @nationalID), '') + N'"'
                + N',"nationalIDTypeID_FK": "'      + ISNULL(CONVERT(NVARCHAR(MAX), 1), '') + N'"'
                + N',"usersStartDate": "'      + ISNULL(CONVERT(NVARCHAR(MAX), GETDATE(),23), '') + N'"'
                + N',"usersActive": "1"'
                + N',"entryData": "'                + ISNULL(CONVERT(NVARCHAR(MAX), @entryData), '') + N'"'
                + N',"hostName": "'                 + ISNULL(CONVERT(NVARCHAR(MAX), @hostName), '') + N'"'
                + N'}';

            INSERT INTO  dbo.AuditLog
            (
                  TableName
                , ActionType
                , RecordID
                , PerformedBy
                , Notes
            )
            VALUES
            (
                  N'[dbo].[UsersSP]'
                , N'UPDATEUSERS'
                , ISNULL(@usersID, 0)
                , @entryData
                , @Note
            );



            
            DECLARE @PreservedShowFullDashboard BIT = 0;

            SELECT @PreservedShowFullDashboard =
                   ISNULL(ud.ShowFullDashboard, 0)
            FROM dbo.UsersDetails ud WITH (UPDLOCK, HOLDLOCK)
            WHERE ud.usersID_FK = @usersID
              AND ud.userActive = 1;

            UPDATE  dbo.UsersDetails SET 
            
                  userActive = 0,canceldBy = cast(@entryData as nvarchar(50)),UDendDate=GETDATE(),userNote =  N' سبب اخر تعديل : ' +@userNote
                  where usersID_FK = @usersID
               

            IF @@ROWCOUNT = 0
            BEGIN
                ;THROW 50002, N'حصل خطأ في تعديل المستفيد', 1; -- برمجي
            END


            INSERT INTO  dbo.UsersDetails
            (
                 [usersID_FK]
                ,[GeneralNo]
                ,[userTypeID_FK]
                ,[firstName_A]
                ,[secondName_A]
                ,[thirdName_A]
                ,[forthName_A]
                ,[lastName_A]
                ,[firstName_E]
                ,[secondName_E]
                ,[thirdName_E]
                ,[forthName_E]
                ,[lastName_E]
                ,[nationalIDIssueDate]
                ,[dateOfBirth]
                ,[genderID_FK]
                ,[nationalityID_FK]
                ,[religionID_FK]
                ,[maritalStatusID_FK]
                ,[educationID_FK]
                ,[userActive]
                ,[userNote]
                ,[usersAuthTypeID_FK]
                ,[IdaraID]
                ,[entryData]
                ,hostName
                ,[ShowFullDashboard]
            )
            VALUES
            (
                  @usersID
                , @GeneralNo
                , @userTypeID_FK 
                , @firstName_A                
                , @secondName_A               
                , @thirdName_A                
                , @forthName_A                
                , @lastName_A                 
                , @firstName_E                
                , @secondName_E               
                , @thirdName_E                
                , @forthName_E                
                , @lastName_E  
                , @nationalIDIssueDate_DT               
                , @dateOfBirth_DT                
                , @genderID_FK                
                , @nationalityID_FK           
                , @religionID_FK              
                , @maritalStatusID_FK         
                , @educationID_FK   
                , 1
                , @userNote                   
                , @UsersAuthTypeID                               
                , @IdaraID
                , @entryData
                , @hostName
                , @PreservedShowFullDashboard
            );

             

            DECLARE @NewID2 BIGINT,@Note2 NVARCHAR(MAX)
            SET @NewID2 = SCOPE_IDENTITY();
            IF @NewID2 IS NULL OR @NewID1 <= 0
            BEGIN
                ;THROW 50002, N'حصل خطأ في تعديل البيانات - NewID2', 1; -- برمجي
            END
            SET @Note2 = N'{'
                + N'"usersID_FK": "'           + ISNULL(CONVERT(NVARCHAR(MAX), @NewID), '') + N'"'
                + N',"GeneralNo": "'      + ISNULL(CONVERT(NVARCHAR(MAX), @GeneralNo), '') + N'"'
                + N',"userTypeID_FK": "'      + ISNULL(CONVERT(NVARCHAR(MAX), @userTypeID_FK), '') + N'"'
                + N',"firstName_A": "' + ISNULL(CONVERT(NVARCHAR(MAX), @firstName_A), '') + N'"'
                + N',"secondName_A": "' + ISNULL(CONVERT(NVARCHAR(MAX), @secondName_A), '') + N'"'
                + N',"thirdName_A": "' + ISNULL(CONVERT(NVARCHAR(MAX), @thirdName_A), '') + N'"'
                + N',"forthName_A": "' + ISNULL(CONVERT(NVARCHAR(MAX), @forthName_A), '') + N'"'
                + N',"lastName_A": "' + ISNULL(CONVERT(NVARCHAR(MAX), @lastName_A), '') + N'"'
                + N',"firstName_E": "' + ISNULL(CONVERT(NVARCHAR(MAX), @firstName_E), '') + N'"'
                + N',"secondName_E": "' + ISNULL(CONVERT(NVARCHAR(MAX), @secondName_E), '') + N'"'
                + N',"thirdName_E": "' + ISNULL(CONVERT(NVARCHAR(MAX), @thirdName_E), '') + N'"'
                + N',"forthName_E": "' + ISNULL(CONVERT(NVARCHAR(MAX), @forthName_E), '') + N'"'
                + N',"lastName_E": "' + ISNULL(CONVERT(NVARCHAR(MAX), @lastName_E), '') + N'"'
                + N',"nationalIDIssueDate": "' + ISNULL(CONVERT(NVARCHAR(MAX), @nationalIDIssueDate), '') + N'"'
                + N',"dateOfBirth": "' + ISNULL(CONVERT(NVARCHAR(MAX), @dateOfBirth), '') + N'"'
                + N',"genderID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @genderID_FK), '') + N'"'
                + N',"nationalityID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @nationalityID_FK), '') + N'"'
                + N',"religionID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @religionID_FK), '') + N'"'
                + N',"maritalStatusID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @maritalStatusID_FK), '') + N'"'
                + N',"educationID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @educationID_FK), '') + N'"'
                + N',"userActive": "1"'
                + N',"userNote": "' + ISNULL(CONVERT(NVARCHAR(MAX), @userNote), '') + N'"'
                + N',"usersAuthTypeID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @UsersAuthTypeID), '') + N'"'
                + N',"IdaraID": "'               + ISNULL(CONVERT(NVARCHAR(MAX), @idaraID_FK), '') + N'"'
                + N',"entryData": "'                + ISNULL(CONVERT(NVARCHAR(MAX), @entryData), '') + N'"'
                + N',"hostName": "'                 + ISNULL(CONVERT(NVARCHAR(MAX), @hostName), '') + N'"'
                + N'}';

            INSERT INTO  dbo.AuditLog
            (
                  TableName
                , ActionType
                , RecordID
                , PerformedBy
                , Notes
            )
            VALUES
            (
                  N'[dbo].[UsersSP]'
                , N'UPDATEUSERS'
                , ISNULL(@NewID2, 0)
                , @entryData
                , @Note2
            );




              UPDATE ud
                SET ud.UDActive = 0,ud.UDEndDate = GETDATE(),ud.CanceldBy = cast(@entryData as nvarchar(50))+','+convert(nvarchar(10),GETDATE(),23)
                FROM dbo.Distributor d
                INNER JOIN dbo.UserDistributor ud 
                    ON ud.distributorID_FK = d.distributorID
                   AND d.distributorType_FK = 1
                WHERE ud.userID_FK = @usersID;


                
            
            INSERT INTO  dbo.UserDistributor
            (
                  userID_FK
                , distributorID_FK
                , UDStartDate
                , UDActive
                , entryData
                , hostName
            )
            VALUES
            (
                  @usersID
                , @distributorID
                , GETDATE()
                , 1
                , @entryData
                , @hostName
            );

            IF @@ROWCOUNT = 0
            BEGIN
                ;THROW 50002, N'حصل خطأ في تعديل المستفيد', 1; -- برمجي
            END

            DECLARE @NewID200 BIGINT,@Note200 NVARCHAR(MAX)
            SET @NewID200 = SCOPE_IDENTITY();

            
            IF @NewID200 IS NULL OR @NewID200 <= 0
            BEGIN
                ;THROW 50002, N'حصل خطأ في تعديل البيانات - Identity', 1; -- برمجي
            END
            SET @Note200 = N'{'
                + N'"userID_FK": "'           + ISNULL(CONVERT(NVARCHAR(MAX), @NewID), '') + N'"'
                + N'"distributorID_FK": "'           + ISNULL(CONVERT(NVARCHAR(MAX), @nationalID), '') + N'"'
                + N',"UDStartDate": "'      + ISNULL(CONVERT(NVARCHAR(MAX), GETDATE(),23), '') + N'"'
                + N',"usersActive": "1"'
                + N',"entryData": "'                + ISNULL(CONVERT(NVARCHAR(MAX), @entryData), '') + N'"'
                + N',"hostName": "'                 + ISNULL(CONVERT(NVARCHAR(MAX), @hostName), '') + N'"'
                + N'}';

            INSERT INTO  dbo.AuditLog
            (
                  TableName
                , ActionType
                , RecordID
                , PerformedBy
                , Notes
            )
            VALUES
            (
                  N'[dbo].[UsersSP]'
                , N'INSERTUSER'
                , ISNULL(@NewID200, 0)
                , @entryData
                , @Note200
            );

            SELECT 1 AS IsSuccessful, N'تم تعديل البيانات بنجاح' AS Message_;
            RETURN;
        END

          ----------------------------------------------------------------
        -- REACTIVATEUSER
        ----------------------------------------------------------------
        IF @Action = N'REACTIVATEUSER'
        BEGIN
            DECLARE @ReactivateUsersID BIGINT =
                TRY_CONVERT(BIGINT, NULLIF(LTRIM(RTRIM(@usersID)), N''));
            DECLARE @ReactivateNationalID NVARCHAR(20);
            DECLARE @ReactivateUsersActive BIT;

            IF @ReactivateUsersID IS NULL
            BEGIN
                ;THROW 50001, N'معرف المستخدم غير صحيح', 1;
            END;

            SELECT
                  @ReactivateNationalID = u.nationalID
                , @ReactivateUsersActive = CONVERT(BIT, CASE WHEN EXISTS
                  (
                      SELECT 1
                      FROM dbo.UsersDetails activeDetails
                      WHERE activeDetails.usersID_FK = u.usersID
                        AND activeDetails.userActive = 1
                  ) THEN 1 ELSE 0 END)
            FROM dbo.Users u WITH (UPDLOCK, HOLDLOCK)
            WHERE u.usersID = @ReactivateUsersID;

            IF @ReactivateNationalID IS NULL
            BEGIN
                ;THROW 50001, N'المستخدم غير موجود بالنظام', 1;
            END;

            IF ISNULL(@ReactivateUsersActive, 0) = 1
            BEGIN
                ;THROW 50001, N'حساب المستخدم نشط بالفعل', 1;
            END;

            DECLARE @SourceUsersDetailsID BIGINT;

            SELECT TOP (1) @SourceUsersDetailsID = details.usersDetailsID
            FROM dbo.UsersDetails details WITH (UPDLOCK, HOLDLOCK)
            WHERE details.usersID_FK = @ReactivateUsersID
            ORDER BY details.usersDetailsID DESC;

            IF @SourceUsersDetailsID IS NULL
            BEGIN
                ;THROW 50001, N'لا توجد بيانات تفاصيل سابقة للمستخدم لإعادة تنشيطه', 1;
            END;

            -- معالجة السجلات القديمة التي عُطّل فيها جدول Users بالطريقة السابقة.
            UPDATE dbo.Users
            SET
                  usersActive = 1
                , updatedby = CONCAT(ISNULL(updatedby, N''), N'|REACTIVATED_BY:', ISNULL(@entryData, N''))
                , updatedDate = CONCAT(ISNULL(updatedDate, N''), N'|', CONVERT(NVARCHAR(23), GETDATE(), 121))
            WHERE usersID = @ReactivateUsersID
              AND usersActive = 0;

            INSERT INTO dbo.UsersDetails
            (
                  usersID_FK, GeneralNo, userTypeID_FK
                , firstName_A, secondName_A, thirdName_A, forthName_A, lastName_A
                , firstName_E, secondName_E, thirdName_E, forthName_E, lastName_E
                , nationalIDIssueDate, nationalIDExpiryDate, nationalIDIssuePlaceCityID_FK
                , dateOfBirth, birthPlaceCityID_FK, genderID_FK, nationalityID_FK
                , religionID_FK, bloodID_FK, maritalStatusID_FK, educationID_FK
                , userActive, userNote, usersAuthTypeID_FK, UDendDate
                , canceldBy, canceldWhy, IdaraID, entryDate, entryData, hostName
            )
            SELECT
                  sourceDetails.usersID_FK, sourceDetails.GeneralNo, sourceDetails.userTypeID_FK
                , sourceDetails.firstName_A, sourceDetails.secondName_A, sourceDetails.thirdName_A, sourceDetails.forthName_A, sourceDetails.lastName_A
                , sourceDetails.firstName_E, sourceDetails.secondName_E, sourceDetails.thirdName_E, sourceDetails.forthName_E, sourceDetails.lastName_E
                , sourceDetails.nationalIDIssueDate, sourceDetails.nationalIDExpiryDate, sourceDetails.nationalIDIssuePlaceCityID_FK
                , sourceDetails.dateOfBirth, sourceDetails.birthPlaceCityID_FK, sourceDetails.genderID_FK, sourceDetails.nationalityID_FK
                , sourceDetails.religionID_FK, sourceDetails.bloodID_FK, sourceDetails.maritalStatusID_FK, sourceDetails.educationID_FK
                , 1, sourceDetails.userNote, sourceDetails.usersAuthTypeID_FK, NULL
                , NULL, NULL, sourceDetails.IdaraID, GETDATE(), @entryData, @hostName
            FROM dbo.UsersDetails sourceDetails
            WHERE sourceDetails.usersDetailsID = @SourceUsersDetailsID;

            IF @@ROWCOUNT = 0
            BEGIN
                ;THROW 50002, N'حصل خطأ في إعادة تنشيط المستخدم', 1;
            END;

            DECLARE @ReactivateNote NVARCHAR(MAX) = N'{'
                + N'"usersID": "' + CONVERT(NVARCHAR(30), @ReactivateUsersID) + N'"'
                + N',"nationalID": "' + ISNULL(@ReactivateNationalID, N'') + N'"'
                + N',"userActive": "1"'
                + N',"entryData": "' + ISNULL(@entryData, N'') + N'"'
                + N',"hostName": "' + ISNULL(@hostName, N'') + N'"'
                + N'}';

            INSERT INTO dbo.AuditLog
            (
                  TableName
                , ActionType
                , RecordID
                , PerformedBy
                , Notes
            )
            VALUES
            (
                  N'[dbo].[UsersSP]'
                , N'REACTIVATEUSER'
                , @ReactivateUsersID
                , @entryData
                , @ReactivateNote
            );

            INSERT INTO dbo.AuthenticationAuditLog
            (
                  EventType
                , UsersID_FK
                , LoginIdentifier
                , IsSuccessful
                , HostName
                , RequestPath
            )
            VALUES
            (
                  N'ACCOUNT_REACTIVATED'
                , @ReactivateUsersID
                , @ReactivateNationalID
                , 1
                , NULLIF(LTRIM(RTRIM(@hostName)), N'')
                , N'/ControlPanel/Users'
            );

            SELECT 1 AS IsSuccessful, N'تمت إعادة تنشيط حساب المستخدم بنجاح' AS Message_;
            RETURN;
        END


          ----------------------------------------------------------------
        -- DELETEUSERS
        ----------------------------------------------------------------
        IF @Action = N'DELETEUSERS'
        BEGIN
            DECLARE @DeactivateUsersID BIGINT =
                TRY_CONVERT(BIGINT, NULLIF(LTRIM(RTRIM(@usersID)), N''));
            DECLARE @DeactivateReason NVARCHAR(4000) =
                NULLIF(LTRIM(RTRIM(@userNote)), N'');
            DECLARE @DeactivatedUsersDetailsID BIGINT;

            IF @DeactivateUsersID IS NULL
            BEGIN
                ;THROW 50001, N'معرف المستخدم غير صحيح', 1;
            END;

            IF @DeactivateReason IS NULL
            BEGIN
                ;THROW 50001, N'سبب تعطيل المستخدم مطلوب', 1;
            END;

            SELECT TOP (1) @DeactivatedUsersDetailsID = details.usersDetailsID
            FROM dbo.UsersDetails details WITH (UPDLOCK, HOLDLOCK)
            WHERE details.usersID_FK = @DeactivateUsersID
              AND details.userActive = 1
            ORDER BY details.usersDetailsID DESC;

            IF @DeactivatedUsersDetailsID IS NULL
            BEGIN
                ;THROW 50001, N'حساب المستخدم معطل بالفعل أو لا يوجد له سجل نشط', 1;
            END;

            UPDATE dbo.UsersDetails
            SET
                  userActive = 0
                , UDendDate = GETDATE()
                , canceldWhy = @DeactivateReason
                , canceldBy = NULLIF(LTRIM(RTRIM(@entryData)), N'')
            WHERE usersDetailsID = @DeactivatedUsersDetailsID
              AND userActive = 1;

            IF @@ROWCOUNT = 0
            BEGIN
                ;THROW 50002, N'حصل خطأ في تعطيل المستخدم', 1;
            END;

            DECLARE @DeactivateNote NVARCHAR(MAX) = N'{'
                + N'"usersID": "' + CONVERT(NVARCHAR(30), @DeactivateUsersID) + N'"'
                + N',"usersDetailsID": "' + CONVERT(NVARCHAR(30), @DeactivatedUsersDetailsID) + N'"'
                + N',"canceldWhy": "' + REPLACE(@DeactivateReason, N'"', N'\"') + N'"'
                + N',"canceldBy": "' + ISNULL(@entryData, N'') + N'"'
                + N',"hostName": "' + ISNULL(@hostName, N'') + N'"'
                + N'}';

            INSERT INTO dbo.AuditLog
            (
                  TableName
                , ActionType
                , RecordID
                , PerformedBy
                , Notes
            )
            VALUES
            (
                  N'[dbo].[UsersDetails]'
                , N'DELETEUSERS'
                , @DeactivatedUsersDetailsID
                , @entryData
                , @DeactivateNote
            );

            SELECT 1 AS IsSuccessful, N'تم تعطيل المستخدم بنجاح' AS Message_;
            RETURN;
        END

          ----------------------------------------------------------------
        -- DELETEUSERS
        ----------------------------------------------------------------
                    IF @Action = N'DELETEUSERS_LEGACY'
                BEGIN
            
                    IF @nationalIDIssueDate_DT IS NULL
            BEGIN
                ;THROW 50001, N'صيغة تاريخ إصدار الهوية غير صحيحة. استخدم YYYY-MM-DD', 1;
            END
            
            IF @dateOfBirth_DT IS NULL
            BEGIN
                ;THROW 50001, N'صيغة تاريخ الميلاد غير صحيحة. استخدم YYYY-MM-DD', 1;
            END


            IF NULLIF(LTRIM(RTRIM(@NationalID)), N'') IS NULL
        BEGIN
            ;THROW 50001, N'رقم الهوية مطلوب', 1;
        END

                      IF NULLIF(LTRIM(RTRIM(@GeneralNo)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'الرقم العام مطلوب', 1;
            END




         IF (select count(*) 
                from dbo.Users ri
                where ri.usersActive = 1 AND RI.nationalID = @nationalID AND RI.usersID <> @usersID
                ) > 0
        BEGIN
            ;THROW 50001, N'رقم الهوية مستخدم مسبقا', 1;
        END


          IF (select count(*) 
                from dbo.Users ri
                inner join dbo.UsersDetails rd on ri.usersID = rd.usersID_FK
                where ri.usersActive = 1 and rd.userActive = 1 and rd.GeneralNo = @generalNo AND RI.usersID <> @usersID
                ) > 0
        BEGIN
            ;THROW 50001, N'الرقم العام مستخدم مسبقا', 1;
        END


        if(@nationalityID_FK_INT = 1)
        Begin
        IF TRY_CONVERT(BIGINT, @NationalID) IS NULL
        BEGIN
            ;THROW 50001, N'رقم الهوية الوطنية يجب أن يكون أرقام فقط', 1;
        END

        IF LEN(@NationalID) <> 10
        BEGIN
            ;THROW 50001, N'رقم الهوية الوطنية يجب أن يكون 10 أرقام', 1;
        END
        
        IF LEFT(@NationalID, 1) <> N'1'
        BEGIN
            ;THROW 50001, N'رقم الهوية الوطنية يجب أن يبدأ بالرقم 1', 1;
        END
        END



         IF (
            (NULLIF(LTRIM(RTRIM(@firstName_A)), N'') IS NULL) 
         OR (NULLIF(LTRIM(RTRIM(@secondName_A)), N'') IS NULL)
         OR (NULLIF(LTRIM(RTRIM(@thirdName_A)), N'') IS NULL)
         OR (NULLIF(LTRIM(RTRIM(@lastName_A)), N'') IS NULL)
         )
        BEGIN
            ;THROW 50001, N'الاسم العربي الرباعي مطلوب', 1;
        END





              IF NULLIF(LTRIM(RTRIM(@UsersAuthTypeID)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع الصلاحية مطلوب', 1;
            END




              IF NULLIF(LTRIM(RTRIM(@userTypeID_FK)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع المستخدم مطلوب', 1;
            END

              IF NULLIF(LTRIM(RTRIM(@IdaraID)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'اسم الادارة مطلوب', 1;
            END

              IF NULLIF(LTRIM(RTRIM(@nationalIDIssueDate)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'تاريخ اصدار الهوية مطلوب', 1;
            END

             IF NULLIF(LTRIM(RTRIM(@dateOfBirth)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'تاريخ الميلاد مطلوب', 1;
            END

             IF NULLIF(LTRIM(RTRIM(@genderID_FK)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع الجنس مطلوب', 1;
            END

             IF NULLIF(LTRIM(RTRIM(@religionID_FK)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع الديانة مطلوب', 1;
            END

             IF NULLIF(LTRIM(RTRIM(@maritalStatusID_FK)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع الحالة الاجتماعية مطلوب', 1;
            END

            IF NULLIF(LTRIM(RTRIM(@educationID_FK)), N'') IS NULL
            BEGIN
                ;THROW 50001, N'نوع الدرجة العلمية مطلوب', 1;
            END



            UPDATE  dbo.Users SET 
            
                  usersActive = 0,
                  updatedby = updatedby +','+cast(@entryData as nvarchar),
                  updatedDate = updatedDate+','+cast(GETDATE() as nvarchar)

                  where usersID = @usersID
               

            IF @@ROWCOUNT = 0
            BEGIN
                ;THROW 50002, N'حصل خطأ في تعطيل المستفيد', 1; -- برمجي
            END
           
            SET @Note = N'{'
                + N'"usersID": "'           + ISNULL(CONVERT(NVARCHAR(MAX), @usersID), '') + N'"'
                + N'"nationalID": "'           + ISNULL(CONVERT(NVARCHAR(MAX), @nationalID), '') + N'"'
                + N',"nationalIDTypeID_FK": "'      + ISNULL(CONVERT(NVARCHAR(MAX), 1), '') + N'"'
                + N',"usersStartDate": "'      + ISNULL(CONVERT(NVARCHAR(MAX), GETDATE(),23), '') + N'"'
                + N',"usersActive": "1"'
                + N',"entryData": "'                + ISNULL(CONVERT(NVARCHAR(MAX), @entryData), '') + N'"'
                + N',"hostName": "'                 + ISNULL(CONVERT(NVARCHAR(MAX), @hostName), '') + N'"'
                + N'}';

            INSERT INTO  dbo.AuditLog
            (
                  TableName
                , ActionType
                , RecordID
                , PerformedBy
                , Notes
            )
            VALUES
            (
                  N'[dbo].[UsersSP]'
                , N'DELETEUSERS'
                , ISNULL(@usersID, 0)
                , @entryData
                , @Note
            );






            
            UPDATE  dbo.UsersDetails SET 
            
                  userActive = 0,UDendDate = GETDATE(),canceldBy = cast(@entryData as nvarchar(50))+','+convert(nvarchar(10),GETDATE(),23),userNote =  N' تم التعطيل بسبب : ' +@userNote
                  where usersID_FK = @usersID
               

            IF @@ROWCOUNT = 0
            BEGIN
                ;THROW 50002, N'حصل خطأ في تعطيل المستفيد', 1; -- برمجي
            END


            DECLARE @NewID3 BIGINT,@Note3 NVARCHAR(MAX)
            SET @NewID3 = SCOPE_IDENTITY();
            IF @NewID3 IS NULL OR @NewID1 <= 0
            BEGIN
                ;THROW 50002, N'حصل خطأ في تعطيل البيانات - NewID2', 1; -- برمجي
            END
            SET @Note3 = N'{'
                + N'"usersID_FK": "'           + ISNULL(CONVERT(NVARCHAR(MAX), @NewID), '') + N'"'
                + N',"GeneralNo": "'      + ISNULL(CONVERT(NVARCHAR(MAX), @GeneralNo), '') + N'"'
                + N',"userTypeID_FK": "'      + ISNULL(CONVERT(NVARCHAR(MAX), @userTypeID_FK), '') + N'"'
                + N',"firstName_A": "' + ISNULL(CONVERT(NVARCHAR(MAX), @firstName_A), '') + N'"'
                + N',"secondName_A": "' + ISNULL(CONVERT(NVARCHAR(MAX), @secondName_A), '') + N'"'
                + N',"thirdName_A": "' + ISNULL(CONVERT(NVARCHAR(MAX), @thirdName_A), '') + N'"'
                + N',"forthName_A": "' + ISNULL(CONVERT(NVARCHAR(MAX), @forthName_A), '') + N'"'
                + N',"lastName_A": "' + ISNULL(CONVERT(NVARCHAR(MAX), @lastName_A), '') + N'"'
                + N',"firstName_E": "' + ISNULL(CONVERT(NVARCHAR(MAX), @firstName_E), '') + N'"'
                + N',"secondName_E": "' + ISNULL(CONVERT(NVARCHAR(MAX), @secondName_E), '') + N'"'
                + N',"thirdName_E": "' + ISNULL(CONVERT(NVARCHAR(MAX), @thirdName_E), '') + N'"'
                + N',"forthName_E": "' + ISNULL(CONVERT(NVARCHAR(MAX), @forthName_E), '') + N'"'
                + N',"lastName_E": "' + ISNULL(CONVERT(NVARCHAR(MAX), @lastName_E), '') + N'"'
                + N',"nationalIDIssueDate": "' + ISNULL(CONVERT(NVARCHAR(MAX), @nationalIDIssueDate), '') + N'"'
                + N',"dateOfBirth": "' + ISNULL(CONVERT(NVARCHAR(MAX), @dateOfBirth), '') + N'"'
                + N',"genderID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @genderID_FK), '') + N'"'
                + N',"nationalityID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @nationalityID_FK), '') + N'"'
                + N',"religionID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @religionID_FK), '') + N'"'
                + N',"maritalStatusID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @maritalStatusID_FK), '') + N'"'
                + N',"educationID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @educationID_FK), '') + N'"'
                + N',"userActive": "1"'
                + N',"userNote": "' + ISNULL(CONVERT(NVARCHAR(MAX), @userNote), '') + N'"'
                + N',"usersAuthTypeID_FK": "' + ISNULL(CONVERT(NVARCHAR(MAX), @UsersAuthTypeID), '') + N'"'
                + N',"IdaraID": "'               + ISNULL(CONVERT(NVARCHAR(MAX), @idaraID_FK), '') + N'"'
                + N',"entryData": "'                + ISNULL(CONVERT(NVARCHAR(MAX), @entryData), '') + N'"'
                + N',"hostName": "'                 + ISNULL(CONVERT(NVARCHAR(MAX), @hostName), '') + N'"'
                + N'}';

            INSERT INTO  dbo.AuditLog
            (
                  TableName
                , ActionType
                , RecordID
                , PerformedBy
                , Notes
            )
            VALUES
            (
                  N'[dbo].[UsersSP]'
                , N'DELETEUSERS'
                , ISNULL(@NewID3, 0)
                , @entryData
                , @Note3
            );




             UPDATE ud
                SET ud.UDActive = 0,ud.UDEndDate = GETDATE(),ud.CanceldBy = cast(@entryData as nvarchar(50))+','+convert(nvarchar(10),GETDATE(),23)
                FROM dbo.Distributor d
                INNER JOIN dbo.UserDistributor ud 
                    ON ud.distributorID_FK = d.distributorID
                   AND d.distributorType_FK = 1
                WHERE ud.userID_FK = @usersID;


            SELECT 1 AS IsSuccessful, N'تم تعطيل المستخدم بنجاح' AS Message_;
            RETURN;
        END


        ----------------------------------------------------------------
        -- Unknown Action
        ----------------------------------------------------------------
        ELSE
        BEGIN
            ;THROW 50001, N'العملية غير مسجلة', 1;
        END

    END TRY
    BEGIN CATCH
        IF @tc = 0 AND XACT_STATE() <> 0
            ROLLBACK;

        ;THROW;
    END CATCH
END

GO

