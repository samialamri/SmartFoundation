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
 AND m.buildingDetailsID=e.HomeID AND m.meterReadActive=1 AND COALESCE(m.dateOfRead,m.entryDate)<=a.ReadAt AND m.meterReadValue BETWEEN 0 AND e.MaxRead)))
 THROW 50001,N'القراءة المرجعية غير صالحة للتحضير المالي.',1;
 IF EXISTS(SELECT 1 FROM @HSMApproved a OUTER APPLY(
 SELECT TOP(1) m.meterReadID FROM Housing.MeterRead m WITH(UPDLOCK,HOLDLOCK)
 WHERE m.meterID_FK=a.MeterID AND m.meterReadActive=1 ORDER BY COALESCE(m.dateOfRead,m.entryDate) DESC,m.meterReadID DESC
 ) latest WHERE ISNULL(latest.meterReadID,-1)<>ISNULL(a.BaselineID,-1))
 THROW 50001,N'تغيرت القراءة المرجعية بعد تسجيل قراءة التبديل.',1;
 -- Zero eligible meters produces an empty set; no artificial reading is inserted.
 -- Missing/invalid meter metadata, rollover, and financial writer concurrency still need QA.

 -- Original calculator uses GETDATE for tax/tariff context and INT for both readings.
 IF EXISTS(SELECT 1 FROM @HSMApproved a JOIN @HSMExpected e
 ON e.ReservationID=a.ReservationID AND e.MeterID=a.MeterID
 JOIN @Parties p ON p.HomeID=e.HomeID
 WHERE @Cutoff<>CONVERT(DATE,GETDATE())
 OR TRY_CONVERT(INT,a.MeterID) IS NULL OR TRY_CONVERT(INT,e.HomeID) IS NULL
 OR TRY_CONVERT(INT,a.ReadValue) IS NULL)
 THROW 50001,N'تاريخ القطع أو قيمة العداد لا تتوافق مع محرك الفوترة الحالي.',1;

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
 THROW 50001,N'القراءة المرجعية لا تطابق المستفيد والمنزل الحاليين.',1;

 -- A periodic bill or an existing exit bill after the baseline requires explicit
 -- reconciliation, not blind cancellation. Preserve real payments.
 IF EXISTS(SELECT 1 FROM @HSMOutgoing x JOIN Housing.MeterRead base ON base.meterReadID=x.BaselineID
 JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.meterID=x.MeterID AND b.BillActive=1
 LEFT JOIN Housing.MeterRead br ON br.meterReadID=b.meterReadID
 WHERE (b.meterReadID IS NULL OR b.meterReadID<>x.BaselineID) AND
 (br.dateOfRead>=base.dateOfRead OR b.BillsToDate>base.dateOfRead
 OR (br.meterReadID IS NULL AND (b.PeriodYear IS NULL OR b.PeriodMonth IS NULL
 OR b.PeriodYear>YEAR(base.dateOfRead) OR (b.PeriodYear=YEAR(base.dateOfRead) AND b.PeriodMonth>=MONTH(base.dateOfRead))))))
 THROW 50001,N'توجد فاتورة خدمات تحتاج تسوية قبل إنشاء فاتورة التبديل.',1;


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
 THEN N'RETAIN_BASELINE_MONTHLY'
 ELSE N'REQUIRES_RECONCILIATION' END
 FROM @HSMOutgoing x
 JOIN Housing.MeterRead base ON base.meterReadID=x.BaselineID
 JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.meterID=x.MeterID AND b.BillActive=1
 LEFT JOIN Housing.MeterRead mr WITH(UPDLOCK,HOLDLOCK) ON mr.meterReadID=b.meterReadID
 WHERE (b.PeriodYear=YEAR(@Cutoff) AND b.PeriodMonth=MONTH(@Cutoff))
 OR b.PeriodYear IS NULL OR b.PeriodMonth IS NULL
 OR b.BillsToDate>COALESCE(base.dateOfRead,base.entryDate)
 OR COALESCE(mr.dateOfRead,mr.entryDate)>COALESCE(base.dateOfRead,base.entryDate);
 IF EXISTS(SELECT 1 FROM @HSMPeriodic WHERE Classification=N'REQUIRES_RECONCILIATION')
 OR EXISTS(SELECT SwapReadID FROM @HSMPeriodic GROUP BY SwapReadID HAVING COUNT(*)>1)
 THROW 50001,N'توجد فاتورة دورية غير مطابقة أو متداخلة؛ يلزم مراجعة مالية.',1;
 -- Existing native monthly invoice remains active and is linked as role 1
 -- only after the financial activation guard. It is never canceled here.
 -- Reject any existing mutation ownership or conflicting preparation link.
 IF EXISTS(SELECT 1 FROM @HSMPeriodic z JOIN @HSMOutgoing x ON x.SwapReadID=z.SwapReadID
 JOIN Housing.HousingSwapBillLink l WITH(UPDLOCK,HOLDLOCK) ON l.BillsID_FK=z.BillID
 WHERE (l.IsActive=1 AND l.LinkRole>1) OR l.housingSwapFinancialPreparationID_FK=x.PrepID)
 THROW 50001,N'توجد ملكية مالية سابقة للفاتورة الدورية؛ يلزم التحقق.',1;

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
 THROW 50001,N'نتيجة محرك احتساب الخدمات غير فريدة أو مفقودة.',1;
 IF EXISTS(SELECT 1 FROM @HSMQuote q JOIN @HSMOutgoing x ON x.SwapReadID=q.SwapReadID
 WHERE q.BaselineID IS NULL OR q.BaselineID<>x.BaselineID OR q.MeterID IS NULL OR q.MeterID<>x.MeterID
 OR q.HomeID IS NULL OR q.HomeID<>x.HomeID OR q.IdaraID IS NULL OR q.IdaraID<>@Idara
 OR q.ChargeID IS NULL OR q.CurrentRead IS NULL OR q.CurrentRead<>x.NewValue
 OR q.LastRead IS NULL OR q.LastRead<>x.OldValue OR q.ReadDiff IS NULL OR q.ReadDiff<0
 OR TRY_CONVERT(INT,q.ReadDiff) IS NULL OR q.Price IS NULL OR q.PriceTax IS NULL
 OR q.ServicePrice IS NULL OR q.ServiceTax IS NULL OR q.Total IS NULL
 OR q.Price<0 OR q.PriceTax<0 OR q.ServicePrice<0 OR q.ServiceTax<0 OR q.Total<0)
 THROW 50001,N'تعذر مطابقة مخرجات احتساب الخدمات مع قراءة التبديل.',1;
 -- Existing calculator handles rollover. Do not introduce a second formula.
 -- Pending: tariff uniqueness, service fee duplication, historical period overlap,
 -- writer lock coordination, exact bill insert and links, cancellation compensation.
 -- No writes are made by this fragment.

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
 THROW 50001,N'سياق تحضير الإعفاء غير صحيح.',1;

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
 -- Meter write core: scope separated from current fixed/estimated worker.
 -- The global activation guard above remains; no production enablement.
 -- Link only positively classified existing monthly invoices as immutable role 1.
 INSERT Housing.HousingSwapBillLink(housingSwapFinancialPreparationID_FK,BillsID_FK,LinkRole,IsActive,IdaraID,entryData,hostName)
 SELECT x.PrepID,z.BillID,1,1,@Idara,@Actor,@Host
 FROM @HSMPeriodic z JOIN @HSMOutgoing x ON x.SwapReadID=z.SwapReadID
 WHERE z.Classification=N'RETAIN_BASELINE_MONTHLY';
 IF @@ROWCOUNT<>(SELECT COUNT(*) FROM @HSMPeriodic)
 THROW 50002,N'تعذر حفظ روابط الفواتير الدورية الأصلية.',1;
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
 THROW 50001,N'بيانات فترة فاتورة التبديل غير صحيحة.',1;
 -- Only the exact retained baseline invoice is permitted. All other overlap
 -- remains fail-closed; no guessed historical split or duplicate fee rule.
 IF EXISTS(SELECT 1 FROM Housing.Bills b WITH(UPDLOCK,HOLDLOCK)
 WHERE b.meterID=@HSMMeter AND b.BillActive=1
 AND (b.PeriodYear IS NULL OR b.PeriodMonth IS NULL
 OR (b.PeriodYear=YEAR(@Cutoff) AND b.PeriodMonth=MONTH(@Cutoff))
 OR b.BillsToDate>=@HSMFrom)
 AND NOT EXISTS(SELECT 1 FROM @HSMPeriodic z
 WHERE z.SwapReadID=@HSMID AND z.BillID=b.BillsID AND z.Classification=N'RETAIN_BASELINE_MONTHLY'))
 THROW 50001,N'توجد فاتورة خدمات متداخلة تحتاج تسوية.',1;
 IF EXISTS(SELECT 1 FROM @HSMPeriodic z LEFT JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.BillsID=z.BillID
 WHERE z.SwapReadID=@HSMID AND (b.BillsID IS NULL OR ISNULL(b.BillActive,0)<>1
 OR ISNULL(b.meterReadID,-1)<>@HSMBaseline OR ISNULL(b.CurrentRead,-1)<>@HSMOld
 OR ISNULL(b.meterID,-1)<>@HSMMeter OR ISNULL(b.residentInfoID_FK,-1)<>@HSMResident
 OR ISNULL(b.generalNo_FK,-1)<>@HSMGeneral OR ISNULL(b.buildingDetailsID,-1)<>@HSMHome
 OR ISNULL(b.idaraID_FK,-1)<>@Idara OR ISNULL(b.BillTypeID_FK,-1)<>2
 OR ISNULL(b.PeriodYear,-1)<>YEAR(@Cutoff) OR ISNULL(b.PeriodMonth,-1)<>MONTH(@Cutoff)))
 THROW 50001,N'تغيرت الفاتورة الدورية الأصلية أثناء التحضير.',1;
 -- A native calculator nonzero service fee on top of the retained invoice
 -- requires approved fee treatment. Do not suppress or duplicate it.
 IF EXISTS(SELECT 1 FROM @HSMPeriodic z JOIN @HSMQuote q ON q.SwapReadID=z.SwapReadID
 WHERE z.SwapReadID=@HSMID AND (q.ServicePrice<>0 OR q.ServiceTax<>0))
 THROW 50001,N'تحتاج رسوم الخدمة مع الفاتورة الدورية إلى تسوية معتمدة.',1;
 IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapMeterRead sr WITH(UPDLOCK,HOLDLOCK)
 WHERE sr.housingSwapMeterReadID=@HSMID AND sr.IdaraID=@Idara AND sr.IsActive=1
 AND sr.approvedAt IS NOT NULL AND sr.approvedBy IS NOT NULL
 AND sr.exitMeterReadID_FK IS NULL AND sr.occupancyMeterReadID_FK IS NULL
 AND sr.baselineMeterReadID_FK=@HSMBaseline AND sr.meterID_FK=@HSMMeter
 AND sr.meterReadValue=@HSMValue AND sr.dateOfRead=@HSMReadAt)
 THROW 50001,N'تغيرت قراءة التبديل المعتمدة.',1;
 -- The normal exit SP uses billPeriodID 1 and read type 3.
 -- Verify this convention on live schema before release.
 INSERT Housing.MeterRead(meterReadTypeID_FK,meterID_FK,billPeriodID_FK,residentInfoID_FK,
 generalNo_FK,buildingDetailsID,buildingDetailsNo,dateOfRead,meterReadValue,
 buildingActionID_FK,meterReadActive,IdaraID_FK,entryData,hostName)
 VALUES(3,@HSMMeter,1,@HSMResident,@HSMGeneral,@HSMHome,@HSMHomeNo,
 @HSMReadAt,@HSMValue,NULL,1,@Idara,@Actor,@Host);
 SET @HSMReadID=CONVERT(INT,SCOPE_IDENTITY());
 IF @HSMReadID IS NULL THROW 50002,N'تعذر تسجيل قراءة الإخلاء المحضرة.',1;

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
 THROW 50001,N'تغيرت نتيجة احتساب فاتورة الخدمات.',1;
 SELECT @HSMCharge=BillChargeTypeID_FK,@HSMService=meterServiceTypeID FROM #HSMWriteQuote;
 IF @HSMCharge IS NULL OR @HSMService IS NULL OR NOT EXISTS(SELECT 1 FROM Housing.BillChargeType
 WHERE BillChargeTypeID=@HSMCharge AND MeterServiceTypeID_FK=@HSMService)
 THROW 50001,N'تصنيف مطالبة الخدمة غير صحيح.',1;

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
 IF @@ROWCOUNT<>1 THROW 50002,N'تعذر إنشاء فاتورة خدمات واحدة للقراءة.',1;
 SET @HSMBillID=CONVERT(BIGINT,SCOPE_IDENTITY());
 INSERT Housing.HousingSwapBillLink(housingSwapFinancialPreparationID_FK,BillsID_FK,LinkRole,IsActive,IdaraID,entryData,hostName)
 VALUES(@HSMPrep,@HSMBillID,2,1,@Idara,@Actor,@Host);
 UPDATE Housing.HousingSwapMeterRead SET exitMeterReadID_FK=@HSMReadID
 WHERE housingSwapMeterReadID=@HSMID AND IsActive=1 AND exitMeterReadID_FK IS NULL AND occupancyMeterReadID_FK IS NULL;
 IF @@ROWCOUNT<>1 THROW 50002,N'تعذر ربط قراءة الإخلاء بالتبديل.',1;
 INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes)
 VALUES(N'[Housing].[MeterRead]',N'HOUSINGSWAP_PREPARATION',@HSMReadID,@Actor,N'تسجيل قراءة إخلاء محضرة للتبديل.'),
 (N'[Housing].[Bills]',N'HOUSINGSWAP_PREPARATION',@HSMBillID,@Actor,N'إنشاء فاتورة خدمات مرتبطة بتحضير التبديل.');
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
 THROW 50001,N'تعذر تحديد أطراف التبديل للتصفية المالية.',1;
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
 THROW 50002,N'نتائج مجموعات الأرصدة غير متسقة.',1;
DECLARE @GateDebtCount INT=(SELECT COUNT(*) FROM @GateBalance WHERE Remaining>0);
DECLARE @GateSurplusCount INT=(SELECT COUNT(*) FROM @GateBalance WHERE Remaining<0);
DECLARE @GateIsCleared BIT=CASE WHEN @GateDebtCount=0 AND @GateSurplusCount=0 THEN 1 ELSE 0 END;
-- During preparation nonzero balances are normal: keep invoices and reservations committed.
-- Caller must expose readiness through the existing ApprovalDL, not an extra result set under INSERT EXEC.
-- Recompute, never trust a browser flag or previously cached cleared state.
IF @RequireCleared=1 AND @GateIsCleared=0
 THROW 50001,N'لا يمكن تنفيذ التبديل قبل تصفية جميع المديونيات والفوائض للأطراف حسب نوع الخدمة ونطاق الرصيد.',1;
 -- Persist exact active claim set at the end of preparation; payments remain mutable.
 UPDATE p SET FinancialCutoffDate=@Cutoff,PreparationStatus=2,preparedAt=SYSDATETIME(),preparedBy=@Actor,
 ClaimSnapshotHash=HASHBYTES('SHA2_256',CONVERT(NVARCHAR(MAX),COALESCE((
 SELECT b.BillsID,b.BillsUID,b.BillChargeTypeID_FK,b.BillTypeID_FK,b.PerviosPeriodID,b.CurrentPeriodID,b.PeriodMonth,b.PeriodYear,b.CurrentPeriodTax,b.meterID,b.buildingUtilityTypeID,b.buildingDetailsID,b.meterTypeID,b.meterServiceTypeID,b.meterReadID,b.residentInfoID_FK,b.generalNo_FK,b.CurrentRead,b.LastRead,b.ReadDiff,b.meterSlideMinValue1,b.meterSlideMaxValue1,b.SlidePriceFactor1,b.PriceForSlide1,b.meterSlideMinValue2,b.meterSlideMaxValue2,b.SlidePriceFactor2,b.PriceForSlide2,b.meterSlideMinValue3,b.meterSlideMaxValue3,b.SlidePriceFactor3,b.PriceForSlide3,b.meterSlideMinValue4,b.meterSlideMaxValue4,b.SlidePriceFactor4,b.PriceForSlide4,b.meterSlideMinValue5,b.meterSlideMaxValue5,b.SlidePriceFactor5,b.PriceForSlide5,b.meterSlideMinValue6,b.meterSlideMaxValue6,b.SlidePriceFactor6,b.PriceForSlide6,b.meterSlideMinValue7,b.meterSlideMaxValue7,b.SlidePriceFactor7,b.PriceForSlide7,b.meterSlideMinValue8,b.meterSlideMaxValue8,b.SlidePriceFactor8,b.PriceForSlide8,b.meterSlideMinValue9,b.meterSlideMaxValue9,b.SlidePriceFactor9,b.PriceForSlide9,b.meterSlideMinValue10,b.meterSlideMaxValue10,b.SlidePriceFactor10,b.PriceForSlide10,b.PRICE,b.PRICETAX,b.meterServicePrice,b.meterServicePriceTAX,b.TotalPrice,b.buildingRentTypeID_FK,b.BillsFromDate,b.BillsToDate,b.PenaltyReason,b.ExitRequestActionID_FK,b.BillActive,b.CanceledBy,b.idaraID_FK,b.entryDate,b.ParentBillsID_FK,b.SplitType,b.SplitDate,b.SplitBy,b.CanceledDate,b.RentCalculationReason
 FROM Housing.Bills b WITH(UPDLOCK,HOLDLOCK)
 WHERE b.residentInfoID_FK=x.ResidentID AND b.idaraID_FK=@Idara AND b.BillActive=1
 AND (b.buildingDetailsID=x.HomeID OR b.buildingDetailsID IS NULL)
 ORDER BY b.BillsID FOR JSON PATH, INCLUDE_NULL_VALUES
),N'[]'))),ClaimSnapshotVersion=1
 FROM Housing.HousingSwapFinancialPreparation p JOIN @Parties x ON x.PrepID=p.housingSwapFinancialPreparationID WHERE p.PreparationStatus=1 AND p.IsClosed=0;
 IF @@ROWCOUNT<>(SELECT COUNT(*) FROM @Parties) THROW 50002,N'تعذر تثبيت حالة التحضير.',1;
 -- Status 2 = prepared; not financial clearance. Recompute clearance on execution.
 UPDATE Housing.HousingSwap SET housingSwapStatusID_FK=2 WHERE housingSwapID=@SwapID AND rowVersion=@SwapVersion AND IsClosed=0 AND housingSwapStatusID_FK=1;
 IF @@ROWCOUNT<>1 THROW 50002,N'تعذر تحديث حالة التبديل.',1;
 INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes) VALUES(N'[Housing].[HousingSwap]',N'PREPAREHOUSINGSWAP',@SwapID,@Actor,N'تم التحضير المالي للتبديل.');
 SELECT 1 AS IsSuccessful,CASE WHEN @GateIsCleared=1 THEN N'اكتمل التحضير المالي؛ يلزم التحقق النهائي عند التنفيذ.' ELSE N'اكتمل التحضير المالي؛ بانتظار تصفية الأرصدة.' END AS Message_;
END;
*/
