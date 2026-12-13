import { Money } from './money.js';

/** Strategy: أثر كل نوع حركة على الرصيد. نوع جديد = سطر جديد دون تعديل الحساب (Open/Closed) */
export const KINDS = Object.freeze({ debt: { sign: 1, label: 'دين' }, payment: { sign: -1, label: 'سداد' } });

export const statementOf = (customer, txs) => {
  let running = Money.of(customer.opening_balance);
  return txs.filter(t => t.customer_id === customer.id && !t.voided)
    .sort((a, b) => Date.parse(a.occurred_at) - Date.parse(b.occurred_at))
    .map(t => ({ ...t, balance: (running = running.plus(Money.of(t.amount).times(KINDS[t.type].sign))) }));
};
export const balanceOf = (c, txs) => statementOf(c, txs).at(-1)?.balance ?? Money.of(c.opening_balance);

export const ranking = (customers, txs) => customers.filter(c => !c.deleted)
  .map(customer => ({ customer, balance: balanceOf(customer, txs) })).sort((a, b) => b.balance.minor - a.balance.minor);

export const dailySummary = (customers, txs, now = new Date()) => {
  const ids = new Set(customers.filter(c => !c.deleted).map(c => c.id)), sum = { debt: Money.of(0), payment: Money.of(0) };
  for (const t of txs)
    if (!t.voided && ids.has(t.customer_id) && new Date(t.occurred_at).toDateString() === now.toDateString()) sum[t.type] = sum[t.type].plus(Money.of(t.amount));
  const total = ranking(customers, txs).reduce((s, r) => (r.balance.positive ? s.plus(r.balance) : s), Money.of(0));
  return { ...sum, total };
};
