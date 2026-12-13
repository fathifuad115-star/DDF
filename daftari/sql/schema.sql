create table public.customers (
  id uuid primary key,
  owner uuid not null default auth.uid() references auth.users,
  name text not null check (name <> ''),
  phone text,
  opening_balance numeric(12,2) not null default 0,
  token_hash text unique,
  deleted boolean not null default false,
  created_at timestamptz not null default now()
);
create table public.transactions (
  id uuid primary key,
  owner uuid not null default auth.uid() references auth.users,
  customer_id uuid not null references public.customers,
  type text not null check (type in ('debt','payment')),
  amount numeric(12,2) not null check (amount > 0),
  description text,
  occurred_at timestamptz not null default now(),
  voided boolean not null default false,
  void_reason text
);
create index on public.transactions (customer_id, occurred_at);

alter table public.customers enable row level security;
alter table public.transactions enable row level security;
create policy own_customers on public.customers to authenticated
  using (owner = auth.uid()) with check (owner = auth.uid());
create policy read_tx on public.transactions for select to authenticated using (owner = auth.uid());
create policy add_tx on public.transactions for insert to authenticated with check (
  owner = auth.uid() and exists (select 1 from public.customers c where c.id = customer_id and c.owner = auth.uid()));
create policy edit_tx on public.transactions for update to authenticated
  using (owner = auth.uid()) with check (owner = auth.uid());
grant select, insert, update on public.customers, public.transactions to authenticated;

-- الحركة المالية لا تتغير ولا تُحذف، تُلغى فقط
create function public.freeze_tx() returns trigger language plpgsql as $$
begin
  if (new.customer_id, new.type, new.amount) is distinct from (old.customer_id, old.type, old.amount)
     or (old.voided and not new.voided) then
    raise exception 'entry is immutable';
  end if;
  return new;
end $$;
create trigger freeze_tx before update on public.transactions for each row execute function public.freeze_tx();

-- صفحة الزبون: ترجع بياناته فقط، بدون الهاتف
create function public.statement(p_token text) returns json
language sql stable security definer set search_path = '' as $$
  select json_build_object(
    'customer', json_build_object('id', c.id, 'name', c.name, 'opening_balance', c.opening_balance),
    'transactions', coalesce((select json_agg(json_build_object('customer_id', t.customer_id, 'type', t.type,
        'amount', t.amount, 'description', t.description, 'occurred_at', t.occurred_at))
      from public.transactions t where t.customer_id = c.id and not t.voided), '[]'::json))
  from public.customers c
  where c.token_hash = encode(sha256(convert_to(p_token, 'UTF8')), 'hex') and not c.deleted
$$;
revoke all on function public.statement(text) from public;
grant execute on function public.statement(text) to anon, authenticated;
