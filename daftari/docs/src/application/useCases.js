import { KINDS } from '../domain/ledger.js';

/** حالة التطبيق: مصدر وحيد للحقيقة + Observer للواجهة، والحفظ عبر StatePort المحقون */
export class AppState {
  #subs = new Set();
  constructor(port, saved) { this.port = port; this.data = { customers: [], transactions: [], outbox: [], synced: false, last: 0, ...saved }; }
  subscribe(fn) { this.#subs.add(fn); return () => this.#subs.delete(fn); }
  notify() { this.#subs.forEach(fn => fn(this.data)); }
  async commit(mutate) { mutate(this.data); await this.port.save(this.data); this.notify(); }
}

export const upsert = (data, table, patch) => {
  const i = data[table].findIndex(x => x.id === patch.id);
  i < 0 ? data[table].push({ ...patch }) : (data[table][i] = { ...data[table][i], ...patch });
};

/** كل Use Case مسؤولية واحدة، ويعتمد على المنافذ فقط (Dependency Inversion) */
export function createUseCases({ state, session, sync, remote, cache, platform: p }) {
  const enqueue = async (table, patch) => {
    await state.commit(d => { upsert(d, table, patch); d.outbox.push({ table, row: patch }); });
    sync.run();
  };
  return {
    addCustomer: ({ name, phone, opening }) => enqueue('customers', { id: p.uuid(), name: name.trim(), phone: phone || '', opening_balance: opening.toNumber(), deleted: false }),
    editCustomer: (c, { name, phone }) => enqueue('customers', { id: c.id, name: name.trim() || c.name, phone }),
    deleteCustomer: c => enqueue('customers', { id: c.id, name: c.name, deleted: true }),
    record(customerId, kind, amount, description, date) {
      if (!KINDS[kind] || !amount.positive) throw new RangeError('حركة غير صالحة');
      return enqueue('transactions', { id: p.uuid(), customer_id: customerId, type: kind, amount: amount.toNumber(), description, occurred_at: (date ? new Date(`${date}T12:00`) : p.now()).toISOString(), voided: false });
    },
    voidTx(t, reason) {
      if (!reason?.trim()) throw new RangeError('سبب الإلغاء مطلوب');
      return enqueue('transactions', { id: t.id, customer_id: t.customer_id, type: t.type, amount: t.amount, voided: true, void_reason: reason.trim() });
    },
    async shareLink(c) {
      if (c.share_token) return c.share_token;
      const tk = p.randomToken();
      await enqueue('customers', { id: c.id, name: c.name, share_token: tk, token_hash: await p.sha256(tk) });
      return tk;
    },
    async login(user, password) {
      const email = user.trim().toLowerCase();
      if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) throw new RangeError('أدخل البريد الإلكتروني الكامل الذي سجلته في Supabase');
      await session.start(email, password);
      sync.run();
    },
    async logout() {
      if (state.data.outbox.length) throw new Error('انتظر اكتمال المزامنة قبل الخروج');
      await session.end();
      await state.commit(d => Object.assign(d, { customers: [], transactions: [], outbox: [], synced: false, last: 0 }));
    },
    async publicStatement(token) {
      try { const s = await remote.statement(token); await cache.set(`s:${token}`, s); return s; } catch { return cache.get(`s:${token}`); }
    },
  };
}
