-- DRAFT: review preflight before enabling. No grants are created.
-- Organization baseline eb3932bc71caf71161502186da332d0f32a3a8db.
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @Approved BIT=0, @MenuID BIGINT=NULL, @DistributorID BIGINT=NULL,
        @RoleID BIGINT=NULL, @AuthLvl INT=NULL;
-- Set explicit reviewed values from HousingSwapRequest.permissions.preflight.sql.
IF @Approved<>1 OR @MenuID IS NULL OR @DistributorID IS NULL OR @AuthLvl IS NULL
    THROW 51000,N'راجع نتائج فحص الصلاحيات وحدد الموزع ومستوى الصلاحية قبل التنفيذ.',1;
IF @@TRANCOUNT<>0 THROW 51000,N'يلزم تشغيل مستقل دون معاملة مفتوحة.',1;
DECLARE @Actions TABLE(ActionName NVARCHAR(500) PRIMARY KEY, ArabicName NVARCHAR(500));
INSERT @Actions VALUES
(N'RESERVEHOUSINGSWAP',N'حجز منازل التبديل'),
(N'PREPAREHOUSINGSWAP',N'التحضير المالي للتبديل'),
(N'EXECUTEHOUSINGSWAP',N'تنفيذ تبديل السكن'),
(N'CANCELHOUSINGSWAP',N'إلغاء عملية تبديل السكن'),
(N'INSERTHOUSINGSWAPMETERREAD',N'تسجيل قراءة عداد التبديل'),
(N'UPDATEHOUSINGSWAPMETERREAD',N'تعديل قراءة عداد التبديل'),
(N'APPROVEHOUSINGSWAPMETERREAD',N'اعتماد قراءة عداد التبديل');
BEGIN TRY
 BEGIN TRANSACTION;
 DECLARE @LockResult INT;
 EXEC @LockResult=sys.sp_getapplock @Resource=N'HousingSwapRequest.PermissionRegistration',@LockMode=N'Exclusive',@LockOwner=N'Transaction',@LockTimeout=5000;
 IF @LockResult<0 THROW 51000,N'تعذر قفل تسجيل الصلاحيات.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.Menu m JOIN dbo.MenuDistributor md ON md.menuID_FK=m.menuID
 JOIN dbo.Distributor d ON d.distributorID=md.distributorID_FK
 WHERE m.menuID=@MenuID AND m.menuName_E=N'HousingSwapRequest' AND m.menuActive=1
 AND d.distributorID=@DistributorID AND d.distributorActive=1 AND md.menuDistributorActive=1 AND ISNULL(md.isDenied,0)=0)
 THROW 51000,N'ربط صفحة الطلب بالموزع غير صحيح.',1;
 IF EXISTS(SELECT 1 FROM dbo.MenuDistributor md JOIN dbo.Menu m ON m.menuID=md.menuID_FK
 WHERE md.distributorID_FK=@DistributorID AND md.menuDistributorActive=1 AND m.menuActive=1 AND m.menuID<>@MenuID)
 THROW 51000,N'الموزع مشترك مع صفحة أخرى؛ يلزم مراجعة الربط.',1;
 IF NOT EXISTS(SELECT 1 FROM dbo.DistributorPermissionType dpt JOIN dbo.PermissionType pt ON pt.permissionTypeID=dpt.permissionTypeID_FK
 WHERE dpt.DistributorID_FK=@DistributorID AND dpt.distributorPermissionTypeActive=1 AND pt.permissionTypeActive=1
 AND pt.permissionTypeName_E=N'INSERTHOUSINGSWAPREQUEST' AND dpt.permissionAuthLvl=@AuthLvl
 AND (pt.RoleID_FK=@RoleID OR (pt.RoleID_FK IS NULL AND @RoleID IS NULL)))
 THROW 51000,N'مستوى الصلاحية أو الدور لا يطابق مرجع الصفحة.',1;
 IF EXISTS(SELECT a.ActionName FROM @Actions a JOIN dbo.PermissionType pt WITH(UPDLOCK,HOLDLOCK)
 ON pt.permissionTypeName_E=a.ActionName GROUP BY a.ActionName HAVING COUNT(*)>1)
 THROW 51000,N'توجد أسماء صلاحيات مكررة.',1;
 IF EXISTS(SELECT 1 FROM @Actions a JOIN dbo.PermissionType pt ON pt.permissionTypeName_E=a.ActionName
 WHERE ISNULL(pt.permissionTypeActive,0)<>1 OR NOT (ISNULL(pt.RoleID_FK,-1)=ISNULL(@RoleID,-1)))
 THROW 51000,N'صلاحية موجودة غير نشطة أو بدور مختلف؛ لا تعدل تلقائياً.',1;
 IF EXISTS(SELECT 1 FROM @Actions a JOIN dbo.PermissionType pt ON pt.permissionTypeName_E=a.ActionName
 JOIN dbo.DistributorPermissionType dpt ON dpt.permissionTypeID_FK=pt.permissionTypeID
 WHERE dpt.DistributorID_FK<>@DistributorID AND dpt.distributorPermissionTypeActive=1)
 THROW 51000,N'توجد صلاحية مرتبطة بموزع آخر؛ راجع التعارض.',1;
 INSERT dbo.PermissionType(permissionTypeName_A,permissionTypeName_E,permissionTypeActive,RoleID_FK)
 SELECT a.ArabicName,a.ActionName,1,@RoleID FROM @Actions a
 WHERE NOT EXISTS(SELECT 1 FROM dbo.PermissionType pt WITH(UPDLOCK,HOLDLOCK) WHERE pt.permissionTypeName_E=a.ActionName);
 IF EXISTS(SELECT pt.permissionTypeID FROM @Actions a JOIN dbo.PermissionType pt ON pt.permissionTypeName_E=a.ActionName
 JOIN dbo.DistributorPermissionType dpt WITH(UPDLOCK,HOLDLOCK) ON dpt.permissionTypeID_FK=pt.permissionTypeID
 WHERE dpt.DistributorID_FK=@DistributorID GROUP BY pt.permissionTypeID HAVING COUNT(*)>1)
 THROW 51000,N'توجد روابط صلاحيات مكررة.',1;
 IF EXISTS(SELECT 1 FROM @Actions a JOIN dbo.PermissionType pt ON pt.permissionTypeName_E=a.ActionName
 JOIN dbo.DistributorPermissionType dpt ON dpt.permissionTypeID_FK=pt.permissionTypeID AND dpt.DistributorID_FK=@DistributorID
 WHERE ISNULL(dpt.distributorPermissionTypeActive,0)<>1 OR dpt.permissionAuthLvl<>@AuthLvl
 OR dpt.distributorPermissionTypeStartDate IS NULL OR CAST(dpt.distributorPermissionTypeStartDate AS DATE)>CAST(GETDATE() AS DATE)
 OR (dpt.distributorPermissionTypeEndDate IS NOT NULL AND CAST(dpt.distributorPermissionTypeEndDate AS DATE)<=CAST(GETDATE() AS DATE)))
 THROW 51000,N'ربط سابق غير صالح؛ يلزم مراجعة مستقلة.',1;
 INSERT dbo.DistributorPermissionType(permissionTypeID_FK,DistributorID_FK,distributorPermissionTypeStartDate,distributorPermissionTypeActive,permissionAuthLvl,entryDate)
 SELECT pt.permissionTypeID,@DistributorID,GETDATE(),1,@AuthLvl,GETDATE()
 FROM @Actions a JOIN dbo.PermissionType pt ON pt.permissionTypeName_E=a.ActionName
 WHERE NOT EXISTS(SELECT 1 FROM dbo.DistributorPermissionType dpt WITH(UPDLOCK,HOLDLOCK)
 WHERE dpt.permissionTypeID_FK=pt.permissionTypeID AND dpt.DistributorID_FK=@DistributorID);
 SELECT a.ActionName,pt.permissionTypeID,dpt.distributorPermissionTypeID,
 (SELECT COUNT_BIG(*) FROM dbo.Permission p WHERE p.DistributorPermissionTypeID_FK=dpt.distributorPermissionTypeID AND p.permissionActive=1) ExistingActiveGrants
 FROM @Actions a JOIN dbo.PermissionType pt ON pt.permissionTypeName_E=a.ActionName
 JOIN dbo.DistributorPermissionType dpt ON dpt.permissionTypeID_FK=pt.permissionTypeID AND dpt.DistributorID_FK=@DistributorID;
 -- Always rollback in this draft; production commit requires separate approved deployment script.
 ROLLBACK TRANSACTION;
 SELECT N'REHEARSAL_ROLLED_BACK' AS Result;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
 THROW;
END CATCH;
