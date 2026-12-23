-- Split details on transactions.
-- Run this in the Supabase SQL editor — the base schema.sql was applied
-- before these columns existed. Fresh installs get them from schema.sql
-- directly and can skip this file.
alter table transactions
  add column if not exists is_split boolean not null default false,
  add column if not exists split_total numeric,
  add column if not exists split_count integer;
