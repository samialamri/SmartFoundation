/*
   SmartFoundation / MoveData - revised legacy allocation reconstruction
   Based on main: SmartFoundation.Database/MoveData/Stored Procedures/
   usp_MigrateLegacyAssignments.sql (reviewed 2026-12-06).
   This script changes the procedure definition only. It does not execute it.
   Execute the procedure only during the agreed complete migration after reset.
*/
CREATE PROCEDURE [MoveData].[usp_MigrateLegacyAssignments]
    @IdaraId bigint,
    @RollbackAfterTest bit = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.Idara WHERE idaraID=1)
        THROW 57990,N'Default migration Idara 1 does not exist.',1;
    IF @IdaraId IS NULL OR NOT EXISTS
        (SELECT 1 FROM dbo.Idara WHERE idaraID=@IdaraId)
        SET @IdaraId=1;
    IF NOT EXISTS (SELECT 1 FROM dbo.Idara WHERE idaraID=@IdaraId)
        THROW 54500,N'The supplied IdaraId does not exist.',1;
    IF EXISTS
    (
        SELECT 1 FROM (VALUES(38),(39),(40),(42),(45),(46),(47)) v(ActionTypeID)
        WHERE NOT EXISTS
        (SELECT 1 FROM Housing.BuildingActionType t WHERE t.buildingActionTypeID=v.ActionTypeID)
    ) THROW 54501,N'Required allocation action types 38,39,40,42,45,46,47 do not exist.',1;

    DECLARE @PeriodsInserted bigint=0,
            @AllocationActionsInserted bigint=0,
            @LetterActionsInserted bigint=0,
            @HousingParentsUpdated bigint=0,
            @NoHouseCancellations bigint=0;

    BEGIN TRY
        BEGIN TRANSACTION;

        /* Use only rows retained by the earlier BuildingAssign migration.
           Use the TARGET parent link, including repaired equivalent parents.
           Keep original source audit metadata for the mapping functions.
           Do not de-duplicate these already-retained rows a second time. */
        SELECT s.BuildingAssignID, s.GeneralNo, s.BuildingActionID_FK,
               s.BuildingAssignTypeID_FK, m.ParentBuildingAssignID,
               s.BuildingNo, s.BuildingAssignDate, s.BuildingAssignNo,
               s.BuildingAssignStatusID_FK, s.MeterReadValue, s.Note,
               s.entryDate, s.entryData, s.hostName
        INTO #ValidAssign
        FROM KFMC.Housing.BuildingAssign s
        JOIN Housing.BuildingAssign m ON m.BuildingAssignID=s.BuildingAssignID
        JOIN KFMC.Housing.BuildingAction a ON a.buildingActionID=s.BuildingActionID_FK
         AND CONVERT(nvarchar(100),a.generalNo_FK)=CONVERT(nvarchar(100),s.GeneralNo)
         AND a.generalNo_FK NOT IN (0,1,18)
        WHERE m.GeneralNo=s.GeneralNo
          AND EXISTS
          (
              SELECT 1 FROM KFMC.Housing.ResidentInfo sr
              JOIN Housing.ResidentInfo tr
                ON tr.residentInfoID=TRY_CONVERT(bigint,sr.residentInfoID)
               AND tr.residentInfoActive=1
              WHERE sr.generalNo=a.generalNo_FK AND sr.residentInfoActive=1
          );

        CREATE UNIQUE CLUSTERED INDEX IX_ValidAssign_ID ON #ValidAssign(BuildingAssignID);
        CREATE INDEX IX_ValidAssign_Action ON #ValidAssign(BuildingActionID_FK,GeneralNo,BuildingAssignTypeID_FK);
        CREATE INDEX IX_ValidAssign_Parent ON #ValidAssign(ParentBuildingAssignID,BuildingAssignTypeID_FK);

        /* Eligible normal-class owners; the already-migrated root and action
           must agree on identity. Source action-18 is not another offer. */
        SELECT DISTINCT a.buildingActionID AS Action27ID,
               r.buildingActionID AS WaitingRootID,
               ma.generalNo_FK AS GeneralNo, ma.residentInfoID_FK AS ResidentInfoID,
               CONVERT(int,mr.buildingActionExtraType1) AS WaitingClassID
        INTO #Owners
        FROM KFMC.Housing.BuildingAction a
        JOIN KFMC.Housing.BuildingAction r ON r.buildingActionID=a.buildingActionParentID
         AND r.buildingActionTypeID_FK=1 AND r.buildingActionActive=1
        JOIN Housing.BuildingAction ma ON ma.buildingActionID=a.buildingActionID
         AND ma.buildingActionTypeID_FK=27 AND ma.buildingActionActive=1
         AND ma.IdaraId_FK=@IdaraId
        JOIN Housing.BuildingAction mr ON mr.buildingActionID=r.buildingActionID
         AND mr.buildingActionTypeID_FK=1 AND mr.buildingActionActive=1
         AND mr.IdaraId_FK=@IdaraId
         AND mr.generalNo_FK=ma.generalNo_FK
         AND ma.buildingActionParentID=mr.buildingActionID
        JOIN Housing.ResidentInfo tr ON tr.residentInfoID=ma.residentInfoID_FK
         AND tr.residentInfoActive=1
        WHERE a.buildingActionTypeID_FK=27
          AND a.buildingActionActive=1
          AND a.generalNo_FK=r.generalNo_FK
          AND CONVERT(nvarchar(100),a.generalNo_FK)=CONVERT(nvarchar(100),ma.generalNo_FK)
          AND COALESCE(a.buildingActionExtraType1,r.buildingActionExtraType1) IN (1,2,3,4)
          /* FIX_COMPLETED_ALLOCATION_ROOT_CLASS_V1 */

    AND
    (
        ----------------------------------------------------
        -- Original behavior: matching waiting class
        ----------------------------------------------------

        mr.buildingActionExtraType1 =
            COALESCE
            (
                a.buildingActionExtraType1,
                r.buildingActionExtraType1
            )

        OR

        ----------------------------------------------------
        -- Exception: proven historical completed housing
        ----------------------------------------------------

        (
            mr.buildingActionExtraType1 IN (1,2,3,4)

            AND a.buildingActionExtraType1 IN (1,2,3,4)

            AND mr.buildingActionExtraType1 =
                r.buildingActionExtraType1

            AND ma.buildingActionExtraType1 =
                a.buildingActionExtraType1

            AND EXISTS
            (
                SELECT 1

                FROM #ValidAssign f

                JOIN KFMC.Housing.BuildingAction sh
                    ON sh.generalNo_FK=a.generalNo_FK
                    AND sh.buildingActionTypeID_FK=2
                    AND sh.buildingActionActive=1
                    AND sh.buildingActionID >
                        a.buildingActionID

                    AND sh.buildingActionParentID IN
                    (
                        a.buildingActionID,
                        r.buildingActionID
                    )

                JOIN Housing.BuildingAction th
                    ON th.buildingActionID =
                       sh.buildingActionID

                    AND th.buildingActionTypeID_FK=2
                    AND th.buildingActionActive=1

                    AND th.residentInfoID_FK =
                        ma.residentInfoID_FK

                    AND th.generalNo_FK=ma.generalNo_FK
                    AND th.IdaraId_FK=@IdaraId

                    AND th.buildingActionParentID =
                        sh.buildingActionParentID

                JOIN Housing.BuildingDetails bd
                    ON bd.buildingDetailsID =
                       th.buildingDetailsID_FK

                    AND bd.IdaraId_FK=@IdaraId

                WHERE f.BuildingActionID_FK =
                      a.buildingActionID

                AND f.GeneralNo=ma.generalNo_FK

                AND f.BuildingAssignTypeID_FK=1

                AND f.BuildingAssignStatusID_FK=4

                AND f.MeterReadValue IS NOT NULL

                AND NULLIF
                (
                    LTRIM(RTRIM(f.BuildingNo)),
                    N''
                ) IS NOT NULL

                AND UPPER
                (
                    LTRIM(RTRIM(f.BuildingNo))
                ) <> N'NO_HOUSE'

                AND UPPER
                (
                    REPLACE
                    (
                        LTRIM(RTRIM(f.BuildingNo)),
                        N' ',
                        N''
                    )
                )
                =
                UPPER
                (
                    REPLACE
                    (
                        LTRIM(RTRIM(sh.buildingDetailsNo)),
                        N' ',
                        N''
                    )
                )

                AND UPPER
                (
                    REPLACE
                    (
                        LTRIM(RTRIM(f.BuildingNo)),
                        N' ',
                        N''
                    )
                )
                =
                UPPER
                (
                    REPLACE
                    (
                        LTRIM(RTRIM(bd.buildingDetailsNo)),
                        N' ',
                        N''
                    )
                )

                AND NOT EXISTS
                (
                    SELECT 1
                    FROM #ValidAssign response
                    WHERE response.ParentBuildingAssignID =
                          f.BuildingAssignID
                    AND response.BuildingAssignTypeID_FK=2
                )
            )
        )
    );
        CREATE UNIQUE CLUSTERED INDEX IX_Owners_Action ON #Owners(Action27ID);
        CREATE INDEX IX_Owners_Root ON #Owners(WaitingRootID);

        /* Same historical period policy and identifiers as the original SP. */
        CREATE TABLE #PeriodMap(WaitingClassID int PRIMARY KEY,AssignPeriodID bigint NOT NULL);
        DECLARE @WaitingClassID int,@AssignPeriodID bigint;
        DECLARE PeriodCursor CURSOR LOCAL FAST_FORWARD FOR
            SELECT wc.waitingClassID
            FROM Housing.WaitingClass wc
            WHERE wc.waitingClassID IN (1,2,3,4)
              AND EXISTS
              (SELECT 1 FROM #Owners o JOIN #ValidAssign v ON v.BuildingActionID_FK=o.Action27ID
               WHERE o.WaitingClassID=wc.waitingClassID)
            ORDER BY wc.waitingClassID;
        OPEN PeriodCursor;
        FETCH NEXT FROM PeriodCursor INTO @WaitingClassID;
        WHILE @@FETCH_STATUS=0
        BEGIN
            SET @AssignPeriodID=NULL;
            SELECT @AssignPeriodID=AssignPeriodID
            FROM Housing.AssignPeriod
            WHERE IdaraId_FK=@IdaraId AND WaitingClassID_FK=@WaitingClassID
              AND AssignPeriodDescrption=CONCAT(N'Legacy allocation migration - WaitingClass ',@WaitingClassID);
            IF @AssignPeriodID IS NULL
            BEGIN
                INSERT Housing.AssignPeriod
                (WaitingClassID_FK,AssignPeriodDescrption,AssignPeriodStartdate,AssignPeriodEnddate,
                 AssignPeriodActive,AssignPeriodClose,AssignPeriodCloseNote,AssignPeriodFinalEND,
                 IdaraId_FK,entryDate,entryData,hostName)
                SELECT @WaitingClassID,CONCAT(N'Legacy allocation migration - WaitingClass ',@WaitingClassID),
                       MIN(v.entryDate),MAX(v.entryDate),1,0,
                       N'Closed legacy allocation period; pending responses remain open.',1,
                       @IdaraId,GETDATE(),NULL,N'Data Migration'
                FROM #Owners o JOIN #ValidAssign v ON v.BuildingActionID_FK=o.Action27ID
                WHERE o.WaitingClassID=@WaitingClassID
                HAVING COUNT_BIG(*)>0;
                IF @@ROWCOUNT<>1 THROW 54512,N'No eligible allocation rows for the legacy period.',1;
                SET @AssignPeriodID=SCOPE_IDENTITY();
                SET @PeriodsInserted+=1;
            END;
            INSERT #PeriodMap VALUES(@WaitingClassID,@AssignPeriodID);
            FETCH NEXT FROM PeriodCursor INTO @WaitingClassID;
        END;
        CLOSE PeriodCursor;
        DEALLOCATE PeriodCursor;

        /* Build a single, deterministic list of retained offers. A No_house
           row is ONE offer regardless of the text in Note. The latest response
           is used, and only status 5/6 is a rejection. */
        SELECT o.Action27ID, o.WaitingRootID, o.GeneralNo, o.ResidentInfoID,
               p.AssignPeriodID, v.BuildingAssignID AS OfferID,
               CONVERT(bit,CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(v.BuildingNo,N''))))=N'NO_HOUSE'
                                THEN 1 ELSE 0 END) AS IsNoHouse,
               CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(v.BuildingNo,N''))))=N'NO_HOUSE'
                    THEN NULL ELSE v.BuildingNo END AS BuildingNo,
               CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(v.BuildingNo,N''))))=N'NO_HOUSE'
                    THEN NULL ELSE bd.BuildingID END AS BuildingID,
               v.MeterReadValue, v.BuildingAssignStatusID_FK AS OfferStatus,
               v.entryDate AS OfferEntryDate, v.entryData AS OfferEntryData,
               v.hostName AS OfferHostName, v.Note AS OfferNote,
               rr.BuildingAssignID AS ResponseID, rr.BuildingAssignStatusID_FK AS ResponseStatus,
               rr.entryDate AS ResponseEntryDate, rr.entryData AS ResponseEntryData,
               rr.hostName AS ResponseHostName, rr.Note AS ResponseNote
        INTO #Offers
        FROM #Owners o
        JOIN #PeriodMap p ON p.WaitingClassID=o.WaitingClassID
        JOIN #ValidAssign v ON v.BuildingActionID_FK=o.Action27ID
         AND v.GeneralNo=o.GeneralNo AND v.BuildingAssignTypeID_FK=1
        OUTER APPLY
        (
            SELECT TOP(1) c.BuildingAssignID,c.BuildingAssignStatusID_FK,
                   c.entryDate,c.entryData,c.hostName,c.Note
            FROM #ValidAssign c
            WHERE c.ParentBuildingAssignID=v.BuildingAssignID
              AND c.BuildingAssignTypeID_FK=2
              AND c.GeneralNo=v.GeneralNo
              AND c.BuildingActionID_FK=v.BuildingActionID_FK
            ORDER BY c.entryDate DESC,c.BuildingAssignID DESC
        ) rr
        OUTER APPLY
        (
            SELECT CASE WHEN COUNT_BIG(*)=1 THEN MIN(t.buildingDetailsID) END AS BuildingID
            FROM KFMC.Housing.BuildingDetails s
            JOIN Housing.BuildingDetails t ON t.buildingDetailsID=s.buildingDetailsID
            WHERE LTRIM(RTRIM(s.buildingDetailsNo))=LTRIM(RTRIM(v.BuildingNo))
              AND UPPER(LTRIM(RTRIM(ISNULL(v.BuildingNo,N''))))<>N'NO_HOUSE'
        ) bd;
        CREATE UNIQUE CLUSTERED INDEX IX_Offers_ID ON #Offers(OfferID);
        CREATE INDEX IX_Offers_Owner ON #Offers(Action27ID,OfferID);

        /* Protect real housing/evacuation and other existing operative branches.
           Traverse the actual target root, not a resident's unrelated requests.
           This snapshot is taken before any generated actions. */
        ;WITH RootIDs AS
        (
            SELECT DISTINCT WaitingRootID FROM #Offers
        ), ActionTree AS
        (
            SELECT r.WaitingRootID,a.buildingActionID,a.buildingActionTypeID_FK,
                   a.buildingActionParentID,a.buildingDetailsNo,a.buildingActionExtraText4,
                   a.generalNo_FK,a.residentInfoID_FK
            FROM RootIDs r JOIN Housing.BuildingAction a ON a.buildingActionID=r.WaitingRootID
            UNION ALL
            SELECT p.WaitingRootID,c.buildingActionID,c.buildingActionTypeID_FK,
                   c.buildingActionParentID,c.buildingDetailsNo,c.buildingActionExtraText4,
                   c.generalNo_FK,c.residentInfoID_FK
            FROM ActionTree p JOIN Housing.BuildingAction c
              ON c.buildingActionParentID=p.buildingActionID
            WHERE c.buildingActionActive=1
        )
        SELECT * INTO #ExistingTree FROM ActionTree OPTION (MAXRECURSION 32767);
        CREATE INDEX IX_ExistingTree_Root ON #ExistingTree(WaitingRootID,buildingActionTypeID_FK);

        CREATE TABLE #Review(Action27ID bigint PRIMARY KEY,Reason nvarchar(200) NOT NULL);

        DECLARE @Action27ID bigint,@WaitingRootID bigint,@GeneralNo bigint,@ResidentInfoID bigint,
                @PeriodID bigint,@CurrentParentID bigint,@OfferID int,@OfferNo int,
                @BuildingNo nvarchar(400),@BuildingID bigint,@MeterReadValue int,
                @OfferStatus int,@IsNoHouse bit,@OfferEntryDate datetime,
                @OfferEntryData nvarchar(1000),@OfferHostName nvarchar(4000),@OfferNote nvarchar(max),
                @ResponseID int,@ResponseStatus int,@ResponseEntryDate datetime,
                @ResponseEntryData nvarchar(1000),@ResponseHostName nvarchar(4000),@ResponseNote nvarchar(max),
                @NewActionID bigint,@HousingActionID bigint,@ProtectedHousingID bigint,
                @AcceptedOfferID int,@Marker nvarchar(200),@ActionType int,
                @NoHouseUsed bit,@PriorRejections int,@OwnerCount int,@HousingCount int,
                @Blocked bit,@IsRejected bit,@StageType int;

        DECLARE ActionCursor CURSOR LOCAL FAST_FORWARD FOR
            SELECT DISTINCT Action27ID,WaitingRootID,GeneralNo,ResidentInfoID,AssignPeriodID
            FROM #Offers ORDER BY Action27ID;
        OPEN ActionCursor;
        FETCH NEXT FROM ActionCursor INTO @Action27ID,@WaitingRootID,@GeneralNo,@ResidentInfoID,@PeriodID;
        WHILE @@FETCH_STATUS=0
        BEGIN
            SET @Blocked=0;
            SET @ProtectedHousingID=NULL;
            SET @AcceptedOfferID=NULL;
            SET @CurrentParentID=@Action27ID;
            SET @PriorRejections=0;
            SET @NoHouseUsed=0;
            SELECT @OwnerCount=COUNT(*) FROM #Owners WHERE WaitingRootID=@WaitingRootID;
            SELECT @HousingCount=COUNT(*),@ProtectedHousingID=MIN(buildingActionID)
            FROM #ExistingTree WHERE WaitingRootID=@WaitingRootID AND buildingActionTypeID_FK=2;

            IF @OwnerCount<>1 OR @HousingCount>1
            BEGIN
                SET @Blocked=1;
                INSERT #Review VALUES(@Action27ID,N'AMBIGUOUS_OWNER_OR_HOUSING_CHAIN');
            END;

            /* A real historical housing chain can be enriched only when a
               unique accepted offer matches that very housing action. Otherwise
               leave its parent and all its operational states unchanged. */
            IF @Blocked=0 AND @HousingCount=1
            BEGIN
                SELECT @AcceptedOfferID=CASE WHEN COUNT_BIG(*)=1 THEN MIN(f.OfferID) END
                FROM #Offers f
                JOIN #ExistingTree h ON h.WaitingRootID=f.WaitingRootID
                 AND h.buildingActionID=@ProtectedHousingID
                 AND h.generalNo_FK=@GeneralNo AND h.residentInfoID_FK=@ResidentInfoID
                WHERE f.Action27ID=@Action27ID AND f.IsNoHouse=0
                  AND f.BuildingID IS NOT NULL AND f.ResponseID IS NULL
                  AND f.MeterReadValue IS NOT NULL
                  AND UPPER(REPLACE(LTRIM(RTRIM(f.BuildingNo)),N' ',N''))
                    =UPPER(REPLACE(LTRIM(RTRIM(h.buildingDetailsNo)),N' ',N''))
                  AND (h.buildingActionParentID IN (@Action27ID,@WaitingRootID)
                       OR EXISTS
                       (SELECT 1 FROM Housing.BuildingAction p
                        WHERE p.buildingActionID=h.buildingActionParentID
                          AND p.buildingActionExtraText4=CONCAT(N'MoveData:Accept:',f.OfferID,N':47')));

                /* No competing, incomplete or excessive attempts may be
                   generated on an already-housed root. */
                IF @AcceptedOfferID IS NULL
                   OR EXISTS
                   (SELECT 1 FROM #Offers f WHERE f.Action27ID=@Action27ID
                    AND f.OfferID<@AcceptedOfferID AND ISNULL(f.ResponseStatus,-1) NOT IN (5,6))
                   OR (SELECT COUNT(*) FROM #Offers f WHERE f.Action27ID=@Action27ID
                       AND f.OfferID<@AcceptedOfferID)>1
                BEGIN
                    SET @Blocked=1;
                    INSERT #Review VALUES(@Action27ID,N'EXISTING_HOUSING_PRESERVED_NO_UNIQUE_ACCEPTED_SEQUENCE');
                END;
            END;

            IF @Blocked=0 AND @HousingCount=0 AND EXISTS
            (
                SELECT 1 FROM #ExistingTree e WHERE e.WaitingRootID=@WaitingRootID
                  AND e.buildingActionID<>@WaitingRootID
                  AND e.buildingActionTypeID_FK NOT IN (18,27)
                  AND ISNULL(e.buildingActionExtraText4,N'') NOT LIKE N'MoveData:Assign:%'
                  AND ISNULL(e.buildingActionExtraText4,N'') NOT LIKE N'MoveData:Reject:%'
                  AND ISNULL(e.buildingActionExtraText4,N'') NOT LIKE N'MoveData:Accept:%'
            )
            BEGIN
                SET @Blocked=1;
                INSERT #Review VALUES(@Action27ID,N'EXISTING_NONALLOCATION_BRANCH_PRESERVED');
            END;

            IF @Blocked=0
            BEGIN
                DECLARE OfferCursor CURSOR LOCAL FAST_FORWARD FOR
                    SELECT OfferID,IsNoHouse,BuildingNo,BuildingID,MeterReadValue,OfferStatus,
                           OfferEntryDate,OfferEntryData,OfferHostName,OfferNote,
                           ResponseID,ResponseStatus,ResponseEntryDate,ResponseEntryData,ResponseHostName,ResponseNote
                    FROM #Offers WHERE Action27ID=@Action27ID
                      AND (@HousingCount=0 OR OfferID<=@AcceptedOfferID)
                    ORDER BY OfferID;
                OPEN OfferCursor;
                FETCH NEXT FROM OfferCursor INTO @OfferID,@IsNoHouse,@BuildingNo,@BuildingID,
                    @MeterReadValue,@OfferStatus,@OfferEntryDate,@OfferEntryData,@OfferHostName,@OfferNote,
                    @ResponseID,@ResponseStatus,@ResponseEntryDate,@ResponseEntryData,@ResponseHostName,@ResponseNote;
                WHILE @@FETCH_STATUS=0
                BEGIN
                    SET @IsRejected=CASE WHEN @ResponseStatus IN (5,6) THEN 1 ELSE 0 END;
                    SET @OfferNo=@PriorRejections+1;

                    /* An unknown home without a proven refusal is history only,
                       never a current reservation. A non-rejection response is
                       not silently converted into a refusal. */
                    IF (@IsNoHouse=1 AND @IsRejected=0)
                       OR (@ResponseID IS NOT NULL AND @IsRejected=0)
                       OR (@IsNoHouse=0 AND @BuildingID IS NULL)
                       OR (@IsRejected=0 AND @HousingCount=0 AND @OfferStatus=4)
                    BEGIN
                        INSERT #Review VALUES(@Action27ID,N'UNRESOLVED_OR_NONREJECTION_OFFER');
                        BREAK;
                    END;

                    SET @ActionType=CASE WHEN @OfferNo=1 THEN 38 ELSE 40 END;
                    SET @Marker=CONCAT(N'MoveData:Assign:',@OfferID,N':',@ActionType);
                    SET @NewActionID=NULL;
                    SELECT @NewActionID=buildingActionID FROM Housing.BuildingAction WHERE buildingActionExtraText4=@Marker;
                    IF @NewActionID IS NULL
                    BEGIN
                        INSERT Housing.BuildingAction
                        (buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,
                         buildingDetailsID_FK,buildingDetailsNo,buildingActionActive,buildingActionParentID,
                         AssignPeriodID_FK,InAssignPeriod,buildingActionNote,buildingActionExtraText4,
                         buildingActionExtraText5,IdaraId_FK,entryDate,entryData,hostName)
                        VALUES(@ActionType,@ResidentInfoID,@GeneralNo,@BuildingID,@BuildingNo,1,@CurrentParentID,
                         @PeriodID,0,LEFT(@OfferNote,1000),@Marker,N'MIGRATION_GENERATED',@IdaraId,
                         @OfferEntryDate,MoveData.fn_MapEntryData(@OfferEntryData),MoveData.fn_MapHostName(@OfferHostName,@OfferEntryData));
                        SET @NewActionID=SCOPE_IDENTITY();
                        SET @AllocationActionsInserted+=1;
                    END;
                    SET @CurrentParentID=@NewActionID;
                    IF @IsNoHouse=1 SET @NoHouseUsed=1;

                    IF @IsRejected=1
                    BEGIN
                        SET @PriorRejections+=1;
                        SET @ActionType=CASE WHEN @PriorRejections=1 THEN 39 ELSE 42 END;
                        SET @Marker=CONCAT(N'MoveData:Reject:',@ResponseID,N':',@ActionType);
                        SET @NewActionID=NULL;
                        SELECT @NewActionID=buildingActionID FROM Housing.BuildingAction WHERE buildingActionExtraText4=@Marker;
                        IF @NewActionID IS NULL
                        BEGIN
                            INSERT Housing.BuildingAction
                            (buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,
                             buildingDetailsID_FK,buildingDetailsNo,buildingActionActive,buildingActionParentID,
                             AssignPeriodID_FK,InAssignPeriod,buildingActionNote,buildingActionExtraText4,
                             buildingActionExtraText5,IdaraId_FK,entryDate,entryData,hostName)
                            VALUES(@ActionType,@ResidentInfoID,@GeneralNo,@BuildingID,@BuildingNo,1,@CurrentParentID,
                             @PeriodID,0,LEFT(@ResponseNote,1000),@Marker,N'MIGRATION_GENERATED',@IdaraId,
                             @ResponseEntryDate,MoveData.fn_MapEntryData(@ResponseEntryData),MoveData.fn_MapHostName(@ResponseHostName,@ResponseEntryData));
                            SET @NewActionID=SCOPE_IDENTITY();
                            SET @AllocationActionsInserted+=1;
                            IF @ActionType=42 AND @NoHouseUsed=1 SET @NoHouseCancellations+=1;
                        END;
                        SET @CurrentParentID=@NewActionID;
                        IF @PriorRejections>=2
                        BEGIN
                            IF EXISTS (SELECT 1 FROM #Offers WHERE Action27ID=@Action27ID AND OfferID>@OfferID)
                                INSERT #Review VALUES(@Action27ID,N'OFFERS_AFTER_SECOND_REJECTION');
                            BREAK;
                        END;
                    END
                    ELSE
                    BEGIN
                        /* Preserve the original accepted-meter reconstruction.
                           A completed housing action is linked only within the
                           protected root and uniquely matching accepted offer. */
                        /* FIX_LEGACY_ACCEPTED_PENDING_V1 */
IF @MeterReadValue IS NOT NULL
   OR (@HousingCount=0 AND @OfferStatus IN (2,3))
                        BEGIN
                            SET @StageType=45;
                            WHILE @StageType <=
    CASE
        WHEN @HousingCount=0
         AND @OfferStatus IN (2,3)
        THEN 45
        ELSE 47
    END
                            BEGIN
                                SET @Marker=CONCAT(N'MoveData:Accept:',@OfferID,N':',@StageType);
                                SET @NewActionID=NULL;
                                SELECT @NewActionID=buildingActionID FROM Housing.BuildingAction WHERE buildingActionExtraText4=@Marker;
                                IF @NewActionID IS NULL
                                BEGIN
                                    INSERT Housing.BuildingAction
                                    (buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,
                                     buildingDetailsNo,buildingActionActive,buildingActionParentID,AssignPeriodID_FK,
                                     InAssignPeriod,buildingActionExtraInt1,buildingActionExtraText4,buildingActionExtraText5,
                                     IdaraId_FK,entryDate,entryData,hostName)
                                    VALUES(@StageType,@ResidentInfoID,@GeneralNo,@BuildingID,@BuildingNo,1,@CurrentParentID,
                                     @PeriodID,0,CASE WHEN @StageType IN (46,47) THEN @MeterReadValue END,
                                     @Marker,N'MIGRATION_GENERATED',@IdaraId,@OfferEntryDate,
                                     MoveData.fn_MapEntryData(@OfferEntryData),MoveData.fn_MapHostName(@OfferHostName,@OfferEntryData));
                                    SET @NewActionID=SCOPE_IDENTITY();
                                    SET @AllocationActionsInserted+=1;
                                END;
                                SET @CurrentParentID=@NewActionID;
                                SET @StageType+=1;
                            END;
                            IF @HousingCount=1 AND @OfferID=@AcceptedOfferID
                            BEGIN
                                UPDATE Housing.BuildingAction SET buildingActionParentID=@CurrentParentID
                                WHERE buildingActionID=@ProtectedHousingID
                                  AND buildingActionTypeID_FK=2
                                  AND generalNo_FK=@GeneralNo
                                  AND buildingActionParentID IN (@Action27ID,@WaitingRootID)
                                  AND ISNULL(buildingActionParentID,-1)<>@CurrentParentID;
                                SET @HousingParentsUpdated+=@@ROWCOUNT;
                            END;
                        END;
                        /* A pending or accepted offer must not be followed by
                           a second reconstructed offer without a rejection. */
                        IF EXISTS (SELECT 1 FROM #Offers WHERE Action27ID=@Action27ID AND OfferID>@OfferID)
                            INSERT #Review VALUES(@Action27ID,N'OFFERS_AFTER_PENDING_OR_ACCEPTED_OFFER');
                        BREAK;
                    END;

                    FETCH NEXT FROM OfferCursor INTO @OfferID,@IsNoHouse,@BuildingNo,@BuildingID,
                        @MeterReadValue,@OfferStatus,@OfferEntryDate,@OfferEntryData,@OfferHostName,@OfferNote,
                        @ResponseID,@ResponseStatus,@ResponseEntryDate,@ResponseEntryData,@ResponseHostName,@ResponseNote;
                END;
                CLOSE OfferCursor;
                DEALLOCATE OfferCursor;
            END;

            FETCH NEXT FROM ActionCursor INTO @Action27ID,@WaitingRootID,@GeneralNo,@ResidentInfoID,@PeriodID;
        END;
        CLOSE ActionCursor;
        DEALLOCATE ActionCursor;

        /* Approved side-class policy: do not generate pending Letter45
           for old letter roots 7/25 or other side-list roots. Preserve
           existing migrated historical 27 -> 2 links and BuildingAssign rows.
           Root/terminal eligibility and side waiting classification are
           handled by the separate BuildingAction migration change. */

        /* Stage 7: reconcile ONLY currently pending reconstructed allocations.
           Run inside the migration transaction, after reconstruction.
           Historical offers remain historical; eligible carry-forward offers
           enter separate, closed-to-new-allocation response periods. */
        DECLARE @MaintenanceCancelled bigint=0,
                @ContinuationPeriods bigint=0,
                @ContinuationOffers bigint=0;

        IF NOT EXISTS (SELECT 1 FROM Housing.BuildingActionType
                       WHERE buildingActionTypeID=44 AND buildingActionTypeActive=1)
            THROW 54530,N'تعريف إجراء الاستبعاد الإداري 44 غير متاح.',1;

        SELECT w.ActionID AS WaitingRootID,
               w.LastActionID AS AllocationID,
CASE
    WHEN w.LastActionTypeID=45
    THEN a.buildingActionParentID
    ELSE w.LastActionID
END AS OfferActionID,
               w.LastActionTypeID AS AllocationType,
               w.AssignPeriodID AS OldPeriodID,
               w.WaitingClassID,
               w.residentInfoID AS ResidentID,
               w.GeneralNo,
               w.buildingDetailsID AS BuildingID,
               w.buildingDetailsNo AS BuildingNo,
               a.entryDate AS AllocationDate,
               a.buildingActionExtraText4 AS SourceMarker
        INTO #CarryPending
        FROM Housing.V_WaitingList w
        JOIN Housing.BuildingAction a ON a.buildingActionID=w.LastActionID
        JOIN #PeriodMap p ON p.AssignPeriodID=w.AssignPeriodID
        WHERE w.IdaraId=@IdaraId
          AND w.LastActionTypeID IN (38,40,45,46,47);

        /* Never silently promote an unverified workflow stage or conflicting offer. */
        IF EXISTS (SELECT 1 FROM #CarryPending WHERE AllocationType NOT IN (38,40,45)
    OR OfferActionID IS NULL
                    OR BuildingID IS NULL OR AllocationDate IS NULL)
            THROW 54531,N'تخصيص مرحل جارٍ في مرحلة غير مدققة أو دون مبنى أو تاريخ؛ يلزم المراجعة.',1;
        IF EXISTS (SELECT WaitingRootID FROM #CarryPending GROUP BY WaitingRootID HAVING COUNT_BIG(*)>1)
           OR EXISTS (SELECT BuildingID FROM #CarryPending GROUP BY BuildingID HAVING COUNT_BIG(*)>1)
           OR EXISTS (SELECT ResidentID FROM #CarryPending GROUP BY ResidentID HAVING COUNT_BIG(*)>1)
            THROW 54532,N'تعارض في التخصيصات الجارية المرحلة؛ لا يمكن استكمالها تلقائياً.',1;

        
SELECT
    p.*,
    f.OfferID,
    b.LastActionID AS HouseActionID,
    b.LastActionTypeID AS HouseActionType,
    b.LastActionEntryDate AS HouseActionDate,

    CASE

        WHEN p.AllocationType IN (38,40)
        AND b.LastActionTypeID=4
        AND b.LastActionEntryDate>p.AllocationDate
        THEN N'MAINTENANCE_CANCEL'

        WHEN b.LastActionTypeID=5
        AND b.LastActionEntryDate<p.AllocationDate
        THEN N'CONTINUE'

        ELSE N'REVIEW'

    END AS Resolution

INTO #CarryDecision

FROM #CarryPending p

LEFT JOIN Housing.BuildingAction oa
    ON oa.buildingActionID=p.OfferActionID
    AND oa.buildingActionTypeID_FK IN (38,40)
    AND oa.buildingActionActive=1
    AND oa.residentInfoID_FK=p.ResidentID
    AND oa.generalNo_FK=p.GeneralNo
    AND oa.buildingDetailsID_FK=p.BuildingID
    AND oa.IdaraId_FK=@IdaraId
    AND oa.AssignPeriodID_FK=p.OldPeriodID

LEFT JOIN #Offers f
    ON f.WaitingRootID=p.WaitingRootID
    AND f.ResidentInfoID=p.ResidentID
    AND f.GeneralNo=p.GeneralNo
    AND f.BuildingID=p.BuildingID
    AND f.ResponseID IS NULL
    AND f.IsNoHouse=0
    AND f.OfferEntryDate=p.AllocationDate
    AND oa.entryDate=f.OfferEntryDate

    AND oa.buildingActionExtraText4=
        CONCAT
        (
            N'MoveData:Assign:',
            f.OfferID,
            N':',
            oa.buildingActionTypeID_FK
        )

    AND
    (
        (
            p.AllocationType IN (38,40)
            AND p.AllocationID=p.OfferActionID
            AND f.OfferStatus=1
            AND f.MeterReadValue IS NULL
            AND p.SourceMarker=
                oa.buildingActionExtraText4
        )

        OR

        (
            p.AllocationType=45
            AND f.OfferStatus IN (2,3)
            AND p.SourceMarker=
                CONCAT
                (
                    N'MoveData:Accept:',
                    f.OfferID,
                    N':45'
                )
        )
    )

LEFT JOIN Housing.V_GetGeneralListForBuilding b
    ON b.buildingDetailsID=p.BuildingID
    AND b.BuildingIdaraID=@IdaraId;

IF EXISTS (SELECT 1 FROM #CarryDecision WHERE OfferID IS NULL OR Resolution=N'REVIEW')
           OR EXISTS (SELECT AllocationID FROM #CarryDecision GROUP BY AllocationID HAVING COUNT_BIG(*)<>1)
           OR EXISTS (SELECT 1 FROM #CarryDecision c
                      JOIN Housing.V_Occupant o ON o.buildingDetailsID=c.BuildingID AND o.IdaraId=@IdaraId)
            
BEGIN
    THROW 54533,N'تعذر إثبات أهلية تخصيص مرحل أو توجد حالة مبنى متعارضة؛ يلزم المراجعة قبل إكمال الترحيل.',1;
END;

        /* Check that the house operation is a real retained source operation,
           not merely a generated record or an unrelated resident action. */
        IF EXISTS
        (
            SELECT 1 FROM #CarryDecision c
            WHERE NOT EXISTS
            (
                SELECT 1 FROM Housing.BuildingAction t
                JOIN KFMC.Housing.BuildingAction s ON s.buildingActionID=t.buildingActionID
                WHERE t.buildingActionID=c.HouseActionID
                  AND t.buildingDetailsID_FK=c.BuildingID AND t.IdaraId_FK=@IdaraId
                  AND t.buildingActionActive=1 AND t.residentInfoID_FK IS NULL
                  AND t.buildingActionTypeID_FK=c.HouseActionType
                  AND s.buildingActionActive=1 AND s.generalNo_FK IS NULL
                  AND s.buildingActionTypeID_FK=c.HouseActionType
                  AND s.entryDate=c.HouseActionDate
            )
        ) THROW 54534,N'لم يثبت أصل إجراء المبنى الذي يحدد مصير التخصيص المرحل.',1;

        /* Administrative exclusion preserves the offer and does not add a refusal.
           The existing AssignSP uses 44 -> 27 for first offers, 44 -> 39 for second. */
        INSERT Housing.BuildingAction
            (buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,
             buildingDetailsID_FK,buildingDetailsNo,buildingActionActive,
             buildingActionParentID,AssignPeriodID_FK,buildingActionNote,
             buildingActionExtraText4,buildingActionExtraText5,
             IdaraId_FK,entryDate,entryData,hostName)
        SELECT 44,c.ResidentID,c.GeneralNo,c.BuildingID,c.BuildingNo,1,
               c.AllocationID,c.OldPeriodID,N'استبعاد إداري أثناء الترحيل: أرسل المنزل للصيانة بعد التخصيص؛ لا يحتسب رفضاً.',
               CONCAT(N'MoveData:MaintenanceExclude:',c.OfferID),N'MIGRATION_GENERATED',
               @IdaraId,c.HouseActionDate,NULL,N'Data Migration'
        FROM #CarryDecision c
        WHERE c.Resolution=N'MAINTENANCE_CANCEL';
        SET @MaintenanceCancelled=@@ROWCOUNT;

        INSERT Housing.BuildingAction
            (buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,
             buildingActionActive,buildingActionParentID,buildingActionNote,
             buildingActionExtraText4,buildingActionExtraText5,
             IdaraId_FK,entryDate,entryData,hostName)
        SELECT CASE c.AllocationType WHEN 38 THEN 27 ELSE 39 END,
               c.ResidentID,c.GeneralNo,1,x.buildingActionID,
               N'إعادة إلى التخصيص بسبب استبعاد إداري للصيانة، دون رفض إضافي.',
               CONCAT(N'MoveData:MaintenanceReturn:',c.OfferID),N'MIGRATION_GENERATED',
               @IdaraId,c.HouseActionDate,NULL,N'Data Migration'
        FROM #CarryDecision c
        JOIN Housing.BuildingAction x
          ON x.buildingActionParentID=c.AllocationID
         AND x.buildingActionTypeID_FK=44
         AND x.buildingActionExtraText4=CONCAT(N'MoveData:MaintenanceExclude:',c.OfferID)
        WHERE c.Resolution=N'MAINTENANCE_CANCEL';
        IF @@ROWCOUNT<>@MaintenanceCancelled
            THROW 54535,N'تعذر استكمال سلسلة الاستبعاد الإداري للتخصيصات المرحلة.',1;
        SET @AllocationActionsInserted+=2*@MaintenanceCancelled;

        /* One distinct carry-forward period per old period. Its description
           references the original period; source offer marker remains unchanged.
           New period is operational for FUTURE responses only. */
        INSERT Housing.AssignPeriod
            (WaitingClassID_FK,AssignPeriodDescrption,AssignPeriodStartdate,
             AssignPeriodEnddate,AssignPeriodActive,AssignPeriodClose,
             AssignPeriodCloseNote,AssignPeriodFinalEND,IdaraId_FK,entryDate,entryData,hostName)
        SELECT c.WaitingClassID,CONCAT(N'استكمال تخصيصات مرحلة - محضر ',c.OldPeriodID),
               MIN(c.AllocationDate),MAX(c.AllocationDate),1,0,
               N'محضر مغلق للتخصيص الجديد ومفتوح لمعالجة التخصيصات الجارية عند الترحيل.',
               1,@IdaraId,GETDATE(),NULL,N'Data Migration'
        FROM #CarryDecision c
        WHERE c.Resolution=N'CONTINUE'
        GROUP BY c.WaitingClassID,c.OldPeriodID;
        SET @ContinuationPeriods=@@ROWCOUNT;

        SELECT DISTINCT c.OldPeriodID,p.AssignPeriodID AS NewPeriodID
        INTO #CarryMap
        FROM #CarryDecision c
        JOIN Housing.AssignPeriod p ON p.IdaraId_FK=@IdaraId
           AND p.WaitingClassID_FK=c.WaitingClassID
           AND p.AssignPeriodDescrption=CONCAT(N'استكمال تخصيصات مرحلة - محضر ',c.OldPeriodID)
        WHERE c.Resolution=N'CONTINUE';
        IF EXISTS (SELECT OldPeriodID FROM #CarryMap GROUP BY OldPeriodID HAVING COUNT_BIG(*)<>1)
            THROW 54536,N'محاضر الاستكمال غير فريدة.',1;

        /* Reuse the original retained allocation, with its exact ID, dates,
           ancestry and source marker. Do not clone offers or earlier refusals.
           InAssignPeriod=1 matches an allocation already confirmed for response. */
        UPDATE a SET
    AssignPeriodID_FK=m.NewPeriodID,
    InAssignPeriod=
        CASE
            WHEN c.AllocationType=45
            THEN a.InAssignPeriod
            ELSE 1
        END
        FROM Housing.BuildingAction a
        JOIN #CarryDecision c ON c.AllocationID=a.buildingActionID
        JOIN #CarryMap m ON m.OldPeriodID=c.OldPeriodID
        WHERE c.Resolution=N'CONTINUE' AND a.AssignPeriodID_FK=c.OldPeriodID;
        SET @ContinuationOffers=@@ROWCOUNT;

DECLARE @AcceptedOffersMoved bigint;

UPDATE a
SET AssignPeriodID_FK=m.NewPeriodID,
    InAssignPeriod=1
FROM Housing.BuildingAction a
JOIN #CarryDecision c
    ON c.OfferActionID=a.buildingActionID
JOIN #CarryMap m
    ON m.OldPeriodID=c.OldPeriodID
WHERE c.Resolution=N'CONTINUE'
AND c.AllocationType=45
AND a.buildingActionTypeID_FK IN (38,40)
AND a.AssignPeriodID_FK=c.OldPeriodID;

SET @AcceptedOffersMoved=@@ROWCOUNT;

IF @AcceptedOffersMoved <>
(
    SELECT COUNT_BIG(*)
    FROM #CarryDecision
    WHERE Resolution=N'CONTINUE'
    AND AllocationType=45
)
    THROW 54541,
    N'تعذر نقل أصل التخصيص المقبول إلى محضر الاستكمال.',1;
        IF @ContinuationOffers<>(SELECT COUNT_BIG(*) FROM #CarryDecision WHERE Resolution=N'CONTINUE')
            THROW 54537,N'تعذر نقل جميع التخصيصات المؤهلة إلى محاضر الاستكمال.',1;

        DECLARE @CarryPeriodID bigint;
        /* No result set in APPLY mode; synchronization stays in this transaction. */
        WHILE EXISTS (SELECT 1 FROM #CarryMap WHERE NewPeriodID>ISNULL(@CarryPeriodID,0))
        BEGIN
            SELECT @CarryPeriodID=MIN(NewPeriodID) FROM #CarryMap
            WHERE NewPeriodID>ISNULL(@CarryPeriodID,0);
            EXEC Housing.SyncAssignPeriodHistory @AssignPeriodID=@CarryPeriodID,@ApplyChanges=1;
        END;

        /* Validate both sides before finalizing legacy response periods. */
        SELECT ActionID,LastActionID,LastActionTypeID,AssignPeriodID,IdaraId
        INTO #CarryPostWaiting
        FROM Housing.V_WaitingList WHERE IdaraId=@IdaraId;

        SELECT b.buildingDetailsID,b.BuildingIdaraID,b.LastActionID
        INTO #CarryPostBuilding
        FROM Housing.V_GetGeneralListForBuilding b
        JOIN #CarryDecision c ON c.BuildingID=b.buildingDetailsID
        WHERE b.BuildingIdaraID=@IdaraId;

        IF EXISTS
        (
            SELECT 1 FROM #CarryDecision c
            WHERE c.Resolution=N'CONTINUE' AND NOT EXISTS
            (
                SELECT 1 FROM Housing.AssignPeriodAllocation al
                JOIN Housing.AssignPeriodMember m ON m.AssignPeriodMemberID=al.AssignPeriodMemberID_FK
                JOIN #CarryMap cm ON cm.NewPeriodID=m.AssignPeriodID_FK AND cm.OldPeriodID=c.OldPeriodID
                JOIN #CarryPostBuilding b ON b.buildingDetailsID=c.BuildingID
                    AND b.BuildingIdaraID=@IdaraId AND b.LastActionID=c.AllocationID
                JOIN #CarryPostWaiting w ON w.ActionID=c.WaitingRootID AND w.IdaraId=@IdaraId
                    AND w.LastActionID=c.AllocationID AND w.AssignPeriodID=cm.NewPeriodID
                WHERE al.AllocationActionID_FK=c.OfferActionID
AND
(
    (
        c.AllocationType IN (38,40)
        AND al.OutcomeActionID_FK IS NULL
    )
    OR
    (
        c.AllocationType=45
        AND al.OutcomeActionID_FK=c.AllocationID
    )
)
                  AND m.DataOrigin=N'OPERATIONAL' AND m.WaitingRootActionID_FK=c.WaitingRootID
                  AND m.ResidentInfoID_FK=c.ResidentID
            )
        ) THROW 54538,N'فشل الربط التشغيلي أو حالة المبنى بعد نقل تخصيص مرحل.',1;

        IF EXISTS
        (
            SELECT 1 FROM #CarryDecision c
            WHERE c.Resolution=N'MAINTENANCE_CANCEL' AND NOT EXISTS
            (
                SELECT 1 FROM #CarryPostWaiting w
                JOIN Housing.BuildingAction a ON a.buildingActionID=w.LastActionID
                JOIN #CarryPostBuilding b ON b.buildingDetailsID=c.BuildingID
                    AND b.BuildingIdaraID=@IdaraId AND b.LastActionID=c.HouseActionID
                WHERE w.ActionID=c.WaitingRootID AND w.IdaraId=@IdaraId
                  AND w.LastActionTypeID=CASE c.AllocationType WHEN 38 THEN 27 ELSE 39 END
                  AND a.buildingActionExtraText4=CONCAT(N'MoveData:MaintenanceReturn:',c.OfferID)
                  AND a.buildingDetailsID_FK IS NULL AND a.AssignPeriodID_FK IS NULL
            )
        ) THROW 54539,N'فشل تحقق إعادة المستفيد إلى التخصيص مع إبقاء المنزل في الصيانة.',1;

        IF EXISTS (SELECT 1 FROM #CarryPostWaiting w JOIN #PeriodMap p ON p.AssignPeriodID=w.AssignPeriodID
                   WHERE w.IdaraId=@IdaraId AND w.LastActionTypeID IN (38,40,45,46,47))
            THROW 54540,N'توجد تخصيصات جارية لم تعالج في المحاضر التاريخية.',1;

        /* Historical periods remain available for history, not as open response
           periods that the operational synchronization intentionally rejects. */
        UPDATE p SET AssignPeriodFinalEND=0,
                     AssignPeriodFinalEnddate=GETDATE(),
                     AssignPeriodFinalENDNote=N'إقفال استكمال الترحيل: نقل التخصيصات الجارية المؤهلة إلى محاضر استكمال مستقلة.'
        FROM Housing.AssignPeriod p JOIN #PeriodMap m ON m.AssignPeriodID=p.AssignPeriodID
        WHERE p.IdaraId_FK=@IdaraId AND p.AssignPeriodFinalEND=1;

        /* Preserve the original summary columns; include review count as a
           supplemental column, without emitting large result sets. */
        SELECT @RollbackAfterTest AS RollbackAfterTest,@PeriodsInserted AS AssignPeriodsInserted,
               @AllocationActionsInserted AS AllocationActionsInserted,@LetterActionsInserted AS LetterActionsInserted,
               @HousingParentsUpdated AS HousingParentsUpdated,@NoHouseCancellations AS NoHouseCancellations,
               (SELECT COUNT_BIG(*) FROM Housing.AssignPeriod WHERE IdaraId_FK=@IdaraId
                AND AssignPeriodDescrption LIKE N'Legacy allocation migration - WaitingClass %') AS HistoricalAssignPeriods,
               (SELECT COUNT_BIG(*) FROM Housing.BuildingAction WHERE buildingActionExtraText4 LIKE N'MoveData:%') AS GeneratedAssignmentActions,
               (SELECT COUNT_BIG(*) FROM #Review) AS ReviewOwners,
               @MaintenanceCancelled AS MaintenanceCancelled,
               @ContinuationPeriods AS ContinuationPeriods,
               @ContinuationOffers AS ContinuationOffers;

        /* Compact reason counts; no row-level dump during migration. */
        IF EXISTS (SELECT 1 FROM #Review)
            SELECT Reason,COUNT_BIG(*) AS ReviewOwners FROM #Review GROUP BY Reason ORDER BY Reason;

        IF @RollbackAfterTest=1 ROLLBACK TRANSACTION;
        ELSE COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF CURSOR_STATUS('local','OfferCursor')>=-1
        BEGIN
            IF CURSOR_STATUS('local','OfferCursor')>=0 CLOSE OfferCursor;
            DEALLOCATE OfferCursor;
        END;
        IF CURSOR_STATUS('local','ActionCursor')>=-1
        BEGIN
            IF CURSOR_STATUS('local','ActionCursor')>=0 CLOSE ActionCursor;
            DEALLOCATE ActionCursor;
        END;
        IF CURSOR_STATUS('local','PeriodCursor')>=-1
        BEGIN
            IF CURSOR_STATUS('local','PeriodCursor')>=0 CLOSE PeriodCursor;
            DEALLOCATE PeriodCursor;
        END;
        IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;

GO

