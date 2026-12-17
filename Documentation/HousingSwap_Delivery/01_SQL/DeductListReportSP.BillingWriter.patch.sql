-- DRAFT / review only. Source blob 89554ccda22ed2898952f397b67a40ddd9567e73; organization baseline eb3932bc71caf71161502186da332d0f32a3a8db.
-- Apply only to a verified current source; preserve native transaction and result contracts.
-- Locate the single anchor: IF @TransactionCount=0 BEGIN TRAN;
-- Insert immediately AFTER it, within existing TRY, before financial reads/writes.
THROW 51000,N'مسودة تنسيق الفوترة؛ لا تنفذ منفردة.',1;
/*
DECLARE @HSBillingResource NVARCHAR(255)=CONCAT(N'Housing.BillingWriter:',CONVERT(BIGINT,@IdaraID));
DECLARE @HSBillingResult INT;
IF @IdaraID IS NULL OR @IdaraID<=0 OR @@TRANCOUNT=0 OR XACT_STATE()<>1
 THROW 50001,N'سياق المعالجة المالية غير صالح.',1;
IF APPLOCK_MODE(N'public',@HSBillingResource,N'Transaction') NOT IN(N'Shared',N'Exclusive')
BEGIN
 EXEC @HSBillingResult=sys.sp_getapplock @Resource=@HSBillingResource,
 @LockMode=N'Shared',@LockOwner=N'Transaction',@LockTimeout=10000,@DbPrincipal=N'public';
 IF @HSBillingResult<0 THROW 50001,N'تجري عملية تبديل سكن في الإدارة؛ يرجى إعادة المحاولة.',1;
END;
*/
-- Never release transaction-owned lock manually; caller commit/rollback owns lifetime.
-- Pending: verify nested call paths, pre-lock cursor declaration/reads, session-owner
-- orchestration, stale prepared-swap claims, and two-session regression tests.
-- This patch does not modify the original procedure or prove concurrency coverage.
