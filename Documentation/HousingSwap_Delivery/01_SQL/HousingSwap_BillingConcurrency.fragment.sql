-- DRAFT ONLY. Organization baseline eb3932bc71caf71161502186da332d0f32a3a8db.
-- Existing occupancy locks are insufficient: monthly rent has no applock,
-- monthly orchestration uses a different period/scope session lock,
-- fixed/estimated service workers use different resources,
-- AllMeterReadSP edit/delete/close do not share the insert occupancy guard.
-- Candidate: short-lived per-administration reader/writer application gate.
-- Ordinary writers take Shared; swap prepare/execute/cancel take Exclusive.
-- Never hold a lock across human approval, payment, or meter capture sessions.
-- No automatic patching of existing procedures; review full call graph first.
THROW 51000,N'مسودة تنسيق أقفال الفوترة والتبديل؛ لا تنفذ منفردة.',1;
/*
-- A: swap entry, after validating session/permission and starting transaction,
-- BEFORE Participants, occupancy, resident, service, row or range locks.
-- Use @Idara or @IdaraID according to existing procedure signature.
DECLARE @SwapBillingGateResource NVARCHAR(255)=CONCAT(N'Housing.BillingWriter:',CONVERT(BIGINT,@Idara));
DECLARE @SwapBillingGateResult INT;
EXEC @SwapBillingGateResult=sys.sp_getapplock
    @Resource=@SwapBillingGateResource,
    @LockMode=N'Exclusive',@LockOwner=N'Transaction',
    @LockTimeout=10000,@DbPrincipal=N'public';
IF @SwapBillingGateResult<0
    THROW 50001,N'تجري معالجة مالية في الإدارة؛ يرجى إعادة المحاولة.',1;

-- B: ordinary writer entry inside existing transaction, before other locks
-- or any occupancy/financial eligibility read. Skip re-acquisition only when
-- this transaction already owns the exact Exclusive or Shared resource.
-- Nested workers must not start independent transactions or release caller locks.
DECLARE @BillingGateResource NVARCHAR(255)=CONCAT(N'Housing.BillingWriter:',CONVERT(BIGINT,@IdaraID));
DECLARE @BillingGateResult INT;
IF @@TRANCOUNT=0 OR XACT_STATE()<>1
    THROW 50001,N'تتطلب معالجة الفوترة معاملة صالحة.',1;
IF APPLOCK_MODE(N'public',@BillingGateResource,N'Transaction') NOT IN(N'Shared',N'Exclusive')
BEGIN
    EXEC @BillingGateResult=sys.sp_getapplock
        @Resource=@BillingGateResource,
        @LockMode=N'Shared',@LockOwner=N'Transaction',
        @LockTimeout=10000,@DbPrincipal=N'public';
    IF @BillingGateResult<0
        THROW 50001,N'تجري عملية تبديل أو معالجة مالية؛ يرجى إعادة المحاولة.',1;
END;

-- C: monthly orchestrator requires a Session Shared gate spanning the
-- complete scope, INCLUDING expected candidate and before/after run details.
-- Acquire BEFORE existing MONTHLY_BILLING scope lock.
-- If scope lock unavailable, release shared gate immediately and defer.
-- Every success/error/early exit must release exactly once.
-- Do not copy this isolated snippet without complete TRY/CATCH integration.
DECLARE @MonthlyGate NVARCHAR(255)=CONCAT(N'Housing.BillingWriter:',CONVERT(BIGINT,@IdaraID));
DECLARE @MonthlyGateResult INT;
EXEC @MonthlyGateResult=sys.sp_getapplock @Resource=@MonthlyGate,
    @LockMode=N'Shared',@LockOwner=N'Session',@LockTimeout=0,@DbPrincipal=N'public';
-- @MonthlyGateResult<0: defer scope, do not mark COMPLETED or SKIPPED.
-- After scope work and release of MONTHLY_BILLING:
-- EXEC sys.sp_releaseapplock @Resource=@MonthlyGate,@LockOwner=N'Session',@DbPrincipal=N'public';

-- D: persisted reservation / preparation validation is separate.
-- Application locks end on commit. They cannot stop future month runs
-- or reads between financial preparation and physical execution.
-- For prepared swaps, ordinary writers must revalidate the current
-- responsibility boundary and exact prepared claims under the gate.
-- Do not skip reserved occupants globally or mark incomplete scopes complete.
-- Until that policy is proven, keep all swap hard stops.
*/
-- Required review and two-session test matrix:
-- 1. Monthly rent (GenerateMonthlyRentBills) direct and orchestrated.
-- 2. GenerateMonthlyFixedServiceBills and nested fixed/estimated workers.
-- 3. AllMeterReadSP: read, edit, delete, close period, open period metadata.
-- 4. MeterReadForOccubentAndExitSP: insert, edit, approval.
-- 5. GenerateExitRentBillsForRequest, GenerateExitServiceBillsForRequest,
--    GenerateHistoricalServiceBillsForExitRequest, ExitMeterBillProrationSP.
-- 6. HousingExitSP, HousingResidentSP, HousingSwapPreparationSP: occupancy changes.
-- 7. Payment, exemption, deduction reports and financial audit writers:
--    call graph not yet complete; no claim of coverage.
-- 8. Different administrations must remain independent.
-- 9. Gate timeout must leave no transaction or session lock leak.
-- 10. Month run counters must not attribute unrelated inserts to its run.
-- 11. Revalidate scope after lock acquisition; test deadlock ordering.
-- 12. Across commit/approval gap, reject or reconcile stale financial snapshots.
