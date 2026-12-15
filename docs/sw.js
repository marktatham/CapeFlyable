// Offline cache: app shell cache-first, forecasts network-first with fallback.
const SHELL = 'flyable-shell-v1';
const DATA = 'flyable-data-v1';
const FILES = ['./', 'index.html', 'style.css', 'config.json', 'manifest.webmanifest',
  'js/app.js', 'js/engine.js', 'js/sample.js', 'icons/icon-180.png', 'icons/icon-192.png'];

self.addEventListener('install', (e) => e.waitUntil(caches.open(SHELL).then((c) => c.addAll(FILES)).then(() => self.skipWaiting())));
self.addEventListener('activate', (e) => e.waitUntil(
  caches.keys().then((keys) => Promise.all(keys.filter((k) => ![SHELL, DATA].includes(k)).map((k) => caches.delete(k))))
    .then(() => self.clients.claim())));

self.addEventListener('fetch', (e) => {
  const url = new URL(e.request.url);
  if (e.request.method !== 'GET') return;
  if (url.hostname === 'api.open-meteo.com') {
    e.respondWith(fetch(e.request).then((res) => {
      const copy = res.clone(); caches.open(DATA).then((c) => c.put(e.request, copy)); return res;
    }).catch(() => caches.match(e.request)));
    return;
  }
  if (url.origin === location.origin) {
    e.respondWith(caches.match(e.request).then((hit) => {
      const net = fetch(e.request).then((res) => { caches.open(SHELL).then((c) => c.put(e.request, res.clone())); return res; });
      return hit || net;
    }));
  }
});
