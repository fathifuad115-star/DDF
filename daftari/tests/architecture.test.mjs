import test from 'node:test';
import assert from 'node:assert/strict';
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
  const platform = { uuid: () => `${name}${++n}`, now: () => new Date('2026-01-05T10:00:00Z'), online: () => online, randomToken: () => 'tok', sha256: async x => `#${x}` };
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
test('الواجهة: كل الشاشات تُرسم ولا تسمح بحقن HTML', async () => {
  const v = await import('../docs/src/presentation/views.js'), a = await device(server(), 'A'); a.offline();
  await a.uc.addCustomer({ name: '<b>x</b>', phone: '1', opening: Money.of(0) });
  await a.uc.record('A1', 'debt', Money.of(5), '<i>', '');
  const d = a.state.data, c = d.customers[0];
  for (const html of [v.home(d), v.customer(c, d), v.report(d), v.shared({ customer: c, transactions: d.transactions }), v.login('x'), v.shell('', { online: true, pending: 0, last: 0, error: '' })])
    assert.ok(html.length > 20 && !html.includes('<b>x</b>') && !html.includes('<i>'));
});
