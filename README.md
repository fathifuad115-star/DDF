<div align="center">
  <img src="daftari/docs/icon-512.png" alt="Daftari" width="112" height="112">
  <h1>Daftari</h1>
  <p><strong>A practical ledger for a neighborhood shop.</strong></p>
  <p>Customer accounts · Inventory · Daily finances</p>
  <p>
    <a href="https://fathifuad115-star.github.io/DDF/">Open the web app</a>
    &nbsp;·&nbsp;
    <a href="https://github.com/fathifuad115-star/DDF/actions">Get the Android app</a>
  </p>
  <p>
    <a href="https://github.com/fathifuad115-star/DDF/actions/workflows/checks.yml"><img alt="Web checks" src="https://github.com/fathifuad115-star/DDF/actions/workflows/checks.yml/badge.svg"></a>
    <a href="https://github.com/fathifuad115-star/DDF/actions/workflows/mobile.yml"><img alt="Android build" src="https://github.com/fathifuad115-star/DDF/actions/workflows/mobile.yml/badge.svg"></a>
    <img alt="Flutter" src="https://img.shields.io/badge/Flutter-Android-0f766e?logo=flutter&logoColor=white">
  </p>
</div>

Daftari keeps customer balances and shop finances together. Record a sale against a customer, track the stock that left the shelf, and see what remains in cash, inventory, and receivables. The Android app saves changes on the phone first and syncs them with Supabase when a connection is available.

## Two ways to use Daftari

| Android app | Web app |
| --- | --- |
| Flutter app with local SQLite storage and a sync queue | Installable PWA served by GitHub Pages |
| Customer accounts, itemized sales, inventory, expenses, settings | Customer accounts, payments, shared statements, and A4 printing |
| Daily finance dashboard and PDF reports | Works in a mobile browser or from the home screen |

Both clients use the same Supabase account and customer ledger. Inventory and shop finance features are available in the Android app.

## What it does

- **Customer accounts:** opening balances, debts, payments, searchable customer list, and a dated activity history.
- **Itemized sales:** add products to a customer's account; the sale records its items and updates available stock.
- **Inventory:** product photos, categories, units, purchase history, weighted-average costs, and low-stock alerts.
- **Daily finances:** cash, inventory value at cost, receivables, daily sales and expenses, and working capital.
- **Reports:** print or save a customer statement or daily shop report as PDF. Share a private customer statement link from the web app.
- **Shop settings:** store name, theme color, and background image.
- **Offline work:** Android changes are stored in SQLite and queued for sync. Pending changes are sent when connectivity returns.

## How the numbers stay consistent

Money calculations use integer agorot inside the app. A product sale is committed by a PostgreSQL function that checks stock, writes the customer transaction and item snapshots, then updates inventory in one database transaction. Retrying a queued sale does not deduct its stock twice. Voiding a sale restores the recorded quantities and keeps the original entry in the account history.

Working capital is calculated as:

```text
cash + inventory at cost + customer receivables
```

Purchases and expenses reduce cash. Customer payments increase cash and reduce receivables. Sales add receivables and reduce inventory.

## Architecture

The Flutter client keeps business rules separate from the screen and storage code. Dependencies are assembled in `main.dart`; the repository interface lets the application use a local-first implementation backed by SQLite and Supabase.

```mermaid
flowchart TD
  UI[Presentation<br/>Flutter screens] --> APP[Application<br/>Use cases and sync]
  APP --> DOMAIN[Domain<br/>Money and ledger rules]
  APP --> PORT[Ledger repository interface]
  SQLITE[SQLite records and outbox] -. adapter .-> PORT
  SUPA[Supabase gateway] -. adapter .-> PORT
  ROOT[main.dart<br/>Composition root] --> UI
  ROOT --> SQLITE
  ROOT --> SUPA
```

```mermaid
sequenceDiagram
  actor Owner
  participant App as Android app
  participant Local as SQLite
  participant Queue as Outbox
  participant Cloud as Supabase
  Owner->>App: Record a payment or sale
  App->>Local: Save records in one local transaction
  App->>Queue: Add the sync operation
  App-->>Owner: Show the saved change immediately
  Queue->>Cloud: Send when online
  Cloud-->>Local: Return current account and inventory data
```

### Repository layout

```text
.
├── mobile/                         Flutter Android client
│   ├── lib/domain/                  Money and ledger rules
│   ├── lib/application/             Use cases, app state, synchronization
│   ├── lib/infrastructure/          SQLite and Supabase adapters
│   ├── lib/presentation/            Screens and PDF reports
│   └── test/                        Domain and use-case tests
├── daftari/                        Existing web PWA
│   ├── docs/src/                    Domain, application, infrastructure, UI
│   ├── sql/                         Supabase schema and migrations
│   └── tests/                       Web architecture checks
├── .github/workflows/               Web checks and Android APK build
└── index.html                       GitHub Pages entry point
```

## Set up Supabase

Run these scripts in the Supabase **SQL Editor**, in order:

1. [`schema.sql`](daftari/sql/schema.sql)
2. [`migration.sql`](daftari/sql/migration.sql)
3. [`migration_mobile_inventory.sql`](daftari/sql/migration_mobile_inventory.sql)

The final migration creates inventory, itemized sales, expenses, store settings, storage policies, and the atomic purchase/sale functions. It also adds product details to shared customer statements.

Create the owner account under **Authentication → Users**, then sign in to the app with that account. Both clients should use the project URL and a **publishable** key. Never put a `secret` or `service_role` key in a client app. Row Level Security scopes private rows to the signed-in owner; the public statement function returns only the fields needed for a shared statement. Treat a share link as private: anyone who has it can open that customer's statement.

Flutter configuration can be supplied at build time:

```bash
flutter build apk --release \
  --dart-define=SUPABASE_URL=https://your-project.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=your-publishable-key
```

The project includes the supplied Supabase project's URL and publishable key as defaults. Replace them if you use another project.

## Run locally

### Android

Install the stable Flutter SDK, Android Studio, and Java 21. Then generate the Android platform folder and run the app:

```bash
cd mobile
flutter create --platforms=android --org com.daftar --project-name daftari_mobile .
flutter pub get
dart format lib test
flutter analyze --no-fatal-infos
flutter test
flutter run
```

### Web PWA

Use Node.js 22 or later for the web checks:

```bash
cd daftari
npm test
```

To open the PWA locally, serve `daftari/docs` over `localhost` or HTTPS. Do not open `index.html` directly from the filesystem; browser modules, IndexedDB, and service workers need a secure origin.

## Download the Android APK

GitHub Actions builds a release APK when mobile code or its database migration changes. Open [Actions → Flutter Android](https://github.com/fathifuad115-star/DDF/actions/workflows/mobile.yml), choose the latest successful run, and download the **`daftari-android-apk`** artifact. Extract the ZIP on your phone and open `app-release.apk` to install it. GitHub keeps each artifact for 30 days.

## Web deployment

GitHub Pages serves the repository root. The root [`index.html`](index.html) forwards to the PWA in `daftari/docs`. To check the deployment, visit the [live app](https://fathifuad115-star.github.io/DDF/).

## Continuous integration

- **Checks** runs the web architecture test on pushes and pull requests.
- **Flutter Android** formats and analyzes Dart, runs the Flutter tests, builds a release APK, and uploads it as a downloadable artifact.

## Stack

Flutter · Dart · Material UI · SQLite · Supabase Auth · PostgreSQL · Row Level Security · GitHub Actions · GitHub Pages · IndexedDB · JavaScript
