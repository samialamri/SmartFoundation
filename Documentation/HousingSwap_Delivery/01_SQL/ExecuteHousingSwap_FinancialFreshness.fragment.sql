-- DRAFT ONLY. Execute after @OutParty, @OutReads and @OutBills are populated,
-- before any operational write, under the shared billing writer contract.
-- The preparation and execution hard stops remain in place.
THROW 51000,N'مسودة إعادة التحقق المالي؛ لا تنفذ منفردة.',1;
/*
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
 -- Re-run the existing @GateBalance query AFTER these checks and before writes.
 -- Do not reuse the earlier materialized @GateBalance. Payment/settlement
 -- writers must also participate in the coordination contract.
 -- Pending: exact persisted claim snapshot (amount/type/date edits, cancellation
 -- of pre-existing claims), tariff metadata drift, historical coverage,
 -- physical custody and dates; do not treat zero balance as sufficient.
 THROW 51000,N'لم يكتمل إثبات ثبات المطالبات والتصفية المالية النهائية.',1;
*/
