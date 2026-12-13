-- شغّله مرة واحدة في Supabase ← SQL Editor (بعد schema.sql)
-- يحفظ رابط مشاركة الزبون عند المالك فقط (محمي بـ RLS)، فيتزامن بين الأجهزة ويُعاد إرساله من أي جوال دون إبطال الرابط القديم
alter table public.customers add column if not exists share_token text;
-- أنشئ وظيفة الكشف إذا لم تكن موجودة؛ تعيد الحقول العامة اللازمة فقط.
create or replace function public.statement(p_token text) returns json
language sql stable security definer set search_path = '' as $$
  select json_build_object(
    'customer', json_build_object('id', c.id, 'name', c.name, 'opening_balance', c.opening_balance),
    'transactions', coalesce((select json_agg(json_build_object('customer_id', t.customer_id, 'type', t.type,
        'amount', t.amount, 'description', t.description, 'occurred_at', t.occurred_at))
      from public.transactions t where t.customer_id = c.id and not t.voided), '[]'::json))
  from public.customers c
  where c.token_hash = encode(sha256(convert_to(p_token, 'UTF8')), 'hex') and not c.deleted
$$;
-- لا تسمح بتنفيذ وظيفة الكشف إلا عبر أدوار Supabase المحددة.
revoke all on function public.statement(text) from public;
grant execute on function public.statement(text) to anon, authenticated;
