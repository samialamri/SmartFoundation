-- DRAFT: financial cancellation before execution only.
-- Derived from the integrated execution authorization/lock header and current tables.
-- Real payments preserved; split invoices and periodic-read restoration not implemented.
THROW 51000,N'مسودة الإلغاء المالي؛ لا تنفذ منفردة.',1;
/*
CREATE PROCEDURE Housing.CancelPreparedHousingSwap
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
 IF @@TRANCOUNT<>1 OR XACT_STATE()<>1 THROW 50001,N'تتطلب العملية معاملة بوابة النظام.',1;
 DECLARE @IdaraID INT=TRY_CONVERT(INT,@idaraID_FK),@ActorID BIGINT=TRY_CONVERT(BIGINT,@entryData),
 @ReqRV BINARY(8)=TRY_CONVERT(BINARY(8),@RowVersionToken,1),@SwapRV BINARY(8)=TRY_CONVERT(BINARY(8),@SwapRowVersionToken,1),
 @SwapID BIGINT,@ExecType INT,@LockResult INT,@LockName NVARCHAR(255),@LockGroup INT,@LockID BIGINT;
 IF @ActorID IS NULL OR @ActorID<=0 OR @IdaraID IS NULL OR @IdaraID<=0 OR @ActionID IS NULL OR @ActionID<=0
 OR @ReqRV IS NULL OR @SwapRV IS NULL OR ISNULL(LEN(@RowVersionToken),0)<>18 OR ISNULL(LEN(@SwapRowVersionToken),0)<>18
 THROW 50001,N'بيانات التنفيذ غير صحيحة.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.UsersDetails ud ON ud.usersID_FK=u.usersID WHERE u.usersID=@ActorID AND u.usersActive=1 AND ud.userActive=1 AND ud.IdaraID=@IdaraID)
 THROW 50001,N'المستخدم لا يتبع للإدارة الحالية.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.V_GetListUserPermission v JOIN dbo.ft_UserPagePermissions(@ActorID,N'HousingSwapRequest') p ON p.permissionTypeName_E=v.permissionTypeName_E
 WHERE v.userID=@ActorID AND v.menuName_E=N'HousingSwapRequest' AND v.permissionTypeName_E=N'CANCELHOUSINGSWAP'
 AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK=@IdaraID) AND CAST(v.permissionStartDate AS DATE)<=CAST(GETDATE() AS DATE)
 AND (v.permissionEndDate IS NULL OR CAST(v.permissionEndDate AS DATE)>CAST(GETDATE() AS DATE)))
 THROW 50001,N'عفوا لاتملك صلاحية لهذه العملية.',1;
 -- Candidate billing gate; existing writer integration remains mandatory.
 DECLARE @SwapBillingGateResource NVARCHAR(255)=CONCAT(N'Housing.BillingWriter:',CONVERT(BIGINT,@IdaraID));
 EXEC @LockResult=sys.sp_getapplock @Resource=@SwapBillingGateResource,@LockMode=N'Exclusive',@LockOwner=N'Transaction',@LockTimeout=10000,@DbPrincipal=N'public';
 IF @LockResult<0 THROW 50001,N'تجري معالجة مالية في الإدارة؛ يرجى إعادة المحاولة.',1;
 EXEC @LockResult=sys.sp_getapplock @Resource=N'Housing.HousingSwapRequest:Participants',@LockMode=N'Exclusive',@LockOwner=N'Transaction',@LockTimeout=10000;
 IF @LockResult<0 THROW 50001,N'تعذر قفل طلبات التبديل.',1;
 SELECT @SwapID=s.housingSwapID,@ExecType=s.housingSwapTypeID_FK
 FROM Housing.HousingSwap s JOIN Housing.HousingSwapRequest q ON q.housingSwapRequestID=s.housingSwapRequestID_FK
 WHERE q.housingSwapRequestID=@ActionID AND q.IdaraID=@IdaraID AND q.rowVersion=@ReqRV AND q.IsClosed=0 AND q.housingSwapRequestStatusID_FK=5
 AND q.approvedByUsersID_FK IS NOT NULL AND q.approvedAt IS NOT NULL AND q.decisionDate IS NOT NULL
 AND s.IdaraID=@IdaraID AND s.rowVersion=@SwapRV AND s.IsClosed=0 AND s.housingSwapStatusID_FK IN(1,2) AND s.housingSwapTypeID_FK=q.housingSwapTypeID_FK;
 IF @SwapID IS NULL OR @ExecType NOT IN(1,2) THROW 50001,N'الطلب غير مؤهل للتنفيذ أو تغيرت بياناته.',1;
 DECLARE @ExecCount INT=CASE @ExecType WHEN 1 THEN 1 ELSE 2 END;
 DECLARE @ExecLocks TABLE(GroupNo INT,EntityID BIGINT,PRIMARY KEY(GroupNo,EntityID));
 INSERT @ExecLocks SELECT 1,residentInfoID_FK FROM Housing.HousingSwapDetails WHERE housingSwapID_FK=@SwapID AND IsReleased=0;
 INSERT @ExecLocks SELECT 2,buildingDetailsID_FK FROM Housing.HousingSwapBuildingReservation WHERE housingSwapID_FK=@SwapID AND IsReleased=0;
 INSERT @ExecLocks SELECT 3,EntityID FROM @ExecLocks WHERE GroupNo=1;
 IF (SELECT COUNT(*) FROM @ExecLocks WHERE GroupNo=1)<>@ExecCount OR (SELECT COUNT(*) FROM @ExecLocks WHERE GroupNo=2)<>2
 THROW 50001,N'عدد الأطراف أو الحجوزات غير مطابق.',1;
 WHILE EXISTS(SELECT 1 FROM @ExecLocks)
 BEGIN
 SELECT TOP(1) @LockGroup=GroupNo,@LockID=EntityID FROM @ExecLocks ORDER BY GroupNo,EntityID;
 SET @LockName=CASE @LockGroup WHEN 1 THEN CONCAT(N'Housing.ResidentHousing:',@LockID) WHEN 2 THEN CONCAT(N'Housing.Occupancy:',@IdaraID,N':',@LockID) ELSE CONCAT(N'Housing.ResidentOccupancy:',@LockID) END;
 EXEC @LockResult=sys.sp_getapplock @Resource=@LockName,@LockMode=N'Exclusive',@LockOwner=N'Transaction',@LockTimeout=10000;
 IF @LockResult<0 THROW 50001,N'تعذر قفل أحد الأطراف أو المنازل.',1;
 DELETE @ExecLocks WHERE GroupNo=@LockGroup AND EntityID=@LockID;
 END;
 IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapRequest WITH(UPDLOCK,HOLDLOCK) WHERE housingSwapRequestID=@ActionID AND IdaraID=@IdaraID AND rowVersion=@ReqRV AND IsClosed=0 AND housingSwapRequestStatusID_FK=5)
 OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwap WITH(UPDLOCK,HOLDLOCK) WHERE housingSwapID=@SwapID AND IdaraID=@IdaraID AND rowVersion=@SwapRV AND IsClosed=0 AND housingSwapStatusID_FK IN(1,2))
 THROW 50001,N'تغير الطلب أثناء الحصول على الأقفال.',1;
 IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapStatus WHERE housingSwapStatusID=6 AND IsClosed=1 AND housingSwapStatusActive=1 AND (IdaraID IS NULL OR IdaraID=@IdaraID))
 OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwapRequestStatus WHERE housingSwapRequestStatusID=8 AND IsClosed=1 AND housingSwapRequestStatusActive=1 AND (IdaraID IS NULL OR IdaraID=@IdaraID))
 THROW 50001,N'حالات الإكمال غير متاحة.',1;
 IF EXISTS(SELECT 1 FROM Housing.HousingSwapDetails d WHERE d.housingSwapID_FK=@SwapID AND (d.IsReleased=1 OR d.IdaraID IS NULL OR d.IdaraID<>@IdaraID OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwapBuildingReservation r WHERE r.housingSwapID_FK=@SwapID AND r.buildingDetailsID_FK=d.fromBuildingDetailsID_FK AND r.IdaraID=@IdaraID AND r.IsReleased=0) OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwapBuildingReservation r WHERE r.housingSwapID_FK=@SwapID AND r.buildingDetailsID_FK=d.toBuildingDetailsID_FK AND r.IdaraID=@IdaraID AND r.IsReleased=0)))
 THROW 50001,N'حجوزات الأطراف غير متسقة.',1;

 IF NULLIF(LTRIM(RTRIM(@Notes)),N'') IS NULL THROW 50001,N'سبب الإلغاء مطلوب.',1;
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
 IF (SELECT COUNT(*) FROM @CancelParty)<>@ExecCount THROW 50001,N'تغير الإشغال أو بدأ التنفيذ الفعلي؛ تعذر الإلغاء.',1;
 IF EXISTS(
 SELECT 1 FROM @CancelParty x JOIN Housing.HousingSwapFinancialPreparation f WITH(UPDLOCK,HOLDLOCK)
 ON f.housingSwapFinancialPreparationID=x.PrepID
 WHERE f.PreparationStatus=2 AND (f.ClaimSnapshotHash IS NULL OR ISNULL(f.ClaimSnapshotVersion,0)<>1
 OR f.ClaimSnapshotHash<>HASHBYTES('SHA2_256',CONVERT(NVARCHAR(MAX),COALESCE((
 SELECT b.BillsID,b.BillsUID,b.BillChargeTypeID_FK,b.BillTypeID_FK,b.PerviosPeriodID,b.CurrentPeriodID,b.PeriodMonth,b.PeriodYear,b.CurrentPeriodTax,b.meterID,b.buildingUtilityTypeID,b.buildingDetailsID,b.meterTypeID,b.meterServiceTypeID,b.meterReadID,b.residentInfoID_FK,b.generalNo_FK,b.CurrentRead,b.LastRead,b.ReadDiff,b.meterSlideMinValue1,b.meterSlideMaxValue1,b.SlidePriceFactor1,b.PriceForSlide1,b.meterSlideMinValue2,b.meterSlideMaxValue2,b.SlidePriceFactor2,b.PriceForSlide2,b.meterSlideMinValue3,b.meterSlideMaxValue3,b.SlidePriceFactor3,b.PriceForSlide3,b.meterSlideMinValue4,b.meterSlideMaxValue4,b.SlidePriceFactor4,b.PriceForSlide4,b.meterSlideMinValue5,b.meterSlideMaxValue5,b.SlidePriceFactor5,b.PriceForSlide5,b.meterSlideMinValue6,b.meterSlideMaxValue6,b.SlidePriceFactor6,b.PriceForSlide6,b.meterSlideMinValue7,b.meterSlideMaxValue7,b.SlidePriceFactor7,b.PriceForSlide7,b.meterSlideMinValue8,b.meterSlideMaxValue8,b.SlidePriceFactor8,b.PriceForSlide8,b.meterSlideMinValue9,b.meterSlideMaxValue9,b.SlidePriceFactor9,b.PriceForSlide9,b.meterSlideMinValue10,b.meterSlideMaxValue10,b.SlidePriceFactor10,b.PriceForSlide10,b.PRICE,b.PRICETAX,b.meterServicePrice,b.meterServicePriceTAX,b.TotalPrice,b.buildingRentTypeID_FK,b.BillsFromDate,b.BillsToDate,b.PenaltyReason,b.ExitRequestActionID_FK,b.BillActive,b.CanceledBy,b.idaraID_FK,b.entryDate,b.ParentBillsID_FK,b.SplitType,b.SplitDate,b.SplitBy,b.CanceledDate,b.RentCalculationReason
 FROM Housing.Bills b WITH(UPDLOCK,HOLDLOCK)
 WHERE b.residentInfoID_FK=x.ResidentID AND b.idaraID_FK=@IdaraID AND b.BillActive=1
 AND (b.buildingDetailsID=x.HomeID OR b.buildingDetailsID IS NULL)
 ORDER BY b.BillsID FOR JSON PATH, INCLUDE_NULL_VALUES
),N'[]')))))
 THROW 50001,N'تغيرت المطالبات منذ التحضير أو لم تحفظ بصمتها؛ يلزم مراجعة التحضير المالي.',1;
 DECLARE @CancelBill TABLE(LinkID BIGINT PRIMARY KEY,BillID BIGINT UNIQUE,RoleID TINYINT,OriginalID BIGINT NULL,OriginalActive BIT NULL,OriginalBy NVARCHAR(1000),OriginalDate DATETIME NULL);
 INSERT @CancelBill
 SELECT l.housingSwapBillLinkID,l.BillsID_FK,l.LinkRole,l.OriginalBillsID_FK,l.OriginalBillActive,l.OriginalCanceledBy,l.OriginalCanceledDate
 FROM Housing.HousingSwapBillLink l WITH(UPDLOCK,HOLDLOCK) JOIN @CancelParty p ON p.PrepID=l.housingSwapFinancialPreparationID_FK
 WHERE l.IsActive=1 AND l.IdaraID=@IdaraID;
 IF EXISTS(SELECT 1 FROM Housing.HousingSwapBillLink l JOIN @CancelParty p ON p.PrepID=l.housingSwapFinancialPreparationID_FK WHERE l.IsActive=1 AND l.IdaraID<>@IdaraID)
 THROW 50001,N'أثر مالي خارج نطاق الإدارة.',1;
 -- Reject missing invoices and unknown roles before any compensation.
 IF EXISTS(SELECT 1 FROM @CancelBill c
 LEFT JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.BillsID=c.BillID
 WHERE b.BillsID IS NULL OR c.RoleID IS NULL OR c.RoleID NOT IN(1,2,3,4))
 THROW 50001,N'توجد روابط فواتير مفقودة أو غير معتمدة في تحضير التبديل.',1;
 -- Role 1: pre-existing invoice, NEVER cancel it.
 IF EXISTS(SELECT 1 FROM @CancelBill c JOIN Housing.HousingSwapBillLink l ON l.housingSwapBillLinkID=c.LinkID
 JOIN @CancelParty p ON p.PrepID=l.housingSwapFinancialPreparationID_FK
 JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.BillsID=c.BillID
 WHERE c.RoleID=1 AND (ISNULL(b.BillActive,0)<>1 OR ISNULL(b.idaraID_FK,-1)<>@IdaraID
 OR ISNULL(b.buildingDetailsID,-1)<>p.HomeID OR ISNULL(b.residentInfoID_FK,-1)<>p.ResidentID))
 THROW 50001,N'تغير إسناد فاتورة أصلية مرتبطة بالتبديل؛ يلزم المراجعة.',1;
 -- Role 2: newly created claim, cancel without reversing actual settlement.
 -- Roles 3/4: replacement and corrective children require complete lineage.
 IF EXISTS(SELECT 1 FROM @CancelBill c JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.BillsID=c.BillID JOIN Housing.HousingSwapBillLink l ON l.housingSwapBillLinkID=c.LinkID JOIN @CancelParty p ON p.PrepID=l.housingSwapFinancialPreparationID_FK
 WHERE c.RoleID IN(2,4) AND (ISNULL(b.BillActive,0)<>1 OR b.ExitRequestActionID_FK IS NOT NULL OR ISNULL(b.idaraID_FK,-1)<>@IdaraID OR ISNULL(b.buildingDetailsID,-1)<>p.HomeID OR ISNULL(b.residentInfoID_FK,-1)<>p.ResidentID))
 THROW 50001,N'تغيرت إحدى الفواتير المحضرة؛ يلزم التحقق من الإسناد.',1;
 -- Historical correction can include unassigned children. This narrow
 -- implementation intentionally does NOT restore split invoices yet.
 IF EXISTS(SELECT 1 FROM @CancelBill WHERE RoleID IN(3,4))
 THROW 51000,N'استعادة الفواتير المجزأة تحتاج استكمال عقد التعويض.',1;
 DECLARE @CancelRead TABLE(SwapReadID BIGINT PRIMARY KEY,ExitReadID INT NULL);
 INSERT @CancelRead SELECT m.housingSwapMeterReadID,m.exitMeterReadID_FK
 FROM Housing.HousingSwapMeterRead m WITH(UPDLOCK,HOLDLOCK)
 JOIN Housing.HousingSwapBuildingReservation r ON r.housingSwapBuildingReservationID=m.housingSwapBuildingReservationID_FK
 WHERE r.housingSwapID_FK=@SwapID AND r.IsReleased=0 AND r.IdaraID=@IdaraID AND m.IdaraID=@IdaraID AND m.IsActive=1 AND m.occupancyMeterReadID_FK IS NULL;
 IF EXISTS(SELECT 1 FROM Housing.HousingSwapMeterRead m JOIN Housing.HousingSwapBuildingReservation r ON r.housingSwapBuildingReservationID=m.housingSwapBuildingReservationID_FK WHERE r.housingSwapID_FK=@SwapID AND m.IsActive=1 AND NOT EXISTS(SELECT 1 FROM @CancelRead x WHERE x.SwapReadID=m.housingSwapMeterReadID))
 THROW 50001,N'توجد قراءة تسكين أو قراءة خارج نطاق الإلغاء.',1;
 IF EXISTS(SELECT 1 FROM @CancelRead x JOIN Housing.HousingSwapMeterRead s ON s.housingSwapMeterReadID=x.SwapReadID JOIN Housing.HousingSwapBuildingReservation r ON r.housingSwapBuildingReservationID=s.housingSwapBuildingReservationID_FK
 WHERE x.ExitReadID IS NOT NULL AND NOT EXISTS(SELECT 1 FROM Housing.MeterRead m WITH(UPDLOCK,HOLDLOCK) JOIN @CancelParty p ON p.HomeID=r.buildingDetailsID_FK WHERE m.meterReadID=x.ExitReadID AND m.meterReadActive=1 AND m.meterReadTypeID_FK=3 AND m.buildingActionID_FK IS NULL AND m.meterID_FK=s.meterID_FK AND m.buildingDetailsID=p.HomeID AND m.residentInfoID_FK=p.ResidentID AND m.IdaraID_FK=@IdaraID AND m.meterReadValue=s.meterReadValue))
 THROW 50001,N'تغيرت قراءة الإخلاء المحضرة.',1;
 IF EXISTS(SELECT 1 FROM Housing.HousingSwapPeriodicReadEffect e JOIN @CancelRead r ON r.SwapReadID=e.housingSwapMeterReadID_FK WHERE e.IsActive=1)
 THROW 51000,N'استعادة قراءة دورية سابقة تحتاج إثبات عدم وجود قراءات لاحقة.',1;
 DECLARE @CancelEx TABLE(ClosureID BIGINT PRIMARY KEY,ExemptionID BIGINT UNIQUE,OldEnd DATETIME NULL);
 INSERT @CancelEx SELECT c.housingSwapExemptionClosureID,c.residentRentExemptionID_FK,c.OriginalEndDate
 FROM Housing.HousingSwapExemptionClosure c WITH(UPDLOCK,HOLDLOCK) JOIN @CancelParty p ON p.PrepID=c.housingSwapFinancialPreparationID_FK
 JOIN Housing.ResidentRentExemption e WITH(UPDLOCK,HOLDLOCK) ON e.residentRentExemptionID=c.residentRentExemptionID_FK
 WHERE c.IsActive=1 AND c.IdaraID=@IdaraID AND c.appliedAt IS NOT NULL AND c.appliedBy IS NOT NULL
 AND e.idaraID_FK=@IdaraID AND e.residentInfoID_FK=p.ResidentID AND e.buildingDetailsID_FK=p.HomeID
 AND e.residentRentExemptionActive=c.OriginalActive AND e.residentRentExemptionStartDate=c.OriginalStartDate
 AND e.residentRentExemptionTypeID_FK=c.exemptionTypeID_FK AND e.residentRentExemptionEndDate=CONVERT(DATETIME,c.AppliedEndDate);
 IF EXISTS(SELECT 1 FROM Housing.HousingSwapExemptionClosure c JOIN @CancelParty p ON p.PrepID=c.housingSwapFinancialPreparationID_FK WHERE c.IsActive=1 AND NOT EXISTS(SELECT 1 FROM @CancelEx x WHERE x.ClosureID=c.housingSwapExemptionClosureID))
 THROW 50001,N'تغيرت بيانات الإعفاء بعد التحضير.',1;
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
 WHERE x.IdaraID=@IdaraID AND l.RoleID=2 AND ep.billsID_FK=l.BillID AND ep.paymentActive=1 AND ep.sourceType=N'SWAP_PREPARATION'
 AND b.buildingPayementActive=1 AND b.IdaraId_FK=@IdaraID AND b.residentInfoID_FK=p.ResidentID AND TRY_CONVERT(BIGINT,b.buildingDetailsID_FK)=p.HomeID AND b.amount=ep.exemptionAmount AND b.UnallocatedRefundID_FK IS NULL
 AND dl.deductActive=1 AND dl.IdaraId_FK=@IdaraID
 AND NOT EXISTS(SELECT 1 FROM Housing.BuildingPayment other WITH(UPDLOCK,HOLDLOCK) WHERE other.deductListID_FK=b.deductListID_FK AND other.paymentID<>b.paymentID);
 IF EXISTS(SELECT 1 FROM Housing.HousingSwapExemptionPaymentLink x JOIN @CancelBill l ON l.LinkID=x.housingSwapBillLinkID_FK WHERE NOT EXISTS(SELECT 1 FROM @CancelCredit c WHERE c.LinkID=x.residentRentExemptionPaymentID_FK))
 THROW 50001,N'تعذر إثبات ملكية سدادات الإعفاء المحضرة.',1;
 -- Additional cancellation guards: preserve original payments and report history.
 IF EXISTS(SELECT 1 FROM @CancelBill c JOIN Housing.DeductListReportDetails d WITH(UPDLOCK,HOLDLOCK)
 ON d.BillsID_FK=c.BillID WHERE c.RoleID IN(2,3,4))
 THROW 50001,N'توجد مطالبة مرتبطة بمسير استقطاع؛ يلزم مراجعة الإلغاء المالي.',1;
 IF EXISTS(SELECT 1 FROM @CancelRead c JOIN Housing.MeterRead m ON m.meterReadID=c.ExitReadID
 JOIN Housing.MeterRead later WITH(UPDLOCK,HOLDLOCK) ON later.meterID_FK=m.meterID_FK
 WHERE later.meterReadActive=1 AND later.meterReadID<>m.meterReadID AND
 (COALESCE(later.dateOfRead,later.entryDate)>COALESCE(m.dateOfRead,m.entryDate)
 OR (COALESCE(later.dateOfRead,later.entryDate)=COALESCE(m.dateOfRead,m.entryDate) AND later.meterReadID>m.meterReadID)))
 THROW 50001,N'توجد قراءة لاحقة لقراءة التبديل؛ يلزم مراجعة الإلغاء.',1;
 IF EXISTS(SELECT 1 FROM @CancelRead c JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK)
 ON b.meterReadID=c.ExitReadID AND b.BillActive=1 WHERE NOT EXISTS(
 SELECT 1 FROM @CancelBill cb WHERE cb.BillID=b.BillsID AND cb.RoleID=2))
 THROW 50001,N'توجد فاتورة مرتبطة بقراءة التبديل خارج نطاق الإلغاء.',1;
 -- Conservative: any report detail (including draft/canceled) blocks until report policy is reviewed.
 -- Existing real payments are not canceled; refund and settlement dependencies remain pending.
 -- Reject missing meter baselines before deactivating a prepared exit read.
 IF EXISTS(SELECT 1 FROM @CancelRead c
 JOIN Housing.HousingSwapMeterRead s ON s.housingSwapMeterReadID=c.SwapReadID
 LEFT JOIN Housing.MeterRead b WITH(UPDLOCK,HOLDLOCK) ON b.meterReadID=s.baselineMeterReadID_FK
 WHERE c.ExitReadID IS NOT NULL AND
 (b.meterReadID IS NULL OR ISNULL(b.meterReadActive,0)<>1
 OR ISNULL(b.meterID_FK,-1)<>s.meterID_FK OR ISNULL(b.IdaraID_FK,-1)<>@IdaraID))
 THROW 50001,N'تغيرت القراءة المرجعية؛ لا يمكن استعادة حالة العداد بأمان.',1;
 -- Before enabling: verify no issued deduction report, downstream settlement,
 -- refund or transfer depends on these claims/credits, and prove compatible
 -- locks with all financial and meter writers. No guess or broad reversal.
 THROW 51000,N'لم تستكمل حراسة التبعيات المالية والقراءات اللاحقة للإلغاء.',1;
 DECLARE @Affected INT;
 SELECT @Affected=COUNT(*) FROM @CancelCredit;
 UPDATE b SET buildingPayementActive=0,disactiveReason=@Why FROM Housing.BuildingPayment b JOIN @CancelCredit c ON c.PaymentID=b.paymentID WHERE b.buildingPayementActive=1;
 IF @@ROWCOUNT<>@Affected THROW 50002,N'تعذر إلغاء سدادات الإعفاء المنشأة للتبديل.',1;
 UPDATE d SET deductActive=0 FROM Housing.DeductList d JOIN @CancelCredit c ON c.DeductID=d.deductListID WHERE d.deductActive=1;
 IF @@ROWCOUNT<>@Affected THROW 50002,N'تعذر إلغاء مستندات الإعفاء الخاصة بالتبديل.',1;
 UPDATE e SET paymentActive=0,canceledBy=@entryData,canceledDate=@CanceledAt,canceledReason=LEFT(@Why,500) FROM Housing.ResidentRentExemptionPayment e JOIN @CancelCredit c ON c.LinkID=e.residentRentExemptionPaymentID WHERE e.paymentActive=1;
 IF @@ROWCOUNT<>@Affected THROW 50002,N'تعذر إغلاق روابط سدادات الإعفاء.',1;
 SELECT @Affected=COUNT(*) FROM @CancelBill WHERE RoleID=2;
 UPDATE b SET BillActive=0,CanceledBy=@entryData,CanceledDate=@CanceledAt FROM Housing.Bills b JOIN @CancelBill c ON c.BillID=b.BillsID WHERE c.RoleID=2 AND b.BillActive=1;
 IF @@ROWCOUNT<>@Affected THROW 50002,N'تعذر إلغاء المطالبات المنشأة للتبديل.',1;
 SELECT @Affected=COUNT(*) FROM @CancelRead WHERE ExitReadID IS NOT NULL;
 UPDATE m SET meterReadActive=0,CanceledBy=@entryData FROM Housing.MeterRead m JOIN @CancelRead c ON c.ExitReadID=m.meterReadID WHERE m.meterReadActive=1 AND m.meterReadTypeID_FK=3 AND m.buildingActionID_FK IS NULL;
 IF @@ROWCOUNT<>@Affected THROW 50002,N'تعذر إلغاء قراءات الإخلاء المحضرة.',1;
 SELECT @Affected=COUNT(*) FROM @CancelEx;
 UPDATE e SET residentRentExemptionEndDate=c.OldEnd FROM Housing.ResidentRentExemption e JOIN @CancelEx c ON c.ExemptionID=e.residentRentExemptionID;
 IF @@ROWCOUNT<>@Affected THROW 50002,N'تعذر استعادة مدة الإعفاء الأصلية.',1;
 UPDATE e SET IsActive=0,closedAt=@CanceledAt,closedBy=@entryData,closeReason=@Why FROM Housing.HousingSwapExemptionClosure e JOIN @CancelEx c ON c.ClosureID=e.housingSwapExemptionClosureID WHERE e.IsActive=1;
 IF @@ROWCOUNT<>@Affected THROW 50002,N'تعذر إغلاق آثار الإعفاء.',1;
 UPDATE l SET IsActive=0,closedAt=@CanceledAt,closeReason=@Why FROM Housing.HousingSwapBillLink l JOIN @CancelBill c ON c.LinkID=l.housingSwapBillLinkID WHERE l.IsActive=1;
 IF @@ROWCOUNT<>(SELECT COUNT(*) FROM @CancelBill) THROW 50002,N'تعذر إغلاق روابط الفواتير.',1;
 UPDATE m SET IsActive=0,canceledAt=@CanceledAt,canceledBy=@entryData,cancelReason=@Why FROM Housing.HousingSwapMeterRead m JOIN @CancelRead c ON c.SwapReadID=m.housingSwapMeterReadID WHERE m.IsActive=1;
 IF @@ROWCOUNT<>(SELECT COUNT(*) FROM @CancelRead) THROW 50002,N'تعذر إغلاق قراءات التبديل.',1;
 IF EXISTS(SELECT 1 FROM @CancelParty p WHERE NOT EXISTS(SELECT 1 FROM Housing.V_Occupant w WHERE w.ActionID=p.RootID AND w.LastActionID=p.OldID AND w.residentInfoID=p.ResidentID AND w.buildingDetailsID=p.HomeID AND w.IdaraId=@IdaraID AND w.LastActionTypeID=2 AND w.ExitDate IS NULL))
 THROW 50002,N'لم تتحقق سلامة الإشغال الأصلي.',1;
 UPDATE f SET PreparationStatus=5,IsClosed=1,closedAt=@CanceledAt,closeReason=@Why FROM Housing.HousingSwapFinancialPreparation f JOIN @CancelParty p ON p.PrepID=f.housingSwapFinancialPreparationID WHERE f.IsClosed=0 AND f.ExitRequestActionID_FK IS NULL;
 IF @@ROWCOUNT<>@ExecCount THROW 50002,N'تعذر إغلاق التحضير.',1;
 UPDATE Housing.HousingSwapDetails SET IsReleased=1,releasedAt=@CanceledAt WHERE housingSwapID_FK=@SwapID AND IdaraID=@IdaraID AND IsReleased=0;
 IF @@ROWCOUNT<>@ExecCount THROW 50002,N'تعذر تحرير الأطراف.',1;
 UPDATE Housing.HousingSwapBuildingReservation SET IsReleased=1,releasedAt=@CanceledAt,releaseReason=@Why WHERE housingSwapID_FK=@SwapID AND IdaraID=@IdaraID AND IsReleased=0;
 IF @@ROWCOUNT<>2 THROW 50002,N'تعذر تحرير المنزلين.',1;
 UPDATE Housing.HousingSwap SET housingSwapStatusID_FK=6,IsClosed=1,closedAt=@CanceledAt,closeReason=@Why WHERE housingSwapID=@SwapID AND IdaraID=@IdaraID AND rowVersion=@SwapRV AND IsClosed=0 AND housingSwapStatusID_FK IN(1,2);
 IF @@ROWCOUNT<>1 THROW 50002,N'تعذر إغلاق التبديل.',1;
 UPDATE Housing.HousingSwapRequest SET housingSwapRequestStatusID_FK=8,IsClosed=1,closedAt=@CanceledAt,closeReason=@Why WHERE housingSwapRequestID=@ActionID AND IdaraID=@IdaraID AND rowVersion=@ReqRV AND IsClosed=0 AND housingSwapRequestStatusID_FK=5;
 IF @@ROWCOUNT<>1 THROW 50002,N'تعذر إغلاق الطلب.',1;
 INSERT Housing.HousingSwapRequestHistory(housingSwapRequestID_FK,previousStatusID_FK,newStatusID_FK,performedByUsersID_FK,reason,relatedActionID_FK,IdaraID,entryDate,entryData,hostName)
 SELECT q.housingSwapRequestID,5,8,@ActorID,@Why,q.sourceOccupancyActionID_FK,@IdaraID,@CanceledAt,@entryData,@hostName FROM Housing.HousingSwapRequest q WHERE q.housingSwapRequestID=@ActionID;
 INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes) VALUES(N'[Housing].[HousingSwap]',N'CANCELHOUSINGSWAP',@SwapID,@entryData,@Why);
 SELECT 1 AS IsSuccessful,N'تم إلغاء التبديل واستعادة الحالة وتحرير الحجوزات.' AS Message_;
END;

*/
