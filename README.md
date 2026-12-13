<div align="center">
  <img src="daftari/docs/icon-192.png" width="92" height="92" alt="Daftari app icon">
  <h1>Daftari</h1>
  <p><strong>A customer ledger for debts, payments, and account statements.</strong></p>
  <p>Arabic-first · RTL · Offline-capable · Installable PWA</p>
  <p>
    <a href="https://fathifuad115-star.github.io/DDF/">Live app</a> ·
    <a href="https://github.com/fathifuad115-star/DDF/actions">CI checks</a>
  </p>
  <p>
    <img alt="Checks" src="https://github.com/fathifuad115-star/DDF/actions/workflows/checks.yml/badge.svg">
    <img alt="Platform" src="https://img.shields.io/badge/platform-PWA-0f766e">
  </p>
</div>

Daftari is a lightweight progressive web app for managing customer balances. It stores changes on the device first, then synchronizes them with Supabase when a connection is available. Install it from a mobile browser to use it like an app.

## Product overview

- Track opening balances, debts, payments, and customer details.
- Keep an auditable transaction history; void entries with a recorded reason instead of deleting them.
- Continue working offline. Pending changes are saved in IndexedDB and sent in order after reconnection.
- Sync the same ledger across phones signed in to the same Supabase account.
- Share a customer statement through a private link. The public statement omits the customer's phone number; links can be revoked.
- Print a clean A4 statement or save it as a PDF.
- Install the responsive PWA on Android and iOS.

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
```

## Run locally

Requirements: Node.js 18 or newer and a Supabase project.

```bash
cd daftari
npm test
```

To run the PWA, serve `daftari/docs` with a local static web server and open its localhost URL. Do not open `index.html` directly from the file system; browser modules, IndexedDB, and service workers require a secure origin such as `localhost` or HTTPS.

## Configure Supabase

1. Create a Supabase project.
2. In **SQL Editor**, run `sql/schema.sql`, then `sql/migration.sql`.
3. In **Authentication → Users**, create the owner account. Sign in with that account's full email address and password.
4. Review `docs/config.js`. It should contain the project URL and a **publishable** key only. Never put a `secret` or `service_role` key in browser code.
5. Disable public sign-ups in Authentication if the ledger is private.

Row Level Security limits customer and transaction access to the signed-in owner. The customer statement endpoint returns only the statement fields needed by the viewer. A share link is a bearer secret: anyone who receives it can open that customer's statement, so send it privately. Revoking a link requires an internet connection to take effect immediately.

## Deploy

GitHub Pages is configured to serve the repository root. The root `index.html` forwards visitors to the PWA in `daftari/docs`.

1. Open **Settings → Pages** in the repository.
2. Choose **Deploy from a branch**, branch `main`, folder `/(root)`.
3. Open the [live app](https://fathifuad115-star.github.io/DDF/).

On mobile, use the browser's **Install app** or **Add to Home Screen** action to launch Daftari without browser controls.

## Verification

GitHub Actions runs the Node.js test suite on every push and pull request. The suite covers money parsing, balance calculations, transaction voiding, offline queues, ordered synchronization, retry behavior, customer sharing and revocation, Supabase request handling, and HTML escaping.

## Technology

Vanilla JavaScript · IndexedDB · Supabase Auth and REST · PostgreSQL Row Level Security · Progressive Web App · GitHub Pages
