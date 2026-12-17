-- DRAFT: integrated orchestration, not deployable.
-- Baseline eb3932bc71caf71161502186da332d0f32a3a8db.
-- Components: Preparation_RentCore.fragment.sql d69fb88a8c95e9f9106cb3932d9f4e850948c150; Preparation_ExemptionCore.fragment.sql 3526f243f7835f56a59f004deeb121a3b801265a; Preparation_BalanceGate.fragment.sql ae320cd3a855d9403410b44ae852afb22456bf2a
-- Pending: authoritative cutoff/day boundary, approved meter workflow, writer concurrency,
-- replacement invoices and cancellation; compile and full journey QA.
THROW 51000,N'مسودة التحضير الموحد؛ لا تنفذ قبل اكتمال الحزمة.',1;
/*
CREATE PROCEDURE Housing.PrepareHousingSwapFinancial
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
 IF @@TRANCOUNT<>1 OR XACT_STATE()<>1 THROW 50001,N'تتطلب العملية معاملة بوابة النظام.',1;
 DECLARE @Idara INT=TRY_CONVERT(INT,@idaraID_FK),@Actor NVARCHAR(20)=@entryData,@Host NVARCHAR(200)=@hostName,
 @User BIGINT=TRY_CONVERT(BIGINT,@entryData),@ReqVersion BINARY(8)=TRY_CONVERT(BINARY(8),@RowVersionToken,1),
 @SwapVersion BINARY(8)=TRY_CONVERT(BINARY(8),@SwapRowVersionToken,1),@SwapID BIGINT,@Type INT,@LockResult INT,@Key BIGINT,@Group INT,@Resource NVARCHAR(255);
 IF @User IS NULL OR @Idara IS NULL OR @Idara<=0 OR @ActionID IS NULL OR @ActionID<=0 OR @ReqVersion IS NULL OR @SwapVersion IS NULL
 OR ISNULL(LEN(@RowVersionToken),0)<>18 OR ISNULL(LEN(@SwapRowVersionToken),0)<>18 OR @Cutoff IS NULL OR @Cutoff>CONVERT(DATE,GETDATE())
 THROW 50001,N'بيانات التحضير غير صحيحة.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UsersDetails ud ON ud.usersID_FK=u.usersID WHERE u.usersID=@User AND u.usersActive=1 AND ud.userActive=1 AND ud.IdaraID=@Idara)
 THROW 50001,N'المستخدم لا يتبع للإدارة الحالية.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.V_GetListUserPermission v JOIN dbo.ft_UserPagePermissions(@User,N'HousingSwapRequest') p ON p.permissionTypeName_E=v.permissionTypeName_E WHERE v.userID=@User AND v.menuName_E=N'HousingSwapRequest' AND v.permissionTypeName_E=N'PREPAREHOUSINGSWAP' AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK=@Idara) AND CAST(v.permissionStartDate AS DATE)<=CAST(GETDATE() AS DATE) AND (v.permissionEndDate IS NULL OR CAST(v.permissionEndDate AS DATE)>CAST(GETDATE() AS DATE)))
 THROW 50001,N'عفوا لاتملك صلاحية لهذه العملية.',1;
 -- Candidate billing gate; existing writer integration remains mandatory.
 DECLARE @SwapBillingGateResource NVARCHAR(255)=CONCAT(N'Housing.BillingWriter:',CONVERT(BIGINT,@Idara));
 EXEC @LockResult=sys.sp_getapplock @Resource=@SwapBillingGateResource,@LockMode=N'Exclusive',@LockOwner=N'Transaction',@LockTimeout=10000,@DbPrincipal=N'public';
 IF @LockResult<0 THROW 50001,N'تجري معالجة مالية في الإدارة؛ يرجى إعادة المحاولة.',1;
 EXEC @LockResult=sys.sp_getapplock @Resource=N'Housing.HousingSwapRequest:Participants',@LockMode=N'Exclusive',@LockOwner=N'Transaction',@LockTimeout=10000;
 IF @LockResult<0 THROW 50001,N'تعذر قفل طلب التبديل.',1;
 SELECT @SwapID=s.housingSwapID,@Type=s.housingSwapTypeID_FK
 FROM Housing.HousingSwap s JOIN Housing.HousingSwapRequest q ON q.housingSwapRequestID=s.housingSwapRequestID_FK
 WHERE q.housingSwapRequestID=@ActionID AND q.IdaraID=@Idara AND q.rowVersion=@ReqVersion AND q.IsClosed=0 AND q.housingSwapRequestStatusID_FK=5
 AND s.IdaraID=@Idara AND s.rowVersion=@SwapVersion AND s.IsClosed=0 AND s.housingSwapStatusID_FK=1 AND s.housingSwapTypeID_FK=q.housingSwapTypeID_FK;
 IF @SwapID IS NULL OR @Type NOT IN(1,2) THROW 50001,N'الطلب غير مؤهل للتحضير أو تغيرت بياناته.',1;
 DECLARE @Locks TABLE(GroupNo INT,EntityID BIGINT,PRIMARY KEY(GroupNo,EntityID));
 INSERT @Locks SELECT 1,residentInfoID_FK FROM Housing.HousingSwapDetails WHERE housingSwapID_FK=@SwapID AND IsReleased=0;
 INSERT @Locks SELECT 2,buildingDetailsID_FK FROM Housing.HousingSwapBuildingReservation WHERE housingSwapID_FK=@SwapID AND IsReleased=0;
 INSERT @Locks SELECT 3,EntityID FROM @Locks WHERE GroupNo=1;
 WHILE EXISTS(SELECT 1 FROM @Locks)
 BEGIN
 SELECT TOP(1) @Group=GroupNo,@Key=EntityID FROM @Locks ORDER BY GroupNo,EntityID;
 SET @Resource=CASE @Group WHEN 1 THEN CONCAT(N'Housing.ResidentHousing:',@Key) WHEN 2 THEN CONCAT(N'Housing.Occupancy:',@Idara,N':',@Key) ELSE CONCAT(N'Housing.ResidentOccupancy:',@Key) END;
 EXEC @LockResult=sys.sp_getapplock @Resource=@Resource,@LockMode=N'Exclusive',@LockOwner=N'Transaction',@LockTimeout=10000;
 IF @LockResult<0 THROW 50001,N'تعذر قفل أحد الأطراف أو المنازل.',1;
 DELETE @Locks WHERE GroupNo=@Group AND EntityID=@Key;
 END;
 IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapRequest WITH(UPDLOCK,HOLDLOCK) WHERE housingSwapRequestID=@ActionID AND IdaraID=@Idara AND rowVersion=@ReqVersion AND IsClosed=0 AND housingSwapRequestStatusID_FK=5)
 OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwap WITH(UPDLOCK,HOLDLOCK) WHERE housingSwapID=@SwapID AND IdaraID=@Idara AND rowVersion=@SwapVersion AND IsClosed=0 AND housingSwapStatusID_FK=1)
 THROW 50001,N'تغير الطلب أثناء التحضير.',1;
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
 THROW 50001,N'بيانات إشغال أطراف التبديل غير متسقة.',1;
 DECLARE @Reservations TABLE(ID BIGINT PRIMARY KEY,HomeID BIGINT UNIQUE);
 INSERT @Reservations SELECT housingSwapBuildingReservationID,buildingDetailsID_FK FROM Housing.HousingSwapBuildingReservation WITH(UPDLOCK,HOLDLOCK) WHERE housingSwapID_FK=@SwapID AND IdaraID=@Idara AND IsReleased=0;
 IF (SELECT COUNT(*) FROM @Reservations)<>2 OR EXISTS(SELECT 1 FROM Housing.HousingSwapDetails d WHERE d.housingSwapID_FK=@SwapID AND (NOT EXISTS(SELECT 1 FROM @Reservations r WHERE r.HomeID=d.fromBuildingDetailsID_FK) OR NOT EXISTS(SELECT 1 FROM @Reservations r WHERE r.HomeID=d.toBuildingDetailsID_FK)))
 THROW 50001,N'حجوزات التبديل غير متسقة.',1;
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
 THROW 50001,N'الحد الأعلى لأحد العدادات غير معرف.',1;
 IF EXISTS(SELECT MeterID FROM @HSMExpected GROUP BY MeterID HAVING COUNT(*)>1)
 THROW 50001,N'يوجد عداد مشترك بين المنازل المحجوزة؛ يلزم التحقق.',1;
 IF EXISTS(SELECT 1 FROM @HSMExpected e WHERE
 (SELECT COUNT(*) FROM Housing.MeterForBuilding l WITH(UPDLOCK,HOLDLOCK)
 WHERE l.meterID_FK=e.MeterID AND l.meterForBuildingActive=1
 AND (l.meterForBuildingStartDate IS NULL OR CONVERT(DATE,l.meterForBuildingStartDate)<=@Cutoff)
 AND (l.meterForBuildingEndDate IS NULL OR CONVERT(DATE,l.meterForBuildingEndDate)>=@Cutoff))<>1)
 THROW 50001,N'ارتباط أحد العدادات غير فريد.',1;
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
 THROW 50001,N'لم تكتمل القراءات المعتمدة لجميع العدادات المؤهلة.',1;
 IF EXISTS(SELECT 1 FROM @Reservations r JOIN Housing.HousingSwapMeterRead sr WITH(UPDLOCK,HOLDLOCK)
 ON sr.housingSwapBuildingReservationID_FK=r.ID AND sr.IsActive=1
 WHERE NOT EXISTS(SELECT 1 FROM @HSMApproved a WHERE a.SwapReadID=sr.housingSwapMeterReadID))
 THROW 50001,N'توجد قراءة نشطة غير مطابقة للعدادات المؤهلة.',1;
 -- Outgoing homes require a verifiable baseline; vacant homes may have no prior read.
 IF EXISTS(SELECT 1 FROM @HSMApproved a JOIN @HSMExpected e ON e.ReservationID=a.ReservationID AND e.MeterID=a.MeterID
 WHERE (a.BaselineID IS NULL AND EXISTS(SELECT 1 FROM @Parties p WHERE p.HomeID=e.HomeID))
 OR (a.BaselineID IS NOT NULL AND NOT EXISTS(SELECT 1 FROM Housing.MeterRead m WITH(UPDLOCK,HOLDLOCK)
 WHERE m.meterReadID=a.BaselineID AND m.meterID_FK=a.MeterID AND m.IdaraID_FK=@Idara
 AND m.buildingDetailsID=e.HomeID AND m.meterReadActive=1 AND m.dateOfRead<=a.ReadAt AND m.meterReadValue BETWEEN 0 AND e.MaxRead)))
 THROW 50001,N'القراءة المرجعية غير صالحة للتحضير المالي.',1;
 IF EXISTS(SELECT 1 FROM @HSMApproved a OUTER APPLY(
 SELECT TOP(1) m.meterReadID FROM Housing.MeterRead m WITH(UPDLOCK,HOLDLOCK)
 WHERE m.meterID_FK=a.MeterID AND m.meterReadActive=1 ORDER BY m.dateOfRead DESC,m.meterReadID DESC
 ) latest WHERE ISNULL(latest.meterReadID,-1)<>ISNULL(a.BaselineID,-1))
 THROW 50001,N'تغيرت القراءة المرجعية بعد تسجيل قراءة التبديل.',1;
 -- Zero eligible meters produces an empty set; no artificial reading is inserted.
 -- Missing/invalid meter metadata, rollover, and financial writer concurrency still need QA.
 -- Hard stop: these contracts are intentionally not guessed.
 -- Meter approval must prove every required reading and exact exit bill linkage.
 -- Cutoff policy must derive from approved readings and agreed responsibility boundary.
 -- Financial writers must share compatible locks; overlapping bills need tracked compensation.
 THROW 51000,N'لم يعتمد بعد عقد القراءات وتاريخ القطع والتزامن المالي.',1;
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
 THROW 50001,N'فاتورة إيجار قائمة بفترة غير موثوقة.',1;
IF EXISTS(SELECT 1 FROM @RentExisting WHERE ToDate>@Cutoff)
 THROW 50001,N'توجد فاتورة إيجار تتجاوز تاريخ القطع وتحتاج معالجة قبل التحضير.',1;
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
 THROW 50001,N'لم تحدد قيمة الإيجار لفترة غير مفوترة.',1;
SELECT @RentExpected=COUNT(*) FROM @RentPlan;
INSERT Housing.Bills(BillsUID,BillChargeTypeID_FK,BillTypeID_FK,PeriodMonth,PeriodYear,buildingDetailsID,residentInfoID_FK,generalNo_FK,PRICE,PRICETAX,TotalPrice,buildingRentTypeID_FK,BillsFromDate,BillsToDate,BillActive,idaraID_FK,entryDate,entryData,hostName)
OUTPUT inserted.BillsID INTO @RentNew(BillsID)
SELECT NEWID(),1,g.BillType,MONTH(g.GapFrom),YEAR(g.GapFrom),p.HomeID,p.ResidentID,p.GeneralNo,g.Amount,0,g.Amount,1,g.GapFrom,g.GapTo,1,@Idara,GETDATE(),@Actor,@Host
FROM @RentPlan g JOIN @Parties p ON p.PrepID=g.PrepID
WHERE NOT EXISTS(SELECT 1 FROM Housing.Bills b WITH(UPDLOCK,HOLDLOCK)
 WHERE b.residentInfoID_FK=p.ResidentID AND b.buildingDetailsID=p.HomeID AND b.idaraID_FK=@Idara AND b.BillActive=1 AND b.BillChargeTypeID_FK=1 AND CONVERT(DATE,b.BillsFromDate)<=g.GapTo AND CONVERT(DATE,b.BillsToDate)>=g.GapFrom);
IF @@ROWCOUNT<>@RentExpected THROW 50002,N'فشل حفظ فواتير الإيجار المطلوبة دون تكرار.',1;
INSERT Housing.HousingSwapBillLink(housingSwapFinancialPreparationID_FK,BillsID_FK,LinkRole,IsActive,IdaraID,entryData,hostName)
SELECT p.PrepID,b.BillsID,2,1,@Idara,@Actor,@Host
FROM @RentNew n JOIN Housing.Bills b ON b.BillsID=n.BillsID JOIN @Parties p ON p.ResidentID=b.residentInfoID_FK AND p.HomeID=b.buildingDetailsID;
IF @@ROWCOUNT<>@RentExpected THROW 50002,N'فشل ربط فواتير الإيجار بتحضير الطرف.',1;
INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes)
SELECT N'[Housing].[Bills]',N'HOUSINGSWAP_PREPARATION',BillsID,@Actor,N'إنشاء فاتورة إيجار ضمن تحضير التبديل.' FROM @RentNew;

 DECLARE @PrepID BIGINT,@IdaraID INT=@Idara,@EntryData NVARCHAR(20)=@Actor,@HostName NVARCHAR(200)=@Host,@ExitDate DATE=@Cutoff;
 DECLARE @Pending TABLE(ID BIGINT PRIMARY KEY);
 INSERT @Pending SELECT PrepID FROM @Parties;
 WHILE EXISTS(SELECT 1 FROM @Pending)
 BEGIN
 SELECT @PrepID=MIN(ID) FROM @Pending;
 EXEC Housing.GenerateHousingSwapHistoricalServiceBills @PrepID=@PrepID,@IdaraID=@IdaraID,@EntryData=@EntryData,@HostName=@HostName,@ExitDate=@ExitDate;
 EXEC Housing.GenerateHousingSwapServiceBills @PrepID=@PrepID,@IdaraID=@IdaraID,@EntryData=@EntryData,@HostName=@HostName,@ExitDate=@ExitDate;
 DECLARE @ExResident BIGINT,@ExHome BIGINT,@ExStart DATE;
SELECT @ExResident=d.residentInfoID_FK,@ExHome=d.fromBuildingDetailsID_FK,@ExStart=p.OccupancyStartDate
FROM Housing.HousingSwapFinancialPreparation p WITH(UPDLOCK,HOLDLOCK)
JOIN Housing.HousingSwapDetails d ON d.housingSwapDetailsID=p.housingSwapDetailsID_FK
WHERE p.housingSwapFinancialPreparationID=@PrepID AND p.IdaraID=@IdaraID AND p.IsClosed=0 AND p.PreparationStatus=1 AND d.IsReleased=0 AND d.IdaraID=@IdaraID;
IF @@ROWCOUNT<>1 OR @ExitDate IS NULL OR @ExitDate<@ExStart
 THROW 50001,N'سياق تحضير الإعفاء غير صحيح.',1;
DECLARE @ExScope TABLE(ID BIGINT PRIMARY KEY,TypeID BIGINT,Percentage INT,StartAt DATETIME,EndAt DATETIME);
INSERT @ExScope
SELECT e.residentRentExemptionID,e.residentRentExemptionTypeID_FK,t.ResidentRentExemptionTypePercentage,
 e.residentRentExemptionStartDate,e.residentRentExemptionEndDate
FROM Housing.ResidentRentExemption e WITH(UPDLOCK,HOLDLOCK)
LEFT JOIN Housing.ResidentRentExemptionType t ON t.ResidentRentExemptionTypeID=e.residentRentExemptionTypeID_FK
WHERE e.residentInfoID_FK=@ExResident AND e.buildingDetailsID_FK=@ExHome AND e.idaraID_FK=@IdaraID
 AND e.residentRentExemptionActive=1
 AND (e.residentRentExemptionEndDate IS NULL OR CONVERT(DATE,e.residentRentExemptionEndDate)>=@ExStart);
IF EXISTS(SELECT 1 FROM @ExScope WHERE StartAt IS NULL OR TypeID IS NULL OR Percentage IS NULL OR Percentage NOT BETWEEN 1 AND 100 OR CONVERT(DATE,StartAt)>@ExitDate OR (EndAt IS NOT NULL AND EndAt<StartAt))
 THROW 50001,N'إعفاء قائم يحتاج مراجعة قبل تحديد نهاية مسؤوليته.',1;
-- Existing payment coverage beyond cutoff requires explicit compensation, not broad cancellation.
IF EXISTS(SELECT 1 FROM @ExScope e JOIN Housing.ResidentRentExemptionPayment x WITH(UPDLOCK,HOLDLOCK) ON x.residentRentExemptionID_FK=e.ID WHERE x.paymentActive=1 AND x.exemptionToDate>@ExitDate)
 THROW 50001,N'يوجد سداد إعفاء يمتد بعد تاريخ القطع؛ يلزم معالجة أثره قبل التحضير.',1;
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
IF @@ROWCOUNT<>@ExClosed THROW 50002,N'تغيرت بيانات الإعفاء أثناء التحضير.',1;
DECLARE @ExPairs TABLE(ExID BIGINT,BillID BIGINT,LinkID BIGINT,PRIMARY KEY(ExID,BillID));
INSERT @ExPairs
SELECT e.ID,b.BillsID,l.housingSwapBillLinkID
FROM @ExScope e JOIN Housing.HousingSwapBillLink l ON l.housingSwapFinancialPreparationID_FK=@PrepID AND l.IsActive=1 AND l.LinkRole IN(2,4)
JOIN Housing.Bills b ON b.BillsID=l.BillsID_FK
WHERE b.BillActive=1 AND b.BillChargeTypeID_FK=1 AND b.residentInfoID_FK=@ExResident AND b.buildingDetailsID=@ExHome AND b.idaraID_FK=@IdaraID
 AND CONVERT(DATE,b.BillsFromDate)<=CASE WHEN e.EndAt IS NOT NULL AND CONVERT(DATE,e.EndAt)<@ExitDate THEN CONVERT(DATE,e.EndAt) ELSE @ExitDate END
 AND CONVERT(DATE,b.BillsToDate)>=CONVERT(DATE,e.StartAt);
DECLARE @ExID BIGINT,@ExBill BIGINT,@ExLink BIGINT;
DECLARE @ExBefore TABLE(ID BIGINT PRIMARY KEY);
WHILE EXISTS(SELECT 1 FROM @ExPairs)
BEGIN
 SELECT TOP(1) @ExID=ExID,@ExBill=BillID,@ExLink=LinkID FROM @ExPairs ORDER BY ExID,BillID;
 DELETE FROM @ExBefore;
 INSERT @ExBefore SELECT residentRentExemptionPaymentID FROM Housing.ResidentRentExemptionPayment WITH(UPDLOCK,HOLDLOCK) WHERE residentRentExemptionID_FK=@ExID AND billsID_FK=@ExBill;
 EXEC Housing.SyncRentExemptionPayments @Action=N'GENERATE',@ResidentRentExemptionID=@ExID,@ThroughDate=@ExitDate,@SourceType=N'SWAP_PREPARATION',@EntryData=@EntryData,@HostName=@HostName,@TargetBillsID=@ExBill;
 INSERT Housing.HousingSwapExemptionPaymentLink(housingSwapBillLinkID_FK,residentRentExemptionPaymentID_FK,IdaraID,entryData,hostName)
 SELECT @ExLink,x.residentRentExemptionPaymentID,@IdaraID,@EntryData,@HostName
 FROM Housing.ResidentRentExemptionPayment x
 WHERE x.residentRentExemptionID_FK=@ExID AND x.billsID_FK=@ExBill AND x.paymentActive=1 AND x.sourceType=N'SWAP_PREPARATION'
 AND NOT EXISTS(SELECT 1 FROM @ExBefore old WHERE old.ID=x.residentRentExemptionPaymentID);
 DELETE @ExPairs WHERE ExID=@ExID AND BillID=@ExBill;
END;
INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes)
SELECT N'[Housing].[ResidentRentExemption]',N'HOUSINGSWAP_PREPARATION',residentRentExemptionID_FK,@EntryData,N'تحديد نهاية الإعفاء في المنزل السابق ضمن تحضير التبديل.'
FROM Housing.HousingSwapExemptionClosure WHERE housingSwapFinancialPreparationID_FK=@PrepID AND IsActive=1;
 DELETE @Pending WHERE ID=@PrepID;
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
 THROW 50001,N'تعذر تحديد أطراف التبديل للتصفية المالية.',1;
-- Separate groups by resident, home (NULL = eligible general balance), and charge.
-- No offset across any of these groups. Do not round nonzero residuals to zero.
DECLARE @GateBalance TABLE(
 ResidentID BIGINT NOT NULL,HomeID BIGINT NULL,ChargeID INT NULL,
 Claims DECIMAL(38,2) NOT NULL,Paid DECIMAL(38,2) NOT NULL,Remaining DECIMAL(38,2) NOT NULL
);
INSERT @GateBalance
SELECT v.residentInfoID,v.buildingDetailsID,v.BillChargeTypeID,
 CONVERT(DECIMAL(38,2),v.SumBillsTotalPrice),CONVERT(DECIMAL(38,2),v.SumTotalPaidBills),
 CONVERT(DECIMAL(38,2),v.Remaining)
FROM Housing.V_SumBillsTotalPriceAndTotalPaidForResident v
JOIN @GateParties p ON p.ResidentID=v.residentInfoID
WHERE v.idaraID=@IdaraID AND (v.buildingDetailsID=p.HomeID OR v.buildingDetailsID IS NULL);
IF EXISTS(SELECT 1 FROM @GateBalance WHERE ChargeID IS NULL)
 OR EXISTS(SELECT 1 FROM @GateBalance GROUP BY ResidentID,HomeID,ChargeID HAVING COUNT(*)>1)
 THROW 50002,N'نتائج مجموعات الأرصدة غير متسقة.',1;
DECLARE @GateDebtCount INT=(SELECT COUNT(*) FROM @GateBalance WHERE Remaining>0);
DECLARE @GateSurplusCount INT=(SELECT COUNT(*) FROM @GateBalance WHERE Remaining<0);
DECLARE @GateIsCleared BIT=CASE WHEN @GateDebtCount=0 AND @GateSurplusCount=0 THEN 1 ELSE 0 END;
-- During preparation nonzero balances are normal: keep invoices and reservations committed.
-- Caller must expose readiness through the existing ApprovalDL, not an extra result set under INSERT EXEC.
-- Recompute, never trust a browser flag or previously cached cleared state.
IF @RequireCleared=1 AND @GateIsCleared=0
 THROW 50001,N'لا يمكن تنفيذ التبديل قبل تصفية جميع المديونيات والفوائض للأطراف حسب نوع الخدمة ونطاق الرصيد.',1;
 UPDATE p SET FinancialCutoffDate=@Cutoff,PreparationStatus=2,preparedAt=SYSDATETIME(),preparedBy=@Actor
 FROM Housing.HousingSwapFinancialPreparation p JOIN @Parties x ON x.PrepID=p.housingSwapFinancialPreparationID WHERE p.PreparationStatus=1 AND p.IsClosed=0;
 IF @@ROWCOUNT<>(SELECT COUNT(*) FROM @Parties) THROW 50002,N'تعذر تثبيت حالة التحضير.',1;
 -- Status 2 = prepared; not financial clearance. Recompute clearance on execution.
 UPDATE Housing.HousingSwap SET housingSwapStatusID_FK=2 WHERE housingSwapID=@SwapID AND rowVersion=@SwapVersion AND IsClosed=0 AND housingSwapStatusID_FK=1;
 IF @@ROWCOUNT<>1 THROW 50002,N'تعذر تحديث حالة التبديل.',1;
 INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes) VALUES(N'[Housing].[HousingSwap]',N'PREPAREHOUSINGSWAP',@SwapID,@Actor,N'تم التحضير المالي للتبديل.');
 SELECT 1 AS IsSuccessful,CASE WHEN @GateIsCleared=1 THEN N'اكتمل التحضير المالي؛ يلزم التحقق النهائي عند التنفيذ.' ELSE N'اكتمل التحضير المالي؛ بانتظار تصفية الأرصدة.' END AS Message_;
END;
*/
