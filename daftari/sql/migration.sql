-- شغّله مرة واحدة في Supabase ← SQL Editor (بعد schema.sql)
-- يحفظ رابط مشاركة الزبون عند المالك فقط (محمي بـ RLS)، فيتزامن بين الأجهزة ويُعاد إرساله من أي جوال دون إبطال الرابط القديم
alter table public.customers add column if not exists share_token text;
-- لا تسمح بتنفيذ وظيفة الكشف إلا عبر أدوار Supabase المحددة.
revoke all on function public.statement(text) from public;
grant execute on function public.statement(text) to anon, authenticated;
