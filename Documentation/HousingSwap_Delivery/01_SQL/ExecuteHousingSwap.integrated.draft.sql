-- Integrated DRAFT: not approved for deployment.
-- Source baseline eb3932bc71caf71161502186da332d0f32a3a8db.
-- Preparation_BalanceGate.fragment.sql ae320cd3a855d9403410b44ae852afb22456bf2a
-- ExecuteHousingSwap_Exit.fragment.sql 2f711d8a3a4820bb796fd74afb0df1266ae0bbb4
-- ExecuteHousingSwap_Occupancy.fragment.sql 65c7c69a5062086140daad22919b6147a2e2e078
-- Input JSON is a candidate gateway contract only, not proof of authorization,
-- actual custody, financial approval or physical handover.
THROW 51000,N'مسودة التنفيذ الذري؛ لا تنفذ قبل اكتمال الاعتماد والاختبار.',1;
/*
CREATE PROCEDURE Housing.ExecuteHousingSwap
 @ActionID BIGINT,
 @RowVersionToken NVARCHAR(100),
 @SwapRowVersionToken NVARCHAR(100),
 @PartyInputJson NVARCHAR(MAX),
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
 WHERE v.userID=@ActorID AND v.menuName_E=N'HousingSwapRequest' AND v.permissionTypeName_E=N'EXECUTEHOUSINGSWAP'
 AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK=@IdaraID) AND CAST(v.permissionStartDate AS DATE)<=CAST(GETDATE() AS DATE)
 AND (v.permissionEndDate IS NULL OR CAST(v.permissionEndDate AS DATE)>CAST(GETDATE() AS DATE)))
 THROW 50001,N'عفوا لاتملك صلاحية لهذه العملية.',1;
 -- Reuse the native permissions for the two real workflow actions created below.
 -- Conservative candidate: no new grants, no bypass, no change to other pages.
 IF EXISTS(
 SELECT 1 FROM (VALUES
 (N'FinancialAuditForExtendAndEvictions',N'FINANCIALAUDITFOREXTENDANDEVICTIONS'),
 (N'HousingExit',N'APPROVEHOUSINGEXIT')) required(PageName,ActionName)
 WHERE NOT EXISTS(SELECT 1 FROM dbo.V_GetListUserPermission v
 JOIN dbo.ft_UserPagePermissions(@ActorID,required.PageName) p ON p.permissionTypeName_E=v.permissionTypeName_E
 WHERE v.userID=@ActorID AND v.menuName_E=required.PageName AND v.permissionTypeName_E=required.ActionName
 AND (v.IdaraID_FK IS NULL OR v.IdaraID_FK=@IdaraID)
 AND CONVERT(DATE,v.permissionStartDate)<=CONVERT(DATE,GETDATE())
 AND (v.permissionEndDate IS NULL OR CONVERT(DATE,v.permissionEndDate)>CONVERT(DATE,GETDATE()))))
 THROW 50001,N'يتطلب تنفيذ التبديل صلاحية التدقيق المالي واعتماد الإخلاء الأصلية.',1;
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
 AND s.IdaraID=@IdaraID AND s.rowVersion=@SwapRV AND s.IsClosed=0 AND s.housingSwapStatusID_FK=2 AND s.housingSwapTypeID_FK=q.housingSwapTypeID_FK;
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
 OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwap WITH(UPDLOCK,HOLDLOCK) WHERE housingSwapID=@SwapID AND IdaraID=@IdaraID AND rowVersion=@SwapRV AND IsClosed=0 AND housingSwapStatusID_FK=2)
 THROW 50001,N'تغير الطلب أثناء الحصول على الأقفال.',1;
 IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapStatus WHERE housingSwapStatusID=5 AND IsClosed=1 AND housingSwapStatusActive=1 AND (IdaraID IS NULL OR IdaraID=@IdaraID))
 OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwapRequestStatus WHERE housingSwapRequestStatusID=6 AND IsClosed=1 AND housingSwapRequestStatusActive=1 AND (IdaraID IS NULL OR IdaraID=@IdaraID))
 THROW 50001,N'حالات الإكمال غير متاحة.',1;
 IF EXISTS(SELECT 1 FROM Housing.HousingSwapDetails d WHERE d.housingSwapID_FK=@SwapID AND (d.IsReleased=1 OR d.IdaraID IS NULL OR d.IdaraID<>@IdaraID OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwapBuildingReservation r WHERE r.housingSwapID_FK=@SwapID AND r.buildingDetailsID_FK=d.fromBuildingDetailsID_FK AND r.IdaraID=@IdaraID AND r.IsReleased=0) OR NOT EXISTS(SELECT 1 FROM Housing.HousingSwapBuildingReservation r WHERE r.housingSwapID_FK=@SwapID AND r.buildingDetailsID_FK=d.toBuildingDetailsID_FK AND r.IdaraID=@IdaraID AND r.IsReleased=0)))
 THROW 50001,N'حجوزات الأطراف غير متسقة.',1;
 -- Candidate input contract; JSON fields must eventually be bound to genuine documents.
 IF ISNULL(ISJSON(@PartyInputJson),0)<>1 OR LEFT(LTRIM(@PartyInputJson),1)<>N'['
 THROW 50001,N'بيانات أطراف التنفيذ غير صحيحة.',1;
 -- Defense in depth: gateway constructs JSON, but worker validates it independently.
 IF DATALENGTH(@PartyInputJson)>40000 OR (SELECT COUNT(*) FROM OPENJSON(@PartyInputJson))<>@ExecCount
 OR EXISTS(SELECT 1 FROM OPENJSON(@PartyInputJson) WHERE [type]<>5)
 THROW 50001,N'عدد أطراف التنفيذ أو بنية البيانات غير صحيحة.',1;
 IF EXISTS(SELECT 1 FROM OPENJSON(@PartyInputJson) j
 CROSS APPLY OPENJSON(j.value) k
 GROUP BY j.[key],k.[key] HAVING COUNT(*)>1)
 THROW 50001,N'توجد حقول مكررة في بيانات التنفيذ.',1;
 IF EXISTS(SELECT 1 FROM OPENJSON(@PartyInputJson) j
 CROSS APPLY OPENJSON(j.value) k
 WHERE k.[key] COLLATE Latin1_General_100_BIN2 NOT IN(N'DetailID',N'AssignPeriodID',N'LetterNo',N'LetterDate',N'Custody',N'PhysicalExitDate',N'OccupancyDate'))
 THROW 50001,N'توجد حقول غير معتمدة في بيانات التنفيذ.',1;
 IF EXISTS(SELECT 1 FROM OPENJSON(@PartyInputJson) j
 WHERE TRY_CONVERT(BIGINT,JSON_VALUE(j.value,'$.DetailID')) IS NULL
 OR NULLIF(LTRIM(RTRIM(JSON_VALUE(j.value,'$.LetterNo'))),N'') IS NULL
 OR DATALENGTH(JSON_VALUE(j.value,'$.LetterNo'))>400
 OR TRY_CONVERT(DATE,JSON_VALUE(j.value,'$.LetterDate'),23) IS NULL
 OR TRY_CONVERT(DATE,JSON_VALUE(j.value,'$.LetterDate'),23)>CONVERT(DATE,GETDATE())
 OR TRY_CONVERT(DATE,JSON_VALUE(j.value,'$.PhysicalExitDate'),23) IS NULL
 OR TRY_CONVERT(DATE,JSON_VALUE(j.value,'$.OccupancyDate'),23) IS NULL)
 THROW 50001,N'بيانات الطرف أو الخطاب أو التواريخ غير صحيحة.',1;
 DECLARE @ExitInput TABLE(DetailID BIGINT PRIMARY KEY,PhysicalExitDate DATE NOT NULL);
 DECLARE @NewOccupancyInput TABLE(DetailID BIGINT PRIMARY KEY,OccupancyDate DATE NOT NULL,AssignPeriodID BIGINT NULL,LetterNo NVARCHAR(200),LetterDate DATE,Custody NVARCHAR(4000));
 INSERT @ExitInput SELECT DetailID,PhysicalExitDate FROM OPENJSON(@PartyInputJson) WITH(DetailID BIGINT,PhysicalExitDate DATE);
 INSERT @NewOccupancyInput SELECT DetailID,OccupancyDate,AssignPeriodID,LetterNo,LetterDate,Custody FROM OPENJSON(@PartyInputJson) WITH(DetailID BIGINT,OccupancyDate DATE,AssignPeriodID BIGINT,LetterNo NVARCHAR(200),LetterDate DATE,Custody NVARCHAR(4000));
 -- Native physical handover and occupancy dates are server dates, not backdated client values.
 IF EXISTS(SELECT 1 FROM @ExitInput WHERE PhysicalExitDate<>CONVERT(DATE,GETDATE()))
 OR EXISTS(SELECT 1 FROM @NewOccupancyInput WHERE OccupancyDate<>CONVERT(DATE,GETDATE()))
 THROW 50001,N'تاريخ الإخلاء والتسكين الفعلي يجب أن يطابق تاريخ الخادم.',1;
 IF (SELECT COUNT(*) FROM @ExitInput)<>@ExecCount OR EXISTS(SELECT 1 FROM @ExitInput i WHERE NOT EXISTS(SELECT 1 FROM Housing.HousingSwapDetails d WHERE d.housingSwapDetailsID=i.DetailID AND d.housingSwapID_FK=@SwapID AND d.IdaraID=@IdaraID AND d.IsReleased=0))
 THROW 50001,N'بيانات التنفيذ لا تطابق الأطراف.',1;
 -- Deliberate stop before any operational mutation until the unresolved
 -- financial, date, allocation, meter and authorization contracts are proven.
 THROW 51000,N'شروط تفعيل التنفيذ الذري لم تستكمل.',1;
 DECLARE @RequireCleared BIT=1;
DECLARE @GateParties TABLE(ResidentID BIGINT PRIMARY KEY,HomeID BIGINT NOT NULL);
INSERT @GateParties
SELECT residentInfoID_FK,fromBuildingDetailsID_FK
FROM Housing.HousingSwapDetails WITH(UPDLOCK,HOLDLOCK)
WHERE housingSwapID_FK=@SwapID AND IdaraID=@IdaraID AND IsReleased=0;
-- Coordinate with existing financial settlement/refund writers by reusing
-- their exact lock keys, restricted to this swap's participants and charge types.
-- Includes inactive charge types with historical claims. Does not require
-- modifications to native procedures or hold locks while users settle.
DECLARE @HSSettlementLocks TABLE(ResidentID BIGINT,ChargeID INT,Kind TINYINT,HomeID BIGINT,
 PRIMARY KEY(ResidentID,ChargeID,Kind));
INSERT @HSSettlementLocks
SELECT p.ResidentID,c.BillChargeTypeID,k.Kind,p.HomeID
FROM @GateParties p CROSS JOIN Housing.BillChargeType c
CROSS JOIN (VALUES(1),(2),(3)) k(Kind);
DECLARE @HSSetResident BIGINT,@HSSetCharge INT,@HSSetKind TINYINT,@HSSetHome BIGINT;
WHILE EXISTS(SELECT 1 FROM @HSSettlementLocks)
BEGIN
 SELECT TOP(1) @HSSetResident=ResidentID,@HSSetCharge=ChargeID,@HSSetKind=Kind,@HSSetHome=HomeID
 FROM @HSSettlementLocks ORDER BY ResidentID,ChargeID,Kind;
 SET @LockName=CASE @HSSetKind
 WHEN 1 THEN CONCAT(N'HUPR|',@IdaraID,N'|',@HSSetResident,N'|',@HSSetCharge)
 WHEN 2 THEN CONCAT(N'HFA|',@IdaraID,N'|',@HSSetResident,N'|',@HSSetCharge,N'|GENERAL')
 ELSE CONCAT(N'HFA|',@IdaraID,N'|',@HSSetResident,N'|',@HSSetCharge,N'|',@HSSetHome) END;
 EXEC @LockResult=sys.sp_getapplock @Resource=@LockName,@LockMode=N'Exclusive',@LockOwner=N'Transaction',@LockTimeout=10000,@DbPrincipal=N'public';
 IF @LockResult<0 THROW 50001,N'تجري تسوية مالية لأحد أطراف التبديل؛ يرجى إعادة المحاولة.',1;
 DELETE @HSSettlementLocks WHERE ResidentID=@HSSetResident AND ChargeID=@HSSetCharge AND Kind=@HSSetKind;
END;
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

IF @@TRANCOUNT<>1 OR XACT_STATE()<>1
 THROW 50001,N'تتطلب مرحلة الإخلاء معاملة التبديل الذرية.',1;
DECLARE @OutParty TABLE(
 DetailID BIGINT PRIMARY KEY,PrepID BIGINT UNIQUE,ResidentID BIGINT UNIQUE,
 HomeID BIGINT UNIQUE,RootID BIGINT,OldID BIGINT,GeneralNo BIGINT NOT NULL,
 HomeNo NVARCHAR(20),OccupancyStart DATE,FinancialCutoff DATE,PhysicalExit DATE,
 ReservationID BIGINT UNIQUE,Exit54 BIGINT NULL,Exit59 BIGINT NULL,
 Exit60 BIGINT NULL,Exit57 BIGINT NULL,Exit58 BIGINT NULL,Exit3 BIGINT NULL,
 Operational62 BIGINT NULL);
-- @ExitInput(DetailID,PhysicalExitDate) is a verified caller-side context,
-- NOT a browser-controlled date or a date fabricated from a meter read.
INSERT @OutParty(DetailID,PrepID,ResidentID,HomeID,RootID,OldID,GeneralNo,HomeNo,OccupancyStart,FinancialCutoff,PhysicalExit,ReservationID)
SELECT d.housingSwapDetailsID,p.housingSwapFinancialPreparationID,d.residentInfoID_FK,d.fromBuildingDetailsID_FK,d.rootActionID_FK,d.oldOccupancyActionID_FK,a.generalNo_FK,b.buildingDetailsNo,p.OccupancyStartDate,p.FinancialCutoffDate,i.PhysicalExitDate,r.housingSwapBuildingReservationID
FROM Housing.HousingSwapDetails d WITH(UPDLOCK,HOLDLOCK)
JOIN Housing.HousingSwap s WITH(UPDLOCK,HOLDLOCK) ON s.housingSwapID=d.housingSwapID_FK
JOIN Housing.HousingSwapFinancialPreparation p WITH(UPDLOCK,HOLDLOCK) ON p.housingSwapDetailsID_FK=d.housingSwapDetailsID
JOIN Housing.HousingSwapBuildingReservation r WITH(UPDLOCK,HOLDLOCK) ON r.housingSwapID_FK=s.housingSwapID AND r.buildingDetailsID_FK=d.fromBuildingDetailsID_FK AND r.IsReleased=0
JOIN Housing.BuildingAction a ON a.buildingActionID=d.oldOccupancyActionID_FK
JOIN Housing.BuildingDetails b ON b.buildingDetailsID=d.fromBuildingDetailsID_FK
JOIN @ExitInput i ON i.DetailID=d.housingSwapDetailsID
WHERE s.housingSwapID=@SwapID AND s.IdaraID=@IdaraID AND s.IsClosed=0 AND s.housingSwapStatusID_FK=2
 AND d.IdaraID=@IdaraID AND d.IsReleased=0 AND d.finalExitActionID_FK IS NULL AND d.financialApprovalActionID_FK IS NULL
 AND p.IdaraID=@IdaraID AND p.IsClosed=0 AND p.PreparationStatus=2 AND p.preparedAt IS NOT NULL AND p.ExitRequestActionID_FK IS NULL
 AND r.IdaraID=@IdaraID AND b.IdaraId_FK=@IdaraID AND b.buildingDetailsActive=1
 AND a.buildingActionTypeID_FK=2 AND a.buildingActionActive=1 AND a.residentInfoID_FK=d.residentInfoID_FK AND a.buildingDetailsID_FK=d.fromBuildingDetailsID_FK AND a.IdaraId_FK=@IdaraID
 AND EXISTS(SELECT 1 FROM Housing.V_Occupant w WHERE w.ActionID=d.rootActionID_FK AND w.LastActionID=d.oldOccupancyActionID_FK AND w.residentInfoID=d.residentInfoID_FK AND w.buildingDetailsID=d.fromBuildingDetailsID_FK AND w.IdaraId=@IdaraID AND w.LastActionTypeID=2 AND w.ExitDate IS NULL);
DECLARE @OutExpected INT=(SELECT CASE housingSwapTypeID_FK WHEN 1 THEN 1 WHEN 2 THEN 2 END FROM Housing.HousingSwap WHERE housingSwapID=@SwapID);
IF @OutExpected IS NULL OR (SELECT COUNT(*) FROM @OutParty)<>@OutExpected OR (SELECT COUNT(*) FROM @ExitInput)<>@OutExpected
 OR EXISTS(SELECT 1 FROM @OutParty WHERE PhysicalExit IS NULL OR FinancialCutoff IS NULL OR OccupancyStart IS NULL OR PhysicalExit<OccupancyStart OR PhysicalExit>CONVERT(DATE,GETDATE()))
 THROW 50001,N'بيانات أطراف الإخلاء غير مكتملة أو تغير الإشغال.',1;
-- Current draft cannot prove a safe split between financial and physical dates.
-- Do not silently rewrite either date.
IF EXISTS(SELECT 1 FROM @OutParty WHERE FinancialCutoff<>PhysicalExit)
 THROW 51000,N'اختلاف تاريخ القطع والاستلام يحتاج اعتماد معالجة المسؤولية.',1;
IF NOT EXISTS(SELECT 1 FROM Housing.BuildingActionType WHERE buildingActionTypeID=62 AND buildingActionTypeActive=1 AND buildingStatusID_FK=2 AND IsResident=0)
 THROW 50001,N'إجراء الإتاحة 62 غير مطابق للتعريف الحالي.',1;
DECLARE @OutReads TABLE(SwapReadID BIGINT PRIMARY KEY,DetailID BIGINT,MeterID BIGINT,ReadID INT UNIQUE);
INSERT @OutReads
SELECT sr.housingSwapMeterReadID,p.DetailID,sr.meterID_FK,sr.exitMeterReadID_FK
FROM @OutParty p JOIN Housing.HousingSwapMeterRead sr WITH(UPDLOCK,HOLDLOCK) ON sr.housingSwapBuildingReservationID_FK=p.ReservationID
JOIN Housing.MeterRead mr WITH(UPDLOCK,HOLDLOCK) ON mr.meterReadID=sr.exitMeterReadID_FK
WHERE sr.IsActive=1 AND sr.IdaraID=@IdaraID AND sr.approvedAt IS NOT NULL AND sr.approvedBy IS NOT NULL
 AND sr.occupancyMeterReadID_FK IS NULL AND mr.meterReadActive=1 AND mr.meterReadTypeID_FK=3
 AND mr.meterID_FK=sr.meterID_FK AND mr.residentInfoID_FK=p.ResidentID AND mr.generalNo_FK=p.GeneralNo
 AND mr.buildingDetailsID=p.HomeID AND mr.IdaraID_FK=@IdaraID AND mr.meterReadValue=sr.meterReadValue AND mr.buildingActionID_FK IS NULL;
IF EXISTS(SELECT 1 FROM @OutParty p JOIN Housing.HousingSwapMeterRead sr ON sr.housingSwapBuildingReservationID_FK=p.ReservationID WHERE sr.IsActive=1 AND NOT EXISTS(SELECT 1 FROM @OutReads x WHERE x.SwapReadID=sr.housingSwapMeterReadID))
 THROW 50001,N'توجد قراءة إخلاء غير معتمدة أو مرتبطة بإجراء آخر.',1;
-- Only attach new, tracked exit-type claims. Existing and historical monthly
-- claims must keep their original classification and linkage.
DECLARE @OutBills TABLE(BillID BIGINT PRIMARY KEY,DetailID BIGINT);
INSERT @OutBills
SELECT b.BillsID,p.DetailID
FROM @OutParty p JOIN Housing.HousingSwapBillLink l WITH(UPDLOCK,HOLDLOCK) ON l.housingSwapFinancialPreparationID_FK=p.PrepID
JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.BillsID=l.BillsID_FK
WHERE l.IsActive=1 AND l.IdaraID=@IdaraID AND l.LinkRole=2 AND b.BillActive=1 AND b.BillTypeID_FK=3 AND b.ExitRequestActionID_FK IS NULL
 AND b.residentInfoID_FK=p.ResidentID AND b.generalNo_FK=p.GeneralNo AND b.buildingDetailsID=p.HomeID AND b.idaraID_FK=@IdaraID;
IF EXISTS(SELECT 1 FROM @OutParty p JOIN Housing.HousingSwapBillLink l ON l.housingSwapFinancialPreparationID_FK=p.PrepID JOIN Housing.Bills b ON b.BillsID=l.BillsID_FK WHERE l.IsActive=1 AND l.LinkRole=2 AND b.BillTypeID_FK=3 AND NOT EXISTS(SELECT 1 FROM @OutBills x WHERE x.BillID=b.BillsID))
 THROW 50001,N'فاتورة إخلاء محضرة غير مطابقة لنطاق التبديل.',1;
IF EXISTS(SELECT 1 FROM @OutParty p JOIN Housing.HousingSwapBillLink l ON l.housingSwapFinancialPreparationID_FK=p.PrepID WHERE l.IsActive=1 AND l.LinkRole IN(3,4))
 THROW 51000,N'توجد آثار تجزئة تحتاج ربطا معتمدا قبل التنفيذ.',1;
-- Activation remains blocked: prove required-meter completeness, exact bill
-- lineage, service/rent coverage, exemption ownership and final zero balances
-- with compatible locks, and map genuine approval authority for action 58.

 IF APPLOCK_MODE(N'public',CONCAT(N'Housing.BillingWriter:',@IdaraID),N'Transaction')<>N'Exclusive'
 THROW 50001,N'لم يتم حجز المعالجة المالية للإدارة.',1;
 -- Revalidate every reserved home, including the vacant destination.
 DECLARE @FreshHomes TABLE(ReservationID BIGINT PRIMARY KEY,HomeID BIGINT UNIQUE);
 INSERT @FreshHomes SELECT housingSwapBuildingReservationID,buildingDetailsID_FK
 FROM Housing.HousingSwapBuildingReservation WITH(UPDLOCK,HOLDLOCK)
 WHERE housingSwapID_FK=@SwapID AND IdaraID=@IdaraID AND IsReleased=0;
 IF (SELECT COUNT(*) FROM @FreshHomes)<>2 THROW 50001,N'تغيرت حجوزات التبديل.',1;
 DECLARE @FreshDate DATE=CONVERT(DATE,GETDATE());
 DECLARE @FreshMeters TABLE(ReservationID BIGINT,MeterID BIGINT,MaxRead BIGINT,PRIMARY KEY(ReservationID,MeterID));
 INSERT @FreshMeters
 SELECT DISTINCT r.ReservationID,m.meterID,t.meterMaxRead
 FROM @FreshHomes r JOIN Housing.MeterForBuilding l WITH(UPDLOCK,HOLDLOCK) ON l.buildingDetailsID_FK=r.HomeID
 JOIN Housing.Meter m WITH(UPDLOCK,HOLDLOCK) ON m.meterID=l.meterID_FK
 JOIN Housing.MeterType t WITH(UPDLOCK,HOLDLOCK) ON t.meterTypeID=m.meterTypeID_FK
 WHERE l.IdaraID_FK=@IdaraID AND l.meterForBuildingActive=1
 AND (l.meterForBuildingStartDate IS NULL OR CONVERT(DATE,l.meterForBuildingStartDate)<=@FreshDate)
 AND (l.meterForBuildingEndDate IS NULL OR CONVERT(DATE,l.meterForBuildingEndDate)>=@FreshDate)
 AND m.IdaraId_FK=@IdaraID AND m.meterActive=1
 AND (m.meterStartDate IS NULL OR CONVERT(DATE,m.meterStartDate)<=@FreshDate)
 AND (m.meterEndDate IS NULL OR CONVERT(DATE,m.meterEndDate)>=@FreshDate)
 AND t.IdaraId_FK=@IdaraID AND t.meterTypeActive=1 AND t.MeterCalculateTypeID_FK=1
 AND (t.meterTypeStartDate IS NULL OR CONVERT(DATE,t.meterTypeStartDate)<=@FreshDate)
 AND (t.meterTypeEndDate IS NULL OR CONVERT(DATE,t.meterTypeEndDate)>=@FreshDate);
 IF EXISTS(SELECT MeterID FROM @FreshMeters GROUP BY MeterID HAVING COUNT(*)>1)
 OR EXISTS(SELECT 1 FROM @FreshMeters WHERE MaxRead IS NULL OR MaxRead<=0)
 THROW 50001,N'تغير تعريف العدادات أو ارتباطها.',1;
 IF EXISTS(SELECT 1 FROM @FreshMeters e WHERE NOT EXISTS(
 SELECT 1 FROM Housing.HousingSwapMeterRead sr WITH(UPDLOCK,HOLDLOCK)
 WHERE sr.housingSwapBuildingReservationID_FK=e.ReservationID AND sr.meterID_FK=e.MeterID
 AND sr.IdaraID=@IdaraID AND sr.IsActive=1 AND sr.approvedAt IS NOT NULL AND sr.approvedBy IS NOT NULL
 AND sr.meterReadValue BETWEEN 0 AND e.MaxRead AND sr.occupancyMeterReadID_FK IS NULL
 AND CONVERT(DATE,sr.dateOfRead)=@FreshDate))
 OR EXISTS(SELECT 1 FROM @FreshHomes r JOIN Housing.HousingSwapMeterRead sr WITH(UPDLOCK,HOLDLOCK)
 ON sr.housingSwapBuildingReservationID_FK=r.ReservationID AND sr.IsActive=1
 WHERE NOT EXISTS(SELECT 1 FROM @FreshMeters e WHERE e.ReservationID=r.ReservationID AND e.MeterID=sr.meterID_FK))
 THROW 50001,N'تغيرت العدادات أو لم تعد القراءات المعتمدة صالحة للتنفيذ.',1;
 -- Latest read must remain the tracked exit read for outgoing homes,
 -- or the captured baseline for a vacant home. No new periodic read accepted.
 IF EXISTS(SELECT 1 FROM @FreshHomes r JOIN Housing.HousingSwapMeterRead sr
 ON sr.housingSwapBuildingReservationID_FK=r.ReservationID AND sr.IsActive=1
 OUTER APPLY(SELECT TOP(1) m.meterReadID FROM Housing.MeterRead m WITH(UPDLOCK,HOLDLOCK)
 WHERE m.meterID_FK=sr.meterID_FK AND m.meterReadActive=1
 ORDER BY COALESCE(m.dateOfRead,m.entryDate) DESC,m.meterReadID DESC) latest
 WHERE ISNULL(latest.meterReadID,-1)<>ISNULL(COALESCE(sr.exitMeterReadID_FK,sr.baselineMeterReadID_FK),-1))
 THROW 50001,N'توجد قراءة جديدة بعد التحضير؛ يلزم إعادة التحقق المالي.',1;
 -- One exact active exit-service claim per prepared outgoing reading.
 IF EXISTS(SELECT 1 FROM @OutReads r JOIN @OutParty p ON p.DetailID=r.DetailID
 WHERE (SELECT COUNT(*) FROM Housing.Bills b WITH(UPDLOCK,HOLDLOCK)
 JOIN Housing.HousingSwapBillLink l ON l.BillsID_FK=b.BillsID AND l.IsActive=1 AND l.LinkRole=2
 WHERE b.meterReadID=r.ReadID AND b.BillActive=1 AND b.BillTypeID_FK=3
 AND b.meterID=r.MeterID AND b.residentInfoID_FK=p.ResidentID AND b.buildingDetailsID=p.HomeID
 AND b.idaraID_FK=@IdaraID AND l.IdaraID=@IdaraID AND l.housingSwapFinancialPreparationID_FK=p.PrepID
 AND b.ExitRequestActionID_FK IS NULL AND b.TotalPrice IS NOT NULL)<>1
 OR (SELECT COUNT(*) FROM Housing.Bills b WITH(UPDLOCK,HOLDLOCK) WHERE b.meterReadID=r.ReadID AND b.BillActive=1)<>1)
 THROW 50001,N'تغير ارتباط فاتورة قراءة الإخلاء.',1;
 -- Reject active claims beyond prepared responsibility boundary or newly
 -- created untracked claims after preparation. Existing payments remain allowed.
 IF EXISTS(SELECT 1 FROM @OutParty p
 JOIN Housing.HousingSwapFinancialPreparation f ON f.housingSwapFinancialPreparationID=p.PrepID
 JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.residentInfoID_FK=p.ResidentID
 AND b.buildingDetailsID=p.HomeID AND b.idaraID_FK=@IdaraID AND b.BillActive=1
 WHERE CONVERT(DATE,b.BillsToDate)>p.FinancialCutoff
 OR (b.entryDate>=f.preparedAt AND NOT EXISTS(SELECT 1 FROM Housing.HousingSwapBillLink l
 WHERE l.housingSwapFinancialPreparationID_FK=p.PrepID AND l.BillsID_FK=b.BillsID AND l.IsActive=1 AND l.IdaraID=@IdaraID)))
 THROW 50001,N'توجد مطالبة مالية جديدة أو تجاوز لتاريخ القطع؛ يلزم مراجعة التحضير.',1;
 IF EXISTS(
 SELECT 1 FROM @OutParty x JOIN Housing.HousingSwapFinancialPreparation f WITH(UPDLOCK,HOLDLOCK)
 ON f.housingSwapFinancialPreparationID=x.PrepID
 WHERE (f.ClaimSnapshotHash IS NULL OR ISNULL(f.ClaimSnapshotVersion,0)<>1
 OR f.ClaimSnapshotHash<>HASHBYTES('SHA2_256',CONVERT(NVARCHAR(MAX),COALESCE((
 SELECT b.BillsID,b.BillsUID,b.BillChargeTypeID_FK,b.BillTypeID_FK,b.PerviosPeriodID,b.CurrentPeriodID,b.PeriodMonth,b.PeriodYear,b.CurrentPeriodTax,b.meterID,b.buildingUtilityTypeID,b.buildingDetailsID,b.meterTypeID,b.meterServiceTypeID,b.meterReadID,b.residentInfoID_FK,b.generalNo_FK,b.CurrentRead,b.LastRead,b.ReadDiff,b.meterSlideMinValue1,b.meterSlideMaxValue1,b.SlidePriceFactor1,b.PriceForSlide1,b.meterSlideMinValue2,b.meterSlideMaxValue2,b.SlidePriceFactor2,b.PriceForSlide2,b.meterSlideMinValue3,b.meterSlideMaxValue3,b.SlidePriceFactor3,b.PriceForSlide3,b.meterSlideMinValue4,b.meterSlideMaxValue4,b.SlidePriceFactor4,b.PriceForSlide4,b.meterSlideMinValue5,b.meterSlideMaxValue5,b.SlidePriceFactor5,b.PriceForSlide5,b.meterSlideMinValue6,b.meterSlideMaxValue6,b.SlidePriceFactor6,b.PriceForSlide6,b.meterSlideMinValue7,b.meterSlideMaxValue7,b.SlidePriceFactor7,b.PriceForSlide7,b.meterSlideMinValue8,b.meterSlideMaxValue8,b.SlidePriceFactor8,b.PriceForSlide8,b.meterSlideMinValue9,b.meterSlideMaxValue9,b.SlidePriceFactor9,b.PriceForSlide9,b.meterSlideMinValue10,b.meterSlideMaxValue10,b.SlidePriceFactor10,b.PriceForSlide10,b.PRICE,b.PRICETAX,b.meterServicePrice,b.meterServicePriceTAX,b.TotalPrice,b.buildingRentTypeID_FK,b.BillsFromDate,b.BillsToDate,b.PenaltyReason,b.ExitRequestActionID_FK,b.BillActive,b.CanceledBy,b.idaraID_FK,b.entryDate,b.ParentBillsID_FK,b.SplitType,b.SplitDate,b.SplitBy,b.CanceledDate,b.RentCalculationReason
 FROM Housing.Bills b WITH(UPDLOCK,HOLDLOCK)
 WHERE b.residentInfoID_FK=x.ResidentID AND b.idaraID_FK=@IdaraID AND b.BillActive=1
 AND (b.buildingDetailsID=x.HomeID OR b.buildingDetailsID IS NULL)
 ORDER BY b.BillsID FOR JSON PATH, INCLUDE_NULL_VALUES
),N'[]')))))
 THROW 50001,N'تغيرت المطالبات منذ التحضير أو لم تحفظ بصمتها؛ يلزم مراجعة التحضير المالي.',1;
 -- Recompute clearance after claim/read freshness checks, immediately before writes.
 -- The shared writer protocol must also cover payment and settlement writers.
 DELETE FROM @GateBalance;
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
 -- Match the native exit audit: missing home ledger evidence is not zero.
 IF EXISTS(SELECT 1 FROM @GateParties p WHERE NOT EXISTS(
 SELECT 1 FROM @GateBalance g WHERE g.ResidentID=p.ResidentID AND g.HomeID=p.HomeID))
 THROW 50001,N'تعذر إثبات الرصيد المالي للمنزل السابق لأحد الأطراف.',1;
 SET @GateDebtCount=(SELECT COUNT(*) FROM @GateBalance WHERE Remaining>0);
 SET @GateSurplusCount=(SELECT COUNT(*) FROM @GateBalance WHERE Remaining<0);
 SET @GateIsCleared=CASE WHEN @GateDebtCount=0 AND @GateSurplusCount=0 THEN 1 ELSE 0 END;
 IF @GateIsCleared=0
 THROW 50001,N'تغير الرصيد المالي بعد التحقق؛ يلزم تصفية المديونيات والفوائض.',1;
 -- Require every tracked generated claim to have a corresponding ledger group.
 IF EXISTS(SELECT 1 FROM @OutParty p
 JOIN Housing.HousingSwapBillLink l ON l.housingSwapFinancialPreparationID_FK=p.PrepID AND l.IsActive=1 AND l.LinkRole=2
 LEFT JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.BillsID=l.BillsID_FK
 WHERE b.BillsID IS NULL OR ISNULL(b.BillActive,0)<>1
 OR ISNULL(b.idaraID_FK,-1)<>@IdaraID OR ISNULL(b.residentInfoID_FK,-1)<>p.ResidentID
 OR ISNULL(b.buildingDetailsID,-1)<>p.HomeID OR b.TotalPrice IS NULL OR b.TotalPrice<0
 OR NOT EXISTS(SELECT 1 FROM @GateBalance g WHERE g.ResidentID=p.ResidentID
 AND g.HomeID=p.HomeID AND g.ChargeID=b.BillChargeTypeID_FK))
 THROW 50001,N'توجد مطالبة محضرة غير ممثلة في مجموعات الرصيد.',1;
 -- Claim identity and financial attributes are now revalidated above.
 -- Remaining: tariff metadata drift, historical coverage, payment writer concurrency,
 -- physical custody and dates. The next activation gate remains in force.

THROW 51000,N'لم يكتمل عقد التنفيذ المالي والإخلاء الفعلي.',1;
DECLARE @OutTodo TABLE(ID BIGINT PRIMARY KEY);
INSERT @OutTodo SELECT DetailID FROM @OutParty;
DECLARE @OD BIGINT,@OP BIGINT,@OR BIGINT,@OG BIGINT,@OH BIGINT,@ONo NVARCHAR(20),@OS DATE,@OE DATE,
 @Parent BIGINT,@A54 BIGINT,@A59 BIGINT,@A60 BIGINT,@A57 BIGINT,@A58 BIGINT,@A3 BIGINT,@A62 BIGINT,@ExpectedRows INT;
WHILE EXISTS(SELECT 1 FROM @OutTodo)
BEGIN
 SELECT @OD=MIN(ID) FROM @OutTodo;
 SELECT @OP=PrepID,@OR=ResidentID,@OG=GeneralNo,@OH=HomeID,@ONo=HomeNo,@OS=OccupancyStart,@OE=PhysicalExit,@Parent=OldID FROM @OutParty WHERE DetailID=@OD;
 SET @A59=NULL;
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionActive,buildingActionNote,buildingActionParentID,buildingActionDate,OccupentDate,ExitDate,IdaraId_FK,entryData,hostName)
 VALUES(54,@OR,@OG,@OH,@ONo,1,N'إخلاء ضمن تبديل السكن',@Parent,@OE,@OS,@OE,@IdaraID,@EntryData,@HostName);
 SET @A54=CONVERT(BIGINT,SCOPE_IDENTITY()); SET @Parent=@A54;
 INSERT Housing.ExitFinancialProcessingCycle(ExitRequestActionID_FK,ProcessingVersion,CreatedAt,entryData,hostName)
 VALUES(@A54,1,SYSDATETIME(),@EntryData,@HostName);
 IF EXISTS(SELECT 1 FROM @OutReads WHERE DetailID=@OD)
 BEGIN
  INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionActive,buildingActionNote,buildingActionParentID,buildingActionDate,OccupentDate,ExitDate,IdaraId_FK,entryData,hostName)
  VALUES(59,@OR,@OG,@OH,@ONo,1,N'قراءات إخلاء معتمدة ضمن التبديل',@Parent,@OE,@OS,@OE,@IdaraID,@EntryData,@HostName);
  SET @A59=CONVERT(BIGINT,SCOPE_IDENTITY()); SET @Parent=@A59;
  SELECT @ExpectedRows=COUNT(*) FROM @OutReads WHERE DetailID=@OD;
  UPDATE mr SET buildingActionID_FK=@A59 FROM Housing.MeterRead mr JOIN @OutReads x ON x.ReadID=mr.meterReadID WHERE x.DetailID=@OD AND mr.buildingActionID_FK IS NULL AND mr.meterReadActive=1 AND mr.meterReadTypeID_FK=3;
  IF @@ROWCOUNT<>@ExpectedRows THROW 50002,N'تعذر ربط قراءات الإخلاء المحضرة.',1;
 END;
 SELECT @ExpectedRows=COUNT(*) FROM @OutBills WHERE DetailID=@OD;
 UPDATE b SET ExitRequestActionID_FK=@A54 FROM Housing.Bills b JOIN @OutBills x ON x.BillID=b.BillsID WHERE x.DetailID=@OD AND b.ExitRequestActionID_FK IS NULL AND b.BillActive=1 AND b.BillTypeID_FK=3;
 IF @@ROWCOUNT<>@ExpectedRows THROW 50002,N'تعذر ربط فواتير الإخلاء المحضرة.',1;
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionActive,buildingActionNote,buildingActionParentID,buildingActionDate,OccupentDate,ExitDate,IdaraId_FK,entryData,hostName)
 VALUES(60,@OR,@OG,@OH,@ONo,1,N'استكمال تحضير الإخلاء للتبديل',@Parent,@OE,@OS,@OE,@IdaraID,@EntryData,@HostName);
 SET @A60=CONVERT(BIGINT,SCOPE_IDENTITY());
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionActive,buildingActionNote,buildingActionParentID,buildingActionDate,OccupentDate,ExitDate,IdaraId_FK,entryData,hostName)
 VALUES(57,@OR,@OG,@OH,@ONo,1,N'إحالة مالية ضمن التبديل',@A60,@OE,@OS,@OE,@IdaraID,@EntryData,@HostName);
 SET @A57=CONVERT(BIGINT,SCOPE_IDENTITY());
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,buildingStatusID_FK,residentInfoID_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionDate,buildingActionNote,buildingActionActive,buildingActionParentID,IdaraId_FK,entryDate,entryData,hostName)
 VALUES(62,2,NULL,@OH,@ONo,GETDATE(),N'إتاحة المنزل ضمن تبديل السكن',1,NULL,@IdaraID,GETDATE(),@EntryData,@HostName);
 SET @A62=CONVERT(BIGINT,SCOPE_IDENTITY());
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionActive,buildingActionNote,buildingActionParentID,buildingActionDate,OccupentDate,ExitDate,IdaraId_FK,entryData,hostName)
 VALUES(58,@OR,@OG,@OH,@ONo,1,N'اعتماد التصفية المالية للتبديل',@A57,GETDATE(),@OS,@OE,@IdaraID,@EntryData,@HostName);
 SET @A58=CONVERT(BIGINT,SCOPE_IDENTITY());
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionActive,buildingActionNote,buildingActionParentID,buildingActionDate,OccupentDate,ExitDate,IdaraId_FK,entryData,hostName)
 VALUES(3,@OR,@OG,@OH,@ONo,1,N'إخلاء نهائي ضمن التبديل',@A58,@OE,@OS,@OE,@IdaraID,@EntryData,@HostName);
 SET @A3=CONVERT(BIGINT,SCOPE_IDENTITY());
 UPDATE Housing.HousingSwapDetails SET financialApprovalActionID_FK=@A58,finalExitActionID_FK=@A3 WHERE housingSwapDetailsID=@OD AND housingSwapID_FK=@SwapID AND IsReleased=0 AND finalExitActionID_FK IS NULL AND financialApprovalActionID_FK IS NULL;
 IF @@ROWCOUNT<>1 THROW 50002,N'تعذر حفظ روابط الإخلاء.',1;
 UPDATE Housing.HousingSwapFinancialPreparation SET ExitRequestActionID_FK=@A54,PreparationStatus=4,IsClosed=1,closedAt=SYSDATETIME(),closeReason=N'ربط التحضير بدورة الإخلاء الفعلية للتبديل' WHERE housingSwapFinancialPreparationID=@OP AND PreparationStatus=2 AND IsClosed=0 AND ExitRequestActionID_FK IS NULL;
 IF @@ROWCOUNT<>1 THROW 50002,N'تعذر إغلاق التحضير المالي.',1;
 UPDATE @OutParty SET Exit54=@A54,Exit59=@A59,Exit60=@A60,Exit57=@A57,Exit58=@A58,Exit3=@A3,Operational62=@A62 WHERE DetailID=@OD;
 INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes) VALUES(N'[Housing].[BuildingAction]',N'EXECUTEHOUSINGSWAP',@A3,@EntryData,N'إخلاء نهائي مرتبط بمعاملة التبديل.');
 DELETE @OutTodo WHERE ID=@OD;
END;
IF EXISTS(SELECT 1 FROM @OutParty p WHERE NOT EXISTS(SELECT 1 FROM Housing.V_WaitingList w WHERE w.ActionID=p.RootID AND w.LastActionID=p.Exit3 AND w.LastActionTypeID=3 AND w.residentInfoID=p.ResidentID AND w.IdaraId=@IdaraID))
 OR EXISTS(SELECT 1 FROM @OutParty p JOIN Housing.V_Occupant w ON w.residentInfoID=p.ResidentID OR w.buildingDetailsID=p.HomeID)
 THROW 50002,N'لم تتحقق نتيجة الإخلاء لجميع الأطراف.',1;
-- Continue occupancy phase in the SAME transaction, then final release/closure.
-- No independent commit here. No payment changes and no regeneration.

IF @@TRANCOUNT<>1 OR XACT_STATE()<>1
 THROW 50001,N'تتطلب مرحلة التسكين معاملة التبديل الذرية.',1;
DECLARE @NewParty TABLE(
 DetailID BIGINT PRIMARY KEY,ResidentID BIGINT UNIQUE,GeneralNo BIGINT NOT NULL,
 RootID BIGINT NOT NULL,FromHome BIGINT NOT NULL,ToHome BIGINT UNIQUE,
 ExitID BIGINT NOT NULL,ClassID INT NOT NULL,OrderID INT NULL,IsSide BIT NOT NULL,
 ReservationID BIGINT UNIQUE,HomeNo NVARCHAR(20),DecisionNo NVARCHAR(200),DecisionDate DATE,
 OccupancyDate DATE NOT NULL,PeriodID BIGINT NULL,LetterNo NVARCHAR(200),LetterDate DATE,
 Custody NVARCHAR(4000),AllocationID BIGINT NULL,ReadActionID BIGINT NULL,ReadyID BIGINT NULL,OccupancyID BIGINT NULL
);
INSERT @NewParty(DetailID,ResidentID,GeneralNo,RootID,FromHome,ToHome,ExitID,ClassID,OrderID,IsSide,ReservationID,HomeNo,DecisionNo,DecisionDate,OccupancyDate,PeriodID,LetterNo,LetterDate,Custody)
SELECT d.housingSwapDetailsID,d.residentInfoID_FK,old.generalNo_FK,d.rootActionID_FK,d.fromBuildingDetailsID_FK,d.toBuildingDetailsID_FK,
 d.finalExitActionID_FK,wc.waitingClassID,root.buildingActionExtraType2,
 CASE WHEN wc.idara_FK IS NULL THEN 0 ELSE 1 END,
 r.housingSwapBuildingReservationID,b.buildingDetailsNo,q.decisionNumber,q.decisionDate,
 i.OccupancyDate,i.AssignPeriodID,i.LetterNo,i.LetterDate,i.Custody
FROM Housing.HousingSwapDetails d WITH(UPDLOCK,HOLDLOCK)
JOIN Housing.HousingSwap s ON s.housingSwapID=d.housingSwapID_FK
JOIN Housing.HousingSwapRequest q ON q.housingSwapRequestID=s.housingSwapRequestID_FK
JOIN Housing.BuildingAction root ON root.buildingActionID=d.rootActionID_FK
JOIN Housing.WaitingClass wc ON wc.waitingClassID=root.buildingActionExtraType1
JOIN Housing.BuildingAction old ON old.buildingActionID=d.oldOccupancyActionID_FK
JOIN Housing.BuildingAction ex ON ex.buildingActionID=d.finalExitActionID_FK
JOIN Housing.HousingSwapBuildingReservation r WITH(UPDLOCK,HOLDLOCK) ON r.housingSwapID_FK=s.housingSwapID AND r.buildingDetailsID_FK=d.toBuildingDetailsID_FK AND r.IsReleased=0
JOIN Housing.BuildingDetails b ON b.buildingDetailsID=d.toBuildingDetailsID_FK
JOIN @NewOccupancyInput i ON i.DetailID=d.housingSwapDetailsID
WHERE s.housingSwapID=@SwapID AND s.IdaraID=@IdaraID AND s.IsClosed=0
 AND q.IdaraID=@IdaraID AND q.IsClosed=0 AND q.approvedAt IS NOT NULL
 AND d.IdaraID=@IdaraID AND d.IsReleased=0 AND d.newOccupancyActionID_FK IS NULL AND d.newAllocationActionID_FK IS NULL
 AND root.buildingActionActive=1 AND root.buildingActionTypeID_FK IN(1,7,25) AND root.residentInfoID_FK=d.residentInfoID_FK AND root.IdaraId_FK=@IdaraID
 AND (wc.idara_FK IS NULL OR wc.idara_FK=@IdaraID)
 AND old.buildingActionTypeID_FK=2 AND old.buildingActionActive=1 AND old.residentInfoID_FK=d.residentInfoID_FK AND old.buildingDetailsID_FK=d.fromBuildingDetailsID_FK AND old.IdaraId_FK=@IdaraID
 AND ex.buildingActionTypeID_FK=3 AND ex.buildingActionActive=1 AND ex.residentInfoID_FK=d.residentInfoID_FK AND ex.buildingDetailsID_FK=d.fromBuildingDetailsID_FK AND ex.IdaraId_FK=@IdaraID AND ex.ExitDate IS NOT NULL
 AND r.IdaraID=@IdaraID AND b.IdaraId_FK=@IdaraID AND b.buildingDetailsActive=1;
DECLARE @NewExpected INT=(SELECT CASE housingSwapTypeID_FK WHEN 1 THEN 1 WHEN 2 THEN 2 END FROM Housing.HousingSwap WHERE housingSwapID=@SwapID);
IF @NewExpected IS NULL OR (SELECT COUNT(*) FROM @NewParty)<>@NewExpected OR (SELECT COUNT(*) FROM @NewOccupancyInput)<>@NewExpected
 OR EXISTS(SELECT 1 FROM @NewParty WHERE OccupancyDate>CONVERT(DATE,GETDATE()) OR DecisionDate IS NULL
 OR NULLIF(LTRIM(RTRIM(LetterNo)),N'') IS NULL OR LetterDate IS NULL
 OR LetterDate>CONVERT(DATE,GETDATE()))
 THROW 50001,N'بيانات الأطراف أو مستندات التسكين غير مكتملة.',1;
-- Candidate date consistency check; no client date is authoritative.
IF EXISTS(SELECT 1 FROM @NewParty n JOIN @OutParty o ON o.DetailID=n.DetailID
 WHERE n.OccupancyDate<o.PhysicalExit OR n.OccupancyDate<o.FinancialCutoff)
 THROW 50001,N'تاريخ التسكين يسبق الإخلاء أو تاريخ القطع المالي.',1;
-- Preserve existing protection: no new occupancy before the last actual exit.
-- Shared-day financial handling remains an activation blocker; no implicit +1
-- or backdating of physical handover to satisfy this check.
IF EXISTS(SELECT 1 FROM @NewParty p JOIN Housing.V_Occupant w ON w.buildingDetailsID=p.ToHome OR w.residentInfoID=p.ResidentID)
 THROW 50001,N'لم يكتمل إخلاء جميع الأطراف أو توجد حركة إشغال متعارضة.',1;
IF EXISTS(SELECT 1 FROM @NewParty p WHERE NOT EXISTS(
 SELECT 1 FROM Housing.V_WaitingList w WHERE w.ActionID=p.RootID AND w.LastActionID=p.ExitID AND w.LastActionTypeID=3 AND w.residentInfoID=p.ResidentID AND w.IdaraId=@IdaraID))
 THROW 50001,N'سلسلة الإخلاء لا تطابق سجل الانتظار الأصلي.',1;
-- No fabricated historical/ordinary AssignPeriod: the final integration must
-- prove a legitimate main-list allocation context, not just an existing ID.
IF EXISTS(SELECT 1 FROM @NewParty p WHERE p.IsSide=0 AND NOT EXISTS(
 SELECT 1 FROM Housing.AssignPeriod a WITH(UPDLOCK,HOLDLOCK) WHERE a.AssignPeriodID=p.PeriodID AND a.WaitingClassID_FK=p.ClassID AND a.IdaraId_FK=@IdaraID AND a.AssignPeriodActive=1 AND a.AssignPeriodClose=1 AND a.AssignPeriodEnddate IS NULL AND a.IsHistoricalOccupancy=0))
 OR EXISTS(SELECT 1 FROM @NewParty WHERE IsSide=1 AND PeriodID IS NOT NULL)
 THROW 50001,N'سياق محضر التخصيص غير مطابق لنوع قائمة الانتظار.',1;
-- Required meter set mirrors the current custody action's active attachment
-- criterion. The full integration must reconcile fixed-rate/non-reading
-- meters with MeterReadForOccubentAndExitDL and the tested SWAP branch.
DECLARE @NewMeter TABLE(DetailID BIGINT,MeterID BIGINT,SwapReadID BIGINT NULL,ReadValue BIGINT NULL,ReadAt DATETIME2(3) NULL,PRIMARY KEY(DetailID,MeterID));
INSERT @NewMeter(DetailID,MeterID)
SELECT p.DetailID,m.MeterID FROM @NewParty p
JOIN @FreshMeters m ON m.ReservationID=p.ReservationID;
-- Reuse the exact consumption-meter set already revalidated before exit.
-- No fixed-rate meter receives an artificial occupancy reading.
UPDATE x SET SwapReadID=r.housingSwapMeterReadID,ReadValue=r.meterReadValue,ReadAt=r.dateOfRead
FROM @NewMeter x JOIN @NewParty p ON p.DetailID=x.DetailID
JOIN Housing.HousingSwapMeterRead r WITH(UPDLOCK,HOLDLOCK) ON r.housingSwapBuildingReservationID_FK=p.ReservationID AND r.meterID_FK=x.MeterID
WHERE r.IsActive=1 AND r.IdaraID=@IdaraID AND r.approvedAt IS NOT NULL AND r.approvedBy IS NOT NULL AND r.occupancyMeterReadID_FK IS NULL;
IF EXISTS(SELECT 1 FROM @NewMeter WHERE SwapReadID IS NULL OR ReadValue IS NULL OR ReadAt IS NULL)
 OR EXISTS(SELECT 1 FROM @NewParty p JOIN Housing.HousingSwapMeterRead r ON r.housingSwapBuildingReservationID_FK=p.ReservationID WHERE r.IsActive=1 AND NOT EXISTS(SELECT 1 FROM @NewMeter x WHERE x.DetailID=p.DetailID AND x.MeterID=r.meterID_FK))
 THROW 50001,N'قراءات التسكين المعتمدة لا تطابق عدادات الوجهة.',1;
-- Internal hard stop until period, side-list re-entry, billing boundary and
-- genuine document inputs have been resolved and integrated.
THROW 51000,N'عقد التخصيص والتسكين وتاريخ المسؤولية لم يكتمل اعتماده.',1;
DECLARE @NewTodo TABLE(ID BIGINT PRIMARY KEY);
INSERT @NewTodo SELECT DetailID FROM @NewParty;
DECLARE @NDetail BIGINT,@NR BIGINT,@NG BIGINT,@NH BIGINT,@NParent BIGINT,@NClass INT,@NOrder INT,@NSide BIT,@NPeriod BIGINT,
 @NNo NVARCHAR(20),@NDecision NVARCHAR(200),@NDecisionDate DATE,@NDate DATE,@NLetter NVARCHAR(200),@NLetterDate DATE,@NCustody NVARCHAR(4000),
 @NAllocation BIGINT,@N45 BIGINT,@N46 BIGINT,@N47 BIGINT,@N2 BIGINT,@NReadID INT,@NMeter BIGINT,@NSwapRead BIGINT,@NValue BIGINT,@NReadAt DATETIME2(3);
WHILE EXISTS(SELECT 1 FROM @NewTodo)
BEGIN
 SELECT @NDetail=MIN(ID) FROM @NewTodo;
 SELECT @NR=ResidentID,@NG=GeneralNo,@NH=ToHome,@NParent=ExitID,@NClass=ClassID,@NOrder=OrderID,@NSide=IsSide,@NPeriod=PeriodID,
 @NNo=HomeNo,@NDecision=DecisionNo,@NDecisionDate=DecisionDate,@NDate=OccupancyDate,@NLetter=LetterNo,@NLetterDate=LetterDate,@NCustody=Custody
 FROM @NewParty WHERE DetailID=@NDetail;
 SET @N46=NULL; SET @NAllocation=NULL;
 IF @NSide=0
 BEGIN
  INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingActionParentID,buildingActionExtraType1,buildingActionExtraType2,AssignPeriodID_FK,buildingActionActive,buildingActionNote,IdaraId_FK,entryData,hostName)
  VALUES(27,@NR,@NG,@NParent,@NClass,@NOrder,@NPeriod,1,N'تبديل سكن',@IdaraID,@EntryData,@HostName);
  SET @NParent=CONVERT(BIGINT,SCOPE_IDENTITY());
  INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionDecisionNo,buildingActionDecisionDate,buildingActionParentID,AssignPeriodID_FK,buildingActionActive,buildingActionNote,IdaraId_FK,entryData,hostName)
  VALUES(38,@NR,@NG,@NH,@NNo,@NDecision,@NDecisionDate,@NParent,@NPeriod,1,N'تبديل سكن',@IdaraID,@EntryData,@HostName);
  SET @NParent=CONVERT(BIGINT,SCOPE_IDENTITY()); SET @NAllocation=@NParent;
 END;
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionDecisionNo,buildingActionDecisionDate,buildingActionParentID,buildingActionExtraType1,buildingActionExtraType2,AssignPeriodID_FK,buildingActionActive,buildingActionNote,IdaraId_FK,entryData,hostName)
 VALUES(45,@NR,@NG,@NH,@NNo,@NDecision,@NDecisionDate,@NParent,@NClass,@NOrder,@NPeriod,1,N'تبديل سكن',@IdaraID,@EntryData,@HostName);
 SET @N45=CONVERT(BIGINT,SCOPE_IDENTITY()); SET @NParent=@N45;
 IF @NSide=1 SET @NAllocation=@N45;
 IF @NAllocation IS NULL THROW 50002,N'تعذر تحديد إجراء التخصيص الجديد.',1;
 IF EXISTS(SELECT 1 FROM @NewMeter WHERE DetailID=@NDetail)
 BEGIN
  INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionDecisionNo,buildingActionDecisionDate,CustdyRecord,buildingActionParentID,AssignPeriodID_FK,buildingActionActive,IdaraId_FK,entryData,hostName)
  VALUES(46,@NR,@NG,@NH,@NNo,@NDecision,@NDecisionDate,@NCustody,@NParent,@NPeriod,1,@IdaraID,@EntryData,@HostName);
  SET @N46=CONVERT(BIGINT,SCOPE_IDENTITY()); SET @NParent=@N46;
  DECLARE @NReads TABLE(MeterID BIGINT PRIMARY KEY);
  INSERT @NReads SELECT MeterID FROM @NewMeter WHERE DetailID=@NDetail;
  WHILE EXISTS(SELECT 1 FROM @NReads)
  BEGIN
   SELECT @NMeter=MIN(MeterID) FROM @NReads;
   SELECT @NSwapRead=SwapReadID,@NValue=ReadValue,@NReadAt=ReadAt FROM @NewMeter WHERE DetailID=@NDetail AND MeterID=@NMeter;
   INSERT Housing.MeterRead(meterReadTypeID_FK,meterID_FK,billPeriodID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID,buildingDetailsNo,dateOfRead,meterReadValue,buildingActionID_FK,meterReadActive,IdaraID_FK,entryData,hostName)
   VALUES(1,@NMeter,1,@NR,@NG,@NH,@NNo,@NReadAt,@NValue,@N46,1,@IdaraID,@EntryData,@HostName);
   SET @NReadID=CONVERT(INT,SCOPE_IDENTITY());
   UPDATE Housing.HousingSwapMeterRead SET occupancyMeterReadID_FK=@NReadID WHERE housingSwapMeterReadID=@NSwapRead AND IsActive=1 AND occupancyMeterReadID_FK IS NULL;
   IF @@ROWCOUNT<>1 THROW 50002,N'تعذر ربط قراءة التسكين المعتمدة.',1;
   INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes) VALUES(N'[Housing].[MeterRead]',N'EXECUTEHOUSINGSWAP',@NReadID,@EntryData,N'قراءة تسكين نوع 1 ضمن تبديل السكن.');
   DELETE @NReads WHERE MeterID=@NMeter;
  END;
 END;
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionDecisionNo,buildingActionDecisionDate,CustdyRecord,buildingActionParentID,AssignPeriodID_FK,buildingActionActive,IdaraId_FK,entryData,hostName)
 VALUES(47,@NR,@NG,@NH,@NNo,@NDecision,@NDecisionDate,@NCustody,@NParent,@NPeriod,1,@IdaraID,@EntryData,@HostName);
 SET @N47=CONVERT(BIGINT,SCOPE_IDENTITY());
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionDecisionNo,buildingActionDecisionDate,buildingActionExtraText2,buildingActionExtraText3,buildingActionDate,OccupentDate,buildingActionParentID,buildingActionExtraType1,buildingActionExtraType2,AssignPeriodID_FK,buildingActionActive,buildingActionNote,IdaraId_FK,entryData,hostName)
 VALUES(2,@NR,@NG,@NH,@NNo,@NDecision,@NDecisionDate,CONVERT(NVARCHAR(10),@NLetterDate,23),@NLetter,@NDate,@NDate,@N47,@NClass,@NOrder,@NPeriod,1,N'تبديل سكن',@IdaraID,@EntryData,@HostName);
 SET @N2=CONVERT(BIGINT,SCOPE_IDENTITY());
 UPDATE Housing.HousingSwapDetails SET newAllocationActionID_FK=@NAllocation,newOccupancyActionID_FK=@N2 WHERE housingSwapDetailsID=@NDetail AND housingSwapID_FK=@SwapID AND IsReleased=0 AND newOccupancyActionID_FK IS NULL AND newAllocationActionID_FK IS NULL;
 IF @@ROWCOUNT<>1 THROW 50002,N'تعذر ربط التسكين الجديد بمعاملة التبديل.',1;
 UPDATE @NewParty SET AllocationID=@NAllocation,ReadActionID=@N46,ReadyID=@N47,OccupancyID=@N2 WHERE DetailID=@NDetail;
 INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes) VALUES(N'[Housing].[BuildingAction]',N'EXECUTEHOUSINGSWAP',@N2,@EntryData,N'تسكين المستفيد في وجهة التبديل.');
 DELETE @NewTodo WHERE ID=@NDetail;
END;
IF EXISTS(SELECT 1 FROM @NewParty p WHERE NOT EXISTS(SELECT 1 FROM Housing.V_Occupant w WHERE w.ActionID=p.RootID AND w.LastActionID=p.OccupancyID AND w.residentInfoID=p.ResidentID AND w.buildingDetailsID=p.ToHome AND w.IdaraId=@IdaraID AND w.LastActionTypeID=2 AND w.ExitDate IS NULL))
 THROW 50002,N'نتيجة الإشغال الجديدة لا تطابق أطراف التبديل.',1;
IF EXISTS(SELECT 1 FROM @NewParty n
 LEFT JOIN Housing.BuildingAction a ON a.buildingActionID=n.AllocationID
 WHERE a.buildingActionID IS NULL OR ISNULL(a.buildingActionTypeID_FK,-1)<>CASE WHEN n.IsSide=1 THEN 45 ELSE 38 END
 OR ISNULL(a.buildingActionActive,0)<>1 OR ISNULL(a.residentInfoID_FK,-1)<>n.ResidentID
 OR ISNULL(a.buildingDetailsID_FK,-1)<>n.ToHome OR ISNULL(a.IdaraId_FK,-1)<>@IdaraID)
 THROW 50002,N'رابط التخصيص الجديد لا يطابق فئة الانتظار والوجهة.',1;
-- Previous occupancy date/tariff boundary and financial concurrency still require QA.
 -- Validate final state before releasing any reservation.
 IF (SELECT COUNT(*) FROM @OutParty)<>@ExecCount OR (SELECT COUNT(*) FROM @NewParty)<>@ExecCount
 OR EXISTS(SELECT 1 FROM @NewParty n JOIN @OutParty o ON o.DetailID=n.DetailID WHERE n.OccupancyID IS NULL OR o.Exit3 IS NULL OR n.ExitID<>o.Exit3)
 OR EXISTS(SELECT 1 FROM Housing.HousingSwapDetails d WHERE d.housingSwapID_FK=@SwapID AND (d.financialApprovalActionID_FK IS NULL OR d.finalExitActionID_FK IS NULL OR d.newAllocationActionID_FK IS NULL OR d.newOccupancyActionID_FK IS NULL))
 OR (SELECT COUNT(*) FROM Housing.HousingSwapFinancialPreparation p JOIN Housing.HousingSwapDetails d ON d.housingSwapDetailsID=p.housingSwapDetailsID_FK WHERE d.housingSwapID_FK=@SwapID AND p.PreparationStatus=4 AND p.IsClosed=1 AND p.ExitRequestActionID_FK IS NOT NULL)<>@ExecCount
 THROW 50002,N'لم تكتمل روابط الإخلاء والتسكين والتحضير.',1;
 IF EXISTS(SELECT 1 FROM @NewMeter m JOIN @NewParty n ON n.DetailID=m.DetailID WHERE NOT EXISTS(
 SELECT 1 FROM Housing.HousingSwapMeterRead sr JOIN Housing.MeterRead mr ON mr.meterReadID=sr.occupancyMeterReadID_FK
 WHERE sr.housingSwapMeterReadID=m.SwapReadID AND sr.IsActive=1 AND mr.meterReadActive=1 AND mr.meterReadTypeID_FK=1 AND mr.meterID_FK=m.MeterID
 AND mr.residentInfoID_FK=n.ResidentID AND mr.buildingDetailsID=n.ToHome AND mr.buildingActionID_FK=n.ReadActionID AND mr.IdaraID_FK=@IdaraID AND mr.meterReadValue=m.ReadValue))
 THROW 50002,N'ربط قراءات التسكين النهائية غير مكتمل.',1;
 DECLARE @ClosedAt DATETIME=GETDATE();
 UPDATE Housing.HousingSwapBuildingReservation SET IsReleased=1,releasedAt=@ClosedAt,releaseReason=N'اكتمال تبديل السكن'
 WHERE housingSwapID_FK=@SwapID AND IdaraID=@IdaraID AND IsReleased=0;
 IF @@ROWCOUNT<>2 THROW 50002,N'تعذر تحرير حجوزات المنازل.',1;
 UPDATE Housing.HousingSwapDetails SET IsReleased=1,releasedAt=@ClosedAt
 WHERE housingSwapID_FK=@SwapID AND IdaraID=@IdaraID AND IsReleased=0;
 IF @@ROWCOUNT<>@ExecCount THROW 50002,N'تعذر تحرير أطراف التبديل.',1;
 UPDATE Housing.HousingSwap SET housingSwapStatusID_FK=5,IsClosed=1,closedAt=@ClosedAt,closeReason=N'اكتمال تبديل السكن'
 WHERE housingSwapID=@SwapID AND IdaraID=@IdaraID AND rowVersion=@SwapRV AND IsClosed=0 AND housingSwapStatusID_FK=2;
 IF @@ROWCOUNT<>1 THROW 50002,N'تعذر إغلاق معاملة التبديل.',1;
 UPDATE Housing.HousingSwapRequest SET housingSwapRequestStatusID_FK=6,IsClosed=1,closedAt=@ClosedAt,closeReason=N'اكتمال تبديل السكن'
 WHERE housingSwapRequestID=@ActionID AND IdaraID=@IdaraID AND rowVersion=@ReqRV AND IsClosed=0 AND housingSwapRequestStatusID_FK=5;
 IF @@ROWCOUNT<>1 THROW 50002,N'تعذر إغلاق طلب التبديل.',1;
 INSERT Housing.HousingSwapRequestHistory(housingSwapRequestID_FK,previousStatusID_FK,newStatusID_FK,performedByUsersID_FK,reason,decisionNumber,decisionDate,relatedActionID_FK,IdaraID,entryDate,entryData,hostName)
 SELECT q.housingSwapRequestID,5,6,@ActorID,N'اكتمال تبديل السكن',q.decisionNumber,q.decisionDate,n.OccupancyID,@IdaraID,@ClosedAt,@entryData,@hostName
 FROM Housing.HousingSwapRequest q JOIN @NewParty n ON n.ResidentID=q.residentInfoID_FK WHERE q.housingSwapRequestID=@ActionID;
 IF @@ROWCOUNT<>1 THROW 50002,N'تعذر تسجيل تاريخ إكمال الطلب.',1;
 INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes) VALUES(N'[Housing].[HousingSwap]',N'EXECUTEHOUSINGSWAP',@SwapID,@entryData,N'اكتمال الإخلاء والتسكين وتحرير الحجوزات ضمن معاملة واحدة.');
 SELECT 1 AS IsSuccessful,N'تم تنفيذ تبديل السكن بنجاح.' AS Message_;
 -- Gateway commits only on successful completion. No nested commit.
END;
*/
