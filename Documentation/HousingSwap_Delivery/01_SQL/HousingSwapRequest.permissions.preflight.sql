-- Housing swap permissions: read-only preflight; organization schema baseline eb3932bc71caf71161502186da332d0f32a3a8db.
SET NOCOUNT ON;
DECLARE @Actions TABLE (ActionName NVARCHAR(500) PRIMARY KEY, ArabicName NVARCHAR(500));
INSERT @Actions VALUES
(N'RESERVEHOUSINGSWAP',N'حجز منازل التبديل'),
(N'PREPAREHOUSINGSWAP',N'التحضير المالي للتبديل'),
(N'EXECUTEHOUSINGSWAP',N'تنفيذ تبديل السكن'),
(N'CANCELHOUSINGSWAP',N'إلغاء عملية تبديل السكن'),
(N'INSERTHOUSINGSWAPMETERREAD',N'تسجيل قراءة عداد التبديل'),
(N'UPDATEHOUSINGSWAPMETERREAD',N'تعديل قراءة عداد التبديل'),
(N'APPROVEHOUSINGSWAPMETERREAD',N'اعتماد قراءة عداد التبديل');
SELECT m.menuID,m.menuName_E,m.programID_FK,m.PageLvl,m.menuActive,
 md.menuDistributorID,md.isDenied,md.menuDistributorActive,d.distributorID,d.distributorCode,d.distributorActive
FROM dbo.Menu m LEFT JOIN dbo.MenuDistributor md ON md.menuID_FK=m.menuID
LEFT JOIN dbo.Distributor d ON d.distributorID=md.distributorID_FK
WHERE m.menuName_E IN(N'HousingSwapRequest',N'HousingSwapApproval',N'HousingSwapPreparation');
SELECT a.ActionName,a.ArabicName,pt.permissionTypeID,pt.permissionTypeActive,pt.RoleID_FK,
 dpt.distributorPermissionTypeID,dpt.DistributorID_FK,dpt.permissionAuthLvl,
 dpt.distributorPermissionTypeActive,dpt.distributorPermissionTypeStartDate,dpt.distributorPermissionTypeEndDate,
 m.menuName_E, m.menuID,
 (SELECT COUNT_BIG(*) FROM dbo.Permission p WHERE p.DistributorPermissionTypeID_FK=dpt.distributorPermissionTypeID AND p.permissionActive=1) AS ActiveGrantCount
FROM @Actions a LEFT JOIN dbo.PermissionType pt ON pt.permissionTypeName_E=a.ActionName
LEFT JOIN dbo.DistributorPermissionType dpt ON dpt.permissionTypeID_FK=pt.permissionTypeID
LEFT JOIN dbo.MenuDistributor md ON md.distributorID_FK=dpt.DistributorID_FK AND md.menuDistributorActive=1
LEFT JOIN dbo.Menu m ON m.menuID=md.menuID_FK AND m.menuActive=1
ORDER BY a.ActionName,pt.permissionTypeID,m.menuID;
-- Existing request mappings establish the correct distributor and role/authorization level.
SELECT m.menuID,m.menuName_E,d.distributorID,d.distributorCode,pt.permissionTypeName_E,pt.RoleID_FK,
 dpt.permissionAuthLvl,dpt.distributorPermissionTypeActive
FROM dbo.Menu m JOIN dbo.MenuDistributor md ON md.menuID_FK=m.menuID
JOIN dbo.Distributor d ON d.distributorID=md.distributorID_FK
JOIN dbo.DistributorPermissionType dpt ON dpt.DistributorID_FK=d.distributorID
JOIN dbo.PermissionType pt ON pt.permissionTypeID=dpt.permissionTypeID_FK
WHERE m.menuName_E=N'HousingSwapRequest' AND m.menuActive=1 AND md.menuDistributorActive=1
AND d.distributorActive=1
ORDER BY d.distributorID,pt.permissionTypeName_E;
