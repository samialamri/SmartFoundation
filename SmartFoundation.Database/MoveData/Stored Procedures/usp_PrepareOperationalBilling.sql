CREATE PROCEDURE [MoveData].[usp_PrepareOperationalBilling]
    @IdaraId bigint,
    @CutoverDate date,
    @RollbackAfterTest bit = 1,
    @InsertedLinks bigint = NULL OUTPUT,
    @UpdatedSpaces bigint = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @InsertedLinks=0;
    SET @UpdatedSpaces=0;
    IF DB_NAME()<>N'DATACORE' OR DB_ID(N'KFMC') IS NULL
        THROW 61400,N'Incorrect migration databases.',1;
    IF @CutoverDate IS NULL OR @IdaraId IS NULL OR NOT EXISTS
       (SELECT 1 FROM dbo.Idara WHERE IdaraID=@IdaraId)
        THROW 61401,N'Invalid cutover date or administration.',1;
    IF @RollbackAfterTest IS NULL
        THROW 61402,N'Rollback mode is required.',1;
    DECLARE @OwnTran bit=CASE WHEN @@TRANCOUNT=0 THEN 1 ELSE 0 END;
    IF @OwnTran=0 AND @RollbackAfterTest=1
        THROW 61403,N'Use rollback mode only as a standalone call.',1;
    DECLARE @MonthStart date=DATEFROMPARTS(YEAR(@CutoverDate),MONTH(@CutoverDate),1);
    DECLARE @NextMonth date=DATEADD(month,1,@MonthStart);
    BEGIN TRY
        IF @OwnTran=1 BEGIN TRANSACTION;
        -- Migration only: never backdate services/spaces after operational billing.
        IF EXISTS(SELECT 1 FROM Housing.MonthlyBillingQueue WITH (UPDLOCK,HOLDLOCK))
           OR EXISTS(SELECT 1 FROM Housing.MonthlyBillingRun WITH (UPDLOCK,HOLDLOCK))
            THROW 61404,N'Operational billing has already started.',1;
        SELECT b.buildingDetailsID,
               CASE WHEN b.buildingDetailsStartDate>@MonthStart THEN b.buildingDetailsStartDate ELSE @MonthStart END AS RequiredStart,
               CASE WHEN b.buildingDetailsEndDate<@NextMonth THEN b.buildingDetailsEndDate ELSE @NextMonth END AS RequiredEnd,
               b.buildingDetailsEndDate AS BuildingEnd
        INTO #POB_Buildings
        FROM Housing.BuildingDetails b
        WHERE b.IdaraId_FK=@IdaraId AND b.buildingDetailsActive=1
          AND b.buildingUtilityTypeID_FK IN (1,13,15)
          AND b.buildingDetailsStartDate<@NextMonth
          AND (b.buildingDetailsEndDate IS NULL OR b.buildingDetailsEndDate>@MonthStart);
        CREATE UNIQUE CLUSTERED INDEX IX_POB_Buildings ON #POB_Buildings(buildingDetailsID);
        IF EXISTS(SELECT 1 FROM #POB_Buildings WHERE RequiredEnd<=RequiredStart)
            THROW 61405,N'Invalid building effective period.',1;
        IF EXISTS(SELECT 1 FROM #POB_Buildings)
           AND EXISTS(SELECT 1 FROM (VALUES(1),(2)) s(ServiceTypeID)
                      WHERE NOT EXISTS(SELECT 1 FROM Housing.MeterServiceType t
                        WHERE t.meterServiceTypeID=s.ServiceTypeID AND t.meterServiceTypeActive=1))
            THROW 61406,N'Required electricity/water service type is inactive or missing.',1;
        -- Do not create/modify administration links or tariffs. Require existing coverage.
        IF EXISTS(SELECT 1 FROM #POB_Buildings b CROSS JOIN (VALUES(1),(2)) s(ServiceTypeID)
                  WHERE NOT EXISTS(SELECT 1 FROM Housing.MeterServiceTypeLinkedWithIdara l
                    WHERE l.MeterServiceTypeID_FK=s.ServiceTypeID AND (l.Idara_FK=@IdaraId OR l.Idara_FK IS NULL)
                      AND l.MeterServiceTypeLinkedWithIdaraActive=1
                      AND l.MeterServiceTypeLinkedWithIdaraStartDate<=b.RequiredStart
                      AND (l.MeterServiceTypeLinkedWithIdaraEndDate IS NULL OR l.MeterServiceTypeLinkedWithIdaraEndDate>=b.RequiredEnd)))
            THROW 61407,N'Required administration service configuration does not cover the period.',1;
        -- Count all active links, not just links that happen to overlap the month.
        SELECT b.buildingDetailsID,s.ServiceTypeID,b.RequiredStart,b.RequiredEnd,b.BuildingEnd,
               COUNT_BIG(m.BuildingDetailsMeterServicesID) AS ActiveLinks,
               SUM(CONVERT(bigint,CASE WHEN m.BuildingDetailsMeterServicesID IS NOT NULL AND
                   (m.BuildingDetailsMeterServicesStartDate IS NULL OR m.BuildingDetailsMeterServicesStartDate>b.RequiredStart
                    OR (m.BuildingDetailsMeterServicesEndDate IS NOT NULL AND m.BuildingDetailsMeterServicesEndDate<b.RequiredEnd)) THEN 1 ELSE 0 END)) AS BadCoverage
        INTO #POB_LinkPlan
        FROM #POB_Buildings b CROSS JOIN (VALUES(1),(2)) s(ServiceTypeID)
        LEFT JOIN Housing.BuildingDetailsMeterServices m WITH (UPDLOCK,HOLDLOCK)
          ON m.BuildingDetailsID_FK=b.buildingDetailsID AND m.IdaraId_FK=@IdaraId
         AND m.MeterServicesTypeID_FK=s.ServiceTypeID AND m.BuildingDetailsMeterServicesActive=1
        GROUP BY b.buildingDetailsID,s.ServiceTypeID,b.RequiredStart,b.RequiredEnd,b.BuildingEnd;
        IF EXISTS(SELECT 1 FROM #POB_LinkPlan WHERE ActiveLinks>1 OR BadCoverage>0)
            THROW 61408,N'Duplicate or incomplete existing service links: review, do not overwrite.',1;
        INSERT Housing.BuildingDetailsMeterServices
        (BuildingDetailsID_FK,MeterServicesTypeID_FK,BuildingDetailsMeterServicesStartDate,
         BuildingDetailsMeterServicesEndDate,BuildingDetailsMeterServicesActive,IdaraId_FK,entryDate,entryData,hostName)
        SELECT buildingDetailsID,ServiceTypeID,RequiredStart,BuildingEnd,1,@IdaraId,GETDATE(),N'MIGRATION',N'usp_PrepareOperationalBilling'
        FROM #POB_LinkPlan WHERE ActiveLinks=0;
        SET @InsertedLinks=@@ROWCOUNT;
        IF @InsertedLinks<>(SELECT COUNT_BIG(*) FROM #POB_LinkPlan WHERE ActiveLinks=0)
            THROW 61409,N'Unexpected number of inserted service links.',1;
        -- Imported active baseline spaces only. Preserve source dates already effective.
        -- Use source values, never infer a date from the generated target value.
        SELECT s.BuildingSpaceID,s.BuildingSpaceStartDate AS SourceStart,
               CONVERT(date,b.RequiredStart) AS ExpectedStart
        INTO #POB_SpacePlan
        FROM KFMC.Housing.BuildingSpace s
        JOIN #POB_Buildings b ON b.buildingDetailsID=s.BuildingDetailsID_FK
        WHERE s.BuildingSpaceActive=1 AND s.BuildingSpaceStartDate>CONVERT(date,b.RequiredStart);
        CREATE UNIQUE CLUSTERED INDEX IX_POB_SpacePlan ON #POB_SpacePlan(BuildingSpaceID);
        IF EXISTS(SELECT 1 FROM #POB_SpacePlan p LEFT JOIN Housing.BuildingSpace t WITH (UPDLOCK,HOLDLOCK)
                    ON t.BuildingSpaceID=p.BuildingSpaceID
                  WHERE t.BuildingSpaceID IS NULL OR t.BuildingSpaceActive<>1
                     OR t.BuildingSpaceStartDate IS NULL
                     OR t.BuildingSpaceStartDate NOT IN (p.SourceStart,p.ExpectedStart))
            THROW 61410,N'Space source/target start-date conflict: review instead of overwriting.',1;
        SELECT t.* INTO #POB_SpacesBefore FROM Housing.BuildingSpace t
        JOIN #POB_SpacePlan p ON p.BuildingSpaceID=t.BuildingSpaceID;
        UPDATE t SET BuildingSpaceStartDate=p.ExpectedStart
        FROM Housing.BuildingSpace t JOIN #POB_SpacePlan p ON p.BuildingSpaceID=t.BuildingSpaceID
        WHERE t.BuildingSpaceStartDate=p.SourceStart AND p.SourceStart<>p.ExpectedStart;
        SET @UpdatedSpaces=@@ROWCOUNT;
        IF EXISTS(SELECT 1 FROM #POB_SpacePlan p LEFT JOIN Housing.BuildingSpace t ON t.BuildingSpaceID=p.BuildingSpaceID
                  WHERE t.BuildingSpaceID IS NULL OR t.BuildingSpaceStartDate IS NULL OR t.BuildingSpaceStartDate<>p.ExpectedStart)
            THROW 61411,N'Space date correction is incomplete.',1;
        IF EXISTS(SELECT BuildingSpaceID,BuildingDetailsID_FK,BuildingSpaceTypeID_FK,BuildingSpaceSequence,
                    CONVERT(varbinary(max),BuildingSpaceName),BuildingSpaceEndDate,BuildingSpaceActive,
                    CONVERT(varbinary(max),BuildingSpaceRemark),entryDate,CONVERT(varbinary(max),entryData),
                    CONVERT(varbinary(max),hostName),CONVERT(varbinary(max),CanceledBy),CanceledDate,
                    BuildingSpaceLength,BuildingSpaceWidth,BuildingSpaceArea
                  FROM #POB_SpacesBefore
                  EXCEPT
                  SELECT t.BuildingSpaceID,t.BuildingDetailsID_FK,t.BuildingSpaceTypeID_FK,t.BuildingSpaceSequence,
                    CONVERT(varbinary(max),t.BuildingSpaceName),t.BuildingSpaceEndDate,t.BuildingSpaceActive,
                    CONVERT(varbinary(max),t.BuildingSpaceRemark),t.entryDate,CONVERT(varbinary(max),t.entryData),
                    CONVERT(varbinary(max),t.hostName),CONVERT(varbinary(max),t.CanceledBy),t.CanceledDate,
                    t.BuildingSpaceLength,t.BuildingSpaceWidth,t.BuildingSpaceArea
                  FROM Housing.BuildingSpace t JOIN #POB_SpacesBefore old ON old.BuildingSpaceID=t.BuildingSpaceID)
            THROW 61412,N'Unexpected change in another BuildingSpace column.',1;
        -- FIX_POB_CORRELATED_AGGREGATE_V2: count links separately from date coverage.
        -- SQL Server error 8124: aggregate expressions cannot mix outer and inner columns.
        IF EXISTS
        (
            SELECT 1 FROM #POB_Buildings b CROSS JOIN (VALUES(1),(2)) s(ServiceTypeID)
            WHERE (SELECT COUNT_BIG(*) FROM Housing.BuildingDetailsMeterServices m
                   WHERE m.BuildingDetailsID_FK=b.buildingDetailsID AND m.IdaraId_FK=@IdaraId
                     AND m.MeterServicesTypeID_FK=s.ServiceTypeID AND m.BuildingDetailsMeterServicesActive=1)<>1
               OR NOT EXISTS
                  (SELECT 1 FROM Housing.BuildingDetailsMeterServices m
                   WHERE m.BuildingDetailsID_FK=b.buildingDetailsID AND m.IdaraId_FK=@IdaraId
                     AND m.MeterServicesTypeID_FK=s.ServiceTypeID AND m.BuildingDetailsMeterServicesActive=1
                     AND m.BuildingDetailsMeterServicesStartDate<=b.RequiredStart
                     AND (m.BuildingDetailsMeterServicesEndDate IS NULL OR m.BuildingDetailsMeterServicesEndDate>=b.RequiredEnd))
        )
            THROW 61413,N'Operational service coverage validation failed.',1;
        IF EXISTS(SELECT 1 FROM #POB_Buildings b WHERE NOT EXISTS
                  (SELECT 1 FROM Housing.BuildingSpace s WHERE s.BuildingDetailsID_FK=b.buildingDetailsID
                   AND s.BuildingSpaceActive=1 AND s.BuildingSpaceStartDate<=CONVERT(date,b.RequiredStart)
                   AND (s.BuildingSpaceEndDate IS NULL OR s.BuildingSpaceEndDate>=CONVERT(date,b.RequiredStart))))
            THROW 61414,N'An eligible building has no effective active space inventory.',1;
        DECLARE @Buildings bigint=(SELECT COUNT_BIG(*) FROM #POB_Buildings);
        IF @OwnTran=1
        BEGIN
            IF @RollbackAfterTest=1 ROLLBACK TRANSACTION;
            ELSE COMMIT TRANSACTION;
        END;
        SELECT N'PASS' AS OperationalBillingPreparation,@MonthStart AS OperationalMonthStart,
               @Buildings AS EligibleBuildings,@InsertedLinks AS InsertedServiceLinks,@UpdatedSpaces AS UpdatedSpaceRows,
               CASE WHEN @OwnTran=0 THEN N'PENDING_OUTER_COMMIT' WHEN @RollbackAfterTest=1 THEN N'ROLLED_BACK' ELSE N'COMMITTED' END AS PreparationStatus;
    END TRY
    BEGIN CATCH
        IF @OwnTran=1 AND XACT_STATE()<>0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;