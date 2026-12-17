-- DRAFT ONLY: compatibility gate for approved outgoing swap reads.
-- Reference: organization eb3932bc71caf71161502186da332d0f32a3a8db,
-- Housing.CalculteElectrictyBills_ByNewReadValue_ForInsert and MeterReadForOccubentAndExitSP.
-- Insert after @HSMApproved completeness checks and before financial writes.
-- Do NOT remove the integrated preparation hard stop.
THROW 51000,N'مسودة توافق فوترة العدادات؛ لا تنفذ منفردة.',1;
/*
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
 AND m.generalNo_FK=p.GeneralNo AND m.dateOfRead>=p.StartDate
 AND TRY_CONVERT(INT,m.meterReadValue) IS NOT NULL;
 IF (SELECT COUNT(*) FROM @HSMOutgoing)<>(SELECT COUNT(*) FROM @HSMApproved a JOIN @HSMExpected e
 ON e.ReservationID=a.ReservationID AND e.MeterID=a.MeterID JOIN @Parties p ON p.HomeID=e.HomeID)
 THROW 50001,N'القراءة المرجعية لا تطابق المستفيد والمنزل الحاليين.',1;

 -- A periodic bill or an existing exit bill after the baseline requires explicit
 -- reconciliation, not blind cancellation. Preserve real payments.
 IF EXISTS(SELECT 1 FROM @HSMOutgoing x JOIN Housing.MeterRead base ON base.meterReadID=x.BaselineID
 JOIN Housing.Bills b WITH(UPDLOCK,HOLDLOCK) ON b.meterID=x.MeterID AND b.BillActive=1
 LEFT JOIN Housing.MeterRead br ON br.meterReadID=b.meterReadID
 WHERE b.meterReadID<>x.BaselineID AND
 (br.dateOfRead>=base.dateOfRead OR b.BillsToDate>base.dateOfRead
 OR (br.meterReadID IS NULL AND (b.PeriodYear IS NULL OR b.PeriodMonth IS NULL
 OR b.PeriodYear>YEAR(base.dateOfRead) OR (b.PeriodYear=YEAR(base.dateOfRead) AND b.PeriodMonth>=MONTH(base.dateOfRead))))))
 THROW 50001,N'توجد فاتورة خدمات تحتاج تسوية قبل إنشاء فاتورة التبديل.',1;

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
*/
