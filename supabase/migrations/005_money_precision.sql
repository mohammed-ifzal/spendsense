-- Phase 6 corrections:
-- 1. Money columns constrained to numeric(12,2) — no unconstrained numeric.
-- 2. transaction_people.kind distinguishes bill shares from repayments, so
--    a repayment links to the person's owed balance and reduces it instead
--    of being an unlinked credit.

-- account_balances depends on these columns; recreate it after the type change.
drop view if exists account_balances;

alter table transactions
  alter column amount type numeric(12,2),
  alter column split_total type numeric(12,2);

alter table accounts
  alter column starting_balance type numeric(12,2),
  alter column monthly_limit type numeric(12,2);

alter table transaction_people
  alter column amount type numeric(12,2);

alter table transaction_people
  add column if not exists kind text not null default 'share'
    check (kind in ('share','repayment'));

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
