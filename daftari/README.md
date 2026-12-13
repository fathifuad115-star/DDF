# دفتري — Dafter FATHi

تطبيق PWA عربي (RTL) لتسجيل ديون وسدادات زبائن دكانة أبو فتحي. يعمل بدون إنترنت ويتزامن بين كل أجهزتك عبر Supabase.

## المعمارية — Clean Architecture
```text
docs/src/
├─ domain/          Money (Value Object) + ledger (حساب الرصيد) — لا يعتمد على أي شيء
├─ application/     Use Cases + AppState + Session + SyncService + ports (العقود)
├─ infrastructure/  IndexedDB + Supabase REST — تنفّذ المنافذ
├─ presentation/    views (HTML نقي) + controller (أحداث وتوجيه)
└─ main.js          Composition Root: المكان الوحيد الذي تُربط فيه الطبقات
```
قاعدة الاعتماد: الأسهم تتجه للداخل فقط (presentation ← application ← domain)، والـ infrastructure تنفّذ منافذ application.

| المبدأ | التطبيق |
|---|---|
| S | Session للتوكن، SyncService للمزامنة، views للعرض فقط |
| O | `KINDS`: نوع حركة جديد = سطر واحد دون لمس حساب الرصيد |
| L | بدائل الذاكرة في الاختبارات تحل محل IndexedDB وSupabase |
| I | منافذ صغيرة: State / Session / Auth / Remote / Cache / Platform |
| D | الـ Use Cases تعتمد على المنافذ، والتنفيذ يُحقن من main.js |

الأنماط: Gateway، Strategy، Observer، Outbox مع upsert idempotent، Composition Root. الاختبارات (`npm test`) تشمل جهازين يتزامنان.
SQL: `sql/schema.sql` ثم `sql/migration.sql`.

## الإعداد (مرة واحدة)
1. Supabase ← SQL Editor: شغّل `sql/schema.sql` (إن لم تشغّله) ثم `sql/migration.sql`.
2. Authentication ← Users ← Add user: البريد `admin@daftari.local` وكلمة مرور قوية مع تفعيل **Auto Confirm User** (إن رفض البريد استخدم بريدك الحقيقي وسجّل به كاملًا).
3. Authentication ← Sign In / Providers: عطّل **Allow new users to sign up**.
4. `docs/config.js` فيه رابط المشروع ومفتاح publishable (علني بطبيعته). لا تضع مفتاح secret أو service_role أبدًا.

## النشر (HTTPS مطلوب)
- **GitHub Pages**: ارفع المشروع كما هو ← Settings ← Pages ← Branch `main` والمجلد `/docs`.
- أو **Netlify Drop**: اسحب مجلد `docs` إلى app.netlify.com/drop.

## التثبيت على الجوال
- أندرويد (Chrome): ⋮ ← تثبيت التطبيق (Install app).
- آيفون (Safari فقط): زر المشاركة ← Add to Home Screen.

سجّل الدخول بنفس الحساب على كل جوال، فتظهر كل الزبائن والحركات القديمة تلقائيًا.

## كيف تعمل المزامنة
- كل حركة تُحفظ فورًا على الجهاز (IndexedDB) ثم تُرسل إلى Supabase. بدون إنترنت تبقى «بانتظار المزامنة» وتُرسل تلقائيًا عند عودة الاتصال، ولا تتكرر (uuid لكل حركة).
- تصلك تغييرات الأجهزة الأخرى عند فتح التطبيق، وعند الرجوع إليه، وكل 30 ثانية، وبزر 🔄.
- الحركات المالية لا تُحذف، بل تُلغى مع ذكر السبب.

## مشاركة رابط الزبون
صفحة الزبون ← «مشاركة الرابط» (واتساب أو مشاركة النظام). الزبون يرى اسمه ورصيده وحركاته فقط، ويتحدّث كشفه تلقائيًا. الرابط محفوظ في حسابك فيتزامن بين أجهزتك.

## الطباعة
«التقرير» ← «طباعة A4» (أو احفظه PDF من نافذة الطباعة).
