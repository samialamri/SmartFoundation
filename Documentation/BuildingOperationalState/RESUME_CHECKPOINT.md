# نقطة الاستئناف — Building Operational State Reengineering
آخر تحديث: 2026-12-16

| المفتاح | القيمة |
|---|---|
| PROJECT | SmartFoundation / Building Operational State Reengineering |
| CURRENT_PHASE | Phase 0 — Discovery & Baseline |
| PHASE_STATUS | IN PROGRESS |
| LAST_COMPLETED_BATCH | P0-01A — Definition Recovery |
| LAST_RESULT | PASS: 4/4 modules, 580/580 HEX chunks, SHA-256 matched for all |
| P0-01 | Initial inventory received; core extraction recovered; detailed discovery still open |
| NEXT_BATCH | P0-02 — Analyze recovered definitions and operational read/write paths |
| ARCHITECTURE_DECISION | NOT APPROVED |
| PRODUCTION_CHANGES | NONE within this reengineering task |
| CLOSED_PHASES | 0/8 |

## اقرأ قبل أي عمل
- [السجل التفصيلي](DETAILED_DOCUMENTATION.md).
- مستودع المنظمة المرجعي للقراءة فقط: https://github.com/ProgrammingSectionKFMC/SmartFoundation (main).
- مستودع التوثيق فقط: samialamri/SmartFoundation / main / Documentation/BuildingOperationalState. المستودع Public؛ لا ترفع ملفات نتائج SQL الخام أو بيانات شخصية أو أسرارا أو نسخ التعريفات الحية.
- DATACORE الحية مرجع تعريفات SQL عند الاختلاف؛ KFMC لا يعدل.
- لا تعديل للـView أو SP أو الجداول أو الفهارس أو C# أو SQL Project أو مستودع المنظمة دون إذن مستقل. لا تنشئ BuildingOperationalState الآن.

## الأدلة المتاحة لدى المستخدم
- Phase0_01_Discovery_Baseline_ReadOnly.rpt — الجرد الأولي.
- P0_01A_Definition_Recovery_ReadOnly.rpt — التعريفات الأربعة HEX، استعادة كاملة محققة.
- الكائنات المستعادة: Housing.V_GetGeneralListForBuilding، Housing.V_WaitingList، Housing.V_Occupant، Housing.fn_BuildingAction_ChainToRoot.
- ملفات الأدلة الأصلية ليست محفوظة في GitHub؛ عند عدم توفرها في محادثة لاحقة اطلب الملف الأصلي ولا تدّع تحليله.

## الخطوة التالية بالتحديد
1. تحليل التعريفات الأربعة المستعادة وتوثيق مصادر الحالة وقواعد الأولوية والاستثناءات ومخرجات التوافق.
2. تجهيز دفعة P0-02 للقراءة فقط لاستخراج تعريفات الإجراءات التشغيلية المطلوبة ومسارات الكتابة والتبعيات غير المباشرة، بالاستناد إلى الجرد السابق دون تكراره.
3. فحص مسارات التخصيص والتسكين والإخلاء والتبديل والصيانة والترحيل والمالية المتأثرة، مع تمييز المؤكد من الافتراض.
4. لا تنتقل إلى Phase 1 حتى اكتمال P0-03 وP0-04 واعتماد baseline.
5. بعد كل دفعة أو قرار حدّث السجل التفصيلي ثم هذا الملف، وتحقق من الحفظ على GitHub. لا تغيير في مستودع المنظمة.

كل استعلام تشخيصي يسبق بعبارة: «قراءة فقط ولا يغير شيء».
