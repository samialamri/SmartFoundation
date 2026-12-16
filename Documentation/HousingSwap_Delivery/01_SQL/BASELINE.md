# Baseline — 2026-12-16

Organization source (read only): ProgrammingSectionKFMC/SmartFoundation @ eb3932bc71caf71161502186da332d0f32a3a8db.

Verified by reading repository files at this commit, not by querying live DATACORE.

- HousingSwapPreparationSP exists; RESERVEHOUSINGSWAP / CANCELHOUSINGSWAP and existing authorization gate present.
- All six financial preparation tables exist. PreparationStatus=2 requires preparedAt and FinancialCutoffDate; status=4 requires actual ExitFinancialProcessingCycle FK, preparedAt and closure. Status=5 is cancellation without exit cycle.
- MeterReadForOccubentAndExitSP does not yet contain SWAP / SWAP_APPROVE integration.
- All eleven previously modified operational procedures contain reservation/participant guard references. Do not reapply earlier patches. This is source presence verification, not byte equality with live SQL or a new runtime test.

| Procedure | Guard reference lines |
|---|---|
| AssignSP | 644,1084 |
| HousingHandoverSP | 51 |
| OtherWaitingListSP | 171 |
| HousingExitSP | 160 |
| HousingExtendSP | 147 |
| HousingHistoricalResidentSP | 242 |
| BuildingDetailsSP | 577,1107 |
| ResidentsSP | 364,579 |
| HousingResidentSP | 113,115 |
| WaitingListByResidentSP | 146 (shared branch) |
| WaitingListMoveListSP | 217 |

Next: author source candidates in this delivery workspace only. Do not deploy before integrated validation and explicit approval. Existing financial formulas and permissions remain unchanged outside the swap-specific scope.
