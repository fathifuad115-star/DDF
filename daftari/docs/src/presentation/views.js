import { KINDS, statementOf, balanceOf, ranking, dailySummary } from '../domain/ledger.js';
import { Money } from '../domain/money.js';

// طبقة العرض: دوال نقية (حالة ← HTML) بلا منطق أعمال ولا وصول للشبكة
const SHOP = 'دكانة أبو فتحي';
export const esc = s => String(s ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const iconPaths = {
  add: '<path d="M12 5v14M5 12h14"/>', search: '<circle cx="11" cy="11" r="7"/><path d="m20 20-4-4"/>',
  link: '<path d="M10 13a5 5 0 0 0 7.1 0l3-3a5 5 0 0 0-7.1-7.1l-1.7 1.7M14 11a5 5 0 0 0-7.1 0l-3 3a5 5 0 0 0 7.1 7.1l1.7-1.7"/>',
  edit: '<path d="M12 20h9"/><path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L8 18l-4 1 1-4Z"/>',
  trash: '<path d="M3 6h18M8 6V4h8v2m3 0-1 14H6L5 6m4 4v6m6-6v6"/>',
  revoke: '<path d="M10 13a5 5 0 0 0 7.1 0l3-3a5 5 0 0 0-7.1-7.1l-1.7 1.7M14 11a5 5 0 0 0-7.1 0l-3 3a5 5 0 0 0 7.1 7.1l1.7-1.7M3 3l18 18"/>',
  sync: '<path d="M20 7v5h-5M4 17v-5h5"/><path d="M5.6 9A7 7 0 0 1 18 6l2 6M4 12l2 6a7 7 0 0 0 12.4-3"/>',
  home: '<path d="m3 10 9-7 9 7v10a1 1 0 0 1-1 1h-6v-7h-4v7H4a1 1 0 0 1-1-1Z"/>',
  report: '<path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8Z"/><path d="M14 2v6h6M8 13h8m-8 4h8"/>',
  logout: '<path d="M10 17l5-5-5-5m5 5H3"/><path d="M12 3h7a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-7"/>',
  print: '<path d="M6 9V2h12v7M6 18H4a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-2"/><path d="M6 14h12v8H6z"/>',
  undo: '<path d="M3 7v6h6M4 13a8 8 0 1 0 2-6L3 10"/>',
  debt: '<path d="M12 2v20m5-15H9.5a3.5 3.5 0 0 0 0 7h5a3.5 3.5 0 0 1 0 7H6"/>',
  payment: '<path d="M12 2v20m5-15H9.5a3.5 3.5 0 0 0 0 7h5a3.5 3.5 0 0 1 0 7H6"/><path d="m17 5 2 2 3-3"/>',
};
const icon = name => `<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${iconPaths[name]}</svg>`;
const day = d => new Date(d).toLocaleDateString('ar-PS-u-nu-latn');
const ils = m => `<span data-count="${m.toNumber()}">${m}</span> <small>₪</small>`;
const avatar = n => `<i class="av" style="--h:${[...n].reduce((h, c) => (h * 31 + c.charCodeAt(0)) % 360, 7)}">${esc([...n][0] || '?')}</i>`;

const rows = (c, txs, owner) => statementOf(c, txs).reverse().map((t, i) => `<li class="tx ${t.type}" style="--i:${i}">
  <div class="row"><b>${KINDS[t.type].label} ${Money.of(t.amount)}</b><span class="muted">الرصيد ${t.balance}</span></div>
  <div class="row"><small class="muted">${day(t.occurred_at)} ${esc(t.description)}</small>${owner ? `<button class="ghost icon-action" data-void="${t.id}" aria-label="إلغاء الحركة" title="إلغاء الحركة">${icon('undo')}<span>إلغاء</span></button>` : ''}</div>
  ${t.items?.length ? `<ul class="sale-items">${t.items.map(item => `<li>${esc(item.name)} · ${esc(item.quantity)} × ${Money.of(item.unit_price)} ₪</li>`).join('')}</ul>` : ''}</li>`).join('');

export const home = d => {
  const s = dailySummary(d.customers, d.transactions);
  return `<section class="hero"><p>إجمالي الديون</p><div class="big">${ils(s.total)}</div>
  <div class="chips"><span class="chip red">اليوم دين ${s.debt}</span><span class="chip mint">سداد ${s.payment}</span></div></section>
  <label class="search-field">${icon('search')}<input id="q" type="search" placeholder="بحث بالاسم أو الهاتف" aria-label="بحث بالاسم أو الهاتف"></label>
  <ul class="list">${ranking(d.customers, d.transactions).map(({ customer: c, balance: b }, i) => `<li style="--i:${i}" data-q="${esc(c.name + ' ' + (c.phone || ''))}">
    <a class="card row" href="#c=${c.id}">${avatar(c.name)}<span class="grow">${esc(c.name)}<small class="muted">${esc(c.phone)}</small></span><b class="${b.positive ? 'red' : 'mint'}">${b} ₪</b></a></li>`).join('')
    || `<li class="card muted">${d.synced ? 'لا يوجد زبائن بعد' : 'جارٍ تحميل بياناتك من السحابة…'}</li>`}</ul>
  <details class="card"><summary>${icon('add')}<span>زبون جديد</span></summary><form data-f="customer"><input name="name" placeholder="اسم الزبون" required><input name="phone" type="tel" placeholder="الهاتف (اختياري)"><input name="opening" inputmode="decimal" placeholder="رصيد افتتاحي (اختياري)"><button class="btn red">إضافة زبون</button></form></details>`;
};

export const customer = (c, d) => `<section class="hero">${avatar(c.name)}<h2>${esc(c.name)}</h2><div class="big">${ils(balanceOf(c, d.transactions))}</div>
  <div class="row noprint action-grid"><button class="ghost" data-share="${c.id}">${icon('link')}<span>${c.share_token ? 'نسخ الرابط' : 'إنشاء رابط الكشف'}</span></button>${c.share_token ? '<button class="ghost danger" data-revoke-share="'+c.id+'">'+icon('revoke')+'<span>إلغاء الرابط</span></button>' : ''}<button class="ghost" data-edit="${c.id}">${icon('edit')}<span>تعديل الزبون</span></button><button class="ghost danger" data-del="${c.id}">${icon('trash')}<span>حذف الزبون</span></button></div>
  ${c.share_token ? '<p class="share-hint noprint">الرابط متاح لمن يملكه. يمكنك إلغاؤه في أي وقت.</p>' : ''}</section>
  <form class="card noprint" data-f="tx" data-id="${c.id}"><input name="amount" inputmode="decimal" placeholder="المبلغ" required><input name="description" placeholder="الوصف"><label class="muted">التاريخ (فارغ = الآن)<input name="date" type="date"></label>
  <div class="row"><button class="btn red" value="debt">${icon('debt')}<span>إضافة دين</span></button><button class="btn mint" value="payment">${icon('payment')}<span>تسجيل سداد</span></button></div></form>
  <ul class="list">${rows(c, d.transactions, true)}</ul>`;

export const editDialog = c => `<dialog class="app-dialog"><form data-f="edit" data-id="${esc(c.id)}"><header><div><span class="eyebrow">بيانات الزبون</span><h2>تعديل الحساب</h2></div><button class="dialog-close" type="button" data-close aria-label="إغلاق">×</button></header><label>اسم الزبون<input name="name" value="${esc(c.name)}" maxlength="120" required autofocus></label><label>رقم الهاتف<input name="phone" type="tel" value="${esc(c.phone || '')}" maxlength="40"></label><footer><button class="ghost" type="button" data-close>إلغاء</button><button class="btn mint" type="submit">حفظ التعديلات</button></footer></form></dialog>`;
export const deleteDialog = c => `<dialog class="app-dialog"><form data-f="delete" data-id="${esc(c.id)}"><header><div><span class="eyebrow">حذف الحساب</span><h2>هل تريد حذف ${esc(c.name)}؟</h2></div><button class="dialog-close" type="button" data-close aria-label="إغلاق">×</button></header><p class="muted">سيختفي الزبون من القائمة. تبقى الحركات محفوظة في قاعدة البيانات.</p><footer><button class="ghost" type="button" data-close>إلغاء</button><button class="btn red" type="submit">حذف الزبون</button></footer></form></dialog>`;
export const voidDialog = t => `<dialog class="app-dialog"><form data-f="void" data-id="${esc(t.id)}"><header><div><span class="eyebrow">تصحيح السجل</span><h2>إلغاء الحركة</h2></div><button class="dialog-close" type="button" data-close aria-label="إغلاق">×</button></header><p class="muted">ستبقى الحركة في السجل مع توضيح سبب الإلغاء.</p><label>سبب الإلغاء<input name="reason" maxlength="240" required autofocus></label><footer><button class="ghost" type="button" data-close>رجوع</button><button class="btn red" type="submit">تأكيد الإلغاء</button></footer></form></dialog>`;

export const report = d => {
  const list = ranking(d.customers, d.transactions).filter(r => r.balance.positive), total = list.reduce((s, r) => s.plus(r.balance), Money.of(0));
  return `<div class="row"><img src="icon-192.png" alt="شعار رصيد" width="56" height="56"><div class="grow"><small class="eyebrow">RASEED | رصيد</small><h2>${SHOP}</h2><small class="muted">تقرير الديون — ${day(Date.now())}</small></div></div>
  <label class="search-field noprint">${icon('search')}<input id="q" type="search" placeholder="تصفية بالاسم" aria-label="تصفية التقرير بالاسم"></label>
  <div class="table-wrap"><table><thead><tr><th>#</th><th>الزبون</th><th>الدين ₪</th></tr></thead><tbody>${list.map(({ customer: c, balance: b }, i) => `<tr data-q="${esc(c.name)}"><td>${i + 1}</td><td>${esc(c.name)}</td><td>${b}</td></tr>`).join('')}
  <tr class="sum"><th colspan="2">الإجمالي العام</th><th>${total}</th></tr></tbody></table></div><button class="btn red noprint" data-print>${icon('print')}<span>طباعة تقرير A4</span></button>`;
};

export const shared = data => data === undefined ? '<p class="card">جارٍ التحميل…</p>' : data
  ? `<section class="statement-head"><img class="statement-logo" src="icon-192.png" alt=""><span class="eyebrow">كشف حساب إلكتروني</span><h1>${SHOP}</h1><p class="muted">حساب الزبون</p><h2>${esc(data.customer.name)}</h2><div class="balance-label">الرصيد الحالي</div><div class="big">${ils(balanceOf(data.customer, data.transactions))}</div><small class="muted">آخر تحديث: ${new Date().toLocaleString('ar-PS-u-nu-latn')}</small></section>
  <section class="statement-body"><h2>سجل الحركات</h2>${data.transactions.length ? `<ul class="list">${rows(data.customer, data.transactions)}</ul>` : '<p class="empty-state">لا توجد حركات مسجلة حتى الآن.</p>'}<button class="btn noprint" data-print>${icon('print')}<span>طباعة أو حفظ PDF</span></button><p class="privacy-note">هذا الكشف خاص بك. لا تشارك الرابط مع غيرك.</p></section>` : '<section class="card unavailable"><h1>تعذّر فتح الكشف</h1><p>قد يكون الرابط غير صالح أو أُلغي، أو لا يوجد اتصال بالإنترنت.</p><button class="ghost" data-retry-share>إعادة المحاولة</button></section>';

export const login = err => `<section class="hero"><img class="logo" src="icon-192.png" alt="شعار رصيد"><h1>RASEED | رصيد</h1><p class="muted">${SHOP}</p>
  <form data-f="login"><label class="sr-only" for="login-email">البريد الإلكتروني</label><input id="login-email" name="user" type="email" placeholder="البريد الإلكتروني" autocomplete="username" inputmode="email" required><input name="password" type="password" placeholder="كلمة المرور" autocomplete="current-password" required><button class="btn red">دخول</button></form><p class="red" role="alert">${esc(err)}</p><small class="muted">استخدم البريد وكلمة المرور اللذين أُنشئ بهما حساب Supabase.</small></section>`;

export const shell = (body, { online, pending, last, error, view = '' }) => `<header class="status noprint"><span class="chip ${online ? 'mint' : 'red'}"><i class="connection-dot"></i>${online ? 'متصل' : 'بدون إنترنت'}</span>
  <span class="muted">${pending ? `${pending} بانتظار المزامنة` : last ? `آخر مزامنة ${new Date(last).toLocaleTimeString('ar-PS-u-nu-latn', { hour: '2-digit', minute: '2-digit' })}` : ''}</span><button class="ghost sync-button" data-sync aria-label="مزامنة الآن" title="مزامنة الآن">${icon('sync')}<span>مزامنة</span></button></header>
  ${error ? `<p class="card red noprint">${esc(error)}</p>` : ''}${body}
  <nav class="noprint" aria-label="التنقل الرئيسي"><a href="#" ${view === '' ? 'aria-current="page"' : ''}>${icon('home')}<small>الرئيسية</small></a><a href="#report" ${view === '#report' ? 'aria-current="page"' : ''}>${icon('report')}<small>التقرير</small></a><a href="#" data-out>${icon('logout')}<small>خروج</small></a></nav>`;
