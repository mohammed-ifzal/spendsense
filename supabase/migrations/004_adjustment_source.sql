-- Balance corrections as visible ledger entries.
-- Postgres can't ALTER a check constraint in place — drop and recreate.
alter table transactions drop constraint if exists transactions_source_check;
alter table transactions
  add constraint transactions_source_check
  check (source in ('manual','notification','cash','adjustment'));
