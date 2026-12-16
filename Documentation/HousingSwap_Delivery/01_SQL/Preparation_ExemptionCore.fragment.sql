-- DRAFT: integration fragment, not standalone. Caller owns transaction and swap/financial writer locks.
-- Source: organization eb3932bc71caf71161502186da332d0f32a3a8db.
-- @PrepID, @IdaraID, @EntryData, @HostName, @ExitDate: validated preparation scope.
-- Preserve original exemption history. Never call generic CANCEL.
THROW 51000,N'مسودة دمج الإعفاءات؛ لا تنفذ منفردة.',1;
/*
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
*/
