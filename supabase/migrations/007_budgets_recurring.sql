-- Category budgets and recurring
-- payment tracking. Run once in the Supabase SQL editor. Safe to re-run.

-- per-category monthly target. Guards personal spending habits
-- (progress uses own_share for splits) — distinct from accounts.monthly_limit,
-- which guards account cash flow using full bank-true amounts.
create table if not exists category_budgets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users not null,
  category text not null,                     -- same free-text values the ledger uses
  monthly_amount numeric(12,2) not null,      -- the target, e.g. 3000.00
  created_at timestamptz default now(),
  unique (user_id, category)                  -- one budget per category
);

-- recurring costs, surfaced separately from the ledger. "Log payment"
-- creates a normal transaction and advances next_due by one cadence.
create table if not exists recurring_payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users not null,
  name text not null,                         -- "Netflix", "Rent"
  amount numeric(12,2) not null,              -- expected amount (editable at log time)
  account_id uuid references accounts,        -- optional default account
  category text,
  cadence text not null check (cadence in ('weekly','monthly','yearly')),
  next_due date not null,
  last_paid_transaction_id uuid references transactions on delete set null,
  active boolean not null default true,       -- soft-archive keeps history
  created_at timestamptz default now()
);

alter table category_budgets enable row level security;
alter table recurring_payments enable row level security;

drop policy if exists "own category_budgets" on category_budgets;
create policy "own category_budgets" on category_budgets
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "own recurring_payments" on recurring_payments;
create policy "own recurring_payments" on recurring_payments
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create index if not exists idx_recurring_payments_user_due
  on recurring_payments (user_id, active, next_due);
