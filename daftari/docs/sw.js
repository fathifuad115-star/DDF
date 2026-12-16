const V = 'raseed-v8';
const FILES = ['./', 'config.js', 'cover.webp', 'favicon.ico', 'apple-touch-icon.png', 'icon-192.png', 'icon-512.png', 'icon-maskable-512.png', 'manifest.webmanifest', 'src/application/ports.js', 'src/application/sync.js', 'src/application/useCases.js', 'src/domain/ledger.js', 'src/domain/money.js', 'src/infrastructure/browser.js', 'src/main.js', 'src/presentation/controller.js', 'src/presentation/views.js', 'styles.css?v=8'];
self.addEventListener('install', e => e.waitUntil(caches.open(V).then(c => c.addAll(FILES)).then(() => self.skipWaiting())));
self.addEventListener('activate', e => e.waitUntil(caches.keys().then(k => Promise.all(k.filter(x => x !== V).map(x => caches.delete(x)))).then(() => clients.claim())));
self.addEventListener('fetch', e => {
  if (e.request.method !== 'GET' || new URL(e.request.url).origin !== location.origin) return;
  // الشبكة أولًا حتى تصل التحديثات، والنسخة المخزنة عند الانقطاع
  e.respondWith(fetch(e.request).then(r => {
    if (r.ok) { const copy = r.clone(); caches.open(V).then(c => c.put(e.request, copy)); }
    return r;
  }).catch(() => caches.match(e.request, { ignoreSearch: true })));
});
