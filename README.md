<div align="center">
  <img src="daftari/docs/icon-512.png" alt="Daftari app icon" width="112" height="112">
  <h1>Daftari</h1>
  <p><strong>The shop ledger that connects every sale to the bigger picture.</strong></p>
  <p>Customer accounts&nbsp; · &nbsp;Products&nbsp; · &nbsp;Cash flow</p>
  <p>
    <a href="https://fathifuad115-star.github.io/DDF/">Open Daftari</a>
    &nbsp;·&nbsp;
    <a href="https://github.com/fathifuad115-star/DDF/releases/latest">Download the latest app</a>
  </p>
  <p>
    <a href="https://github.com/fathifuad115-star/DDF/actions/workflows/checks.yml"><img alt="Web checks" src="https://github.com/fathifuad115-star/DDF/actions/workflows/checks.yml/badge.svg"></a>
    <a href="https://github.com/fathifuad115-star/DDF/actions/workflows/mobile.yml"><img alt="Android build" src="https://github.com/fathifuad115-star/DDF/actions/workflows/mobile.yml/badge.svg"></a>
    <img alt="Flutter" src="https://img.shields.io/badge/Flutter-Android-0f766e?logo=flutter&logoColor=white">
  </p>
  <p><strong>Made with</strong></p>
  <p>
    <img alt="Dart" src="https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white">
    <img alt="JavaScript" src="https://img.shields.io/badge/JavaScript-F7DF1E?logo=javascript&logoColor=222222">
    <img alt="HTML5" src="https://img.shields.io/badge/HTML5-E34F26?logo=html5&logoColor=white">
    <img alt="CSS3" src="https://img.shields.io/badge/CSS3-1572B6?logo=css3&logoColor=white">
    <img alt="PostgreSQL" src="https://img.shields.io/badge/SQL-PostgreSQL-4169E1?logo=postgresql&logoColor=white">
  </p>
</div>

Daftari brings customer balances, product sales, stock, and daily shop finances into one place. When an item is sold to a customer, it appears on that customer's account and leaves inventory. The dashboard then reflects the cash, stock, and receivables that make up the shop's working capital.

The project includes an Arabic, right-to-left Flutter app for Android and Windows, plus an installable web app. The native apps save changes locally first and sync them with Supabase when a connection is available.

## Made for the way a shop runs

### Keep customer accounts clear

Add opening balances, record debts and payments, and review each customer's history. Correct manual debts or payments with an audited replacement; cancel itemized sales with a reason and restore stock.

### Know what is on the shelf

Create products with a photo, category, unit, purchase cost, and sale price. Record restocks, see weighted-average cost and low-stock alerts, and add selected products directly to a customer's account.

### See the whole shop, not just the ledger

The dashboard calculates cash from recorded payments, incoming transfers, purchases, and expenses; it does not add an unverified opening-cash value. Inventory is valued at cost and receivables retain the existing ledger calculation. Incoming transfers have a separate ledger and affect cash until cancelled.

### Share and print a clean report

Share a private customer statement link, prepare an SMS with the current balance and statement link for your review, or print a customer statement or daily shop report to PDF. Change the store name, theme color, and dashboard background in settings.

## One sale, end to end

```mermaid
flowchart LR
  C[Choose a customer] --> P[Select products]
  P --> S[Confirm the sale]
  S --> A[Add itemized debt to account]
  S --> I[Reduce available stock]
  A --> R[Share or print statement]
  I --> D[Refresh the shop dashboard]
```

The sale and its stock movements are written together by a PostgreSQL function. If a device is offline, the app saves the change locally and queues it for the same operation when the connection returns.

## Built around dependable numbers

| Design choice | What it means in practice |
| --- | --- |
| Exact money values | Calculations use integer agorot inside the app to avoid floating-point balance drift. |
| Atomic sales | The database checks stock, writes the customer transaction and item details, then updates inventory in one transaction. |
| Safe retries | A queued sale has a stable ID, so retrying it will not deduct stock twice. |
| Traceable corrections | Voided entries stay in the account history; voiding a product sale restores its recorded stock. |
| Owner-scoped data | Supabase Row Level Security keeps private records within the signed-in owner's account. |
| Minimal customer sharing | Shared statements omit customer phone numbers and use revocable private links. |

Working capital is calculated as:

```text
cash + inventory at cost + customer receivables
```

Purchases and expenses reduce cash. Payments increase cash and reduce receivables. Product sales add receivables and reduce inventory.

## Android, Windows, and web

| Android | Windows desktop | Web |
| --- | --- | --- |
| Flutter app with local SQLite storage and an ordered sync queue | Flutter desktop app with local SQLite and a wide-screen navigation rail | Installable PWA hosted on GitHub Pages |
| Customer accounts, inventory, itemized sales, expenses, and settings | Same customer, inventory, finance, and report tools as Android | Customer accounts, payments, shareable statements, and A4 printing |
| Daily finance dashboard and PDF reports | Uses the same Supabase account and sync queue | Opens in a mobile browser and can be added to the home screen |

All three clients connect to the same Supabase customer ledger. Android and Windows also share inventory and shop-finance features.

## How it is built

The Flutter client follows a clean, layered structure. Screens call application use cases; the domain holds money and ledger rules; repository interfaces keep those rules independent from SQLite and Supabase.

```mermaid
flowchart TD
  UI[Presentation<br/>Flutter screens] --> APP[Application<br/>Use cases and sync]
  APP --> DOMAIN[Domain<br/>Money and ledger rules]
  APP --> PORT[Repository interface]
  SQLITE[SQLite and outbox] -. adapter .-> PORT
  SUPA[Supabase gateway] -. adapter .-> PORT
  ROOT[main.dart<br/>Composition root] --> UI
  ROOT --> SQLITE
  ROOT --> SUPA
```

### The tools behind the ledger

| Area | Tools |
| --- | --- |
| **Programming languages** | **Dart** for Android and Windows; **JavaScript, HTML, and CSS** for the web app; **SQL** for database schema and operations |
| Native apps | Flutter and Material UI |
| Offline data | SQLite on Android and Windows; IndexedDB in the web app |
| Backend | Supabase Auth, PostgreSQL, database functions, and Row Level Security |
| Delivery | GitHub Pages for the web app; GitHub Actions for checks, Android APKs, and Windows desktop builds |

### Project map

```text
.
├── mobile/                         Flutter Android app
│   ├── lib/domain/                  Money and ledger rules
│   ├── lib/application/             Use cases, app state, sync
│   ├── lib/infrastructure/          SQLite and Supabase adapters
│   ├── lib/presentation/            Screens and PDF reports
│   └── test/                        Domain and use-case tests
├── daftari/                        Existing web app
│   ├── docs/src/                    Domain, application, data, and UI
│   ├── sql/                         Database schema and migrations
│   └── tests/                       Web checks
├── .github/workflows/               Web checks and Android build
└── index.html                       GitHub Pages entry point
```

## Get the Android app

1. Open [the latest release](https://github.com/fathifuad115-star/DDF/releases/latest).
2. Download `app-release.apk` on your Android phone and open it to install.

## Get the Windows desktop app

1. Open [the latest release](https://github.com/fathifuad115-star/DDF/releases/latest).
2. Download `daftari-windows.zip`, extract it, and launch `daftari_mobile.exe`.

The Windows app keeps its offline database in the current Windows user's application data folder and syncs with Supabase when online.

## For developers

### Supabase setup

Run these files in the Supabase SQL Editor, in order:

1. [`schema.sql`](daftari/sql/schema.sql)
2. [`migration.sql`](daftari/sql/migration.sql)
3. [`migration_mobile_inventory.sql`](daftari/sql/migration_mobile_inventory.sql)
4. [`migration_finance_updates.sql`](daftari/sql/migration_finance_updates.sql)
5. [`migration_customer_debt_form.sql`](daftari/sql/migration_customer_debt_form.sql)

The mobile migration creates inventory, itemized-sales, expense, and settings tables. The finance migration adds the owner-protected incoming-transfer ledger. The debt-form migration enables saving optional items and an extra amount as one atomic customer debt. Create the owner account in **Authentication → Users** and sign in using its email and password.

The in-app update option opens this releases page. Android still asks you to confirm installing a downloaded APK; updates are not installed silently. To publish Android and Windows downloads, push a version tag such as `v1.1.7`; GitHub Actions builds both apps and attaches them to that release.

Both clients need only the Supabase project URL and a **publishable** key. Never place a `secret` or `service_role` key in client code. The app includes the supplied project's URL and publishable key as defaults; use `--dart-define` to configure a different project:

```bash
flutter build apk --release \
  --dart-define=SUPABASE_URL=https://your-project.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=your-publishable-key
```

Anyone with a customer statement link can view that statement. Send links privately; owners can revoke them.

### Run locally

Install Flutter, Android Studio, and Java 21. Generate the Android platform folder, then start the app:

```bash
cd mobile
flutter create --platforms=android --org com.daftar --project-name daftari_mobile .
flutter pub get
dart format lib test
flutter analyze --no-fatal-infos
flutter test
flutter run
```

Run the web checks with Node.js 22 or later:

```bash
cd daftari
npm test
```

To open the PWA locally, serve `daftari/docs` over `localhost` or HTTPS. Browser modules, IndexedDB, and service workers do not work from a `file://` URL.

## Build and deployment

- **Checks** runs the web architecture test on pushes and pull requests.
- **Flutter Android** formats and analyzes Dart, runs Flutter tests, builds a release APK, and publishes it as a downloadable artifact.
- **GitHub Pages** serves the repository root; [`index.html`](index.html) forwards visitors to the PWA in `daftari/docs`.

---

<div align="center">
  <sub>Daftari · Customer accounts and shop operations, in one ledger.</sub>
</div>
