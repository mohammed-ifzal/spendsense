-- Daily AI limits and account deletion. Additive only: no existing row, column
-- or constraint is changed.

-- ── How many AI requests a user made today ─────────────────────────
-- parse = a sentence or a month summary, ask = a question in Ask,
-- step = the follow-up requests Ask makes while it looks things up.
create table if not exists ai_usage (
  user_id uuid not null references auth.users on delete cascade,
  day date not null,
  kind text not null check (kind in ('parse', 'ask', 'step')),
  used integer not null default 0 check (used >= 0),
  primary key (user_id, day, kind)
);

alter table ai_usage enable row level security;

-- Users can see their own count but never change it: only claude-proxy
-- writes here, with the service role.
revoke all on ai_usage from anon, authenticated;
grant select on ai_usage to authenticated;
grant all on ai_usage to service_role;
drop policy if exists "read own ai_usage" on ai_usage;
create policy "read own ai_usage" on ai_usage
  for select to authenticated using (user_id = (select auth.uid()));

-- Counts one request. False when today's limit is already used up. One
-- statement, so parallel requests can't slip past the limit.
create or replace function take_ai_quota(p_user uuid, p_kind text, p_limit integer)
returns boolean
language plpgsql security invoker set search_path = public
as $$
begin
  if p_limit < 1 then return false; end if;
  insert into ai_usage as u (user_id, day, kind, used)
  values (p_user, (now() at time zone 'Asia/Kolkata')::date, p_kind, 1)
  on conflict (user_id, day, kind) do update set used = u.used + 1
    where u.used < p_limit;
  return found;
end $$;

-- ── Everything a user has stored, in one transaction ───────────────
-- Called by the delete-account function, which then removes the login itself.
create or replace function delete_user_data(p_user uuid)
returns void
language plpgsql security invoker set search_path = public
as $$
begin
  if p_user is null then raise exception 'No user given'; end if;
  delete from transaction_people where user_id = p_user;
  delete from recurring_payments where user_id = p_user;
  delete from transactions where user_id = p_user;
  delete from people where user_id = p_user;
  delete from category_budgets where user_id = p_user;
  delete from monthly_summaries where user_id = p_user;
  delete from ai_usage where user_id = p_user;
  delete from accounts where user_id = p_user;
end $$;

-- Server side only. The app can't call either of these.
revoke execute on function take_ai_quota(uuid, text, integer) from public, anon, authenticated;
revoke execute on function delete_user_data(uuid) from public, anon, authenticated;
grant execute on function take_ai_quota(uuid, text, integer) to service_role;
grant execute on function delete_user_data(uuid) to service_role;

notify pgrst, 'reload schema';
