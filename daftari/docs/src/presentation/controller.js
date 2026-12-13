import * as v from './views.js';
import { Money } from '../domain/money.js';

// Controller: يربط الأحداث بالـ Use Cases ويعيد الرسم عند تغيّر الحالة (Observer). لا يحتوي منطق أعمال.
const countUp = root => root.querySelectorAll('[data-count]').forEach(n => {
  const to = +n.dataset.count;
  if (!to || matchMedia('(prefers-reduced-motion: reduce)').matches) return;
  const t0 = performance.now(), step = t => { const k = Math.min(1, (t - t0) / 700); n.textContent = Money.of(to * (1 - (1 - k) ** 3)); if (k < 1) requestAnimationFrame(step); };
  requestAnimationFrame(step);
});

export function mount({ root, state, session, sync, uc }) {
  let shared, last = null;
  const hash = () => location.hash, isShare = () => hash().startsWith('#s=');
  const draw = force => {
    if (!force && document.activeElement?.matches('input')) return; // لا نقاطع الكتابة
    const d = state.data, h = hash();
    if (isShare()) root.innerHTML = v.shared(shared);
    else if (!session.active) root.innerHTML = v.login(sync.error);
    else {
      const c = h.startsWith('#c=') && d.customers.find(x => x.id === h.slice(3) && !x.deleted);
      root.innerHTML = v.shell(c ? v.customer(c, d) : h === '#report' ? v.report(d) : v.home(d), { online: navigator.onLine, pending: d.outbox.length, last: d.last, error: sync.error, view: h === '#report' ? '#report' : '' });
    }
    if (h !== last) { last = h; root.classList.add('anim'); countUp(root); setTimeout(() => root.classList.remove('anim'), 1200); }
  };
  const guard = fn => async e => { try { await fn(e); } catch (err) { alert(err.message); } };
  const loadShared = async () => { const route = hash(), token = route.slice(3); shared = undefined; draw(true); shared = await uc.publicStatement(token); if (route === hash()) draw(true); };
  const tick = () => (isShare() ? loadShared() : sync.run());
  const share = async c => {
    if (!navigator.onLine) throw new Error('مشاركة الرابط تحتاج إنترنت');
    const link = `${location.origin}${location.pathname}#s=${await uc.shareLink(c)}`;
    if (navigator.share) await navigator.share({ title: 'كشف حسابك', text: `كشف حسابك في دكانة أبو فتحي`, url: link }).catch(() => {});
    else if (navigator.clipboard?.writeText) { await navigator.clipboard.writeText(link); alert('تم نسخ رابط الكشف. أرسله للزبون بشكل خاص.'); }
    else { prompt('انسخ رابط الكشف وأرسله للزبون بشكل خاص:', link); }
  };

  document.addEventListener('submit', guard(async e => {
    e.preventDefault();
    const f = e.target, x = Object.fromEntries(new FormData(f)), kind = f.dataset.f;
    if (kind === 'login') { try { await uc.login(x.user, x.password); sync.error = ''; } catch (err) { sync.error = err instanceof RangeError ? err.message : 'تعذر تسجيل الدخول. تحقق من البريد وكلمة المرور واتصال الإنترنت.'; } }
    if (kind === 'customer') await uc.addCustomer({ name: x.name, phone: x.phone, opening: x.opening ? Money.parse(x.opening) : Money.of(0) });
    if (kind === 'tx') await uc.record(f.dataset.id, e.submitter?.value, Money.parse(x.amount), x.description, x.date);
    if (kind === 'edit') await uc.editCustomer(state.data.customers.find(c => c.id === f.dataset.id), { name: x.name, phone: x.phone });
    if (kind === 'delete') { location.hash = ''; await uc.deleteCustomer(state.data.customers.find(c => c.id === f.dataset.id)); }
    if (kind === 'void') await uc.voidTx(state.data.transactions.find(t => t.id === f.dataset.id), x.reason);
    draw(true);
  }));
  document.addEventListener('click', guard(async e => {
    const close = e.target.closest('[data-close]');
    if (close) { close.closest('dialog')?.close(); return; }
    if (e.target instanceof HTMLDialogElement && e.target.open) { e.target.close(); return; }
    const el = e.target.closest('[data-void],[data-share],[data-revoke-share],[data-retry-share],[data-edit],[data-del],[data-print],[data-out],[data-sync]');
    if (!el) return;
    const d = el.dataset, find = id => state.data.customers.find(c => c.id === id);
    if ('print' in d) return print();
    if ('retryShare' in d) return loadShared();
    if ('sync' in d) return sync.run();
    if ('out' in d) { e.preventDefault(); await uc.logout(); location.hash = ''; return draw(true); }
    if (d.void) { root.insertAdjacentHTML('beforeend', v.voidDialog(state.data.transactions.find(t => t.id === d.void))); root.querySelector('dialog')?.showModal(); return; }
    if (d.share) await share(find(d.share));
    if (d.revokeShare && confirm('إلغاء رابط الكشف؟ لن يتمكن الزبون من فتحه بعد ذلك.')) await uc.revokeShare(find(d.revokeShare));
    if (d.edit) { root.insertAdjacentHTML('beforeend', v.editDialog(find(d.edit))); root.querySelector('dialog')?.showModal(); return; }
    if (d.del) { root.insertAdjacentHTML('beforeend', v.deleteDialog(find(d.del))); root.querySelector('dialog')?.showModal(); return; }
    draw(true);
  }));
  document.addEventListener('input', e => e.target.id === 'q' && root.querySelectorAll('[data-q]').forEach(x => (x.hidden = !x.dataset.q.includes(e.target.value.trim()))));

  state.subscribe(() => draw());
  addEventListener('hashchange', () => (isShare() ? loadShared() : draw(true)));
  addEventListener('online', tick); addEventListener('offline', () => draw());
  document.addEventListener('visibilitychange', () => !document.hidden && tick());
  setInterval(tick, 30000);
  draw(true); tick();
}
