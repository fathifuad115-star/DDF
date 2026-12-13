// تنفيذ المنافذ على المتصفح: IndexedDB للتخزين المحلي + خدمات المنصة
const open = () => new Promise((ok, no) => {
  const r = indexedDB.open('daftar', 1);
  r.onupgradeneeded = () => r.result.createObjectStore('kv');
  r.onsuccess = () => ok(r.result); r.onerror = () => no(r.error);
});
export class IdbKv {
  #db = open();
  async #tx(mode, fn) {
    const tx = (await this.#db).transaction('kv', mode), q = fn(tx.objectStore('kv'));
    return new Promise((ok, no) => { tx.oncomplete = () => ok(q.result); tx.onerror = () => no(tx.error); });
  }
  get(key) { return this.#tx('readonly', s => s.get(key)); }
  set(key, value) { return this.#tx('readwrite', s => s.put(value, key)); }
}
export const statePort = kv => ({ save: d => kv.set('state', d) });
export const sessionPort = kv => ({ get: () => kv.get('session'), set: s => kv.set('session', s) });
const hex = b => [...new Uint8Array(b)].map(x => x.toString(16).padStart(2, '0')).join('');
export const platform = {
  uuid: () => crypto.randomUUID(), now: () => new Date(), online: () => navigator.onLine,
  randomToken: () => hex(crypto.getRandomValues(new Uint8Array(32))),
  sha256: async t => hex(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(t))),
};
