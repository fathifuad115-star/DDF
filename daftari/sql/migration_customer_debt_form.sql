-- Atomic debt entry with optional itemized stock. Run after
-- migration_mobile_inventory.sql.
create or replace function public.create_customer_debt(
  p_transaction_id uuid,
  p_customer_id uuid,
  p_items jsonb,
  p_additional_amount numeric default 0,
  p_description text default '',
  p_occurred_at timestamptz default now()
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_owner uuid := auth.uid();
  v_line record;
  v_product public.products%rowtype;
  v_items_total numeric(12,2) := 0;
  v_total numeric(12,2);
begin
  if v_owner is null then raise exception 'Authentication required'; end if;
  if p_additional_amount is null or p_additional_amount < 0 then
    raise exception 'Additional amount cannot be negative';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' then
    raise exception 'Items must be an array';
  end if;
  if exists (select 1 from public.transactions where id = p_transaction_id and owner = v_owner) then
    return p_transaction_id;
  end if;
  if not exists (
    select 1 from public.customers
    where id = p_customer_id and owner = v_owner and not deleted
  ) then
    raise exception 'Customer not found';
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
    v_items_total := v_items_total + round(v_line.quantity * v_product.sale_price, 2);
  end loop;

  v_total := v_items_total + p_additional_amount;
  if v_total <= 0 then raise exception 'Debt amount must be positive'; end if;

  insert into public.transactions(id, owner, customer_id, type, amount, description, occurred_at, voided)
  values (
    p_transaction_id, v_owner, p_customer_id, 'debt', v_total,
    coalesce(nullif(btrim(p_description), ''), 'Debt'), p_occurred_at, false
  );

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

revoke all on function public.create_customer_debt(uuid, uuid, jsonb, numeric, text, timestamptz) from public;
grant execute on function public.create_customer_debt(uuid, uuid, jsonb, numeric, text, timestamptz) to authenticated;
