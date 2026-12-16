-- DRAFT: occupancy phase of ExecuteHousingSwap, after ALL outgoing exits.
-- Source eb3932bc71caf71161502186da332d0f32a3a8db.
-- Caller owns the transaction, authorization, ordered locks, finance clearance,
-- actual exit cycles, physical/financial dates and destination eligibility.
-- @SwapID BIGINT, @IdaraID INT, @EntryData NVARCHAR(20), @HostName NVARCHAR(200).
-- @NewOccupancyInput: one row per DetailID, with genuine custody and occupancy
-- documents, actual date, and actual approved allocation-period reference if required.
-- @NewOccupancyInput(DetailID,OccupancyDate,AssignPeriodID,LetterNo,LetterDate,Custody).
-- This draft does NOT authorize a new allocation period or a new waiting root.
THROW 51000,N'مسودة مرحلة التسكين للتبديل؛ لا تنفذ منفردة.',1;
/*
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
 OR EXISTS(SELECT 1 FROM @NewParty WHERE OccupancyDate>CONVERT(DATE,GETDATE()) OR DecisionDate IS NULL)
 THROW 50001,N'بيانات الأطراف أو مستندات التسكين غير مكتملة.',1;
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
 SELECT 1 FROM Housing.AssignPeriod a WHERE a.AssignPeriodID=p.PeriodID AND a.WaitingClassID_FK=p.ClassID AND a.IdaraId_FK=@IdaraID AND a.AssignPeriodActive=1 AND a.IsHistoricalOccupancy=0))
 OR EXISTS(SELECT 1 FROM @NewParty WHERE IsSide=1 AND PeriodID IS NOT NULL)
 THROW 50001,N'سياق محضر التخصيص غير مطابق لنوع قائمة الانتظار.',1;
-- Required meter set mirrors the current custody action's active attachment
-- criterion. The full integration must reconcile fixed-rate/non-reading
-- meters with MeterReadForOccubentAndExitDL and the tested SWAP branch.
DECLARE @NewMeter TABLE(DetailID BIGINT,MeterID BIGINT,SwapReadID BIGINT NULL,ReadValue BIGINT NULL,ReadAt DATETIME2(3) NULL,PRIMARY KEY(DetailID,MeterID));
INSERT @NewMeter(DetailID,MeterID)
SELECT p.DetailID,m.meterID_FK FROM @NewParty p
JOIN Housing.MeterForBuilding m WITH(UPDLOCK,HOLDLOCK) ON m.buildingDetailsID_FK=p.ToHome
WHERE m.meterForBuildingActive=1 AND (m.meterForBuildingEndDate IS NULL OR CONVERT(DATE,m.meterForBuildingEndDate)>CONVERT(DATE,GETDATE()))
 AND m.IdaraID_FK=@IdaraID;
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
 @N45 BIGINT,@N46 BIGINT,@N47 BIGINT,@N2 BIGINT,@NReadID INT,@NMeter BIGINT,@NSwapRead BIGINT,@NValue BIGINT,@NReadAt DATETIME2(3);
WHILE EXISTS(SELECT 1 FROM @NewTodo)
BEGIN
 SELECT @NDetail=MIN(ID) FROM @NewTodo;
 SELECT @NR=ResidentID,@NG=GeneralNo,@NH=ToHome,@NParent=ExitID,@NClass=ClassID,@NOrder=OrderID,@NSide=IsSide,@NPeriod=PeriodID,
 @NNo=HomeNo,@NDecision=DecisionNo,@NDecisionDate=DecisionDate,@NDate=OccupancyDate,@NLetter=LetterNo,@NLetterDate=LetterDate,@NCustody=Custody
 FROM @NewParty WHERE DetailID=@NDetail;
 SET @N46=NULL;
 IF @NSide=0
 BEGIN
  INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingActionParentID,buildingActionExtraType1,buildingActionExtraType2,AssignPeriodID_FK,buildingActionActive,buildingActionNote,IdaraId_FK,entryData,hostName)
  VALUES(27,@NR,@NG,@NParent,@NClass,@NOrder,@NPeriod,1,N'تبديل سكن',@IdaraID,@EntryData,@HostName);
  SET @NParent=CONVERT(BIGINT,SCOPE_IDENTITY());
  INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionDecisionNo,buildingActionDecisionDate,buildingActionParentID,AssignPeriodID_FK,buildingActionActive,buildingActionNote,IdaraId_FK,entryData,hostName)
  VALUES(38,@NR,@NG,@NH,@NNo,@NDecision,@NDecisionDate,@NParent,@NPeriod,1,N'تبديل سكن',@IdaraID,@EntryData,@HostName);
  SET @NParent=CONVERT(BIGINT,SCOPE_IDENTITY());
 END;
 INSERT Housing.BuildingAction(buildingActionTypeID_FK,residentInfoID_FK,generalNo_FK,buildingDetailsID_FK,buildingDetailsNo,buildingActionDecisionNo,buildingActionDecisionDate,buildingActionParentID,buildingActionExtraType1,buildingActionExtraType2,AssignPeriodID_FK,buildingActionActive,buildingActionNote,IdaraId_FK,entryData,hostName)
 VALUES(45,@NR,@NG,@NH,@NNo,@NDecision,@NDecisionDate,@NParent,@NClass,@NOrder,@NPeriod,1,N'تبديل سكن',@IdaraID,@EntryData,@HostName);
 SET @N45=CONVERT(BIGINT,SCOPE_IDENTITY()); SET @NParent=@N45;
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
 UPDATE Housing.HousingSwapDetails SET newAllocationActionID_FK=@N45,newOccupancyActionID_FK=@N2 WHERE housingSwapDetailsID=@NDetail AND housingSwapID_FK=@SwapID AND IsReleased=0 AND newOccupancyActionID_FK IS NULL AND newAllocationActionID_FK IS NULL;
 IF @@ROWCOUNT<>1 THROW 50002,N'تعذر ربط التسكين الجديد بمعاملة التبديل.',1;
 UPDATE @NewParty SET AllocationID=@N45,ReadActionID=@N46,ReadyID=@N47,OccupancyID=@N2 WHERE DetailID=@NDetail;
 INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes) VALUES(N'[Housing].[BuildingAction]',N'EXECUTEHOUSINGSWAP',@N2,@EntryData,N'تسكين المستفيد في وجهة التبديل.');
 DELETE @NewTodo WHERE ID=@NDetail;
END;
IF EXISTS(SELECT 1 FROM @NewParty p WHERE NOT EXISTS(SELECT 1 FROM Housing.V_Occupant w WHERE w.ActionID=p.RootID AND w.LastActionID=p.OccupancyID AND w.residentInfoID=p.ResidentID AND w.buildingDetailsID=p.ToHome AND w.IdaraId=@IdaraID AND w.LastActionTypeID=2 AND w.ExitDate IS NULL))
 THROW 50002,N'نتيجة الإشغال الجديدة لا تطابق أطراف التبديل.',1;
-- Additional required final checks: allocation evidence (45 for side vs actual
-- 38 allocation reference for main), previous occupancy date/tariff boundary,
-- no financial gaps/duplication, correct billing baseline ordering, all links.
*/
