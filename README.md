<div align="center">
  <img src="daftari/docs/icon-192.png" width="92" height="92" alt="Daftari app icon">
  <h1>Daftari</h1>
  <p><strong>A customer ledger for debts, payments, and account statements.</strong></p>
<p>Android · Offline-first · Supabase sync · Existing web PWA</p>
  <p>
    <a href="https://fathifuad115-star.github.io/DDF/">Live app</a> ·
    <a href="https://github.com/fathifuad115-star/DDF/actions">CI and APK downloads</a>
  </p>
  <p>
    <img alt="Checks" src="https://github.com/fathifuad115-star/DDF/actions/workflows/checks.yml/badge.svg">
    <img alt="Platform" src="https://img.shields.io/badge/platform-Flutter%20Android-0f766e">
  </p>
</div>

Daftari contains two clients for the same Supabase ledger: the existing installable web app and a native Flutter Android app in `mobile/`. The Android app is built around local-first data, offline operation, and account-level synchronization across devices.

## Product overview

- Track opening balances, debts, payments, and customer details.
- Keep an auditable transaction history; void entries with a recorded reason instead of deleting them.
- Continue working offline. Pending changes are saved in IndexedDB and sent in order after reconnection.
- Sync the same ledger across phones signed in to the same Supabase account.
- Share a customer statement through a private link. The public statement omits the customer's phone number; links can be revoked.
- Print a clean A4 statement or save it as a PDF.
- Install the responsive PWA on Android and iOS.
- Record products, stock purchases, weighted-average costs, customer sales, and expenses.
- See cash, inventory value, receivables, daily activity, and working capital in the owner dashboard.
- Keep product sales as itemized customer transactions. Customer share statements include purchased items and can be printed to PDF.
- Change the store name, visual theme, and store background; add product photos.

## Architecture

The code follows Clean Architecture: business rules stay independent from browser and network details, while dependencies point inward.

```mermaid
flowchart LR
  UI[Presentation<br/>Views and Controller] --> APP[Application<br/>Use Cases and Sync]
  APP --> DOMAIN[Domain<br/>Money and Ledger]
  INFRA[Infrastructure<br/>IndexedDB and Supabase] -. implements ports .-> APP
  MAIN[Composition Root<br/>main.js] --> UI
  MAIN --> APP
  MAIN --> INFRA
```

### Data flow

```mermaid
sequenceDiagram
  actor User
  participant App as Daftari PWA
  participant IDB as IndexedDB
  participant Queue as Outbox
  participant DB as Supabase
  User->>App: Record a debt or payment
  App->>IDB: Save the updated ledger
  App->>Queue: Enqueue the change
  Note over App,Queue: If offline, keep the change pending
  App->>DB: Push queued rows in order when online
  DB-->>App: Return current customer and transaction rows
  App->>IDB: Store the synchronized state
```

### Project structure

```text
daftari/
├── docs/                     PWA served by GitHub Pages
│   └── src/
│       ├── domain/           Money values and ledger calculations
│       ├── application/      Use cases, session, ports, synchronization
│       ├── infrastructure/   IndexedDB and Supabase gateways
│       └── presentation/     Accessible views and UI controller
├── sql/                      Supabase schema and migration
└── tests/                    Domain, use-case, sync, gateway, and view tests
mobile/
├── lib/domain/               Exact money and business calculations
├── lib/application/          Use cases, app state, and synchronization
├── lib/infrastructure/       SQLite outbox and Supabase adapters
└── lib/presentation/         Flutter screens and responsive navigation
```

### Flutter dependency direction

```mermaid
flowchart LR
  UI[Presentation] --> APP[Application and Use Cases]
  APP --> DOMAIN[Domain]
  APP --> PORTS[Repository Interfaces]
  SQLITE[SQLite] -. implements .-> PORTS
  SUPABASE[Supabase Gateway] --> APP
  ROOT[Composition Root] --> UI
  ROOT --> SQLITE
  ROOT --> SUPABASE
```

## Run locally

Requirements: Node.js 18 or newer and a Supabase project.

```bash
cd daftari
npm test
```

To work on Android, install the current stable Flutter SDK and Android Studio, then:

```bash
cd mobile
flutter create --platforms=android --org com.daftar --project-name daftari_mobile .
flutter pub get
dart format lib test
flutter analyze
flutter test
flutter run
```

To run the PWA, serve `daftari/docs` with a local static web server and open its localhost URL. Do not open `index.html` directly from the file system; browser modules, IndexedDB, and service workers require a secure origin such as `localhost` or HTTPS.

## Configure Supabase

1. Create a Supabase project.
2. In **SQL Editor**, run `sql/schema.sql`, then `sql/migration.sql`, then `sql/migration_mobile_inventory.sql` to enable inventory and finance tables/RPCs. The last migration updates public customer statements to include sale item details.
3. In **Authentication → Users**, create the owner account. Sign in with that account's full email address and password.
4. The PWA uses `docs/config.js`. Flutter uses the project URL and **publishable** key in `mobile/lib/main.dart`, overridable with `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...`. Never put a `secret` or `service_role` key in either client.
5. Disable public sign-ups in Authentication if the ledger is private.

Row Level Security limits customer and transaction access to the signed-in owner. The customer statement endpoint returns only the statement fields needed by the viewer. A share link is a bearer secret: anyone who receives it can open that customer's statement, so send it privately. Revoking a link requires an internet connection to take effect immediately.

Mobile migration RPCs commit a customer sale and its stock movements atomically on the server. Local changes are saved to SQLite before sync, and remain queued on connection failure. The app uses the same signed-in Supabase account across devices. Working capital is presented as cash + inventory at cost + customer receivables; stock purchases and expenses reduce cash, while sale items add receivables and reduce stock.

## Deploy

GitHub Pages is configured to serve the repository root. The root `index.html` forwards visitors to the PWA in `daftari/docs`.

1. Open **Settings → Pages** in the repository.
2. Choose **Deploy from a branch**, branch `main`, folder `/(root)`.
3. Open the [live app](https://fathifuad115-star.github.io/DDF/).

On mobile, use the browser's **Install app** or **Add to Home Screen** action to launch Daftari without browser controls.

## Verification

GitHub Actions runs the web test suite and Flutter checks. The Android workflow formats, analyzes, tests, builds a release APK, and stores it as the `daftari-android-apk` artifact. To download it, open **Actions → Flutter Android → latest successful run → Artifacts**. Artifacts are retained for 30 days.

## Technology

Flutter · Dart · SQLite · Supabase Auth and PostgreSQL · Row Level Security · Android APK · Vanilla JavaScript PWA · IndexedDB · GitHub Pages
