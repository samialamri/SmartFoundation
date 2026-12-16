-- DRAFT integration fragment; no standalone execution.
-- Source: organization eb3932bc71caf71161502186da332d0f32a3a8db.
-- Use existing financial views without changing ledger eligibility or allocating payments.
-- Caller: validated swap, @SwapID BIGINT, @IdaraID INT, active transaction.
-- @RequireCleared BIT: 0 during preparation (display status only), 1 immediately before execution.
-- Writer/range locking across financial operations requires final integration verification.
THROW 51000,N'مسودة بوابة التصفية المالية؛ لا تنفذ منفردة.',1;
/*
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
INSERT @GateBalance
SELECT v.residentInfoID,v.buildingDetailsID,v.BillChargeTypeID,
 CONVERT(DECIMAL(38,2),v.SumBillsTotalPrice),CONVERT(DECIMAL(38,2),v.SumTotalPaidBills),
 CONVERT(DECIMAL(38,2),v.Remaining)
FROM Housing.V_SumBillsTotalPriceAndTotalPaidForResident v
JOIN @GateParties p ON p.ResidentID=v.residentInfoID
WHERE v.idaraID=@IdaraID AND (v.buildingDetailsID=p.HomeID OR v.buildingDetailsID IS NULL);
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
*/
