-- What a standalone payable was for ("Cab to the airport"). A payable has no
-- transaction, so it had nowhere to keep this. Additive: no row is rewritten.
alter table transaction_people add column if not exists note text;

notify pgrst, 'reload schema';
