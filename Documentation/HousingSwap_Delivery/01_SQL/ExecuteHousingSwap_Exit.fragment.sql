-- DRAFT ONLY: outgoing phase of ExecuteHousingSwap.
-- Organization baseline eb3932bc71caf71161502186da332d0f32a3a8db.
-- Caller must validate permission, request/swap rowversions, ordered locks,
-- prepared financial scope, meter baseline and clearance within one transaction.
-- The effective physical handover date must come from the approved business rule.
-- @SwapID BIGINT, @IdaraID INT, @EntryData NVARCHAR(20), @HostName NVARCHAR(200).
-- No activation before the cutoff/shared-day policy, actual handover and
-- financial writer synchronization have been resolved.
THROW 51000,N'مسودة مرحلة الإخلاء للتبديل؛ لا تنفذ منفردة.',1;
/*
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
*/
