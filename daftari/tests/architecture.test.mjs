import test from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { Money } from '../docs/src/domain/money.js';
import { balanceOf, ranking } from '../docs/src/domain/ledger.js';
import { AppState, createUseCases } from '../docs/src/application/useCases.js';
import { Session, SyncService } from '../docs/src/application/sync.js';

// بدائل في الذاكرة تطبّق نفس المنافذ (Liskov): خادم واحد وجهازان
const server = () => {
  const t = { customers: new Map(), transactions: new Map() }, f = { push: 0 };
  return { t, f, pull: async table => [...t[table].values()],
    push: async (table, row) => { if (f.push-- > 0) throw new Error('offline'); t[table].set(row.id, { ...t[table].get(row.id), ...row }); } };
};
const device = async (remote, name) => {
  let n = 0, online = true;
  const platform = { uuid: () => `${name}${++n}`, now: () => new Date('2026-01-05T10:00:00Z'), online: () => online, randomToken: () => 'a'.repeat(64), sha256: async x => `#${x}` };
  const s = { access: 'a', refresh: 'r', exp: Infinity }, session = new Session({}, { get: async () => s, set: async () => {} });
  await session.restore();
  const state = new AppState({ save: async () => {} }), sync = new SyncService(state, session, remote, platform);
  return { state, sync, uc: createUseCases({ state, session, sync, remote, cache: {}, platform }), offline: () => (online = false), online: () => (online = true) };
};

test('Money: يقبل الأرقام العربية ويرفض غير الصالح', () => {
  assert.equal(Money.parse('١٢٫٥').minor, 1250);
  assert.throws(() => Money.parse('-5'), RangeError);
  assert.throws(() => Money.parse('1.234'), RangeError);
});
test('الرصيد = افتتاحي + ديون − سداد، والملغى لا يُحتسب', async () => {
  const a = await device(server(), 'A'); a.offline();
  await a.uc.addCustomer({ name: 'س', phone: '', opening: Money.of(10) });
  await a.uc.record('A1', 'debt', Money.parse('20.5'), '', '');
  await a.uc.record('A1', 'payment', Money.parse('5'), '', '');
  const d = a.state.data;
  assert.equal(balanceOf(d.customers[0], d.transactions).toString(), '25.50');
  await a.uc.voidTx(d.transactions[0], 'خطأ');
  assert.equal(balanceOf(d.customers[0], d.transactions).toString(), '5.00');
  assert.throws(() => a.uc.record('A1', 'gift', Money.of(1), '', ''), RangeError);
});
test('جهازان: ما يُسجَّل على الأول يظهر على الثاني بعد المزامنة', async () => {
  const srv = server(), a = await device(srv, 'A'), b = await device(srv, 'B');
  a.offline();
  await a.uc.addCustomer({ name: 'أبو علي', phone: '', opening: Money.of(0) });
  await a.uc.record('A1', 'debt', Money.parse('25.5'), 'خبز', '');
  assert.equal(a.state.data.outbox.length, 2);
  a.online(); await a.sync.run(); await b.sync.run();
  assert.equal(a.state.data.outbox.length, 0);
  const [{ customer, balance }] = ranking(b.state.data.customers, b.state.data.transactions);
  assert.deepEqual([customer.name, balance.toString()], ['أبو علي', '25.50']);
});
test('فشل الشبكة لا يفقد الحركات ولا يكرّرها', async () => {
  const srv = server(), a = await device(srv, 'A'); a.offline();
  await a.uc.addCustomer({ name: 'س', phone: '', opening: Money.of(0) }); a.online();
  srv.f.push = 1; await a.sync.run();
  assert.equal(a.state.data.outbox.length, 1); assert.match(a.sync.error, /offline/);
  await a.sync.run();
  assert.equal(a.state.data.outbox.length, 0); assert.equal(srv.t.customers.size, 1);
});
test('المزامنة ترسل الزبون قبل حركته وتحفظ كل إزالة من صندوق الصادر', async () => {
  const order = [], remote = {
    push: async (table, row) => { order.push([table, row.id]); },
    pull: async () => [],
  }, a = await device(remote, 'Q');
  await a.uc.addCustomer({ name: 'أ', phone: '', opening: Money.of(0) });
  await a.uc.record('Q1', 'debt', Money.of(2), '', '');
  await a.sync.run();
  assert.deepEqual(order.map(([table]) => table), ['customers', 'transactions']);
  assert.equal(a.state.data.outbox.length, 0);
});
test('الدخول يتطلب البريد الكامل ولا ينشئ جلسة ببريد افتراضي', async () => {
  const a = await device(server(), 'L');
  await assert.rejects(a.uc.login('Admin', 'x'), /البريد الإلكتروني الكامل/);
});
test('رابط الكشف يستخدم رمزًا عشوائيًا ويمكن إلغاؤه دون حذف حساب الزبون', async () => {
  const srv = server(), a = await device(srv, 'S');
  await a.uc.addCustomer({ name: 'زبون', phone: '', opening: Money.of(4) });
  const c = a.state.data.customers[0], token = await a.uc.shareLink(c);
  assert.match(token, /^[a-f0-9]{64}$/);
  assert.equal(a.state.data.customers[0].token_hash, `#${token}`);
  assert.equal(srv.t.customers.get(c.id).token_hash, `#${token}`);
  await a.uc.revokeShare(a.state.data.customers[0]);
  assert.equal(a.state.data.customers[0].share_token, null);
  assert.equal(a.state.data.customers[0].token_hash, null);
  assert.equal(a.state.data.customers[0].deleted, false);
  assert.equal(srv.t.customers.get(c.id).token_hash, null);
});
test('الكشف العام لا يستخدم cache محليًا ويمنع الرموز غير الصالحة', async () => {
  let calls = 0;
  const a = await device({ ...server(), statement: async token => { calls++; return { customer: { name: 'س' }, transactions: [] }; } }, 'P');
  assert.equal(await a.uc.publicStatement('short'), null);
  assert.equal(calls, 0);
  const data = await a.uc.publicStatement('a'.repeat(64));
  assert.equal(data.customer.name, 'س');
  assert.equal(calls, 1);
});
test('حالة التطبيق تحفظ التغييرات عبر المنفذ قبل إشعار الواجهة', async () => {
  let persisted = null, notified = false;
  const state = new AppState({ save: async value => { persisted = structuredClone(value); } });
  state.subscribe(() => { notified = true; });
  await state.commit(d => d.customers.push({ id: 'c1', name: 'محفوظ' }));
  assert.equal(persisted.customers[0].name, 'محفوظ');
  assert.equal(notified, true);
});
test('Supabase Gateway يرسل مفتاح publishable وبيانات الدخول ويعرض رسالة الخطأ', async () => {
  const { SupabaseGateway } = await import('../docs/src/infrastructure/supabase.js');
  const calls = [], gateway = new SupabaseGateway({ url: 'https://example.supabase.co', key: 'sb_publishable_test' }, async (url, init) => {
    calls.push({ url, init });
    return { ok: true, text: async () => JSON.stringify({ access_token: 'a', refresh_token: 'r', expires_in: 3600 }) };
  });
  const session = await gateway.login('owner@example.com', 'secret');
  assert.equal(session.access, 'a');
  assert.equal(calls[0].init.headers.apikey, 'sb_publishable_test');
  assert.deepEqual(JSON.parse(calls[0].init.body), { email: 'owner@example.com', password: 'secret' });
  const bad = new SupabaseGateway({ url: 'https://example.supabase.co', key: 'k' }, async () => ({ ok: false, status: 401, text: async () => '{"msg":"Invalid login credentials"}' }));
  await assert.rejects(bad.login('owner@example.com', 'bad'), e => e.status === 401 && e.message === 'Invalid login credentials');
});
test('الواجهة: كل الشاشات تُرسم ولا تسمح بحقن HTML', async () => {
  const v = await import('../docs/src/presentation/views.js'), a = await device(server(), 'A'); a.offline();
  await a.uc.addCustomer({ name: '<b>x</b>', phone: '1', opening: Money.of(0) });
  await a.uc.record('A1', 'debt', Money.of(5), '<i>', '');
  const d = a.state.data, c = d.customers[0];
  for (const html of [v.home(d), v.customer(c, d), v.editDialog(c), v.deleteDialog(c), v.voidDialog(d.transactions[0]), v.report(d), v.shared({ customer: c, transactions: d.transactions }), v.login('x'), v.shell('', { online: true, pending: 0, last: 0, error: '' })])
    assert.ok(html.length > 20 && !html.includes('<b>x</b>') && !html.includes('<i>'));
  assert.match(v.customer(c, d), /data-edit=.*<svg/);
  assert.match(v.customer(c, d), /data-del=/);
  assert.match(v.editDialog(c), /data-f="edit"/);
  assert.match(v.deleteDialog(c), /data-f="delete"/);
});

test('PWA: اسم RASEED وأيقونات التثبيت متوفرة', () => {
  const manifest = JSON.parse(readFileSync(new URL('../docs/manifest.webmanifest', import.meta.url)));
  assert.equal(manifest.name, 'RASEED');
  assert.equal(manifest.short_name, 'رصيد');
  for (const icon of manifest.icons) {
    assert.ok(existsSync(new URL(`../docs/${icon.src}`, import.meta.url)));
  }
  assert.ok(existsSync(new URL('../docs/favicon.ico', import.meta.url)));
  assert.ok(existsSync(new URL('../docs/apple-touch-icon.png', import.meta.url)));
});
