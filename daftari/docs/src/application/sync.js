import { upsert } from './useCases.js';

/** الجلسة: تحتفظ بالتوكن وتجدده عند الحاجة (مسؤولية واحدة) */
export class Session {
  constructor(auth, port) { this.auth = auth; this.port = port; this.cur = null; }
  get active() { return !!this.cur; }
  async restore() { this.cur = (await this.port.get()) ?? null; }
  async start(email, password) { await this.#set(await this.auth.login(email, password)); }
  async token() { if (Date.now() > this.cur.exp) await this.#set(await this.auth.refresh(this.cur)); return this.cur.access; }
  expire() { if (this.cur) this.cur.exp = 0; }
  end() { return this.#set(null); }
  async #set(s) { this.cur = s; await this.port.set(s); }
}

/** المزامنة: Outbox يُرسل بالترتيب (upsert idempotent بالـ uuid) ثم تُسحب آخر نسخة وتُدمج محليًا */
export class SyncService {
  #running = null;
  error = '';
  constructor(state, session, remote, platform) { Object.assign(this, { state, session, remote, platform }); }
  async run() {
    if (!this.session.active || !this.platform.online()) return;
    if (this.#running) {
      await this.#running;
      if (this.session.active && this.state.data.outbox.length && !this.error && this.platform.online()) return this.run();
      return;
    }
    const work = this.#execute(); this.#running = work;
    try {
      await work;
    } finally { if (this.#running === work) this.#running = null; }
    if (this.session.active && this.state.data.outbox.length && !this.error && this.platform.online()) return this.run();
  }
  async #execute() {
    try {
      const token = await this.session.token(), d = this.state.data;
      while (d.outbox.length) {
        const { table, row } = d.outbox[0];
        await this.remote.push(table, row, token);
        await this.state.commit(x => void x.outbox.shift());
      }
      const fresh = { customers: await this.remote.pull('customers', token), transactions: await this.remote.pull('transactions', token) };
      await this.state.commit(x => {
        Object.assign(x, fresh, { synced: true, last: Date.now() });
        x.outbox.forEach(({ table, row }) => upsert(x, table, row));
      });
      this.error = '';
    } catch (e) {
      this.error = String(e.message).slice(0, 200);
      if (e.status === 401) this.session.expire();
      if (/refresh_token|invalid_grant/.test(e.message)) { await this.session.end(); this.error = 'انتهت الجلسة، سجّل الدخول من جديد (بياناتك المحفوظة لن تضيع)'; }
    } finally { this.state.notify(); }
  }
}
