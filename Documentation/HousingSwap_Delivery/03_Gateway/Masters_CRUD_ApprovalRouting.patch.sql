-- DRAFT: corrected page ownership per user decision 2026-12-17.
-- Source baseline eb3932bc71caf71161502186da332d0f32a3a8db.
-- Remove dormant HousingSwapPreparation route only in final reviewed deployment.
-- Insert request fragment before existing HousingSwapRequest branch.
-- Approval branch retains ONLY approve/reject and existing authorization.
-- p32 cutoff; execution scalar candidate uses p33/p34 and p43-p50; JSON built only server-side.
THROW 51000,N'مسودة توجيه التبديل؛ لا تنفذ منفردة.',1;
/*
-- Candidate meter actions; use existing /crud/update and secure session parameters.
-- p01 request, p24 request RV, p31 swap RV, p35 reservation, p36 meter,
-- p37 new read, p38 read RV, p23 reason. No new transport or controller endpoint.
-- Keep this branch ahead of the original HousingSwapRequest branch.
ELSE IF @pageName_ = 'HousingSwapRequest' AND @ActionType IN
    (N'INSERTHOUSINGSWAPMETERREAD',N'UPDATEHOUSINGSWAPMETERREAD',N'APPROVEHOUSINGSWAPMETERREAD')
BEGIN
    IF NOT EXISTS(SELECT 1 FROM dbo.V_GetListUserPermission v
        WHERE v.userID=@entrydata AND v.menuName_E=@pageName_ AND v.permissionTypeName_E=@ActionType)
    BEGIN
        SET @ok=0; SET @msg=N'عفوا لاتملك صلاحية لهذه العملية'; GOTO Finish;
    END;
    DECLARE @HSMRequest BIGINT=TRY_CONVERT(BIGINT,@parameter_01),
            @HSMReservation BIGINT=TRY_CONVERT(BIGINT,@parameter_35),
            @HSMMeter BIGINT=TRY_CONVERT(BIGINT,@parameter_36);
    IF @HSMRequest IS NULL OR @HSMRequest<=0
       OR @HSMReservation IS NULL OR @HSMReservation<=0
       OR @HSMMeter IS NULL OR @HSMMeter<=0
       OR ISNULL(DATALENGTH(@parameter_24),0)<>36 OR TRY_CONVERT(BINARY(8),@parameter_24,1) IS NULL
       OR ISNULL(DATALENGTH(@parameter_31),0)<>36 OR TRY_CONVERT(BINARY(8),@parameter_31,1) IS NULL
       OR (@ActionType<>N'INSERTHOUSINGSWAPMETERREAD' AND
           (ISNULL(DATALENGTH(@parameter_38),0)<>36 OR TRY_CONVERT(BINARY(8),@parameter_38,1) IS NULL))
       OR (@ActionType=N'INSERTHOUSINGSWAPMETERREAD' AND NULLIF(@parameter_38,N'') IS NOT NULL)
       OR (@ActionType=N'APPROVEHOUSINGSWAPMETERREAD' AND NULLIF(@parameter_37,N'') IS NOT NULL)
       OR DATALENGTH(@parameter_37)>2000 OR DATALENGTH(@parameter_23)>2000
       THROW 50001,N'بيانات قراءة عداد التبديل غير صحيحة.',1;
    DELETE FROM @Result;
    INSERT INTO @Result(IsSuccessful,Message_)
    EXEC Housing.HousingSwapMeterReadSP @Action=@ActionType,@ActionID=@HSMRequest,
        @ReservationID=@HSMReservation,@meterID=@HSMMeter,
        @NewMeterReadValue=@parameter_37,@RowVersionToken=@parameter_24,
        @SwapRowVersionToken=@parameter_31,@MeterReadRowVersionToken=@parameter_38,
        @Notes=@parameter_23,@idaraID_FK=@idaraID,@entryData=@entrydata,@hostName=@hostName;
    IF (SELECT COUNT(*) FROM @Result)<>1
        THROW 50002,N'نتيجة إجراء قراءة التبديل غير متسقة.',1;
    SELECT @ok=IsSuccessful,@msg=Message_ FROM @Result;
    GOTO Finish;
END

-- Insert immediately before the existing HousingSwapRequest branch.
-- Existing request creation/edit/cancellation actions remain unchanged.
ELSE IF @pageName_ = 'HousingSwapRequest' AND @ActionType IN(N'RESERVEHOUSINGSWAP',N'CANCELHOUSINGSWAP',N'PREPAREHOUSINGSWAP',N'EXECUTEHOUSINGSWAP')
BEGIN
    IF NOT EXISTS(SELECT 1 FROM dbo.V_GetListUserPermission v
        WHERE v.userID=@entrydata AND v.menuName_E=@pageName_ AND v.permissionTypeName_E=@ActionType)
    BEGIN
        SET @ok=0; SET @msg=N'عفوا لاتملك صلاحية لهذه العملية'; GOTO Finish;
    END;
    DELETE FROM @Result;
    IF @ActionType IN(N'RESERVEHOUSINGSWAP',N'CANCELHOUSINGSWAP',N'PREPAREHOUSINGSWAP',N'EXECUTEHOUSINGSWAP')
    BEGIN
        DECLARE @HSRouteRequest BIGINT=TRY_CONVERT(BIGINT,@parameter_01),
                @HSRouteTarget BIGINT=TRY_CONVERT(BIGINT,NULLIF(@parameter_30,N'')),
                @HSRouteCutoff DATE=TRY_CONVERT(DATE,@parameter_32,23);
        IF @HSRouteRequest IS NULL OR @HSRouteRequest<=0
          OR ISNULL(DATALENGTH(@parameter_24),0)<>36
          OR TRY_CONVERT(BINARY(8),@parameter_24,1) IS NULL
          OR (@ActionType<>N'RESERVEHOUSINGSWAP' AND
              (ISNULL(DATALENGTH(@parameter_31),0)<>36 OR TRY_CONVERT(BINARY(8),@parameter_31,1) IS NULL))
          OR DATALENGTH(@parameter_23)>2000
          OR (NULLIF(@parameter_30,N'') IS NOT NULL AND
              (@ActionType<>N'RESERVEHOUSINGSWAP' OR @HSRouteTarget IS NULL OR @HSRouteTarget<=0))
            THROW 50001,N'بيانات طلب التبديل أو نسخة السجل غير صحيحة.',1;
        IF @ActionType=N'RESERVEHOUSINGSWAP'
        BEGIN
            INSERT INTO @Result(IsSuccessful,Message_)
            EXEC Housing.HousingSwapPreparationSP @Action=@ActionType,@ActionID=@HSRouteRequest,
                @VacantTargetBuildingID=@HSRouteTarget,@RowVersionToken=@parameter_24,
                @SwapRowVersionToken=@parameter_31,@Notes=@parameter_23,
                @idaraID_FK=@idaraID,@entryData=@entrydata,@hostName=@hostName;
        END
        ELSE IF @ActionType=N'CANCELHOUSINGSWAP'
        BEGIN
            -- Candidate unified compensation handles both initial and prepared stages.
            -- Until tested, preserve original initial cancellation; do not switch production.
            INSERT INTO @Result(IsSuccessful,Message_)
            EXEC Housing.CancelPreparedHousingSwap @ActionID=@HSRouteRequest,
                @RowVersionToken=@parameter_24,@SwapRowVersionToken=@parameter_31,
                @Notes=@parameter_23,@idaraID_FK=@idaraID,@entryData=@entrydata,@hostName=@hostName;
        END
        ELSE IF @ActionType=N'PREPAREHOUSINGSWAP'
        BEGIN
            IF @HSRouteCutoff IS NULL OR CONVERT(NVARCHAR(10),@HSRouteCutoff,23)<>@parameter_32
                THROW 50001,N'تاريخ القطع غير صحيح.',1;
            -- Cutoff still requires server-side business validation in the worker.
            INSERT INTO @Result(IsSuccessful,Message_)
            EXEC Housing.PrepareHousingSwapFinancial @ActionID=@HSRouteRequest,
                @RowVersionToken=@parameter_24,@SwapRowVersionToken=@parameter_31,@Cutoff=@HSRouteCutoff,
                @idaraID_FK=@idaraID,@entryData=@entrydata,@hostName=@hostName;
        END
        ELSE IF @ActionType=N'EXECUTEHOUSINGSWAP'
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
              (TRY_CONVERT(BIGINT,NULLIF(@parameter_33,N'')),TRY_CONVERT(BIGINT,NULLIF(@parameter_34,N'')),
               @parameter_43,@parameter_44,@parameter_45,@parameter_33,@parameter_34);
            IF NULLIF(@parameter_46,N'') IS NOT NULL OR NULLIF(@parameter_47,N'') IS NOT NULL
               OR NULLIF(@parameter_48,N'') IS NOT NULL OR NULLIF(@parameter_49,N'') IS NOT NULL OR NULLIF(@parameter_50,N'') IS NOT NULL
                INSERT @HSRouteParty VALUES
                (TRY_CONVERT(BIGINT,NULLIF(@parameter_46,N'')),TRY_CONVERT(BIGINT,NULLIF(@parameter_47,N'')),
                 @parameter_48,@parameter_49,@parameter_50,@parameter_46,@parameter_47);
            IF EXISTS(SELECT 1 FROM @HSRouteParty WHERE DetailID IS NULL OR DetailID<=0
                OR (NULLIF(PeriodText,N'') IS NOT NULL AND (AssignPeriodID IS NULL OR AssignPeriodID<=0))
                OR NULLIF(LTRIM(RTRIM(LetterNo)),N'') IS NULL OR DATALENGTH(LetterNo)>400
                OR TRY_CONVERT(DATE,LetterDateText,23) IS NULL OR DATALENGTH(LetterDateText)<>20
                OR CONVERT(NVARCHAR(10),TRY_CONVERT(DATE,LetterDateText,23),23)<>LetterDateText
                OR TRY_CONVERT(DATE,LetterDateText,23)>@HSExecutionDay)
                OR EXISTS(SELECT DetailID FROM @HSRouteParty GROUP BY DetailID HAVING COUNT(*)>1)
                THROW 50001,N'بيانات أطراف التنفيذ أو الخطابات غير صحيحة.',1;
            SELECT @HSRoutePartyJson=(SELECT DetailID,AssignPeriodID,LetterNo,
                TRY_CONVERT(DATE,LetterDateText,23) AS LetterDate,Custody,
                @HSExecutionDay AS PhysicalExitDate,@HSExecutionDay AS OccupancyDate
                FROM @HSRouteParty ORDER BY DetailID FOR JSON PATH,INCLUDE_NULL_VALUES);
            -- Preserve deployment blocker until physical handover and document authority are validated.
            THROW 51000,N'لم يعتمد بعد عقد التنفيذ ومحاضر العهدة.',1;
            INSERT INTO @Result(IsSuccessful,Message_)
            EXEC Housing.ExecuteHousingSwap @ActionID=@HSRouteRequest,
                @RowVersionToken=@parameter_24,@SwapRowVersionToken=@parameter_31,@PartyInputJson=@HSRoutePartyJson,
                @idaraID_FK=@idaraID,@entryData=@entrydata,@hostName=@hostName;
        END;
    END

    IF (SELECT COUNT(*) FROM @Result)<>1
        THROW 50002,N'نتيجة عملية التبديل غير متسقة.',1;
    SELECT @ok=IsSuccessful,@msg=Message_ FROM @Result;
    GOTO Finish;
END

-- Keep existing HousingSwapRequest branch and intervening branches in place.
-- Replace only existing HousingSwapApproval branch with:
ELSE IF @pageName_ = 'HousingSwapApproval'
BEGIN
    IF NOT EXISTS(SELECT 1 FROM dbo.V_GetListUserPermission v
        WHERE v.userID=@entrydata AND v.menuName_E=@pageName_
          AND v.permissionTypeName_E=@ActionType)
    BEGIN
        SET @ok=0;
        SET @msg=N'عفوا لاتملك صلاحية لهذه العملية';
        GOTO Finish;
    END;
    DELETE FROM @Result;
    IF @ActionType IN(N'APPROVEHOUSINGSWAPREQUEST',N'REJECTHOUSINGSWAPREQUEST')
    BEGIN
        INSERT INTO @Result(IsSuccessful,Message_)
        EXEC Housing.HousingSwapApprovalSP
            @Action=@ActionType,@ActionID=@parameter_01,
            @DecisionNumber=@parameter_06,@DecisionDate=@parameter_07,
            @Notes=@parameter_23,@RowVersionToken=@parameter_24,
            @idaraID_FK=@idaraID,@entryData=@entrydata,@hostName=@hostName;
    END
    ELSE
    BEGIN
        SET @ok=0; SET @msg=N'نوع العملية المطلوبة غير معروف. ActionType';
        GOTO Finish;
    END;
    IF (SELECT COUNT(*) FROM @Result)<>1
        THROW 50002,N'نتيجة عملية التبديل غير متسقة.',1;
    SELECT @ok=IsSuccessful,@msg=Message_ FROM @Result;
    GOTO Finish;
END

*/
