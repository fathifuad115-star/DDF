// Value Object: المبلغ بأصغر وحدة (قرش) فلا أخطاء فاصلة عائمة، وغير قابل للتعديل
export class Money {
  #m;
  constructor(minor) { this.#m = Math.round(minor); Object.freeze(this); }
  static of(amount) { return new Money(Number(amount || 0) * 100); }
  static parse(text) {
    const s = String(text).trim().replace(/[٠-٩]/g, d => '٠١٢٣٤٥٦٧٨٩'.indexOf(d)).replace('٫', '.');
    if (!/^\d{1,9}(\.\d{1,2})?$/.test(s)) throw new RangeError('مبلغ غير صالح');
    return new Money(s * 100);
  }
  get minor() { return this.#m; }
  get positive() { return this.#m > 0; }
  plus(o) { return new Money(this.#m + o.minor); }
  times(k) { return new Money(this.#m * k); }
  toNumber() { return this.#m / 100; }
  toString() { return (this.#m / 100).toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 }); }
}
