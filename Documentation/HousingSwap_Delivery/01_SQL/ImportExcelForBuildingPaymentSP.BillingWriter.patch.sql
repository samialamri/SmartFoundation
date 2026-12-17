-- DRAFT ONLY. Organization baseline eb3932bc71caf71161502186da332d0f32a3a8db; blob ee81a4dd3ce87fe2e73245ccb329c72a9af00aee.
-- Current live import performance hotfix WITH RECOMPILE must be preserved.
-- Insert before exact anchor: -- منع استيراد نفس الملف أكثر من مرة فقط
-- Existing transaction has started. Earlier SENT report check must be repeated
-- under the gate before activation. No change to import or classifier behavior.
THROW 51000,N'مسودة تنسيق استيراد السدادات؛ لا تنفذ منفردة.',1;
/*
DECLARE @HSBillingResource NVARCHAR(255)=CONCAT(N'Housing.BillingWriter:',@ImportIdaraID);
DECLARE @HSBillingResult INT;
IF @ImportIdaraID IS NULL OR @ImportIdaraID<=0 OR @@TRANCOUNT=0 OR XACT_STATE()<>1
 THROW 50001,N'سياق استيراد السدادات غير صالح.',1;
IF APPLOCK_MODE(N'public',@HSBillingResource,N'Transaction') NOT IN(N'Shared',N'Exclusive')
BEGIN
 EXEC @HSBillingResult=sys.sp_getapplock @Resource=@HSBillingResource,
 @LockMode=N'Shared',@LockOwner=N'Transaction',@LockTimeout=10000,@DbPrincipal=N'public';
 IF @HSBillingResult<0 THROW 50001,N'تجري عملية تبديل سكن في الإدارة؛ يرجى إعادة المحاولة.',1;
END;
IF @DeductListReportID IS NOT NULL AND NOT EXISTS(
 SELECT 1 FROM Housing.DeductListReport reportRow
 WHERE reportRow.DeductListReportID=@DeductListReportID
 AND reportRow.IdaraID_FK=@ImportIdaraID AND reportRow.ReportStatus=N'SENT'
 AND reportRow.BillingType=CASE WHEN @BillChargeTypeID=1 THEN N'RENT' ELSE N'SERVICE' END
 AND reportRow.PeriodMonth=@IssueMonthInt AND reportRow.PeriodYear=@IssueYearInt)
 THROW 50001,N'تغيرت أهلية المسير الصادر قبل الاستيراد.',1;
*/
-- Verify current live source, transaction ownership, classifier runtime,
-- nested writers and duplicate-file regression before applying.
