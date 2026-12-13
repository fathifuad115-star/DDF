// بوابة Supabase (Auth + REST): تنفّذ AuthPort وRemotePort، وكل تفاصيل HTTP محصورة هنا
export class SupabaseGateway {
  #session = s => ({ access: s.access_token, refresh: s.refresh_token, exp: Date.now() + (s.expires_in - 60) * 1000 });
  constructor({ url, key }, http = fetch.bind(globalThis)) { this.base = url.replace(/\/(rest\/v1\/?)?$/, ''); this.key = key; this.http = http; }
  async #call(path, { body, token, prefer } = {}) {
    const r = await this.http(this.base + path, {
      method: body ? 'POST' : 'GET',
      headers: { apikey: this.key, 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }), ...(prefer && { Prefer: prefer }) },
      body: body && JSON.stringify(body),
    });
    const text = await r.text();
    if (!r.ok) throw Object.assign(new Error(text), { status: r.status });
    return text ? JSON.parse(text) : null;
  }
  async login(email, password) { return this.#session(await this.#call('/auth/v1/token?grant_type=password', { body: { email, password } })); }
  async refresh({ refresh }) { return this.#session(await this.#call('/auth/v1/token?grant_type=refresh_token', { body: { refresh_token: refresh } })); }
  push(table, row, token) { return this.#call(`/rest/v1/${table}?on_conflict=id`, { body: row, token, prefer: 'resolution=merge-duplicates,return=minimal' }); }
  async pull(table, token) {
    const all = [];
    for (let o = 0, n = 1000; n === 1000; o += 1000) { const page = await this.#call(`/rest/v1/${table}?select=*&order=id&limit=1000&offset=${o}`, { token }); all.push(...page); n = page.length; }
    return all;
  }
  statement(shareToken) { return this.#call('/rest/v1/rpc/statement', { body: { p_token: shareToken } }); }
}
