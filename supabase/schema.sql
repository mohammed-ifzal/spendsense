-- SpendSense: starting schema
-- Run this once in the new Supabase project's SQL editor.
-- Then run supabase/migrations in number order.

create table accounts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users not null,
  name text not null, -- stable key: 'spending' | 'savings' | 'other'
  display_name text not null,
  created_at timestamptz default now(),
  unique (user_id, name) -- makes per-user default-account seeding idempotent
);

create table transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users not null,
  account_id uuid references accounts not null,
  amount numeric not null, -- ALWAYS the user's real share — balances need no reconciliation
  direction text not null check (direction in ('debit','credit')),
  category text,
  note text,
  merchant_raw text, -- original raw input text (e.g. natural-language entry), kept for reference
  source text not null default 'manual' check (source in ('manual','notification','cash')),
  is_split boolean not null default false,
  split_total numeric,  -- full bill amount when is_split (e.g. 500)
  split_count integer,  -- number of ways it was split (e.g. 5)
  occurred_at timestamptz not null default now(),
  created_at timestamptz default now()
);

create table monthly_summaries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users not null,
  month date not null,
  summary_text text,
  generated_at timestamptz default now()
);

-- Row Level Security — on from day one
alter table accounts enable row level security;
alter table transactions enable row level security;
alter table monthly_summaries enable row level security;

create policy "own accounts" on accounts
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy "own transactions" on transactions
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy "own monthly_summaries" on monthly_summaries
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Ledger queries are always per-user, recent-first
create index idx_transactions_user_occurred on transactions (user_id, occurred_at desc);
