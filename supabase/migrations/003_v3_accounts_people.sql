-- Account settings, people and settle-up.
-- Run once in the Supabase SQL editor. Safe to re-run.

-- account customization, starting balance, monthly limit
alter table accounts
  add column if not exists icon text,
  add column if not exists starting_balance numeric not null default 0,
  add column if not exists monthly_limit numeric;

-- settle-up: people are labels only — no auth, no sharing.
create table if not exists people (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users not null,
  name text not null,
  created_at timestamptz default now(),
  unique (user_id, name)
);

create table if not exists transaction_people (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users not null,
  transaction_id uuid references transactions on delete cascade not null,
  person_id uuid references people not null,
  amount numeric not null,             -- that person's share
  direction text not null check (direction in ('owes_me','i_owe')),
  settled boolean not null default false,
  settled_at timestamptz,
  created_at timestamptz default now()
);

alter table people enable row level security;
alter table transaction_people enable row level security;

drop policy if exists "own people" on people;
create policy "own people" on people
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "own transaction_people" on transaction_people;
create policy "own transaction_people" on transaction_people
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create index if not exists idx_transaction_people_user_settled
  on transaction_people (user_id, settled);

-- displayed balance = starting_balance + ledger sum, always computed.
-- security_invoker makes the view respect the caller's RLS.
create or replace view account_balances
  with (security_invoker = true) as
select
  a.id as account_id,
  a.user_id,
  a.starting_balance
    + coalesce(sum(
        case when t.direction = 'credit' then t.amount else -t.amount end
      ), 0) as balance
from accounts a
left join transactions t on t.account_id = a.id
group by a.id;
