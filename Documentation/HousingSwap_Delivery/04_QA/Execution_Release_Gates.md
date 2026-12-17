# HousingSwap — Execution and release gates
Status: DRAFT / NOT DEPLOYABLE. Baseline organization commit eb3932bc71caf71161502186da332d0f32a3a8db.

## Native MVC contract
- Use HousingSwapRequest and existing SmartTable/SmartForm; approval page remains approve/reject only.
- FieldConfig, FormConfig, TableAction, TableActionGuards and SmartTableDsModel definitions inspected at baseline. Build and runtime not verified.
- Dataset 0 permissions, 1–3 original, 4 state, 5 vacant, 6 parties, 7 meter counts, 8 balance indicators, 9 meter details.
- Existing HousingResident uses read-only p25 occupancy date, p23 issued letter number, p24 letter date, p20 hidden allocation period, p32 custody record. HousingExit displays server-derived exit date, with normal exit registration day as physical exit date.
- Do not transplant those parameter numbers: swap gateway already assigns different meanings.
- Final execution needs verified party IDs, allocation periods by waiting class, issued letter data and custody evidence, server-authoritative physical/occupancy dates. Candidate JSON p33/p34 remains disabled. No free-form JSON or invented custody data.
- Validate native modal row hydration, token string preservation, permission revocation and denied POST independently of toolbar.

## SQL integration gates
- Verify live schema and source hashes; reconcile historical/current service workers and all call signatures before replacing any existing worker.
- Confirm date boundary across preparation/settlement/physical execution, including delayed settlement and month rollover. Do not equate financial cutoff to server date as final policy without evidence.
- Verify actual meter service eligibility, tariff uniqueness, rollover, INT range, baseline ownership, fixed fee treatment, zero eligible meters.
- Preserve existing monthly claims and payments. No blind cancellation; split/replacement and periodic restoration remain blocked pending lineage and financial tests.
- Shared billing coordination: all writers must participate, including monthly rent/fixed services, meter edit/delete/close, exit and settlement/report/refund writers. Confirm lock order, timeout, session release and no unrelated scope counters.
- Validate active claim snapshot including edits/cancellations, zero balances per resident/home/charge and eligible general balances. No cross-group offset.
- No release while hard stops or disabled write branches remain.

## Test matrix (isolated DATACORE test database only)
| ID | Case | Expected evidence |
|---|---|---|
| QA01 | Single party to vacant home | Two reservations; one outgoing claim set; exact new occupancy |
| QA02 | Two party exchange | Both parties succeed atomically; no partial occupancy |
| QA03 | Wrong administration / missing permission / revoked grant | Denied server-side; no writes |
| QA04 | Stale request/swap/read version | Rejected; no writes |
| QA05 | Missing, duplicate, invalid meter or rollover | Valid native calculator result or safe rejection |
| QA06 | Existing valid monthly baseline | Preserved bill/read/payment; delta consumption only; verify fee policy |
| QA07 | New read or claim after preparation | Reject stale preparation |
| QA08 | Debt or surplus per group | Block execution; allow genuine settlement |
| QA09 | Cancel before preparation | Release both reservations; preserve original occupancy |
| QA10 | Cancel prepared with ordinary payment | Cancel eligible new claim only; retain payment and correct residual |
| QA11 | Deduction report / refund / later read dependency | Safe rejection or reviewed compensation |
| QA12 | Failure after first party or bill | Full rollback; no open transaction |
| QA13 | Concurrent monthly billing and swap | No duplicate or misattributed claims; no deadlock/leak |
| QA14 | Different administrations | No cross-administration data or lock interference |
| QA15 | Main/side waiting class and custody/letter | Correct native action sequence and documents |
| QA16 | Month boundary and delayed clearance | Correct non-overlapping responsibility periods |
| QA17 | Existing normal occupancy/exit/monthly workflow | Regression PASS; no unrelated change |
| QA18 | Build, MVC load, native modals, invalid POST | Build clean; server guards; no unexpected enabled buttons |
| QA19 | Deployment rehearsal and rollback | Source hashes, backup, isolated transaction/rollback evidence |
| QA20 | Performance | Baseline and measured latency, execution plans, lock durations |

## Delivery sequence
1. Reconcile SQL and verify contracts; eliminate duplicate write paths.
2. Compile SQL and MVC in isolated test environment; do not deploy to live.
3. Execute QA matrix with exact fixture IDs and evidence; no PASS without results.
4. Create final ZIP, ordered deployment scripts, rollback scripts and change manifest only after blockers resolved.
5. User approval required for live DATACORE, organization repository and deployment.

No live database or organization repository change authorized by this document.
