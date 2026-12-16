-- DRAFT INTEGRATION FRAGMENT — not standalone SQL.
-- Derived from HousingSwap_08_IntegratedPreparation_Rehearsal.sql, lines 255–304.
-- Previously tested in rollback, not deployed. No fixture IDs, test permissions or synthetic payments.
-- Caller owns transaction, ordered swap locks, party validation and authoritative cutoff.
-- Required caller variables: @Idara INT, @Actor NVARCHAR(20), @Host NVARCHAR(200), @Cutoff DATE.
-- @Parties(PrepID,ResidentID,HomeID,StartDate,GeneralNo) must contain validated reserved outgoing parties.
-- Unresolved: financial day allocation, existing overlapping bills and shared financial writer locks.
-- Do not activate this fragment until those contracts are settled.
THROW 51000,N'مسودة دمج الإيجار؛ لا تنفذ منفردة.',1;
/*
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
*/
