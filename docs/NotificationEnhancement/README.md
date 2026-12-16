# SmartFoundation Notification Enhancement

Approved scope — 2026-12-16
Baseline: personal main 704e56861d95a4cf00330ecd1c2f2d4272927c42.
Organization reference (read-only): ProgrammingSectionKFMC/SmartFoundation main eb3932bc71caf71161502186da332d0f32a3a8db.
Four reviewed notification-related files differ between baselines; do not overwrite personal files from organization.

## Required
- N01: Read-only audit, then narrowly scoped security, error logging, UTC, active/date filtering, read/click correctness and SQL performance fixes.
- N02: SignalR authenticated user delivery, reconnect synchronization, remove continuous polling only after verification.
- N03: Audit existing 13 notification branches in organization baseline; verify personal baseline count. Add only necessary workflow notifications for Housing, ElectronicBillSystem, IncomeSystem. Target effective next-action permission within verified administration. Waiting-list transfers are the sole cross-administration workflow exception.
- N04: Regression/security/load tests, live SQL parity, deployment review and documentation.

Preserve existing tables, public procedure contracts, targeting options, bell UI and historical records. No new workflow engine. No automatic broadcast for operational events. Do not infer permission IDs.
N05 (optional/deferred): transactional outbox and background worker with durable retries; not a release blocker. Without this, failed creation can lose a notification despite logging.

## Safety
Work only on feature/notification-enhancement. No main merge, organization writes, database changes, deployment or live tests without explicit approval. All candidate changes require local build and isolated SQL validation before release. No claim of operational PASS based solely on static checks.

## Status
N01: IN PROGRESS (source baseline identified).
N02-N04: OPEN.
N05: DEFERRED.
