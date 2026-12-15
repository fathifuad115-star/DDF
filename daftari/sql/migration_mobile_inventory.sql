-- Daftari mobile: inventory, sales, expenses, and owner settings.
-- Run after schema.sql and migration.sql. All monetary columns use numeric(12,2).

create table if not exists public.products (
  id uuid primary key,
  owner uuid not null default auth.uid() references auth.users,
  name text not null check (btrim(name) <> ''),
  category text not null default 'General',
  unit text not null default 'pcs',
  image_url text,
  qty_on_hand numeric(14,3) not null default 0 check (qty_on_hand >= 0),
  reorder_level numeric(14,3) not null default 0 check (reorder_level >= 0),
  cost_price numeric(12,2) not null default 0 check (cost_price >= 0),
  sale_price numeric(12,2) not null default 0 check (sale_price >= 0),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.inventory_movements (
  id uuid primary key,
  owner uuid not null default auth.uid() references auth.users,
  product_id uuid not null references public.products(id) on delete restrict,
  movement_type text not null check (movement_type in ('purchase','sale','adjustment')),
  quantity numeric(14,3) not null check (quantity > 0),
  unit_cost numeric(12,2) not null default 0 check (unit_cost >= 0),
  note text,
  source_transaction_id uuid references public.transactions(id) on delete restrict,
  occurred_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create table if not exists public.sale_items (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null default auth.uid() references auth.users,
  transaction_id uuid not null references public.transactions(id) on delete restrict,
  product_id uuid references public.products(id) on delete set null,
  product_name text not null,
  quantity numeric(14,3) not null check (quantity > 0),
  unit_price numeric(12,2) not null check (unit_price >= 0),
  unit_cost numeric(12,2) not null check (unit_cost >= 0),
  created_at timestamptz not null default now()
);

create table if not exists public.expenses (
  id uuid primary key,
  owner uuid not null default auth.uid() references auth.users,
  title text not null check (btrim(title) <> ''),
  category text not null default 'General',
  amount numeric(12,2) not null check (amount > 0),
  incurred_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create table if not exists public.store_settings (
  owner uuid primary key default auth.uid() references auth.users,
  store_name text not null default 'Daftari',
  opening_cash numeric(12,2) not null default 0 check (opening_cash >= 0),
  background_url text,
  brand_color text not null default 'ff137c6e',
  updated_at timestamptz not null default now()
);

create index if not exists products_owner_active_idx on public.products(owner, active);
create index if not exists movements_owner_date_idx on public.inventory_movements(owner, occurred_at desc);
create index if not exists sale_items_owner_date_idx on public.sale_items(owner, created_at desc);
create index if not exists expenses_owner_date_idx on public.expenses(owner, incurred_at desc);

alter table public.products enable row level security;
alter table public.inventory_movements enable row level security;
alter table public.sale_items enable row level security;
alter table public.expenses enable row level security;
alter table public.store_settings enable row level security;

drop policy if exists products_owner on public.products;
create policy products_owner on public.products for all to authenticated
  using (owner = auth.uid()) with check (owner = auth.uid());
drop policy if exists movements_read_owner on public.inventory_movements;
create policy movements_read_owner on public.inventory_movements for select to authenticated
  using (owner = auth.uid());
drop policy if exists sale_items_read_owner on public.sale_items;
create policy sale_items_read_owner on public.sale_items for select to authenticated
  using (owner = auth.uid());
drop policy if exists expenses_owner on public.expenses;
create policy expenses_owner on public.expenses for all to authenticated
  using (owner = auth.uid()) with check (owner = auth.uid());
drop policy if exists settings_owner on public.store_settings;
create policy settings_owner on public.store_settings for all to authenticated
  using (owner = auth.uid()) with check (owner = auth.uid());

grant select, insert, update, delete on public.products, public.expenses, public.store_settings to authenticated;
grant select on public.inventory_movements, public.sale_items to authenticated;

-- Purchasing updates stock and weighted-average cost in one transaction.
create or replace function public.record_stock_purchase(
  p_movement_id uuid,
  p_product_id uuid,
  p_quantity numeric,
  p_unit_cost numeric,
  p_note text default '',
  p_occurred_at timestamptz default now()
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_owner uuid := auth.uid();
  v_product public.products%rowtype;
  v_new_quantity numeric(14,3);
  v_average_cost numeric(12,2);
begin
  if v_owner is null then raise exception 'Authentication required'; end if;
  if p_quantity <= 0 or p_unit_cost < 0 then raise exception 'Invalid purchase values'; end if;
  if exists (select 1 from public.inventory_movements where id = p_movement_id and owner = v_owner) then
    return p_movement_id;
  end if;

  select * into v_product from public.products
    where id = p_product_id and owner = v_owner and active for update;
  if not found then raise exception 'Product not found'; end if;

  v_new_quantity := v_product.qty_on_hand + p_quantity;
  v_average_cost := case when v_new_quantity = 0 then p_unit_cost
    else round(((v_product.qty_on_hand * v_product.cost_price) + (p_quantity * p_unit_cost)) / v_new_quantity, 2) end;

  update public.products set qty_on_hand = v_new_quantity, cost_price = v_average_cost
    where id = p_product_id and owner = v_owner;
  insert into public.inventory_movements(id, owner, product_id, movement_type, quantity, unit_cost, note, occurred_at)
    values (p_movement_id, v_owner, p_product_id, 'purchase', p_quantity, p_unit_cost, nullif(btrim(p_note), ''), p_occurred_at);
  return p_movement_id;
end;
$$;

-- A sale is atomic: validate stock, write the existing debt ledger, snapshot line prices,
-- and decrement inventory. Retrying the same transaction UUID never decrements stock twice.
create or replace function public.create_customer_sale(
  p_transaction_id uuid,
  p_customer_id uuid,
  p_items jsonb,
  p_description text default '',
  p_occurred_at timestamptz default now()
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_owner uuid := auth.uid();
  v_line record;
  v_product public.products%rowtype;
  v_total numeric(12,2) := 0;
begin
  if v_owner is null then raise exception 'Authentication required'; end if;
  if exists (select 1 from public.transactions where id = p_transaction_id and owner = v_owner) then
    return p_transaction_id;
  end if;
  if not exists (select 1 from public.customers where id = p_customer_id and owner = v_owner and not deleted) then
    raise exception 'Customer not found';
  end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'A sale needs at least one item';
  end if;

  for v_line in
    select product_id, sum(quantity)::numeric as quantity
      from jsonb_to_recordset(p_items) as item(product_id uuid, quantity numeric)
      group by product_id order by product_id
  loop
    if v_line.quantity <= 0 then raise exception 'Invalid item quantity'; end if;
    select * into v_product from public.products
      where id = v_line.product_id and owner = v_owner and active for update;
    if not found then raise exception 'Product not found'; end if;
    if v_product.qty_on_hand < v_line.quantity then
      raise exception 'Insufficient stock for %', v_product.name;
    end if;
    v_total := v_total + round(v_line.quantity * v_product.sale_price, 2);
  end loop;
  if v_total <= 0 then raise exception 'Sale total must be positive'; end if;

  insert into public.transactions(id, owner, customer_id, type, amount, description, occurred_at, voided)
    values (p_transaction_id, v_owner, p_customer_id, 'debt', v_total,
      coalesce(nullif(btrim(p_description), ''), 'Product sale'), p_occurred_at, false);

  for v_line in
    select product_id, sum(quantity)::numeric as quantity
      from jsonb_to_recordset(p_items) as item(product_id uuid, quantity numeric)
      group by product_id order by product_id
  loop
    select * into v_product from public.products
      where id = v_line.product_id and owner = v_owner for update;
    update public.products set qty_on_hand = qty_on_hand - v_line.quantity
      where id = v_product.id and owner = v_owner;
    insert into public.sale_items(owner, transaction_id, product_id, product_name, quantity, unit_price, unit_cost)
      values (v_owner, p_transaction_id, v_product.id, v_product.name, v_line.quantity, v_product.sale_price, v_product.cost_price);
    insert into public.inventory_movements(id, owner, product_id, movement_type, quantity, unit_cost, note, source_transaction_id, occurred_at)
      values (gen_random_uuid(), v_owner, v_product.id, 'sale', v_line.quantity, v_product.cost_price,
        coalesce(nullif(btrim(p_description), ''), 'Customer sale'), p_transaction_id, p_occurred_at);
  end loop;
  return p_transaction_id;
end;
$$;

revoke all on function public.record_stock_purchase(uuid, uuid, numeric, numeric, text, timestamptz) from public;
revoke all on function public.create_customer_sale(uuid, uuid, jsonb, text, timestamptz) from public;
grant execute on function public.record_stock_purchase(uuid, uuid, numeric, numeric, text, timestamptz) to authenticated;
grant execute on function public.create_customer_sale(uuid, uuid, jsonb, text, timestamptz) to authenticated;

-- Voiding a product sale restores its stock exactly once; the financial row stays in the ledger.
create or replace function public.restore_sale_stock_on_void() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_item record;
begin
  if new.voided and not old.voided then
    for v_item in select product_id, product_name, quantity, unit_cost
      from public.sale_items where transaction_id = new.id and owner = new.owner
    loop
      if v_item.product_id is not null then
        update public.products set qty_on_hand = qty_on_hand + v_item.quantity
          where id = v_item.product_id and owner = new.owner;
        insert into public.inventory_movements(id, owner, product_id, movement_type, quantity, unit_cost,
          note, source_transaction_id, occurred_at)
          values (gen_random_uuid(), new.owner, v_item.product_id, 'adjustment', v_item.quantity,
            v_item.unit_cost, 'Voided sale: ' || coalesce(new.void_reason, ''), new.id, now());
      end if;
    end loop;
  end if;
  return new;
end;
$$;
drop trigger if exists restore_sale_stock_after_void on public.transactions;
create trigger restore_sale_stock_after_void after update of voided on public.transactions
  for each row execute function public.restore_sale_stock_on_void();
revoke all on function public.restore_sale_stock_on_void() from public;

-- The existing anonymous statement link remains limited to public-safe fields,
-- and now includes product snapshots for sales on a customer's account.
create or replace function public.statement(p_token text) returns json
language sql stable security definer set search_path = '' as $$
  select json_build_object(
    'customer', json_build_object('id', c.id, 'name', c.name, 'opening_balance', c.opening_balance),
    'transactions', coalesce((
      select json_agg(json_build_object(
        'id', t.id,
        'customer_id', t.customer_id,
        'type', t.type,
        'amount', t.amount,
        'description', t.description,
        'occurred_at', t.occurred_at,
        'items', coalesce((
          select json_agg(json_build_object(
            'name', si.product_name,
            'quantity', si.quantity,
            'unit_price', si.unit_price
          ) order by si.created_at, si.id)
          from public.sale_items si
          where si.transaction_id = t.id and si.owner = t.owner
        ), '[]'::json)
      ) order by t.occurred_at)
      from public.transactions t
      where t.customer_id = c.id and t.owner = c.owner and not t.voided
    ), '[]'::json)
  )
  from public.customers c
  where c.token_hash = encode(sha256(convert_to(p_token, 'UTF8')), 'hex') and not c.deleted
$$;
revoke all on function public.statement(text) from public;
grant execute on function public.statement(text) to anon, authenticated;

-- Product and store images are public assets; only the signed-in owner can upload to their own folder.
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('shop-assets', 'shop-assets', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = true, file_size_limit = 5242880,
  allowed_mime_types = array['image/jpeg','image/png','image/webp'];
drop policy if exists shop_assets_owner_insert on storage.objects;
create policy shop_assets_owner_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'shop-assets' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists shop_assets_owner_update on storage.objects;
create policy shop_assets_owner_update on storage.objects for update to authenticated
  using (bucket_id = 'shop-assets' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'shop-assets' and (storage.foldername(name))[1] = auth.uid()::text);
