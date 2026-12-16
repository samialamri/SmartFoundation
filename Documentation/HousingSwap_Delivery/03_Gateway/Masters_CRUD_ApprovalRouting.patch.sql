-- DRAFT PATCH: not standalone SQL. Apply only with matching PreparationSP and permissions.
-- Source eb3932bc71caf71161502186da332d0f32a3a8db, blob e2e147cc5bf507c7309dce6c0d589533501eba01.
-- Replace EXACTLY the following original branch header:
-- ELSE IF @pageName_ = 'HousingSwapPreparation'
-- With:
-- ELSE IF @pageName_ = 'HousingSwapApproval' AND @ActionType IN(N'RESERVEHOUSINGSWAP',N'CANCELHOUSINGSWAP')
-- Existing approval/rejection branch below remains unchanged.
-- Existing permission gate uses @pageName_ and therefore now checks HousingSwapApproval.
-- All parameter mapping and validation preserved.
-- Reviewed replacement fragment (commented to avoid accidental execution):
/*
ELSE IF @pageName_ = 'HousingSwapApproval' AND @ActionType IN(N'RESERVEHOUSINGSWAP',N'CANCELHOUSINGSWAP')
        BEGIN
            IF (SELECT COUNT(*) FROM dbo.V_GetListUserPermission v
                WHERE v.userID=@entrydata AND v.menuName_E=@pageName_
                  AND v.permissionTypeName_E=@ActionType)<=0
            BEGIN
                SET @ok=0;
                SET @msg=N'عفوا لاتملك صلاحية لهذه العملية';
                GOTO Finish;
            END
            IF @ActionType NOT IN(N'RESERVEHOUSINGSWAP',N'CANCELHOUSINGSWAP') OR @ActionType IS NULL
                THROW 50001,N'نوع العملية المطلوبة غير معروف.',1;
            DECLARE @SwapPrepRequest BIGINT=TRY_CONVERT(BIGINT,@parameter_01),
                    @SwapPrepTarget BIGINT=TRY_CONVERT(BIGINT,NULLIF(@parameter_30,N''));
            IF @SwapPrepRequest IS NULL OR @SwapPrepRequest<=0
               OR (NULLIF(@parameter_30,N'') IS NOT NULL AND (@SwapPrepTarget IS NULL OR @SwapPrepTarget<=0))
               OR ISNULL(DATALENGTH(@parameter_24),0)<>36
               OR (@ActionType=N'CANCELHOUSINGSWAP' AND ISNULL(DATALENGTH(@parameter_31),0)<>36)
               OR DATALENGTH(@parameter_23)>2000
                THROW 50001,N'بيانات طلب التبديل أو نسخة السجل غير صحيحة.',1;
            DELETE FROM @Result;
            INSERT INTO @Result(IsSuccessful,Message_)
            EXEC Housing.HousingSwapPreparationSP @Action=@ActionType,@ActionID=@SwapPrepRequest,
                 @VacantTargetBuildingID=@SwapPrepTarget,@RowVersionToken=@parameter_24,
                 @SwapRowVersionToken=@parameter_31,@Notes=@parameter_23,
                 @idaraID_FK=@idaraID,@entryData=@entrydata,@hostName=@hostName;
            SELECT TOP 1 @ok=IsSuccessful,@msg=Message_ FROM @Result;
            GOTO Finish;
        END

        
*/
