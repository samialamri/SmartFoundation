-- DRAFT ONLY. Read-only classification before financial writes.
-- Reference: MeterReadForOccubentAndExitSP, organization eb3932bc71caf71161502186da332d0f32a3a8db.
-- Original exit logic retains a valid monthly invoice and uses the latest read.
-- Its fixed-fee flag is informational; no fee suppression in the original.
-- Do not change the general billing policy or cancel a monthly invoice.
THROW 51000,N'مسودة تصنيف تداخل الفوترة الدورية؛ لا تنفذ منفردة.',1;
/*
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
 -- Candidate only: retaining a baseline monthly bill requires no mutation of
 -- the bill, read, payment, or deduction report. LinkRole=1 may be used after
 -- integration review; cancellation must leave it untouched.
 -- Keep existing hard stop: fee policy, coverage, historical bills and writers
 -- must be proven before permitting the additional delta invoice.
 IF EXISTS(SELECT 1 FROM @HSMPeriodic)
 THROW 51000,N'الفاتورة الدورية صالحة مبدئيا؛ لم يعتمد بعد تكامل فاتورة فرق الاستهلاك.',1;
*/
