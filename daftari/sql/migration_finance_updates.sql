-- Daftari finance updates. Run after migration_mobile_inventory.sql.
-- Opening cash is intentionally not inferred by the app; cash comes only from
-- recorded customer payments, incoming transfers, purchases, and expenses.

create table if not exists public.transfers (
  id uuid primary key,
  owner uuid not null default auth.uid() references auth.users,
  sender_name text not null check (btrim(sender_name) <> ''),
  sender_phone text,
  amount numeric(12,2) not null check (amount > 0),
  note text,
  occurred_at timestamptz not null default now(),
  voided boolean not null default false,
  void_reason text,
  created_at timestamptz not null default now()
);

create index if not exists transfers_owner_date_idx
  on public.transfers(owner, occurred_at desc);

alter table public.transfers enable row level security;
drop policy if exists transfers_owner on public.transfers;
create policy transfers_owner on public.transfers for all to authenticated
  using (owner = auth.uid()) with check (owner = auth.uid());
grant select, insert, update on public.transfers to authenticated;

create or replace function public.freeze_transfer() returns trigger
language plpgsql set search_path = '' as $$
begin
  if (new.owner, new.sender_name, new.sender_phone, new.amount, new.occurred_at)
    is distinct from (old.owner, old.sender_name, old.sender_phone, old.amount, old.occurred_at)
    or (old.voided and not new.voided) then
    raise exception 'transfer is immutable; cancel and re-enter it';
  end if;
  return new;
end $$;
drop trigger if exists freeze_transfer on public.transfers;
create trigger freeze_transfer before update on public.transfers
  for each row execute function public.freeze_transfer();
revoke all on function public.freeze_transfer() from public;
