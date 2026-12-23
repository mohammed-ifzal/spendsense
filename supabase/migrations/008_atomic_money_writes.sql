-- Constraints, indexes and all-or-nothing saves.
-- Additive only: no existing row is rewritten.

-- ── Constraints ────────────────────────────────────────────────────
alter table transactions alter column is_split set not null;
alter table transactions
  add constraint transactions_amount_positive check (amount > 0),
  add constraint transactions_own_share_range
    check (own_share is null or (own_share >= 0 and own_share <= amount));
alter table transaction_people
  add constraint transaction_people_amount_positive check (amount > 0),
  add constraint transaction_people_standalone_is_payable
    check (transaction_id is not null or (kind = 'share' and direction = 'i_owe')),
  add constraint transaction_people_settled_has_time
    check (not settled or settled_at is not null);
alter table recurring_payments
  add constraint recurring_payments_amount_positive check (amount > 0);
alter table category_budgets
  add constraint category_budgets_amount_positive check (monthly_amount > 0);
alter table accounts
  add constraint accounts_monthly_limit_range
    check (monthly_limit is null or monthly_limit >= 0);

-- Day of month the schedule is anchored to, so 31 Jan -> 28 Feb -> 31 Mar.
-- Null (existing rows) means "use next_due's day".
alter table recurring_payments
  add column if not exists anchor_day integer check (anchor_day between 1 and 31);

-- ── Foreign-key indexes ────────────────────────────────────────────
create index if not exists idx_transactions_account on transactions (account_id);
create index if not exists idx_transaction_people_transaction on transaction_people (transaction_id);
create index if not exists idx_transaction_people_person on transaction_people (person_id);
create index if not exists idx_monthly_summaries_user_month on monthly_summaries (user_id, month);
create index if not exists idx_recurring_payments_account on recurring_payments (account_id);
create index if not exists idx_recurring_payments_last_paid on recurring_payments (last_paid_transaction_id);

-- ── Save a transaction and its receivables as one unit ─────────────
-- p_links: null = leave links alone; [] = remove receivables;
--          [{"name": "...", "amount": 100}] = replace receivables.
-- The caller generates p_tx.id, so a retry updates instead of duplicating.
-- Runs as the caller: RLS still applies.
create or replace function save_transaction(p_tx jsonb, p_links jsonb default null)
returns void
language plpgsql security invoker set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_tx transactions;
  v_rep record;
  v_link record;
  v_person uuid;
  v_shares numeric;
begin
  if v_uid is null then raise exception 'Not signed in'; end if;
  v_tx := jsonb_populate_record(null::transactions, p_tx);

  if not exists (select 1 from accounts where id = v_tx.account_id and user_id = v_uid) then
    raise exception 'Unknown account';
  end if;

  select amount, direction into v_rep from transaction_people
    where transaction_id = v_tx.id and kind = 'repayment' limit 1;
  if found and (
    v_rep.amount <> v_tx.amount
    or v_tx.direction <> case when v_rep.direction = 'owes_me' then 'credit' else 'debit' end
    or coalesce(v_tx.is_split, false)
    or jsonb_array_length(coalesce(p_links, '[]'::jsonb)) > 0
  ) then
    raise exception 'This is a repayment. Delete it and record it again to change the amount.';
  end if;

  if p_links is not null and exists (
    select 1 from transaction_people s
    where s.transaction_id = v_tx.id and s.kind = 'share'
      and s.direction = 'owes_me' and s.settled
      and not exists (
        select 1 from jsonb_array_elements(p_links) l
          join people p on p.id = s.person_id
        where lower(btrim(l->>'name')) = lower(btrim(p.name))
          and (l->>'amount')::numeric = s.amount)
  ) then
    raise exception 'A share on this bill is already settled, so it cannot be changed.';
  end if;

  insert into transactions (id, user_id, account_id, amount, direction, category, note,
      merchant_raw, source, is_split, own_share, split_total, split_count, occurred_at)
  values (v_tx.id, v_uid, v_tx.account_id, v_tx.amount, v_tx.direction, v_tx.category,
      v_tx.note, v_tx.merchant_raw, coalesce(v_tx.source, 'manual'),
      coalesce(v_tx.is_split, false), v_tx.own_share, v_tx.split_total, v_tx.split_count,
      coalesce(v_tx.occurred_at, now()))
  on conflict (id) do update set
      account_id = excluded.account_id, amount = excluded.amount,
      direction = excluded.direction, category = excluded.category, note = excluded.note,
      merchant_raw = excluded.merchant_raw, source = excluded.source,
      is_split = excluded.is_split, own_share = excluded.own_share,
      split_total = excluded.split_total, split_count = excluded.split_count,
      occurred_at = excluded.occurred_at;

  if p_links is not null then
    delete from transaction_people
      where transaction_id = v_tx.id and kind = 'share'
        and direction = 'owes_me' and not settled;

    for v_link in
      select btrim(l->>'name') as name, (l->>'amount')::numeric as amount
      from jsonb_array_elements(p_links) l
    loop
      if coalesce(v_link.name, '') = '' then raise exception 'Every person needs a name'; end if;
      select id into v_person from people
        where user_id = v_uid and lower(btrim(name)) = lower(v_link.name)
        order by created_at limit 1;
      if v_person is null then
        insert into people (user_id, name) values (v_uid, v_link.name) returning id into v_person;
      end if;
      -- Settled shares were kept above; only add the ones that are missing.
      if not exists (select 1 from transaction_people
          where transaction_id = v_tx.id and person_id = v_person
            and kind = 'share' and direction = 'owes_me') then
        insert into transaction_people (user_id, transaction_id, person_id, amount, direction, kind)
        values (v_uid, v_tx.id, v_person, v_link.amount, 'owes_me', 'share');
      end if;
    end loop;
  end if;

  select sum(amount) into v_shares from transaction_people
    where transaction_id = v_tx.id and kind = 'share' and direction = 'owes_me';
  if v_shares is not null then
    if v_tx.direction <> 'debit' then
      raise exception 'A split bill must be money out.';
    end if;
    if v_tx.own_share is null or v_tx.own_share + v_shares <> v_tx.amount then
      raise exception 'Your share plus everyone else''s must equal the amount.';
    end if;
  end if;
end $$;

-- ── Record a repayment as one unit ─────────────────────────────────
-- The position is read here, under a lock, so a double tap or a stale screen
-- cannot over-repay. Landing on zero settles the whole history with one
-- settled_at, which is what identifies the batch if it is undone later.
create or replace function record_repayment(
  p_tx_id uuid, p_person_id uuid, p_account_id uuid, p_amount numeric)
returns void
language plpgsql security invoker set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_name text;
  v_net numeric;
  v_they_paid boolean;
begin
  if v_uid is null then raise exception 'Not signed in'; end if;
  select name into v_name from people
    where id = p_person_id and user_id = v_uid for update;
  if not found then raise exception 'Unknown person'; end if;
  if exists (select 1 from transactions where id = p_tx_id) then return; end if;
  if not exists (select 1 from accounts where id = p_account_id and user_id = v_uid) then
    raise exception 'Unknown account';
  end if;

  select coalesce(sum(amount
      * case when direction = 'owes_me' then 1 else -1 end
      * case when kind = 'repayment' then -1 else 1 end), 0)
    into v_net from transaction_people
    where user_id = v_uid and person_id = p_person_id and not settled;
  if p_amount is null or p_amount <= 0 or p_amount > abs(v_net) then
    raise exception 'Repayment must be between 0 and the % outstanding.', abs(v_net);
  end if;
  v_they_paid := v_net > 0;

  insert into transactions (id, user_id, account_id, amount, direction, category, note, source)
  values (p_tx_id, v_uid, p_account_id, p_amount,
    case when v_they_paid then 'credit' else 'debit' end, 'repayment',
    case when v_they_paid then 'Repayment from ' else 'Repayment to ' end || v_name, 'manual');
  insert into transaction_people (user_id, transaction_id, person_id, amount, direction, kind)
  values (v_uid, p_tx_id, p_person_id, p_amount,
    case when v_they_paid then 'owes_me' else 'i_owe' end, 'repayment');

  if p_amount = abs(v_net) then
    update transaction_people set settled = true, settled_at = now()
      where user_id = v_uid and person_id = p_person_id and not settled;
  end if;
end $$;

-- ── Deleting a repayment that settled a history reopens that history ─
create or replace function reopen_settlement_on_repayment_delete()
returns trigger
language plpgsql security invoker set search_path = public
as $$
begin
  update transaction_people set settled = false, settled_at = null
    where user_id = old.user_id and person_id = old.person_id
      and settled and settled_at = old.settled_at;
  return null;
end $$;

drop trigger if exists reopen_settlement on transaction_people;
create trigger reopen_settlement after delete on transaction_people
  for each row when (old.kind = 'repayment' and old.settled)
  execute function reopen_settlement_on_repayment_delete();

revoke execute on function save_transaction(jsonb, jsonb) from public, anon;
revoke execute on function record_repayment(uuid, uuid, uuid, numeric) from public, anon;
grant execute on function save_transaction(jsonb, jsonb) to authenticated;
grant execute on function record_repayment(uuid, uuid, uuid, numeric) to authenticated;

notify pgrst, 'reload schema';
