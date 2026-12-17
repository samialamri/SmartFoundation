-- HousingSwap only: persist financial claim identity at preparation.
-- No backfill: legacy prepared rows require review; NULL is fail-closed.
-- Candidate for isolated rehearsal only; no independent deployment.
THROW 51000,N'مسودة أعمدة إثبات المطالبات؛ لا تنفذ منفردة.',1;
/*
ALTER TABLE Housing.HousingSwapFinancialPreparation ADD
 ClaimSnapshotHash BINARY(32) NULL,
 ClaimSnapshotVersion TINYINT NULL;
ALTER TABLE Housing.HousingSwapFinancialPreparation ADD CONSTRAINT CK_HSFP_ClaimSnapshot
 CHECK ((ClaimSnapshotHash IS NULL AND ClaimSnapshotVersion IS NULL)
 OR (ClaimSnapshotHash IS NOT NULL AND ClaimSnapshotVersion IS NOT NULL AND ClaimSnapshotVersion=1));
*/
