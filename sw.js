/* Sour Tomato Girl — PWA service worker, offline-first shell cache */
// Bump CACHE whenever a cache-first asset (manifest, icons) changes, otherwise an
// installed phone keeps serving the old copy forever.
const CACHE = 'sourtomato-v5';
const ASSETS = [
  './',
  './index.html',
  './manifest.json',
  './icon-192.png',
  './icon-512.png',
  './icon-180.png'
];

self.addEventListener('install', e => {
  // addAll() is atomic: one 404 aborts the whole install and the app gets no offline
  // cache at all. Add them individually so a missing icon cannot break the shell.
  e.waitUntil(
    caches.open(CACHE)
      .then(c => Promise.all(ASSETS.map(a => c.add(a).catch(() => {}))))
      .then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', e => {
  e.waitUntil(
    caches.keys().then(keys => Promise.all(keys.filter(k => k !== CACHE).map(k => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', e => {
  const url = new URL(e.request.url);
  // Never cache Supabase API calls — always go to network.
  if (url.hostname.endsWith('supabase.co')) return;
  if (e.request.method !== 'GET') return;

  const isDoc = e.request.mode === 'navigate' ||
    (e.request.destination === 'document') ||
    url.pathname.endsWith('/') || url.pathname.endsWith('index.html');

  if (isDoc) {
    // Network-first for the app shell so updates always reach the user;
    // fall back to cache when offline.
    e.respondWith(
      fetch(e.request).then(res => {
        const copy = res.clone();
        caches.open(CACHE).then(c => c.put('./index.html', copy)).catch(() => {});
        return res;
      // Both sides of the old `a || b` were Promises, and a Promise is always truthy,
      // so the fallback never ran and a miss resolved to undefined (error page).
      }).catch(() => caches.match('./index.html').then(hit => hit || caches.match('./')))
    );
    return;
  }

  // Cache-first for static assets (icons, manifest).
  e.respondWith(
    caches.match(e.request).then(hit => hit || fetch(e.request).then(res => {
      const copy = res.clone();
      caches.open(CACHE).then(c => c.put(e.request, copy)).catch(() => {});
      return res;
    }))
  );
});
