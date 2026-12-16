# مشروع إعادة هندسة الحالة التشغيلية للمباني
Building Operational State Reengineering — SmartFoundation

تاريخ البدء وآخر تحديث: 2026-12-16
الحالة: Phase 0 — IN PROGRESS
النطاق: مهمة مستقلة، وليست إعادة هندسة شاملة للنظام.

## 1. الحوكمة ومصادر الحقيقة
- المرجع الرئيسي للقراءة: [ProgrammingSectionKFMC/SmartFoundation](https://github.com/ProgrammingSectionKFMC/SmartFoundation)، main. تم التحقق من إمكانية قراءة README.md. لا كتابة أو commits أو PRs في مستودع المنظمة ضمن هذه المهمة.
- مستودع التوثيق: samialamri/SmartFoundation، main، داخل Documentation/BuildingOperationalState فقط. لا تعديل للكود في المستودع الشخصي.
- DATACORE الحية هي المرجع النهائي لتعريفات SQL وحالة البيانات؛ عند تعذر الوصول إليها يعتمد SQL Project في مستودع المنظمة مرجعا بديلا للقراءة والتحليل، مع وسم الأدلة SOURCE_SNAPSHOT وعدم ادعاء التطابق مع LIVE أو إثبات البيانات الفعلية؛ عند اختلاف المصدر البرمجي معها، يوثق الاختلاف ولا يفترض التطابق. KFMC مصدر تاريخي لا يعدل.
- المستودع الشخصي Public وقت التحقق. لا تحفظ هنا مخرجات SQL الخام، بيانات شخصية، أسرار، تفاصيل اتصال، أو نسخ التعريفات الحية. تبقى الأدلة التفصيلية في ملفات المستخدم الأصلية، ويقتصر هذا السجل على النطاق والقرارات والملخصات غير الحساسة.
- الملف RESUME_CHECKPOINT.md هو نقطة الاستئناف المختصرة. يحدث الملفان عند كل دفعة مكتملة أو قرار معتمد أو تغيير حالة، قبل الانتقال إلى محادثة أخرى. لا ادعاء بإغلاق مرحلة دون أدلة.

## 2. المشكلة والهدف
تعتمد حالة المبنى الحالية على Housing.V_GetGeneralListForBuilding الذي يعيد تحليل سلاسل تاريخية وقواعد متداخلة للإشغال والتخصيص والإخلاء والتشغيل. ظهر أثر الأداء عند تحميل الشاشة التفاعلية بنطاق إدارة واحدة؛ وقد عولج المسار الحالي بفصل snapshot داخل DL حسب تقرير المستخدم، دون تغيير الفيو. هذا تخفيف للأثر وليس حلا معماريا نهائيا.
الهدف: قراءة حالة حالية موثوقة وقابلة للتوسع إلى 100 ألف مبنى أو أكثر، مع اتساق المعاملات وحماية التاريخ والبيانات المالية ونطاق الإدارة وقابلية الاستعادة والتدقيق.

## 3. ضوابط معمارية ثابتة
ASP.NET Core MVC .NET 8، SQL Server، Dapper؛ القراءة عبر MastersServies وdbo.Masters_DataLoad وPage DL، والكتابة عبر dbo.Masters_CRUD وPage SP. لا EF أو Repository أو REST كبديل دون طلب صريح.
يمنع تعديل SQL الحي أو KFMC أو MVC أو SQL Project أو الفهارس أو قواعد العمل دون موافقة مستقلة. لا NOLOCK أو رفع Timeout كبديل عن التشخيص؛ لا تعطيل قيود أو حذف تاريخ أو استخدام معرفات ثابتة لتصحيح البيانات. تستبعد نسخ الإجراءات المؤرخة من الاعتماد التشغيلي فقط دون حذف. كل استعلام تشخيصي يسبق بعبارة «قراءة فقط ولا يغير شيء». تراعى Unicode في الرسائل العربية.

## 4. فرضيات الدراسة (ليست قرارات تصميم)
- الفصل المفاهيمي بين Operational State وOccupancy State وAllocation State، دون افتراض أن LastActionTypeID يكفي لكل منها.
- قد ينتهي الإشغال الفعلي وتبقى إجراءات المستفيد الإدارية جارية؛ لا يعيد إجراء إداري لاحق حالة المبنى إلى الخلف.
- التخصيص لا يعني إشغالا فعليا، والشغور لا يعني الجاهزية. تحمى الصيانة والحجوزات الصحيحة والإشغال القائم من التحرير الخاطئ.
- تدرس قواعد مهلة الإخلاء، التسليم، الرفض والإلغاء وإعادة التخصيص والتبديل، ونطاق الإدارة والتزامن، وجميع أنواع الإجراءات الفعلية.
- تدرس الاستفادة من AssignPeriod وAssignPeriodMember وAssignPeriodAllocation دون تكرار مصدر الحقيقة أو افتراض اكتمال تغطيتها.
- تدرس بدائل تحسين الفيو، تقسيمه، Current State Table، Materialized Read Model، Transactional/Event-Driven Projection، State Machine، Snapshot، Hybrid. لا اعتماد لجدول جديد أو اختيار بديل قبل Phase 1 وPhase 2.
- عند اختيار حل لاحقا، يحدد مصدر الحقيقة وحدود المعاملة والمفاتيح والقيود والتزامن والتدقيق وIdempotency وإعادة البناء والمطابقة والاستعادة والتوافق.

## 5. خطة المراحل وبوابات الاعتماد
| المرحلة | المخرجات والبوابة | الحالة |
|---|---|---|
| 0 Discovery & Baseline | جرد التعريفات والعلاقات والمستهلكين والكتاب والبيانات والتعارضات والترحيل والوظائف الخارجية وMVC | IN PROGRESS |
| 1 Business State Model | State Transition Matrix وحالات التزامن والتعارض واعتماد قواعد العمل مع المستخدم | OPEN |
| 2 Architecture & Technical Design | مقارنة البدائل وتصميم البيانات والمعاملات والأمن والاستعادة واعتماد التصميم | OPEN |
| 3 Parallel Implementation | بناء مواز بعد إذن التنفيذ ومقارنة الفيو والحالة الجديدة والحالة المتوقعة دون استبدال الإنتاج | OPEN |
| 4 Full Validation | تحقق كل المباني والسيناريوهات والتزامن وrollback والترحيل وعزل الإدارات وسلامة المالية | OPEN |
| 5 Performance & Scalability | قياسات واقعية في بيئة معزولة عند 2,660 / 10k / 25k / 50k / 100k؛ CPU/IO/plans/TempDB/locking/rebuild | OPEN |
| 6 Controlled Migration | backup وbackfill ومطابقة وrollback وتوافق المستهلكين وانتقال معتمد صراحة | OPEN |
| 7 Documentation & Closure | توثيق التصميم والأدلة والاختبارات والقرارات ومزامنة SQL Project بعد الموافقة | OPEN |

## 6. Phase 0 — سجل الدفعات
### P0-01 — الجرد الأولي
الحالة: جرد أولي مستلم؛ كان PARTIAL PASS بسبب اقتطاع التعريفات عند التصدير.
المصدر: Phase0_01_Discovery_Baseline_ReadOnly.rpt (ملف المستخدم؛ غير مرفوع للمستودع).
تم جرد الكائنات الأساسية والأعمدة والفهارس والمفاتيح والقيود والتبعيات الأولية والبحث النصي ومرشحي MoveData وTriggers. كشف الجرد أن نطاق التأثير يتجاوز Dashboard إلى التخصيص والتسكين والإخلاء والعدادات والمالية والصيانة والترحيل. اكتشفت علاقات تبديل السكن ونموذج AssignPeriod؛ لا يثبت وجودها اكتمال المسارات التشغيلية. البحث النصي والتبعيات المسجلة مرشحان للتحليل وليس إثباتا لحصر كل الكتاب أو Dynamic SQL.
لا اعتماد لإضافة فهارس أو تعديل تعريفات في هذه المرحلة.
### P0-01A — استعادة التعريفات
الحالة: PASS (سلامة الاستخراج).
المصدر: P0_01A_Definition_Recovery_ReadOnly.rpt (ملف المستخدم؛ غير مرفوع للمستودع).
تم فعليا إعادة تجميع HEX بالترتيب وفحص تطابق عدد الأجزاء وحجم البايتات وSHA-256 لكل تعريف. أربعة من أربعة تعريفات مطابقة، 580 جزءا من 580، دون فقد.
الكائنات: Housing.V_GetGeneralListForBuilding، Housing.V_WaitingList، Housing.V_Occupant، Housing.fn_BuildingAction_ChainToRoot.
سلامة الاستعادة لا تعني صحة القواعد أو توافق SQL Project ولا اكتمال تعريفات جميع SPs التابعة.
### P0-02 — تحليل قواعد الفيو ومسارات القراءة والكتابة
الحالة: IN PROGRESS — P0-02A static analysis and live manifest completed; P0-02B pending.
ابدأ بتحليل التعريفات الأربعة المستعادة، حصر مصادر الحالة والأولوية والفروع والاستثناءات، ثم استخراج تعريفات SPs التشغيلية المرتبطة بالقراءة والكتابة على دفعات قابلة للتحقق. ميز بين الأدلة الحية ومصدر المنظمة والتفسير. افحص Dynamic SQL وMasters gateways والتبديل والصيانة والتخصيص والإخلاء؛ لا تغييرات.
### P0-03 — البيانات الفعلية
الحالة: PENDING. حصر الأهلية والحالات حسب الإدارة، سلاسل غير محسومة، التكرار والتعارض والتاريخ الموروث دون تعديل.
### P0-04 — المستهلكون وخط الأساس
الحالة: PENDING. MVC والتقارير وDashboard وJobs وTriggers والعمليات الخارجية ومسارات MoveData، ومراجعة التغطية واعتماد baseline.

## 7. بوابات إغلاق Phase 0
- [x] استعادة التعريفات الحية الأربعة الأساسية والتحقق من سلامتها.
- [x] جرد أولي للأعمدة والفهارس والعلاقات والقيود.
- [ ] تحليل التعريفات وقواعد الأولوية والقرارات الفعلية.
- [ ] حصر وتصنيف المستهلكين والكتاب المباشرين وغير المباشرين، بما في ذلك Dynamic SQL.
- [ ] حصر تعريفات الإجراءات التشغيلية ومسارات الترحيل والتبديل والصيانة والمالية المتأثرة.
- [ ] تدقيق جميع المباني والحالات والتعارضات والنطاق الإداري.
- [ ] تدقيق MVC والتقارير وDashboards وSQL Jobs والعمليات الخارجية.
- [ ] اعتماد خط الأساس مع المستخدم قبل Phase 1.

## 8. سجل القرارات
| ID | القرار | الحالة |
|---|---|---|
| GOV-001 | مستودع المنظمة مرجع قراءة فقط؛ الشخصي توثيق المهمة فقط | ADOPTED |
| GOV-002 | DATACORE الحية مرجع SQL النهائي؛ لا تعديل دون إذن | ADOPTED |
| GOV-003 | لا تنفيذ أو تغيير تصميم قبل بوابات الاعتماد | ADOPTED |
| GOV-004 | تحديث سجل تفصيلي ونقطة استئناف بعد كل دفعة أو قرار | ADOPTED |
| ARCH-001 | فصل الحالات الثلاث كموضوع دراسة | PROPOSED |
| ARCH-002 | اختيار آلية الحالة الحالية | NOT DECIDED |

## 9. الحالة الحالية
لا تغييرات إنتاجية أو تعديل كود ضمن مهمة إعادة الهندسة. حل الأداء السابق خارج نطاق التنفيذ المعماري الجديد. Phase 0 مفتوحة، P0-01A ناجحة، P0-02 قيد العمل؛ P0-02A تحليل ثابت وmanifest حي مكتملان؛ P0-02B معلق. لا يوجد تصميم معتمد ولا تنفيذ مواز ولا إغلاق للمشروع.

## 10. تحديث P0-02A — 2026-12-16
- GOV-005 (ADOPTED): عند غياب النسخة الحية نرجع إلى SQL Project في مستودع المنظمة فقط؛ نميز SOURCE_SNAPSHOT وLIVE ولا نستخدم المستودع الشخصي مرجعا للكود. لا تكتب في مستودع المنظمة.
- LIVE_EXPORT: أعيد التحقق من 4/4 تعريفات و580/580 أجزاء HEX وبصماتها، وقرئت كاملة. لا حاجة لإعادة P0-01A.
- SOURCE_SNAPSHOT: تم فتح SmartFoundation.Database.sqlproj والتعريفات الأربعة المقابلة وقراءة 9 إجراءات مخزنة من main في مستودع المنظمة: HousingHandoverSP, HousingExitSP, HousingResidentSP, AssignSP, AssignStatusSP, OtherWaitingListSP, HousingSwapRequestSP, HousingSwapApprovalSP, BuildingDetailsSP. الفحص الأولي لا يعني اكتمال حصر الفروع أو التطابق الحي.
- الفيو يجمع أهلية المبنى وسلاسل الإشغال والتشغيل والتخصيص ومهلة الإخلاء والاحتياط لاشتقاق إجراء عرض واحد. V_Occupant مشتق من V_WaitingList. يوجد اختلاف في معايير الترتيب بين المسارات.
- DISC-01..08 (OPEN): أولوية التخصيص على القرار؛ نطاق الإدارة في الاحتياط؛ اختلاف ترتيب التاريخ والمعرف؛ حدود عمق السلسلة؛ عدم إظهار تصنيف المراجعة؛ حسم التخصيصات المتعددة؛ تغطية البيانات الموروثة؛ مطابقة حالة الإشغال بين المصادر. هذه ملاحظات ثابتة من الكود ومخاطر تحتاج قياسا وليست أخطاء بيانات مثبتة.
- إجراءات التخصيص والتسليم والإخلاء والتسكين تستخدم ضوابط معاملات وتزامن، وتوجد قواعد منفصلة لتحرير المبنى وأهلية المستفيد. نموذج انتقالات التسليم قابل للتهيئة حسب الإدارة والصلاحية؛ يجب جرده قبل وضع مصفوفة الحالات. مسارات التبديل والقوائم الجانبية وتعديل بيانات المبنى مرشحة للدراسة التفصيلية.
- P0-02A-LIVE: إعداد P0_02A_Live_Manifest_ReadOnly.sql محليا لاستخراج بصمات التعريفات لـ16 كائنا وجرد قواعد الانتقال الفعالة (لا تصدير لتعريفات أو بيانات مستفيدين ولا تشغيل الفيو). لم ينفذ على DATACORE بعد. تحفظ نتائج الملف خارج المستودع العام. إذا تعذر الوصول للحية نستمر من نسخة المنظمة مع إبقاء التحقق الحي معلقا.
- NEXT: قراءة manifest عند توفره، وتصنيف مسارات الكتابة المباشرة وغير المباشرة بما فيها Masters gateways وMoveData؛ لا انتقال إلى Phase 1 ولا تعديل إنتاجي.

## 11. تحديث P0-02A-LIVE — 2026-12-16
- GOV-006: يمكن الاستمرار من نسخة احتياطية مستعادة مصرح بها من DATACORE؛ تميز الأدلة LIVE / RESTORED_SNAPSHOT / SOURCE_SNAPSHOT، ويثبت تاريخ النسخة والاستعادة قبل اعتمادها. لا نقل لنسخة تشغيلية أو بيانات حساسة خارج بيئة العمل إلا وفق تصريح وسياسة الجهة، ويفضل بيانات منزوعة الهوية. لا تحفظ النسخ أو النتائج الخام في المستودع العام.
- LIVE MANIFEST: PASS (availability only). 16/16 definitions AVAILABLE؛ علامة MANIFEST_COMPLETE موجودة. أعيد حساب SHA-256 من أجزاء HEX الأصلية للأربعة الأساسية وطابقت 4/4 بصمات manifest الجديدة حرفيا. لا يلزم إعادة استخراجها. لم تثبت مطابقة الإجراءات الـ12 الأخرى لملفات SQL Project. اختلاف حجم النص الخام ليس وحده دليلا على اختلاف منطق العمل؛ قد يكون تنسيقا أو اختلاف سطر/تعريف.
- LIVE TRANSITION CATALOG: 16 قاعدة نشطة، كلها عامة دون إدارة محددة، ولا تكرار ضمن مفاتيح التجميع المعروضة. تبين أن جدول انتقالات التسليم لا يغطي بالضرورة كل دورة المبنى؛ بعض الانتقالات قد تنفذ بمسارات أخرى. لا تصحيح تلقائي لانتقال غائب. راجع التباين بين القواعد الفعلية والفروع الخاصة بالتسليم في SOURCE_SNAPSHOT، خصوصا الانتقال بعد الإخلاء ووجود حالة مصدر لا تظهر لها قاعدة دخول ضمن الكتالوج.
- SOURCE_SNAPSHOT: فحص ثلاثة Masters gateways. Masters_CRUD يتضمن استدعاءات للمسارات التسعة محل التدقيق؛ Masters_DataLoad يستدعي Dashboard DL. Masters_ExtraDataLoad يحتاج فحصا مستقلا أوسع. لا ادعاء بتغطية كل الطرق أو مطابقة النسخة الحية. فحص sqlproj كشف مجموعة MoveData للتجهيز والترحيل والتحقق وإعادة الضبط؛ لا تنفيذ لها.
- P0-02B: تجهيز ملف محلي P0_02B_Writer_Inventory_ReadOnly.sql لجرد المرشحين والروابط وأدلة is_updated/is_selected من SQL metadata مع حفظ أخطاء الربط وعدم تصنيف Dynamic SQL أو التعريفات غير المتاحة كقراءة فقط. لم ينفذ بعد. لا تشغيل لإجراءات العمل أو الفيو أو تعديل دائم؛ المتغيرات الجدولية للجلسة فقط. فحص metadata قد يستهلك موارد مؤقتة. النسخ المؤرخة تظهر للجرد دون اعتماد تشغيلي.
- NEXT: استلام نتائج P0-02B؛ تصنيف الكتاب والمسارات غير المباشرة، ثم تدقيق تعريفات المسارات ذات الأولوية من LIVE عند الحاجة أو من مصدر المنظمة عند تعذر الوصول. Phase 0 مفتوحة.

## 12. P0-02B — تشخيص تكلفة الجرد وتغيير طريقة العمل (2026-12-16)
- محاولة الجرد المتقدم ثم الجرد النصي المخفف تجاوزتا الزمن المقبول. عينة DMV من المستخدم أثبتت أن العبء في INSERT @Candidate: CPU-bound، عشرات الملايين من logical reads، دون blocking أو physical reads في العينة. لا يثبت ذلك عيبا في الفيو الإنتاجي. لا توجد خطة تنفيذ محفوظة لتحديد العامل الداخلي الأكثر تكلفة. طلب إلغاء الاستعلام ولم يؤكد الإلغاء بعد.
- قرار إجرائي: إيقاف P0-02B وP0-02B1 كاستعلامات جرد شامل على DATACORE. لا إعادة تشغيلهما. استكمال التصنيف خارج SQL Server من تقرير P0-01 الموجود وملفات SQL في مستودع المنظمة، واستخدام استعلامات حية محددة فقط عند وجود حاجة مثبتة. لا تعديل على الإنتاج.
- أعيد تحليل القسم 10 من التقرير الأصلي محليا: 177 كائنا مرشحا، منها 110 SPs. من الإجراءات المخزنة 55 تجمع بين MentionsAction وMentionsDMLKeyword؛ أحدها نسخة مؤرخة مرشحة للاستبعاد، فيبقى 54 مرشحا أوليا (29 Housing، 23 MoveData، 2 dbo). هذه مؤشرات نصية وليست إثبات كتابة، ولا تستبعد كتاب الجداول الأخرى أو المسارات غير المباشرة أو Dynamic SQL. جميع المرشحين الآخرين يبقون ضمن نطاق الاكتشاف.
- SOURCE_SNAPSHOT: تمت مراجعة إضافية لإجراءات HousingExtendSP وWaitingListSP وWaitingListMoveListSP، وظهرت عمليات INSERT/UPDATE صريحة على BuildingAction. SyncAssignPeriodHistory يحتوي INSERT على AssignPeriodMember وAssignPeriodAllocation. MoveData.usp_MigrateBuildingActions وusp_FinalizeVacantBuildingActions وusp_MigrateLegacyAssignments تحتوي كتابة مباشرة على BuildingAction. فحص أولي لـ usp_ResetMigrationData وusp_RegisterLegacyOpenExitCycles وusp_MigrateOccupantCustodyActions لا يكفي لتصنيفها النهائي؛ يجب تحليل SQL الديناميكي والاستدعاءات. لا إثبات لمطابقة المصدر مع LIVE في هذه الدفعة.
- P0-02B-OFFLINE = IN PROGRESS. التالي: إكمال تصنيف الإجراءات من التقرير السابق ومصدر المنظمة، فصل القراء والكتاب والتوجيه والعمليات التاريخية، وتحديد أقل قدر من التعريفات الحية اللازمة. لا طلب استعلام شامل جديد ولا انتقال إلى Phase 1.

## 13. P0-02B-OFFLINE — دفعة تصنيف المرشحين (2026-12-16)
الحالة: FIRST-PASS COMPLETE على قائمة 54 مرشحا نصيا غير مؤرخ؛ P0-02B الكلية IN PROGRESS. جميع الاستنتاجات الجديدة هنا SOURCE_SNAPSHOT؛ لم يتم تشغيل أي SQL حي أو تغيير كود المنظمة.
- أُعيد فتح تقرير P0-01 محليا للتحقق من قائمة 177 مرشحا. تم استكمال المرور الأولي على المرشحين الـ54 من الدفعات السابقة والحالية (29 Housing، 23 MoveData، 2 dbo)، مع إبقاء النسخة المؤرخة خارج الاعتماد التشغيلي. هذه ليست قائمة كاملة لكل كتاب الحالة. البحث النصي/regex لا يثبت عدم الكتابة أو اكتمال فحص الفروع والأسماء المستعارة والاستدعاءات؛ لا تغلق P0-02B بعد.
- أدلة كتابة إضافية مؤكدة من ملفات المصدر: FinancialAuditForExtendAndEvictionsSP (INSERT BuildingAction في مساري التدقيق)، MeterReadForOccubentAndExitSP (INSERT فعلي في مسار اعتماد مرحلة القراءة)، HousingHistoricalResidentSP (INSERT BuildingAction وAssignPeriod، وإدارة الإشغال التاريخي والإلغاء)، WaitingListByResidentSP (INSERT/UPDATE BuildingAction).
- MoveData.usp_MigrateBuildings يكتب BuildingDetails وBuildingSpace؛ usp_MigrateAll منسق يستدعي إجراءات الترحيل؛ usp_RegisterLegacyOpenExitCycles يكتب ExitFinancialProcessingCycle؛ usp_MigrateOccupantCustodyActions يكتب OccupantCustodyAction. لا تصنف الأخيرين ككتابة مباشرة على BuildingAction. usp_ResetMigrationData يحذف مباشرة BuildingAction وBuildingDetails وAssignPeriod وAssignPeriodMember وAssignPeriodAllocation وBuildingSpace ضمن مسار Reset؛ يجب أن يدخل ضمن تصميم إعادة البناء المستقبلي. لا تشغيل أو تعديل لهذه الإجراءات.
- HousingSwapRequestSP وHousingSwapApprovalSP: ثبت في نسخة المصدر تعديل HousingSwapRequest وتسجيل التاريخ والتدقيق، ولم يظهر DML مباشر على BuildingAction في الفحص الأولي؛ يظل مسار التنفيذ الفعلي للتبديل والتبعيات غير المباشرة مطلوبا. لا افتراض أن الاعتماد ينقل الإشغال.
- Housing.BuildingDetailsSP ينشئ ويعدل ويعطل BuildingDetails. توسيع نطاق الجرد: BuildingTypeSP وBuildingUtilityTypeSP وBuildingClassSP تكتب جداولها المرجعية، وBuildingSpacesSP يكتب BuildingSpace الذي يدخل في ضوابط أهلية التخصيص. لا يقتصر نطاق الكتابة على BuildingAction.
- مصادر الفيو من نسخة المنظمة: BuildingDetails, BuildingType, BuildingUtilityType, MilitaryLocation, MilitaryAreaCity, MilitaryArea, BuildingClass, BuildingAction, AssignPeriodMember, AssignPeriodAllocation, BuildingActionType, fn_BuildingAction_ChainToRoot. يجب التمييز بين تغيير الأهلية/وصف المبنى وتغيير الحالة التشغيلية نفسها. الفيو الحي مرجع SQL النهائي.
- إجراءات AllMeterReadSP وExitMeterBillProrationSP وFinancialAuditForUserSP وGenerateExitRentBillsForRequest وGenerateExitServiceBillsForRequest وGenerateHistoricalServiceBillsForExitRequest وManageExitRentExemptionClosure وRentExemptionSP وإجراءات تصنيف/ربط السدادات: لم يظهر DML صريح مباشر على جداول الحالة المستهدفة في المسح الأولي؛ لا اعتماد بأنها read-only (تكتب المالية، وقد تستدعي إجراءات أخرى). RentExemptionDL وWaitingListByResidentDL وDashboard DL مرشحون للاستهلاك، وتظل تبعياتهم غير المباشرة قيد التحقق.
- FinalCheck_* وusp_FinalValidateMigrationForEveryResident وusp_ValidateMigration مرشحو التحقق؛ بعضهم يكتب نتائج مؤقتة/أسماء مستعارة، ولا يوجد إثبات نهائي بأنها خالية من الكتابة الدائمة. إجراءات ترحيل السدادات والفواتير والعدادات والمستفيدين والفئات تراجع حسب تأثيرها على أهلية الحالة وعلاقاتها، لا بمجرد وجود كلمة BuildingAction.
- تصنيف التحليل: State Writer / State Consumer / Financial Consumer / Orchestrator / Migration Writer، مع فصل كاتب البيانات المرجعية والكتابة المساندة. لا اعتماد لمصفوفة الانتقالات أو تصميم الجدول.
- NEXT P0-02B-COVERAGE: توسيع الجرد من كل مصادر الحالة الفعلية وجداول الأهلية والمرجعيات، فحص بقية 56 SP خارج مجموعة المرشحين الـ54 (مع إبقاء النسخة المؤرخة مستبعدة)، تتبع SQL غير المباشر وalias DML وgateways وكتابة التطبيق/Triggers/Jobs. ترتيب طلبات التحقق الحي المحددة عند الحاجة فقط. لا إعادة لاستعلامي الجرد المكلفين. P0-03 وP0-04 مفتوحتان.

## 14. P0-02B-COVERAGE — نتائج الجرد الحي المكتمل (2026-12-16)
- وصل تقرير P0-02B1 إلى FAST_INVENTORY_COMPLETE بعد المحاولة المكلفة التي سبق تشخيصها. سياق الالتقاط المبلغ عنه: DATACORE، 2026-12-16 10:53:42 +03:00. لا إعادة تشغيل لهذا الاستعلام. نتيجة الاكتمال لا تعني أن أداءه مقبول.
- تم تحليل الملفين المرفقين محليا (03_CANDIDATES و06_MODULE_EDGES) باستخدام قراءة TSV وحساب رسم التبعيات الموجه؛ تطابقت الأعداد مع الملخص الحي. 10/10 أهداف موجودة، 179 مرشحا فريدا (110 P، 40 V، 18 FN، 10 IF، 1 TR)، 6 نسخ مؤرخة (5 Views و1 SP)، 173 غير مؤرخ، 179/179 تعريف متاح، 129 MetadataHit، 172 TextHit، 20 LexicalDMLHint، 28 DynamicHint، 11 يحمل المؤشرين معا. 295 رابطا فريدا بين 136 كائنا، و43 مرشحا خارج شبكة الروابط المرفقة. عدم ظهور رابط لا يثبت عدم وجود تبعية.
- التبعيات المباشرة / غير المباشرة فقط من الرسم المرفق: V_GetGeneralListForBuilding = 27/4؛ V_WaitingList = 44/14؛ V_Occupant = 23/5؛ fn_BuildingAction_ChainToRoot = 24/53؛ SyncAssignPeriodHistory = 3/2. اتحاد مستهلكي المكونات الأربعة الأولى، باستثناء المكونات الأربعة نفسها، 74 كائنا (65 SP و9 Views)، منها 7 Views مرشحة تجريبية لا يظهر لها مستهلك وارد في هذه الشبكة. لا تفترض أن التجريبية إنتاجية أو آمنة للحذف. جميع الأرقام تخص الجرد المرفق ولا تشمل كل SQL الديناميكي أو المستهلكين الخارجيين.
- Gateway edges: Masters_CRUD=24 (23 إلى SP وواحد إلى V_MoveWaitingList)، Masters_DataLoad=27، Masters_ExtraDataLoad=4. تشمل علاقات قراءة واستدعاء؛ ليست جميعها عمليات كتابة. ثبتت علاقة AssignSP وAssignStatusSP وMoveData.usp_MigrateLegacyAssignments مع SyncAssignPeriodHistory؛ يستلزم ذلك تغطية تاريخ التخصيص ومسار الترحيل. تبعية V_Occupant على V_WaitingList مثبتة.
- LexicalDMLHint ليس اختبار كتابة: 13 Housing و7 MoveData. ثبت من SOURCE_SNAPSHOT وجود كتابة BuildingAction في FinancialAuditForExtendAndEvictionsSP وHousingExtendSP وOtherWaitingListSP وWaitingListByResidentSP وWaitingListSP رغم أن علامتها الحية صفر. لا يدعى تطابق تعريفاتها مع LIVE. كما أن نمط البحث السابق بلا حد نهاية لاسم الجدول يلتقط BuildingDetailsMeterServices عند البحث عن BuildingDetails؛ لا يصنف ذلك كتابة على BuildingDetails. DynamicHint ليس إثبات Dynamic SQL، إذ يشمل EXEC @return = sys.sp_getapplock ونحوه (مثال AssignSP في المصدر).
- مراجعة إضافية SOURCE_SNAPSHOT: MetersSP يكتب Meter/MeterRead/MeterForBuilding وBuildingDetailsMeterServices وBills وجداول أسعار وخدمات؛ تحقق من alias m وmr. usp_MigrateBuildingFixedServices يكتب BuildingDetailsMeterServices ويحدث Bills بواسطة alias bill. usp_PrepareOperationalBilling يضيف روابط الخدمات ويعدل BuildingSpaceStartDate بواسطة alias t على BuildingSpace، لذلك يؤثر على أهلية تخصيص المباني ولا يصنف مجرد قارئ مالي. Maintenance.BuildingMaintenanceRequestSP يكتب طلب الصيانة وإجراءاته وAuditLog؛ لم يظهر DML مباشر على جداول الحالة المستهدفة في فحص المصدر. MoveData.FinalCheck_All يستدعي سبعة إجراءات تحقق، ولا يصنف ككاتب مباشر بناء على ذلك وحده.
- لا تعديل إنتاجي أو تشغيل SQL في هذه الدفعة. P0-02B1 RESULT ACQUIRED / PASS (اكتمال الملف فقط؛ PERFORMANCE NOT ACCEPTABLE). P0-02B-COVERAGE = IN PROGRESS. لا اعتماد للحصر النهائي بعد.
- NEXT: استكمال مراجعة المجموعة غير المؤرخة ذات DynamicHint (28) وحسم التبعية/الكتابة بالأسماء المستعارة وEXEC return status، ثم مراجعة بقية مسارات الجداول المرجعية وMVC/Triggers/Jobs. استخدم هذه القائمة الحية لتوجيه المصدر، ولا تستخرج جردًا شاملا مجددا. لا انتقال إلى P0-03 حتى تثبيت المسارات الحرجة أو توثيق حدود التغطية بوضوح.

## 15. GOV-007 — أولوية تحسين الفيو والمحافظة على النتائج (2026-12-16)
اعتماد المستخدم: الهدف الأساسي تحسين أداء Housing.V_GetGeneralListForBuilding دون الإخلال بنتائجه. لا إعادة هندسة واسعة أو تغيير قواعد العمل ضمن تحسين الأداء. أي فرق وظيفي يحتاج قرارا مستقلا. بوابة القبول: تطابق جميع الأعمدة وأنواعها وترتيبها وNULL وتعدد الصفوف وجميع قيم النتائج على نفس لقطة البيانات، بما يشمل LastActionID وLastActionTypeID ونطاق الإدارة؛ ثم قياس CPU وIO والمدة وخطط التنفيذ على نفس الظروف. لا تكفي مقارنة العدد أو hash وحده. تحفظ الحالات الحالية حتى إن بدت مشتبهة، وتوثق منفصلة.
SOURCE_SNAPSHOT: تمت قراءة تعريف الفيو في المنظمة (blob 350cbfd834cab91aa10d89a9a8fde422c684398c). توجد سبع نسخ مرشحة سابقة، ويظهر أن التعريف الحالي يتضمن تحسينات V6/V7 سابقة (TOP(1) seeks ودمج release gates). مواضع الدراسة المحددة: تكرار EligibleBuildings في عدة CTEs، LastOp مستخدم مرتين، سلسلتان recursive بحد 32، وOUTER APPLY الاحتياطي مع استدعاء ChainToRoot. هذه فرضيات تكلفة وليست إثباتا لخطة التنفيذ. الحفاظ على ترتيب COALESCE وشروط الربط والفرز والأهلية الزمنية دون تغيير. NEXT: تحليل المرشحين السابقين وخطط التنفيذ وعقد المخرجات قبل اقتراح تحسين مواز في بيئة اختبار؛ مراجعة DynamicHint المتبقية حسب تأثيرها على عقد الفيو، دون توسع غير ضروري. لا تعديل على الإنتاج أو المنظمة. P0-02B-COVERAGE مفتوحة.

## 16. Baseline actual execution plan — 2026-12-16
- GOV-007 clarification: current production view is the final result of V1–V7; do not repeat earlier versions. Preserve all 35 output columns, values, NULLs, multiplicity and business rules. Performance only; no production changes.
- LIVE evidence: SELECT * FROM Housing.V_GetGeneralListForBuilding OPTION(RECOMPILE); messages execution CPU 2312 ms, elapsed 2330 ms; compile CPU 531 ms, elapsed 541 ms. Actual SQLPLAN QueryTimeStats CPU/elapsed 2394 ms; root actual rows 2660; 306 RelOp nodes. Separate counters are not identical measurement scopes. No raw plan or business rows published.
- CONFIRMED HOTSPOT: Node 241, OperationalFlow anchor alias a, IX_BuildingAction_Waiting, actual CPU 1736 ms (~72.5% of plan total), 1922 executions, 4745418 rows read, 1919 output rows, 124930 logical reads, 0 physical reads. Seek uses action types 38/40/45, active and department; resident/building matching is residual. Allocation action ID matching is deferred to Node 245 (AssignPeriodAllocation_Member). Node 240 reads 1922 allocation action candidates; Node 245 returns 53 rows. Both assignment tables contain 53 rows per plan. Node 246 confirmation lookup reads 101866 rows across 53 executions. Node 213 spool replays 53 rows over 2660 executions (140980 total); its inclusive CPU overlaps child operators, do not sum CPU across subtree. One sort spill warning and cardinality conversion warnings exist; not the primary proven bottleneck.
- Candidate hypothesis: anchor OperationalFlow from recorded member/allocation IDs and seek BuildingAction by PK; keep all original joins, predicates, CASE, recursion, depth and precedence. Test alternative join shapes or narrowly targeted access paths on isolated restored database only. SQL textual join order alone does not guarantee physical join order. No approved index/hint or implementation yet.
- NEXT: prepare equivalent candidate for isolated testing with exact all-column/multiset comparison and actual plans; test current scope before scaling 10k/25k/50k/100k. No further expensive live inventory. P0 discovery remains open; do not claim performance targets achieved.

## 17. P0-02C Candidate A — prepared, not executed
تم إعداد ملف اختبار محلي P0_02C_CandidateA_Isolated_Benchmark.sql من تعريف LIVE المستعاد والمتحقق ببصمة SHA-256. التغيير المنطقي الوحيد في الاستعلام المرشح هو تجربة FORCESEEK على PK_BuildingAction(buildingActionID) للاسم المستعار a في anchor الخاص بـOperationalFlow. لا تغيير للشروط أو ترتيب الأولويات أو إنشاء فهرس أو View دائم. الملف يمنع التنفيذ على DATACORE ويشترط اسم DATACORE...TEST... وتأكيد المستخدم لعزل النسخة وعدم وجود كتاب متزامنين، ويتحقق من بصمة الفيو والفهرس. SELECT INTO لجدولين مؤقتين مع OPTION(RECOMPILE) للمرجع والمرشح، ومقارنة metadata والمفاتيح والقيم الثنائية وأطوالها في الاتجاهين؛ إذا ظهرت مفاتيح مكررة يتوقف القبول للمراجعة. القياس SELECT INTO وليس مطابقا تماما لقياس SELECT السابق، لذا تقارن العينتان الجديدتان معا. لا يدعى ثبات النتائج عبر تغير البيانات أو حدود GETDATE؛ الاختبار في نسخة معزولة فقط. FORCESEEK فرضية قد تفشل في توليد خطة أو قد لا تحسن الأداء. لم ينفذ SQL ولم يعتمد أي hint إنتاجي. NEXT: استعادة نسخة اختبار مصرح بها، تنفيذ الملف، إرفاق ملخص النتائج وMessages وActual SQLPLAN دون نشر بيانات خام. P0-02C PREPARED / TEST PENDING.

## 18. Candidate A — current snapshot equivalence result (2026-12-16)
User supplied BENCHMARK_COMPLETE with capture context DATACORE. BaselineRows=2660, CandidateRows=2660, SchemaDifferences=0, BaselineDuplicateKeys=0, CandidateDuplicateKeys=0, BaselineOnly=0, CandidateOnly=0, PASS_CURRENT_SNAPSHOT. Functional comparison PASS for reported snapshot only; not proof for all future data. Environment isolation NOT VERIFIED: database name DATACORE conflicts with intended DATACORE...TEST... guard; exact executed script and any guard changes not verified. No claim of permanent changes or lack thereof from result alone. Do not rerun or modify production. Performance evidence for Candidate A not yet received: request existing Messages and actual SQLPLAN for baseline and candidate without rerunning. No approval of FORCESEEK or production deployment. P0-02C equivalence reported PASS; performance and environment verification PENDING; scalability PENDING.

## 19. Candidate A — performance benchmark received (2026-12-16)
- Reported repeat equivalence PASS_CURRENT_SNAPSHOT: 2660 rows each, zero schema differences, duplicate keys and bidirectional differences. Context DATACORE; isolation remains unverified. Do not rerun on production.
- Matched SELECT INTO benchmark: execution CPU 2422 -> 812 ms (-66.5%); elapsed 2489 -> 815 ms (-67.3%); compile elapsed 569 -> 788 ms; combined elapsed 3058 -> 1603 ms. BuildingAction logical reads 195250 -> 70479 (-63.9%); Worktable 184318 -> 178893 (-2.9%); total listed logical reads 528816 -> 408351 (-22.8%).
- Actual SQLPLAN inspected locally: baseline 307 operators, plan CPU 2390 ms; candidate 310 operators, plan CPU 745 ms. Baseline Node 242 alias a IX_BuildingAction_Waiting CPU 1726 ms, 4747340 rows read, 1922 executions; candidate no comparable expensive seek. Confirmation alias still reads 101866 rows / 53 executions (candidate Node 250 CPU 37 ms). Sort spills remain; candidate has two spill warnings. No raw plan uploaded.
- Candidate A PERFORMANCE PASS for reported current benchmark; not approved for production or scale. NEXT: isolated test Candidate B targeting confirmation lookup by exact PK, retaining LEFT JOIN semantics, compare against A and original; investigate repeated Worktable and eligible-building work only if measured. No production changes authorized. Full scale and regression pending.

## 20. Candidate B — isolated benchmark prepared (2026-12-16)
Prepared local P0_02D_CandidateB_Isolated_Benchmark.sql by deriving from Candidate A script. Verified text comparison locally: B differs from A only in adding FORCESEEK (PK_BuildingAction (buildingActionID)) to confirmation LEFT JOIN in OperationalFlow and temporary destination name. Benchmark measures original/A/B in one session, compares each candidate against original using schema, duplicate keys, exact binary values and lengths, and bidirectional EXCEPT. Strict isolated test guard retained, context also reports server name; no permanent objects created. SQL compilation/runtime not verified; candidate B may fail optimization or regress performance. The earlier execution on database named DATACORE did not establish isolation; do not bypass guard or run this benchmark on production. NEXT: execute on approved restored isolated DATACORE...TEST... only, collect Messages, equivalence report and actual SQLPLAN. Compare incremental benefit B vs A; retain A if B has no meaningful benefit or fails. No deployment approved. P0-02D PREPARED / TEST PENDING.

## 21. Candidate B — three-way benchmark received (2026-12-16)
- Reported equivalence A and B PASS_CURRENT_SNAPSHOT, 2660 rows each, zero schema differences, duplicate keys and bidirectional differences. Environment named DATACORE; isolation remains unverified, conflicts with intended guard. No repeat benchmark on production. Exact executed guard not verified.
- Matched benchmark Messages: original/A/B execution CPU 2437/797/781 ms; elapsed 2510/792/1064 ms; compile elapsed 539/786/775 ms; listed logical reads 528816/408351/405595; BuildingAction reads 195250/70479/67723; Worktable reads 184318/178893/178893. B vs A incremental CPU -2.0%, total reads -0.67%, elapsed +34.3%. Single sample; no robust timing superiority claim.
- Actual SQLPLAN 1(8) parsed locally: original/A/B 307/310/310 RelOps; QueryTimeStats CPU 2403/740/719 ms and elapsed 2403/740/720 ms. Confirmation alias Node 250 in A: IX_BuildingAction_Waiting, 53 executions, 101866 rows read, 2756 logical reads, CPU 38 ms, zero output. B: PK_BuildingAction, 53 executions, zero logical reads, CPU 0 ms, zero output; ActualRowsRead attribute absent, not reported as measured zero. Confirmations with matches not exercised by this snapshot. Both A/B retain two sort spills. Candidate B retained provisionally for next experiment because targeted redundant access eliminated; A retained as comparator, no production hint approval. Worktable is now 44.1% of B logical reads; largest repeated spool subtrees and EligibleBuildings expansion to investigate next. B performance qualification partial, scalability and regression PENDING. No raw results, internal server name or plans published.
- NEXT: isolate and analyze recurring eligible-building/spool paths, seek minimal logically equivalent rewrite (Candidate C) only after confirming exact live definition. Test realistic populated confirmation cases and consumer shapes on isolated restored DB; no live scans or permanent change. Preserve 35 columns and all values/multiplicity. Do not claim 100k readiness.

## 22. Candidate C — repeated LastOp elimination (prepared)
Actual B plan re-read locally: seven Index Spools at nodes 119/139/164/203/209/270/290, each executed 2660 times; respective logical reads 21396/21444/21420/21420/21384/21402/21492. Node 270 subtree reads BuildingAction x and eligibility reference tables. Candidate C hypothesis: carry o.OpID/OpType/OpEntry through Decision as LastHouseOpID/Type/Entry and remove final redundant LEFT JOIN LastOp lastHouseOp; redirect release predicates 42/43/44 to carried values. No external output columns added, no change to CASE, COALESCE, recursive traversal, eligibility predicates or B hints. Equivalence assumes unique eligible building/admin key and deterministic latest operation on stable snapshot; must test, not claim proven. Prepared local P0_02E_CandidateC_Isolated_Benchmark.sql from B benchmark, compares original/B/C, preserves original definition hash guard and strict isolated DATACORE...TEST... guard. Static generation verified, SQL execution not tested. No permanent objects or production changes authorized. NEXT: execute on isolated restored test DB only; compare full outputs and plan including spool/Worktable and logical reads. If no gain or any mismatch, retain B/A. No scaling readiness claim.

## 23. Candidate C — measured results (2026-12-16)
Reported B/C PASS_CURRENT_SNAPSHOT, 2660 rows each, zero schema/key/bidirectional differences. Environment DATACORE; isolation still not verified. Matched baseline/B/C Messages: CPU 2516/781/703 ms; elapsed 2561/772/963 ms; compile elapsed 546/782/708 ms; total listed logical reads 530792/405596/344634; BuildingAction 197226/67724/59678; Worktable 184318/178893/157497. C reduces total reads 15.0% vs B and 35.1% vs baseline; CPU 10.0% vs B and 72.1% vs baseline. Wall time sample regressed vs B; no stable latency superiority claim. Actual SQLPLAN parsed locally: 307/310/289 operators, plan CPU 2464/720/638 ms, elapsed 2464/720/639 ms; repeated 2660-execution Index Spools seven -> six, two sort spill warnings remain in B/C. C retained as best resource-efficiency candidate. Remaining C nodes 118/138 repeat eligibility joins; 163 fallback chain, 202 action lookup, 208 operation lookup, 269 release conditions. Next investigate removing redundant final EligibleBuildings reference by carrying existing building columns through Decision; preserve exact joins and output metadata, test only isolated restored DB. No approved production changes, scale/regression pending. No raw plan or server name published.

## 24. Candidate D — prepared, not executed
Derived local P0_02F_CandidateD_Isolated_Benchmark.sql directly from existing Candidate C benchmark. D carries b.* inside Decision, eliminates final EligibleBuildings JOIN Decision and uses Decision b with qualified carried action fields. Original external 35-column SELECT list and all eligibility, action, release and precedence predicates retained. FROM EligibleBuildings references decrease from 5 to 4 in query text; physical savings not established. Equivalence depends on unique eligible building/admin key and stable data; wider intermediate row may offset gains. Static replacement checks passed, SQL compilation and runtime not tested. Original definition hash and strict isolated DATACORE...TEST... guard retained. Benchmark compares original/C/D, exact binary values, lengths, schema and duplicate keys. NEXT execute in approved isolated restored test database only; no guard bypass, no production changes. Collect Messages and actual plans. Candidate C remains best observed resource efficiency until D measured. No scale or deployment approval.
