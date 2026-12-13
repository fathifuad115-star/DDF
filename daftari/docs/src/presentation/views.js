import { KINDS, statementOf, balanceOf, ranking, dailySummary } from '../domain/ledger.js';
import { Money } from '../domain/money.js';

// طبقة العرض: دوال نقية (حالة ← HTML) بلا منطق أعمال ولا وصول للشبكة
const SHOP = 'دكانة أبو فتحي';
export const esc = s => String(s ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const day = d => new Date(d).toLocaleDateString('ar-PS-u-nu-latn');
const ils = m => `<span data-count="${m.toNumber()}">${m}</span> <small>₪</small>`;
const avatar = n => `<i class="av" style="--h:${[...n].reduce((h, c) => (h * 31 + c.charCodeAt(0)) % 360, 7)}">${esc([...n][0] || '?')}</i>`;

const rows = (c, txs, owner) => statementOf(c, txs).reverse().map((t, i) => `<li class="tx ${t.type}" style="--i:${i}">
  <div class="row"><b>${KINDS[t.type].label} ${Money.of(t.amount)}</b><span class="muted">الرصيد ${t.balance}</span></div>
  <div class="row"><small class="muted">${day(t.occurred_at)} ${esc(t.description)}</small>${owner ? `<button class="ghost" data-void="${t.id}">إلغاء</button>` : ''}</div></li>`).join('');

export const home = d => {
  const s = dailySummary(d.customers, d.transactions);
  return `<section class="hero"><p>إجمالي الديون</p><div class="big">${ils(s.total)}</div>
  <div class="chips"><span class="chip red">اليوم دين ${s.debt}</span><span class="chip mint">سداد ${s.payment}</span></div></section>
  <input id="q" type="search" placeholder="🔍 بحث بالاسم أو الهاتف">
  <ul class="list">${ranking(d.customers, d.transactions).map(({ customer: c, balance: b }, i) => `<li style="--i:${i}" data-q="${esc(c.name + ' ' + (c.phone || ''))}">
    <a class="card row" href="#c=${c.id}">${avatar(c.name)}<span class="grow">${esc(c.name)}<small class="muted">${esc(c.phone)}</small></span><b class="${b.positive ? 'red' : 'mint'}">${b} ₪</b></a></li>`).join('')
    || `<li class="card muted">${d.synced ? 'لا يوجد زبائن بعد' : 'جارٍ تحميل بياناتك من السحابة…'}</li>`}</ul>
  <details class="card"><summary>＋ زبون جديد</summary><form data-f="customer"><input name="name" placeholder="اسم الزبون" required><input name="phone" type="tel" placeholder="الهاتف (اختياري)"><input name="opening" inputmode="decimal" placeholder="رصيد افتتاحي (اختياري)"><button class="btn red">إضافة</button></form></details>`;
};

export const customer = (c, d) => `<section class="hero">${avatar(c.name)}<h2>${esc(c.name)}</h2><div class="big">${ils(balanceOf(c, d.transactions))}</div>
  <div class="row noprint"><button class="ghost" data-share="${c.id}">🔗 مشاركة</button><button class="ghost" data-edit="${c.id}">✏️ تعديل</button><button class="ghost" data-del="${c.id}">🗑️ حذف</button></div></section>
  <form class="card noprint" data-f="tx" data-id="${c.id}"><input name="amount" inputmode="decimal" placeholder="المبلغ" required><input name="description" placeholder="الوصف"><label class="muted">التاريخ (فارغ = الآن)<input name="date" type="date"></label>
  <div class="row"><button class="btn red" value="debt">إضافة دين</button><button class="btn mint" value="payment">تسجيل سداد</button></div></form>
  <ul class="list">${rows(c, d.transactions, true)}</ul>`;

export const report = d => {
  const list = ranking(d.customers, d.transactions).filter(r => r.balance.positive), total = list.reduce((s, r) => s.plus(r.balance), Money.of(0));
  return `<div class="row"><img src="icon-192.png" alt="شعار المحل" width="56" height="56"><div class="grow"><h2>${SHOP}</h2><small class="muted">تقرير الديون — ${day(Date.now())}</small></div></div>
  <input id="q" class="noprint" type="search" placeholder="تصفية بالاسم">
  <table><thead><tr><th>#</th><th>الزبون</th><th>الدين ₪</th></tr></thead><tbody>${list.map(({ customer: c, balance: b }, i) => `<tr data-q="${esc(c.name)}"><td>${i + 1}</td><td>${esc(c.name)}</td><td>${b}</td></tr>`).join('')}
  <tr class="sum"><th colspan="2">الإجمالي العام</th><th>${total}</th></tr></tbody></table><button class="btn red noprint" data-print>🖨️ طباعة A4</button>`;
};

export const shared = data => data === undefined ? '<p class="card">جارٍ التحميل…</p>' : data
  ? `<section class="hero"><p>${SHOP}</p><h2>${esc(data.customer.name)}</h2><p class="muted">رصيدك الحالي</p><div class="big">${ils(balanceOf(data.customer, data.transactions))}</div></section>
  <ul class="list">${rows(data.customer, data.transactions)}</ul><button class="btn noprint" data-print>🖨️ طباعة</button>` : '<p class="card">الرابط غير صالح أو لا يوجد اتصال.</p>';

export const login = err => `<section class="hero"><img class="logo" src="icon-192.png" alt="شعار المحل"><h1>دفتري</h1><p class="muted">${SHOP}</p>
  <form data-f="login"><label class="sr-only" for="login-email">البريد الإلكتروني</label><input id="login-email" name="user" type="email" placeholder="البريد الإلكتروني" autocomplete="username" inputmode="email" required><input name="password" type="password" placeholder="كلمة المرور" autocomplete="current-password" required><button class="btn red">دخول</button></form><p class="red" role="alert">${esc(err)}</p><small class="muted">استخدم البريد وكلمة المرور اللذين أُنشئ بهما حساب Supabase.</small></section>`;

export const shell = (body, { online, pending, last, error }) => `<header class="status noprint"><span class="chip ${online ? 'mint' : 'red'}">${online ? '● متصل' : '● بدون إنترنت'}</span>
  <span class="muted">${pending ? `⏳ ${pending} بانتظار المزامنة` : last ? `✅ ${new Date(last).toLocaleTimeString('ar-PS-u-nu-latn', { hour: '2-digit', minute: '2-digit' })}` : ''}</span><button class="ghost" data-sync aria-label="مزامنة">🔄</button></header>
  ${error ? `<p class="card red noprint">${esc(error)}</p>` : ''}${body}
  <nav class="noprint"><a href="#">🏠<small>الرئيسية</small></a><a href="#report">📄<small>التقرير</small></a><a href="#" data-out>🚪<small>خروج</small></a></nav>`;
