CREATE   PROCEDURE MoveData.FinalCheck_All
    @IdaraId bigint=1,
    @CutoverDate date,
    @WaterMonthlyAmount decimal(18,2)=8.25,
    @ShowDetails bit=1
AS
BEGIN
    SET NOCOUNT ON;
    IF @CutoverDate IS NULL THROW 59070,N'تاريخ القطع مطلوب.',1;
    CREATE TABLE #FCAllSummary1 (
        [اسم التدقيق] nvarchar(100) NULL,
        [الإدارة] bigint NULL,
        [عدد سجلات الانتظار] bigint NULL,
        [عدد المنتظرين] bigint NULL,
        [عدد سجلات التخصيص] bigint NULL,
        [الفحوص الناجحة] bigint NULL,
        [الفحوص الفاشلة] bigint NULL,
        [فحوص تحتاج مراجعة] bigint NULL,
        [النتيجة النهائية] nvarchar(100) NULL,
        [تاريخ التدقيق] datetime2(7) NULL
    );
    CREATE TABLE #FCAllSummary2 (
        [اسم التدقيق] nvarchar(100) NULL,
        [الإدارة] bigint NULL,
        [سجلات الإشغال المتوقعة] bigint NULL,
        [سجلات الإشغال الفعلية] bigint NULL,
        [الساكنون في القديم] bigint NULL,
        [الساكنون في الجديد] bigint NULL,
        [الفحوص الناجحة] bigint NULL,
        [الفحوص الفاشلة] bigint NULL,
        [التحذيرات] bigint NULL,
        [فحوص تحتاج مراجعة] bigint NULL,
        [النتيجة النهائية] nvarchar(100) NULL,
        [تاريخ التدقيق] datetime2(7) NULL
    );
    CREATE TABLE #FCAllSummary3 (
        [اسم التدقيق] nvarchar(100) NULL,
        [الإدارة] bigint NULL,
        [الإخلاءات المتوقعة] bigint NULL,
        [الإخلاءات الفعلية] bigint NULL,
        [الإخلاءات المكتملة] bigint NULL,
        [الإخلاءات تحت التدقيق المالي] bigint NULL,
        [الإخلاءات الملغاة المحفوظة] bigint NULL,
        [إجراءات تحرير المنازل] bigint NULL,
        [الفحوص الناجحة] bigint NULL,
        [الفحوص الفاشلة] bigint NULL,
        [النتيجة النهائية] nvarchar(100) NULL,
        [تاريخ التدقيق] datetime2(7) NULL
    );
    CREATE TABLE #FCAllSummary4 (
        [اسم التدقيق] nvarchar(100) NULL,
        [الإدارة] bigint NULL,
        [تاريخ القطع] date NULL,
        [نهاية الفوترة التاريخية] date NULL,
        [المطالبات المتوقعة] bigint NULL,
        [المطالبات الفعلية] bigint NULL,
        [المبالغ المتوقعة] decimal(38,4) NULL,
        [المبالغ الفعلية] decimal(38,4) NULL,
        [الفحوص الناجحة] bigint NULL,
        [الفحوص الفاشلة] bigint NULL,
        [النتيجة النهائية] nvarchar(100) NULL,
        [تاريخ التدقيق] datetime2(7) NULL
    );
    CREATE TABLE #FCAllSummary5 (
        [اسم التدقيق] nvarchar(100) NULL,
        [الإدارة] bigint NULL,
        [السدادات المتوقعة] bigint NULL,
        [السدادات الفعلية] bigint NULL,
        [المبالغ المتوقعة] decimal(38,4) NULL,
        [المبالغ الفعلية] decimal(38,4) NULL,
        [السدادات المؤهلة المتوقعة] decimal(38,4) NULL,
        [السدادات المؤهلة الفعلية] decimal(38,4) NULL,
        [الفحوص الناجحة] bigint NULL,
        [الفحوص الفاشلة] bigint NULL,
        [النتيجة النهائية] nvarchar(100) NULL,
        [تاريخ التدقيق] datetime2(7) NULL
    );
    CREATE TABLE #FCAllSummary6 (
        [اسم التدقيق] nvarchar(100) NULL,
        [الإدارة] bigint NULL,
        [سجلات المصدر] bigint NULL,
        [التكرارات المستبعدة] bigint NULL,
        [السجلات المتوقعة] bigint NULL,
        [السجلات الفعلية] bigint NULL,
        [الفحوص الناجحة] bigint NULL,
        [الفحوص الفاشلة] bigint NULL,
        [النتيجة النهائية] nvarchar(100) NULL,
        [تاريخ التدقيق] datetime2(7) NULL
    );
    CREATE TABLE #FCAllSummary7 (
        [إجمالي المباني] bigint NULL,
        [المؤهلة] bigint NULL,
        [الظاهرة] bigint NULL,
        [دون حالة] bigint NULL,
        [الإجراء 62 المتوقع] bigint NULL,
        [الإجراء 62 الفعلي] bigint NULL,
        [فحوص ناجحة] bigint NULL,
        [فحوص فاشلة] bigint NULL,
        [FinalStatus] nvarchar(100) NULL
    );

    EXEC MoveData.FinalCheck_WaitingList @IdaraId=@IdaraId, @ShowDetails=@ShowDetails;
    EXEC MoveData.FinalCheck_Occupants @IdaraId=@IdaraId, @ShowDetails=@ShowDetails;
    EXEC MoveData.FinalCheck_Evacuations @IdaraId=@IdaraId, @ShowDetails=@ShowDetails;
    EXEC MoveData.FinalCheck_FinancialClaims @IdaraId=@IdaraId, @CutoverDate=@CutoverDate, @WaterMonthlyAmount=@WaterMonthlyAmount, @ShowDetails=@ShowDetails;
    EXEC MoveData.FinalCheck_Payments @IdaraId=@IdaraId, @ShowDetails=@ShowDetails;
    EXEC MoveData.FinalCheck_ExtendedOccupants @IdaraId=@IdaraId, @ShowDetails=@ShowDetails;
    EXEC MoveData.FinalCheck_BuildingStatus @IdaraId=@IdaraId, @ShowDetails=@ShowDetails;

    /* Last seven result sets: original stage summaries. */
    SELECT * FROM #FCAllSummary1;
    SELECT * FROM #FCAllSummary2;
    SELECT * FROM #FCAllSummary3;
    SELECT * FROM #FCAllSummary4;
    SELECT * FROM #FCAllSummary5;
    SELECT * FROM #FCAllSummary6;
    SELECT N'التدقيق النهائي لحالات المباني' AS [اسم التدقيق], @IdaraId AS [الإدارة], [إجمالي المباني], [المؤهلة], [الظاهرة], [دون حالة], [الإجراء 62 المتوقع], [الإجراء 62 الفعلي], [فحوص ناجحة], [فحوص فاشلة], CASE [FinalStatus] WHEN N'PASS' THEN N'ناجح' WHEN N'FAIL' THEN N'فشل' ELSE [FinalStatus] END AS [النتيجة النهائية] FROM #FCAllSummary7;
END;