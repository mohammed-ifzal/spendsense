-- Split semantics:
-- transactions.amount = real money that moved (bank-true), never a share.
-- own_share carries the user's personal portion for analytics; payables
-- ("someone else paid") are standalone transaction_people rows with no
-- transaction until actually repaid.

alter table transactions add column if not exists own_share numeric(12,2);

alter table transaction_people alter column transaction_id drop not null;

-- Existing fronted splits stored amount = my share, split_total = full bill.
-- Real money moved was the full bill: promote it into amount, preserve my
-- share in own_share. Only rows with owes_me receivables qualify — those
-- are provably "I fronted the bill". Metadata-only NL splits (no people
-- linked) stay untouched: for those, "my share" may genuinely be all that
-- left the account.
update transactions t
set own_share = amount,
    amount    = split_total
where is_split
  and split_total is not null
  and own_share is null
  and exists (
    select 1 from transaction_people tp
    where tp.transaction_id = t.id
      and tp.direction = 'owes_me'
      and tp.kind = 'share'
  );
