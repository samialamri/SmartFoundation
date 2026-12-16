# نقطة الاستئناف — Building Operational State Reengineering
آخر تحديث: 2026-12-16

| المفتاح | القيمة |
|---|---|
| PROJECT | SmartFoundation / Building Operational State Reengineering |
| CURRENT_PHASE | Phase 0 — Discovery & Baseline |
| PHASE_STATUS | IN PROGRESS |
| LAST_COMPLETED_BATCH | P0-02B1 — Live inventory result received and reconciled offline |
| LAST_RESULT | PASS (output only): 179 candidates, 295 unique edges, 10/10 targets, 0 missing definitions; performance unacceptable; coverage open |
| P0-01 | Initial inventory received; core extraction recovered; detailed discovery still open |
| NEXT_BATCH | P0-02B-COVERAGE — resolve 28 DynamicHint candidates and remaining indirect paths offline |
| ARCHITECTURE_DECISION | NOT APPROVED |
| PRODUCTION_CHANGES | NONE within this reengineering task |
| CLOSED_PHASES | 0/8 |

## اقرأ قبل أي عمل
- [السجل التفصيلي](DETAILED_DOCUMENTATION.md).
- مستودع المنظمة المرجعي للقراءة فقط: https://github.com/ProgrammingSectionKFMC/SmartFoundation (main).
- مستودع التوثيق فقط: samialamri/SmartFoundation / main / Documentation/BuildingOperationalState. المستودع Public؛ لا ترفع ملفات نتائج SQL الخام أو بيانات شخصية أو أسرارا أو نسخ التعريفات الحية.
- DATACORE الحية مرجع تعريفات SQL عند الاختلاف؛ عند غيابها استخدم SQL Project في مستودع المنظمة للقراءة فقط، وميز SOURCE_SNAPSHOT عن LIVE. KFMC لا يعدل.
- لا تعديل للـView أو SP أو الجداول أو الفهارس أو C# أو SQL Project أو مستودع المنظمة دون إذن مستقل. لا تنشئ BuildingOperationalState الآن.

## الأدلة المتاحة لدى المستخدم
- Phase0_01_Discovery_Baseline_ReadOnly.rpt — الجرد الأولي.
- P0_01A_Definition_Recovery_ReadOnly.rpt — التعريفات الأربعة HEX، استعادة كاملة محققة.
- الكائنات المستعادة: Housing.V_GetGeneralListForBuilding، Housing.V_WaitingList، Housing.V_Occupant، Housing.fn_BuildingAction_ChainToRoot.
- ملفات الأدلة الأصلية ليست محفوظة في GitHub؛ عند عدم توفرها في محادثة لاحقة اطلب الملف الأصلي ولا تدّع تحليله.

## الخطوة التالية بالتحديد
1. تم تحليل التعريفات الأربعة المستعادة وفحص 9 SPs من نسخة المنظمة مبدئيا. راجع تحديث P0-02A في السجل التفصيلي. تم استلام manifest الحي: 16/16، وبصمات الأربعة تطابق الاستخراج السابق. التالي: متابعة P0-02B-OFFLINE من تقرير P0-01 ومصدر المنظمة؛ لا تشغل استعلامي الجرد السابقين.
2. تجهيز دفعة P0-02 للقراءة فقط لاستخراج تعريفات الإجراءات التشغيلية المطلوبة ومسارات الكتابة والتبعيات غير المباشرة، بالاستناد إلى الجرد السابق دون تكراره.
3. فحص مسارات التخصيص والتسكين والإخلاء والتبديل والصيانة والترحيل والمالية المتأثرة، مع تمييز المؤكد من الافتراض.
4. لا تنتقل إلى Phase 1 حتى اكتمال P0-03 وP0-04 واعتماد baseline.
5. بعد كل دفعة أو قرار حدّث السجل التفصيلي ثم هذا الملف، وتحقق من الحفظ على GitHub. لا تغيير في مستودع المنظمة.

كل استعلام تشخيصي يسبق بعبارة: «قراءة فقط ولا يغير شيء».

P0-02 = IN PROGRESS. P0-02A static analysis and live manifest completed; P0-02B/P0-02B1 attempted, expensive; offline classification in progress. DISC-01..08 open; no confirmed data defect or architecture approval.

GOV-006: عند الانتقال للعمل من نسخة مستعادة مصرح بها، سجل وقت النسخة والاستعادة وميز RESTORED_SNAPSHOT عن LIVE وعن SOURCE_SNAPSHOT. لا نقل أو نشر بيانات جهة العمل دون تصريح. لا حفظ backup أو raw SQL outputs في المستودع العام.
P0-02B/P0-02B1 live scan method superseded; P0-02B1 result received complete; do not rerun. No need to cancel completed execution. Do not repeat manifest or core HEX recovery unless definitions change.

## نقطة الاستئناف الجديدة
P0-02B-OFFLINE: تم تحليل 177 مرشحا من تقرير P0-01 (110 إجراءات مخزنة)، 54 مرشح كتابة أولي غير مؤرخ بعد تصفية إشارات MentionsAction وMentionsDMLKeyword. لا تعتبر هذه القائمة نهائية. راجع القسم 12 في السجل التفصيلي: اكتشفت أدلة كتابة إضافية من نسخة المنظمة في مسارات الإمهال والانتظار والترحيل ومزامنة التخصيص. أكمل التصنيف خارج SQL Server؛ لا جرد حي شامل، ولا إعادة PASS السابق. تحقق حي محدود فقط عند الحاجة.

## تحديث P0-02B-OFFLINE
FIRST-PASS COMPLETE: تم المرور الأولي على 54 مرشحا غير مؤرخ (29 Housing، 23 MoveData، 2 dbo) عبر الدفعات السابقة والحالية. ليست شهادة حصر كامل. P0-02B = IN PROGRESS. راجع القسم 13 في DETAILED_DOCUMENTATION.md (commit 55d92b87).
- أدلة جديدة: كتابة الحالة في FinancialAuditForExtendAndEvictionsSP وMeterReadForOccubentAndExitSP وHousingHistoricalResidentSP وWaitingListByResidentSP، وكتابة بيانات الأهلية في إجراءات المباني والجداول المرجعية؛ Reset يحذف جداول الحالة، وMigrateAll منسق.
- NEXT: P0-02B-COVERAGE: مراجعة المرشحين خارج مجموعة الـ54؛ توسيع الاعتماد إلى مصادر الفيو الفعلية والجداول المرجعية ومسارات الأهلية؛ تتبع الاستدعاءات والأسماء المستعارة وDynamic SQL وgateways والكتابة الخارجية. راجع بقية 56 إجراء من أصل 110 (تشمل النسخة المؤرخة المستبعدة)، ولا تفترض أن غير المرشح النصي لا يكتب الحالة.
- لا جرد حي شامل، ولا استعلامات على DATACORE في هذه الدفعة. التحقق الحي المؤثر لاحقا فقط. لا تعديل في المنظمة أو SQL. لا انتقال إلى Phase 1.

## تحديث نتائج الجرد الحي (P0-02B1)
تم استلام FAST_INVENTORY_COMPLETE والتحقق محليا من الملفين: 179 مرشحا (110 SP)، 6 مؤرخة، 20 مؤشر DML، 28 مؤشر Dynamic، 0 تعريف مفقود، 295 رابطا فريدا بين 136 كائنا. أربعة مكونات أساسية لها 74 مستهلكا فريدا في الرسم المرفق بعد استبعاد المكونات نفسها، منها 7 candidate views بلا مستهلك وارد مسجل. مؤشرات DML وDynamic ليست إثباتا للكتابة أو SQL الديناميكي. ثبتت حالات اختلاف بين العلامات الحية والكتابة التي تظهر في ملفات المصدر (لم تثبت مطابقة النسخ). راجع القسم 14 من التوثيق (commit bcab88c9).
NEXT: حل تصنيف 28 DynamicHint من المصدر، حصر alias DML والمسارات غير المباشرة والجداول المرجعية، ومراجعة التغطية خارج SQL Server. لا إعادة لأي جرد شامل حي. P0-02B-COVERAGE IN PROGRESS؛ P0-03/P0-04 PENDING. لا تغيير في مستودع المنظمة أو قاعدة البيانات.

## GOV-007 — الهدف الحاكم
تحسين أداء الفيو الحالي دون أي إخلال بنتائجه. لا تغيير قواعد العمل أو إعادة هندسة شاملة ضمن هذه المهمة دون اعتماد مستقل. المطلوب تطابق schema وكل الصفوف والقيم وتعددها على لقطة واحدة، ثم قياس الأداء. راجع القسم 15. الخطوة التالية مراجعة نسخ V1–V7 السابقة وخطط التنفيذ وتحديد موضع التكلفة، مع استكمال التبعيات المؤثرة فقط. لا تعديل حي.

## Actual plan checkpoint — 2026-12-16
Current production view is final V7-derived baseline; no repeat V1–V7. Actual plan received and analyzed: 2660 rows, 306 operators, 2394 ms plan CPU/elapsed. Node 241 in OperationalFlow anchor: 1736 ms CPU, 4745418 rows read, 1922 executions, 1919 rows output, 124930 logical reads. Node 245 eventually restricts to 53 recorded allocations. Next: design minimal equivalent anchor access-path candidate in isolated restored database, compare all output columns and multiplicity exactly, then benchmark actual plan. No live changes, no new index approved, no raw plan in public repo. See section 16. P0 remains open.

## P0-02C — Candidate A
NEXT_BATCH: تنفيذ P0_02C_CandidateA_Isolated_Benchmark.sql على نسخة DATACORE...TEST... معزولة ومصرح بها فقط. الملف محلي وليس منشورا في المستودع العام. Candidate A يختبر FORCESEEK على PK_BuildingAction للاسم المستعار a في OperationalFlow، دون تعديل منطق الفيو. لا تنفيذ على LIVE ولا تغيير دائم. بصمة المرجع مثبتة؛ المقارنة الثنائية لجميع الأعمدة وتفرد المفتاح وmetadata وقياس الأداء مضمّنة. الحالة PREPARED / TEST PENDING؛ لا نتائج اختبار بعد. راجع القسم 17.

## Candidate A result checkpoint
PASS_CURRENT_SNAPSHOT reported: 2660/2660 rows, zero schema differences, duplicate keys and bidirectional differences; BENCHMARK_COMPLETE. DatabaseName=DATACORE, isolation not verified and inconsistent with intended guard; do not rerun on production. NEXT: inspect existing Messages and Actual SQLPLAN for both baseline and candidate, establish test environment and actual executed script if necessary. Performance PENDING, scalability PENDING, no deployment approval. See section 18.

## Candidate A performance checkpoint
Reported current-snapshot equivalence PASS; execution elapsed 2489 -> 815 ms, CPU 2422 -> 812 ms, logical reads 528816 -> 408351. Actual SQLPLAN inspected; main expensive access eliminated, confirmation access remains (101866 rows / 53 executions). Candidate A PERFORMANCE PASS for current sample only. Isolation unverified (DATACORE); no further tests on production. NEXT: isolated Candidate B exact-PK confirmation lookup test, compare A and original, then scale and regression. No deployment approval. See section 19.

## Candidate B checkpoint
NEXT: P0_02D_CandidateB_Isolated_Benchmark.sql prepared locally, not executed. Original/A/B comparison; B adds exact PK seek hint on confirmation LEFT JOIN only. Strict isolated database guard retained. Do not bypass. Collect Messages, equivalence report and actual SQLPLAN on approved isolated restored test database. Keep A as best observed candidate until B proves incremental benefit. See section 20. No permanent changes or deployment approval.

## Candidate B results checkpoint
A/B both PASS_CURRENT_SNAPSHOT (2660 each, zero differences). Original/A/B execution CPU 2437/797/781 ms, elapsed 2510/792/1064 ms, logical reads 528816/408351/405595. Actual plan CPU 2403/740/719 ms; B eliminates confirmation redundant reads (2756 -> 0) on current zero-match sample. B retained provisionally, A comparator; incremental wall-clock benefit not established. Worktable 178893 reads in both, two sort spills remain. NEXT: Candidate C investigation of repeated EligibleBuildings/spool paths; regression with populated confirmations and scale in isolated restored DB. Database context DATACORE, isolation unverified; no repeat tests on production. No deployment approval. Section 21.

## Candidate C checkpoint
P0_02E_CandidateC_Isolated_Benchmark.sql prepared locally, not executed. B plan node 270: 2660 executions and 21402 reads; candidate removes repeated LastOp join by carrying existing Decision operation fields, preserving release rules and external schema. Compare original/B/C with exact equivalence and actual plans. Strict isolated TEST guard remains mandatory. No production changes, no approval, scalability pending. See section 22.

## Candidate C result checkpoint
B/C equivalence PASS_CURRENT_SNAPSHOT; 2660 rows each, zero differences. Original/B/C CPU 2516/781/703 ms, elapsed 2561/772/963 ms, reads 530792/405596/344634. Actual plan CPU 2464/720/638 ms; 307/310/289 operators; repeated spools seven -> six. C best observed resource efficiency, wall-time superiority vs B not established. Next investigate redundant final EligibleBuildings join (Candidate D); isolated restored test only. Isolation unverified, no deployment approval, scale/regression pending. Section 23.

## Candidate D checkpoint
P0_02F_CandidateD_Isolated_Benchmark.sql prepared locally from C. D carries eligible building columns through Decision and removes redundant final eligibility join. Text references 5 -> 4; physical benefit unverified. Original/C/D equivalence and performance comparison, strict isolated TEST guard retained. SQL execution pending. No live changes or deployment approval. Section 24.

## Candidate D result checkpoint
C/D equivalence PASS_CURRENT_SNAPSHOT (2660 each, zero differences). Baseline/C/D CPU 2437/672/609 ms; elapsed 2492/688/896 ms; reads 530792/344634/312943; actual plan CPU 2387/634/586 ms, RelOps 307/289/270, spill warnings 1/2/1. Six recurring spools remain; D best observed resource efficiency, not proven faster than C across repeated wall-time tests. NEXT: investigate remaining spool subtrees and potential consolidation of latest-action paths for Candidate E, only isolated restored test DB. Isolation unverified; no deployment approval; scalability/regression pending. Section 25.

## Candidate E checkpoint
P0_02G_CandidateE_Isolated_Benchmark.sql prepared locally. E replaces LastOp/LastGrace CTE joins with two correlated OUTER APPLY TOP(1) in Decision, preserving predicates/tie-breaks; Housing2 and recursive paths unchanged. FROM EligibleBuildings 4 -> 2 text references. Compare original/D/E on isolated restored TEST database only; SQL runtime pending. D best observed resource efficiency until E measured. No deployment approval. Section 26.

## Candidate E result checkpoint
Fixed E restores p.BuildingID and p.IdaraID after Msg 207. D/E PASS_CURRENT_SNAPSHOT (2660 rows each, zero differences). Baseline/D/E CPU 2531/640/422 ms, elapsed 2610/658/693 ms, reads 530792/312943/264320; actual plan CPU 2500/606/381 ms, RelOps 307/270/239. Six repeated spools remain. E best resource-efficiency candidate; next investigate fallback/spool paths for F. Isolation unverified; no repeat on production, no deployment approval; scale/regression pending. Section 27.

## Candidate F checkpoint
P0_02H_CandidateF_Isolated_Benchmark.sql prepared locally from corrected E. Moves existing allocation LEFT JOIN before fbRaw and adds allocation-is-null gate to fbRaw; all existing conditions and final COALESCE retained. Original/E/F exact comparison, strict isolated TEST guard. Runtime and benefit pending; reject any difference. E best observed candidate. Full regression and scale pending; no deployment approval. Section 28.

## Candidate F result checkpoint
E/F equivalence PASS_CURRENT_SNAPSHOT; original/E/F CPU 2454/438/453 ms, elapsed 2509/425/715 ms, reads 530794/264322/264376. Actual plan CPU 2404/378/398 ms, 307/239/239 operators. F no incremental benefit; retain corrected E as provisional preferred candidate, exclude F. NEXT: isolated consumer-shape/edge-case regression and scale testing of E, optional offline spool investigation. No production changes or deployment approval; isolation unverified. Section 29.

## GOV-008 — optimization freeze
User directs satisfactory improvement over excessive rewrites. Freeze corrected E as final validation candidate; reject F and stop new optimization candidates for now. NEXT isolated safety/regression, consumer shapes and realistic scale qualification only. Resume optimization only for demonstrated material issues with user agreement. Current snapshot equivalence PASS, scale and deployment PENDING; no production modifications authorized. Section 30.

## P0-03A validation checkpoint
Frozen corrected E remains unchanged. Local P0_03A_CandidateE_ConsumerValidation.sql prepared, not executed. Strict isolated TEST guard; separate test view created inside transaction and rolled back. Exact schema and value comparison for full output, assignment filters, NULL, building join, department and representative handover point lookups. Empty coverage distinguished. Not full SP/workflow validation. NEXT execute in isolated restored test database only and return compact result sets; then edge-case and scale qualification. Section 31. No production deployment approval.

## P0-03A — interrupted validation and recovery (2026-12-16)
User reported actual test view schema 35 columns, zero differences; consumer validation interrupted due to severe slowdown in non-confirmed isolated environment. SSMS closed via Task Manager; subsequent user-reported checks showed no current requests in queried database, test view OBJECT_ID NULL, no open user transactions in queried database, and normal speed restored. Schema comparison PASS only; consumer validation INCOMPLETE. Retire heavy P0-03A script; do not rerun. Candidate E remains frozen under GOV-008. No confirmed cause beyond suspected workload/transaction contention; no assertion of complete server-wide health. Next validation only on approved isolated restored database, bounded small batches, no long DDL transaction. No deployment approval or production changes authorized.

## P0-04 — guarded release package prepared (2026-12-16)
GOV-008 freeze remains. User agreed to prepare deployment/restore package and defer 100k scale qualification to a separate future isolated phase; scalability not established. Local source recovery verified original SHA-256 against reference; reviewed token-level differences and verified corrected E body matches prior benchmark and schema-tested view, excluding benchmark SELECT INTO and OPTION(RECOMPILE). Prepared local P0_04_CandidateE_Release_Package.zip with separate guarded ALTER VIEW deployment and restoration scripts plus review manifest. Both disabled by default, require explicit target and approval, production opt-in separate, expected-definition hashes, metadata comparison of 35 columns, short lock-wait timeout, rollback on caught error. Restore retains original body with ALTER header, hence different stored-definition hash from original CREATE. No runtime execution verified, no production authorization or changes. NEXT limited isolated deployment/restore rehearsal and consumer safety checks; explicit production approval only afterwards. P0-03A retired; avoid heavy live tests. Raw definitions/package not published to public repository.

## P0-04T — bounded test deployment rehearsal prepared (2026-12-16)
User confirmed restored test database shares production server resources; data separation only, not resource isolation. Baseline definition hash confirmed PASS by user. Prepared local three-step test-only package with exact target identity guard (internal identifiers omitted from public docs), no production opt-in, original and candidate SHA guards, short lock timeout and low deadlock priority. Step 1 captures original once outside DDL transaction, then commits guarded ALTER VIEW in test DB; step 2 captures E once in same session and compares binary values, lengths, schema and unique keys; step 3 independently restores original body and checks metadata/hash. No long DDL transaction across data reads, no scale or load test on shared server, execute outside peak hours, one step at a time; restore after successful test deployment even on comparison failure. Local DDL literal hashes independently verified; SQL runtime pending. GOV-008 freeze retained. No production authorization, no database changes performed by assistant. Full workflow and scale evidence remain limited/deferred.

## P0-05 — scale equivalence qualification (2026-12-16)
User-reported test deployment committed after resolving stored CREATE versus submitted ALTER header hash difference. Corrected E stored hash verified. Actual test-view comparison passed at 2660 rows. User authorized synthetic scale testing in test database sharing server resources, not production database. Reported exact equivalence at 2660, 5320, 10640, 53200 and 106400 eligible rows, zero schema differences, duplicate keys and bidirectional output differences. Final physical counts: BuildingDetails 108600, BuildingAction 1857560, ResidentInfo/ResidentDetails each 516400, AssignPeriodMember/Allocation each 2120. Forty-fold replicated cohort; not independent future workflow coverage or concurrent load certification. At 5320 rows original/E CPU 1297/812 ms, elapsed 1363/825 ms, compile elapsed 658/335 ms; MAXDOP 2. Final 106400 performance Messages not supplied, so final performance qualification remains pending. Independent restoration rehearsal still pending; prior diagnostic transaction rollback was confirmed but is not a substitute for post-commit restoration. Freeze E; no further optimization under GOV-008 unless material evidence and user approval. NEXT obtain existing final Messages without rerunning benchmark, verify restoration using corrected guarded test script, agree on test data cleanup separately, and request explicit production deployment approval. No production changes reported or authorized. No raw definitions, internal server identifiers or personal data published.

## P0-05 final performance evidence (2026-12-16)
User supplied final STATISTICS IO/TIME for 106400 eligible rows, 1857560 historical actions, MAXDOP 2, original inline versus deployed E test view. Original/E execution CPU 29234/16467 ms (-43.67%), elapsed 29422/9663 ms (-67.16%, 3.045x speedup), compile elapsed 1400/1588 ms, total listed logical reads independently summed 19566606/12190226 (-37.70%). Worktable reads 11050552/9352658, BuildingAction 3158070/2787246, BuildingDetails 1292703/16241. Listed physical reads zero for both. Exact snapshot equivalence previously confirmed zero differences across 35 columns and 106400 rows. Scale performance demonstrated for this synthetic replicated cohort and single full-result comparison, not concurrent production workload or SLA. E remains frozen, recommend no additional optimization. NEXT independent post-commit restore rehearsal, explicit production approval and corrected guarded release preparation; cleanup of test data separately authorized. No production deployment or organization source modification performed.

## GOV-009 — Candidate E approved (2026-12-16)
User explicitly approved Candidate E following final scale equivalence and performance evidence. Optimization work CLOSED; freeze corrected E and exclude F. Approved measured scope: 106400 eligible rows, 1857560 historical actions, zero schema/key/output differences; elapsed 29422 -> 9663 ms and CPU 29234 -> 16467 ms. Approval is not evidence of production execution or independent restoration rehearsal. Remaining release gate: execute corrected independent test restore and verify original hash, then prepare/verify guarded production deployment, post-deployment validation, organization SQL source synchronization and final closure. Concurrent load and unseen workflow scenarios not certified. No further optimization planned; no production changes performed in this turn. Test data cleanup separate. No internal identifiers or raw definitions published.

## P0-06 — independent restoration rehearsal passed (2026-12-16)
User supplied post-commit test restoration result COMMITTED, DefinitionSHA256 EB9773FBE1C2FF401B92F6757F3F7BED735F5976003A143B021D3C29FE3838DB, OpenTransactions 0. This matches the original reference definition exactly. Test deployment and independent restoration now evidenced; E remains frozen and approved under GOV-009. Next prepare corrected guarded production deployment and rollback package using observed stored CREATE header hashes, verify current production definition and target identity, perform controlled deployment and post-deployment comparison, then synchronize organization SQL source with permission. Production deployment not performed. Synthetic test data cleanup remains separate; concurrent workload and unseen workflow scenarios not certified. No additional optimization.

## P0-07 — production deployment and snapshot comparison passed (2026-12-16)
User reported BASELINE_CAPTURED 2660, COMMITTED with approved Candidate E stored-definition SHA256 2E4FFD4C84509D1E7C6218B33E61F700BFE9E43322AD7A887E6FB6E3055429C6, OpenTransactions 0. Post-deployment EQUIVALENCE PASS_CURRENT_SNAPSHOT: 2660/2660 rows, zero schema differences, duplicate keys and bidirectional output differences. Production deployment accepted on reported evidence; no rollback indicated. Production performance timing not supplied in this result; earlier benchmark timing must not be represented as fresh production measurement. Freeze E; no additional optimization. Remaining: limited application smoke check, synchronize organization SQL project only with explicit authorization, final documentation closure; synthetic test database cleanup separately authorized. No organization source changes performed. Concurrent workload and unseen workflow scenarios not certified.

## P0-07 — production performance smoke measurement (2026-12-16)
User reported production database context and approved Candidate E SHA256 2E4FFD4C84509D1E7C6218B33E61F700BFE9E43322AD7A887E6FB6E3055429C6; full view SELECT INTO temporary table returned 2660 rows in 360 ms measured wall time. Compared descriptively with prior original 2509 ms sample, 85.65% lower elapsed time / 6.97x speedup; different runs and recompilation/cache conditions, not controlled paired benchmark. Current CPU and logical reads not provided. Prior production exact equivalence and scale/restoration evidence unchanged. Production performance smoke check PASS; no further SQL optimization planned under GOV-008/009. Remaining application UI smoke checks and organization SQL project synchronization with authorization, then final closure. No additional database or organization source changes performed. No internal server identifiers or raw definitions published.

## Final production STATISTICS IO/TIME evidence (2026-12-16)
User supplied production measurement CPU 359 ms, SQL execution elapsed 367 ms, separate wall-clock measurement 360 ms, summed listed logical reads 264322, BuildingAction 60728, Worktable 159016, physical reads zero. Prior original reference CPU 2454 ms, elapsed 2509 ms; descriptive improvements 85.4% CPU and 85.4% execution elapsed, not a controlled paired benchmark. User reiterates unchanged house states as paramount due to system-wide dependency. Production snapshot equivalence remains PASS 2660 rows, zero differences across all 35 columns; synthetic scale equivalence PASS through 106400 rows. These establish tested snapshot equivalence, not proof of every unseen workflow or concurrent schedule. No further SQL changes; maintain frozen approved E. Remaining UI smoke checks and authorized organization SQL source synchronization. No live changes in this turn.
