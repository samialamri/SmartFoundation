-- REVIEW ONLY | baseline eb3932bc71caf71161502186da332d0f32a3a8db
-- Each section is a separate source patch, not one executable batch.
-- Mandatory: check latest live definitions and caller lock order before application.
THROW 51000,N'مسودة تنسيق الإخلاء والتسكين؛ لا تنفذ منفردة.',1;
-- GenerateExitRentBillsForRequest | source blob d8228f588608ac3cd76a071b27783154985f7cc9
-- Preserve original business checks and existing locks.
/*
-- INSERT AFTER unique anchor:
-- IF @TransactionCount = 0
--             BEGIN TRANSACTION;
DECLARE @HSBillingResource1 NVARCHAR(255)=CONCAT(N'Housing.BillingWriter:',CONVERT(BIGINT,@IdaraID)), @HSBillingResult1 INT;
IF @IdaraID IS NULL OR @IdaraID<=0 OR @@TRANCOUNT=0 OR XACT_STATE()<>1
 THROW 50001,N'سياق المعالجة المالية غير صالح.',1;
IF APPLOCK_MODE(N'public',@HSBillingResource1,N'Transaction') NOT IN(N'Shared',N'Exclusive')
BEGIN
 EXEC @HSBillingResult1=sys.sp_getapplock @Resource=@HSBillingResource1,@LockMode=N'Shared',@LockOwner=N'Transaction',@LockTimeout=10000,@DbPrincipal=N'public';
 IF @HSBillingResult1<0 THROW 50001,N'تجري عملية تبديل سكن في الإدارة؛ يرجى إعادة المحاولة.',1;
END;

*/

-- GenerateExitServiceBillsForRequest | source blob 43b36567962601ecad3be4427b540db8072c70fd
-- Preserve original business checks and existing locks.
/*
-- INSERT AFTER unique anchor:
-- IF @CancelStartingTran = 0 BEGIN TRANSACTION;
DECLARE @HSBillingResource1 NVARCHAR(255)=CONCAT(N'Housing.BillingWriter:',CONVERT(BIGINT,@IdaraID)), @HSBillingResult1 INT;
IF @IdaraID IS NULL OR @IdaraID<=0 OR @@TRANCOUNT=0 OR XACT_STATE()<>1
 THROW 50001,N'سياق المعالجة المالية غير صالح.',1;
IF APPLOCK_MODE(N'public',@HSBillingResource1,N'Transaction') NOT IN(N'Shared',N'Exclusive')
BEGIN
 EXEC @HSBillingResult1=sys.sp_getapplock @Resource=@HSBillingResource1,@LockMode=N'Shared',@LockOwner=N'Transaction',@LockTimeout=10000,@DbPrincipal=N'public';
 IF @HSBillingResult1<0 THROW 50001,N'تجري عملية تبديل سكن في الإدارة؛ يرجى إعادة المحاولة.',1;
END;

-- INSERT AFTER unique anchor:
-- IF @RegenInitialTranCount = 0 BEGIN TRANSACTION;
DECLARE @HSBillingResource2 NVARCHAR(255)=CONCAT(N'Housing.BillingWriter:',CONVERT(BIGINT,@IdaraID)), @HSBillingResult2 INT;
IF @IdaraID IS NULL OR @IdaraID<=0 OR @@TRANCOUNT=0 OR XACT_STATE()<>1
 THROW 50001,N'سياق المعالجة المالية غير صالح.',1;
IF APPLOCK_MODE(N'public',@HSBillingResource2,N'Transaction') NOT IN(N'Shared',N'Exclusive')
BEGIN
 EXEC @HSBillingResult2=sys.sp_getapplock @Resource=@HSBillingResource2,@LockMode=N'Shared',@LockOwner=N'Transaction',@LockTimeout=10000,@DbPrincipal=N'public';
 IF @HSBillingResult2<0 THROW 50001,N'تجري عملية تبديل سكن في الإدارة؛ يرجى إعادة المحاولة.',1;
END;

-- INSERT AFTER unique anchor:
-- IF @PriorTranCount = 0 BEGIN TRANSACTION;
DECLARE @HSBillingResource3 NVARCHAR(255)=CONCAT(N'Housing.BillingWriter:',CONVERT(BIGINT,@IdaraID)), @HSBillingResult3 INT;
IF @IdaraID IS NULL OR @IdaraID<=0 OR @@TRANCOUNT=0 OR XACT_STATE()<>1
 THROW 50001,N'سياق المعالجة المالية غير صالح.',1;
IF APPLOCK_MODE(N'public',@HSBillingResource3,N'Transaction') NOT IN(N'Shared',N'Exclusive')
BEGIN
 EXEC @HSBillingResult3=sys.sp_getapplock @Resource=@HSBillingResource3,@LockMode=N'Shared',@LockOwner=N'Transaction',@LockTimeout=10000,@DbPrincipal=N'public';
 IF @HSBillingResult3<0 THROW 50001,N'تجري عملية تبديل سكن في الإدارة؛ يرجى إعادة المحاولة.',1;
END;

*/

-- HousingExitSP | source blob 85a240423d3bc4e14aa4b3cad1248310e3811343
-- Preserve original business checks and existing locks.
/*
-- INSERT AFTER unique anchor:
-- IF @tc = 0
--             BEGIN TRAN;
DECLARE @HSBillingResource1 NVARCHAR(255)=CONCAT(N'Housing.BillingWriter:',CONVERT(BIGINT,@IdaraID_INT)), @HSBillingResult1 INT;
IF @IdaraID_INT IS NULL OR @IdaraID_INT<=0 OR @@TRANCOUNT=0 OR XACT_STATE()<>1
 THROW 50001,N'سياق المعالجة المالية غير صالح.',1;
IF APPLOCK_MODE(N'public',@HSBillingResource1,N'Transaction') NOT IN(N'Shared',N'Exclusive')
BEGIN
 EXEC @HSBillingResult1=sys.sp_getapplock @Resource=@HSBillingResource1,@LockMode=N'Shared',@LockOwner=N'Transaction',@LockTimeout=10000,@DbPrincipal=N'public';
 IF @HSBillingResult1<0 THROW 50001,N'تجري عملية تبديل سكن في الإدارة؛ يرجى إعادة المحاولة.',1;
END;

*/

-- HousingResidentSP | source blob 96d8ac86fb6070d10409491618df8e10b8663f82
-- Move/revalidate pre-transaction building number, waiting action type, meter count and decision date under gate.
/*
-- INSERT AFTER unique anchor:
-- IF @tc = 0
--             BEGIN TRAN;
DECLARE @HSBillingResource1 NVARCHAR(255)=CONCAT(N'Housing.BillingWriter:',CONVERT(BIGINT,@IdaraID_INT)), @HSBillingResult1 INT;
IF @IdaraID_INT IS NULL OR @IdaraID_INT<=0 OR @@TRANCOUNT=0 OR XACT_STATE()<>1
 THROW 50001,N'سياق المعالجة المالية غير صالح.',1;
IF APPLOCK_MODE(N'public',@HSBillingResource1,N'Transaction') NOT IN(N'Shared',N'Exclusive')
BEGIN
 EXEC @HSBillingResult1=sys.sp_getapplock @Resource=@HSBillingResource1,@LockMode=N'Shared',@LockOwner=N'Transaction',@LockTimeout=10000,@DbPrincipal=N'public';
 IF @HSBillingResult1<0 THROW 50001,N'تجري عملية تبديل سكن في الإدارة؛ يرجى إعادة المحاولة.',1;
END;

*/

-- MeterReadForOccubentAndExitSP | source blob dc64a712fe1eb4d65feb66a905398f8f8b318d91
-- Recompute pre-transaction MeterServiceCount under gate.
/*
-- INSERT AFTER unique anchor:
-- IF @tc = 0
--             BEGIN TRAN;
DECLARE @HSBillingResource1 NVARCHAR(255)=CONCAT(N'Housing.BillingWriter:',CONVERT(BIGINT,@IdaraID_INT)), @HSBillingResult1 INT;
IF @IdaraID_INT IS NULL OR @IdaraID_INT<=0 OR @@TRANCOUNT=0 OR XACT_STATE()<>1
 THROW 50001,N'سياق المعالجة المالية غير صالح.',1;
IF APPLOCK_MODE(N'public',@HSBillingResource1,N'Transaction') NOT IN(N'Shared',N'Exclusive')
BEGIN
 EXEC @HSBillingResult1=sys.sp_getapplock @Resource=@HSBillingResource1,@LockMode=N'Shared',@LockOwner=N'Transaction',@LockTimeout=10000,@DbPrincipal=N'public';
 IF @HSBillingResult1<0 THROW 50001,N'تجري عملية تبديل سكن في الإدارة؛ يرجى إعادة المحاولة.',1;
END;

*/
-- No releases of transaction-owned locks. Do not activate independently.
