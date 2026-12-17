-- DRAFT ONLY. Requires Preparation_MeterBillingCompatibility.fragment.sql variables.
-- Place after historical service reconciliation and repeat compatibility gate
-- under shared writer locks. Replace, never duplicate, the current service worker.
-- No deployment before cutoff, tariffs, cancellation, and concurrency are proven.
THROW 51000,N'مسودة إنشاء فاتورة خدمات التبديل؛ لا تنفذ منفردة.',1;
/*
 DECLARE @HSMWriteTodo TABLE(ID BIGINT PRIMARY KEY);
 INSERT @HSMWriteTodo SELECT SwapReadID FROM @HSMOutgoing;
 DECLARE @HSMID BIGINT,@HSMPrep BIGINT,@HSMMeter BIGINT,@HSMHome BIGINT,
 @HSMResident BIGINT,@HSMGeneral BIGINT,@HSMValue BIGINT,@HSMOld BIGINT,
 @HSMBaseline INT,@HSMReadAt DATETIME2(3),@HSMReadID INT,@HSMBillID BIGINT,
 @HSMHomeNo NVARCHAR(50),@HSMFrom DATE,@HSMCharge INT,@HSMService INT;
 WHILE EXISTS(SELECT 1 FROM @HSMWriteTodo)
 BEGIN
 SELECT @HSMID=MIN(ID) FROM @HSMWriteTodo;
 SELECT @HSMPrep=x.PrepID,@HSMMeter=x.MeterID,@HSMHome=x.HomeID,
 @HSMResident=x.ResidentID,@HSMGeneral=x.GeneralNo,@HSMValue=x.NewValue,
 @HSMOld=x.OldValue,@HSMBaseline=x.BaselineID,@HSMReadAt=x.ReadAt,
 @HSMFrom=CASE WHEN p.StartDate>DATEFROMPARTS(YEAR(@Cutoff),MONTH(@Cutoff),1)
 THEN p.StartDate ELSE DATEFROMPARTS(YEAR(@Cutoff),MONTH(@Cutoff),1) END
 FROM @HSMOutgoing x JOIN @Parties p ON p.PrepID=x.PrepID WHERE x.SwapReadID=@HSMID;
 SET @HSMHomeNo=NULL;
 SELECT @HSMHomeNo=b.buildingDetailsNo FROM Housing.BuildingDetails b
 WHERE b.buildingDetailsID=@HSMHome AND b.IdaraId_FK=@Idara AND b.buildingDetailsActive=1;
 IF @HSMHomeNo IS NULL OR @Cutoff<>CONVERT(DATE,GETDATE()) OR @HSMFrom>@Cutoff
 THROW 50001,N'بيانات فترة فاتورة التبديل غير صحيحة.',1;
 -- Fail closed if any same-month claim exists: split/fee reconciliation is separate.
 IF EXISTS(SELECT 1 FROM Housing.Bills b WITH(UPDLOCK,HOLDLOCK)
 WHERE b.meterID=@HSMMeter AND b.BillActive=1
 AND (b.PeriodYear IS NULL OR b.PeriodMonth IS NULL
 OR (b.PeriodYear=YEAR(@Cutoff) AND b.PeriodMonth=MONTH(@Cutoff))
 OR b.BillsToDate>=@HSMFrom))
 THROW 50001,N'توجد فاتورة خدمات متداخلة تحتاج تسوية.',1;
 IF NOT EXISTS(SELECT 1 FROM Housing.HousingSwapMeterRead sr WITH(UPDLOCK,HOLDLOCK)
 WHERE sr.housingSwapMeterReadID=@HSMID AND sr.IdaraID=@Idara AND sr.IsActive=1
 AND sr.approvedAt IS NOT NULL AND sr.approvedBy IS NOT NULL
 AND sr.exitMeterReadID_FK IS NULL AND sr.occupancyMeterReadID_FK IS NULL
 AND sr.baselineMeterReadID_FK=@HSMBaseline AND sr.meterID_FK=@HSMMeter
 AND sr.meterReadValue=@HSMValue AND sr.dateOfRead=@HSMReadAt)
 THROW 50001,N'تغيرت قراءة التبديل المعتمدة.',1;
 -- The normal exit SP uses billPeriodID 1 and read type 3.
 -- Verify this convention on live schema before release.
 INSERT Housing.MeterRead(meterReadTypeID_FK,meterID_FK,billPeriodID_FK,residentInfoID_FK,
 generalNo_FK,buildingDetailsID,buildingDetailsNo,dateOfRead,meterReadValue,
 buildingActionID_FK,meterReadActive,IdaraID_FK,entryData,hostName)
 VALUES(3,@HSMMeter,1,@HSMResident,@HSMGeneral,@HSMHome,@HSMHomeNo,
 @HSMReadAt,@HSMValue,NULL,1,@Idara,@Actor,@Host);
 SET @HSMReadID=CONVERT(INT,SCOPE_IDENTITY());
 IF @HSMReadID IS NULL THROW 50002,N'تعذر تسجيل قراءة الإخلاء المحضرة.',1;

 -- Recalculate using the real inserted read ID, excluding it from the baseline.
 -- The exact existing calculator supplies all ten tariff tiers and taxes.
 SELECT f.* INTO #HSMWriteQuote
 FROM Housing.CalculteElectrictyBills_ByNewReadValue_ForInsert(@HSMMeter,CONVERT(INT,@HSMValue),@HSMReadID) f;
 IF (SELECT COUNT(*) FROM #HSMWriteQuote)<>1 OR NOT EXISTS(
 SELECT 1 FROM #HSMWriteQuote f JOIN @HSMQuote q ON q.SwapReadID=@HSMID
 WHERE f.meterReadID=@HSMBaseline AND f.meterID=@HSMMeter AND f.buildingDetailsID=@HSMHome
 AND f.IdaraId_FK=@Idara AND f.residentInfoID_FK=@HSMResident AND f.generalNo_FK=@HSMGeneral
 AND f.CurrentRead=@HSMValue AND f.LastRead=@HSMOld AND f.ReadDiff=q.ReadDiff
 AND f.BillChargeTypeID_FK=q.ChargeID AND f.PRICE=q.Price AND f.PRICETAX=q.PriceTax
 AND f.meterServicePrice=q.ServicePrice AND f.meterServicePriceTAX=q.ServiceTax AND f.TotalPrice=q.Total)
 THROW 50001,N'تغيرت نتيجة احتساب فاتورة الخدمات.',1;
 SELECT @HSMCharge=BillChargeTypeID_FK,@HSMService=meterServiceTypeID FROM #HSMWriteQuote;
 IF @HSMCharge IS NULL OR @HSMService IS NULL OR NOT EXISTS(SELECT 1 FROM Housing.BillChargeType
 WHERE BillChargeTypeID=@HSMCharge AND MeterServiceTypeID_FK=@HSMService)
 THROW 50001,N'تصنيف مطالبة الخدمة غير صحيح.',1;

 INSERT Housing.Bills(BillChargeTypeID_FK,BillTypeID_FK,PerviosPeriodID,CurrentPeriodID,
 PeriodMonth,PeriodYear,BillsFromDate,BillsToDate,CurrentPeriodTax,meterNo,meterID,meterName_A,meterName_E,
 meterDescription,buildingDetailsNo,buildingUtilityTypeID,buildingDetailsID,meterTypeID,meterServiceTypeID,
 meterReadID,residentInfoID_FK,generalNo_FK,CurrentRead,LastRead,ReadDiff,
 meterSlideMinValue1,meterSlideMaxValue1,SlidePriceFactor1,PriceForSlide1,meterSlideMinValue2,meterSlideMaxValue2,SlidePriceFactor2,PriceForSlide2,meterSlideMinValue3,meterSlideMaxValue3,SlidePriceFactor3,PriceForSlide3,meterSlideMinValue4,meterSlideMaxValue4,SlidePriceFactor4,PriceForSlide4,meterSlideMinValue5,meterSlideMaxValue5,SlidePriceFactor5,PriceForSlide5,meterSlideMinValue6,meterSlideMaxValue6,SlidePriceFactor6,PriceForSlide6,meterSlideMinValue7,meterSlideMaxValue7,SlidePriceFactor7,PriceForSlide7,meterSlideMinValue8,meterSlideMaxValue8,SlidePriceFactor8,PriceForSlide8,meterSlideMinValue9,meterSlideMaxValue9,SlidePriceFactor9,PriceForSlide9,meterSlideMinValue10,meterSlideMaxValue10,SlidePriceFactor10,PriceForSlide10,
 PRICE,PRICETAX,meterServicePrice,meterServicePriceTAX,TotalPrice,BillActive,idaraID_FK,entryDate,entryData,hostName)
 SELECT @HSMCharge,3,f.PerviosPeriodID,1,MONTH(@Cutoff),YEAR(@Cutoff),@HSMFrom,@Cutoff,
 f.CurrentPeriodTax,f.meterNo,f.meterID,f.meterName_A,f.meterName_E,f.meterDescription,
 f.buildingDetailsNo,f.buildingUtilityTypeID,@HSMHome,f.meterTypeID,f.meterServiceTypeID,
 @HSMReadID,@HSMResident,@HSMGeneral,f.CurrentRead,f.LastRead,f.ReadDiff,
 f.meterSlideMinValue1,f.meterSlideMaxValue1,f.SlidePriceFactor1,f.PriceForSlide1,f.meterSlideMinValue2,f.meterSlideMaxValue2,f.SlidePriceFactor2,f.PriceForSlide2,f.meterSlideMinValue3,f.meterSlideMaxValue3,f.SlidePriceFactor3,f.PriceForSlide3,f.meterSlideMinValue4,f.meterSlideMaxValue4,f.SlidePriceFactor4,f.PriceForSlide4,f.meterSlideMinValue5,f.meterSlideMaxValue5,f.SlidePriceFactor5,f.PriceForSlide5,f.meterSlideMinValue6,f.meterSlideMaxValue6,f.SlidePriceFactor6,f.PriceForSlide6,f.meterSlideMinValue7,f.meterSlideMaxValue7,f.SlidePriceFactor7,f.PriceForSlide7,f.meterSlideMinValue8,f.meterSlideMaxValue8,f.SlidePriceFactor8,f.PriceForSlide8,f.meterSlideMinValue9,f.meterSlideMaxValue9,f.SlidePriceFactor9,f.PriceForSlide9,f.meterSlideMinValue10,f.meterSlideMaxValue10,f.SlidePriceFactor10,f.PriceForSlide10,
 f.PRICE,f.PRICETAX,f.meterServicePrice,f.meterServicePriceTAX,f.TotalPrice,1,@Idara,GETDATE(),@Actor,@Host
 FROM #HSMWriteQuote f
 WHERE NOT EXISTS(SELECT 1 FROM Housing.Bills b WITH(UPDLOCK,HOLDLOCK) WHERE b.meterReadID=@HSMReadID AND b.BillActive=1);
 IF @@ROWCOUNT<>1 THROW 50002,N'تعذر إنشاء فاتورة خدمات واحدة للقراءة.',1;
 SET @HSMBillID=CONVERT(BIGINT,SCOPE_IDENTITY());
 INSERT Housing.HousingSwapBillLink(housingSwapFinancialPreparationID_FK,BillsID_FK,LinkRole,IsActive,IdaraID,entryData,hostName)
 VALUES(@HSMPrep,@HSMBillID,2,1,@Idara,@Actor,@Host);
 UPDATE Housing.HousingSwapMeterRead SET exitMeterReadID_FK=@HSMReadID
 WHERE housingSwapMeterReadID=@HSMID AND IsActive=1 AND exitMeterReadID_FK IS NULL AND occupancyMeterReadID_FK IS NULL;
 IF @@ROWCOUNT<>1 THROW 50002,N'تعذر ربط قراءة الإخلاء بالتبديل.',1;
 INSERT dbo.AuditLog(TableName,ActionType,RecordID,PerformedBy,Notes)
 VALUES(N'[Housing].[MeterRead]',N'HOUSINGSWAP_PREPARATION',@HSMReadID,@Actor,N'تسجيل قراءة إخلاء محضرة للتبديل.'),
 (N'[Housing].[Bills]',N'HOUSINGSWAP_PREPARATION',@HSMBillID,@Actor,N'إنشاء فاتورة خدمات مرتبطة بتحضير التبديل.');
 DROP TABLE #HSMWriteQuote;
 DELETE @HSMWriteTodo WHERE ID=@HSMID;
 END;
 -- Keep the new reading and claim unbound to BuildingAction until atomic execution.
 -- No payments modified; only outgoing occupied homes generate claims.
 -- Mandatory remaining gates: exact service-period coverage, tariff uniqueness,
 -- periodic writer compatibility, cancellation restoration, full rollback tests.
*/
