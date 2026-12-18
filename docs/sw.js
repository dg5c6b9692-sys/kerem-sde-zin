// Kerem Sde Zin offline cache. The app shell, libraries, icons and imagery tiles are cache-first;
// data/ (sensor.json, vineyard.kml) and the PDFs are network-first, so the newest data shows whenever there is a connection.
const SHELL = 'kerem-shell-v114', TILES = 'kerem-tiles-v1', DATA = 'kerem-data-v1';
const CORE = ['./', 'index.html', 'manifest.webmanifest', 'vendor/three.min.js', 'vendor/OrbitControls.js',
  'icons/icon-192.png', 'icons/icon-512.png', 'icons/apple-touch-icon.png'];
self.addEventListener('install', e => { e.waitUntil(caches.open(SHELL).then(c => c.addAll(CORE)).then(() => self.skipWaiting())); });
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => ![SHELL, TILES, DATA].includes(k)).map(k => caches.delete(k))))
    .then(() => self.clients.claim()));
});
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || u.origin !== location.origin) return;
  const p = u.pathname;
  if (p.includes('/data/') || p.endsWith('.pdf')) {                       // network first, cached copy when offline
    const key = new Request(u.origin + u.pathname);
    e.respondWith(fetch(e.request).then(r => { if (r.ok) { const c = r.clone(); caches.open(DATA).then(x => x.put(key, c)); } return r; })
      .catch(() => caches.match(key)));
    return;
  }
  const store = p.includes('/tiles/') ? TILES : SHELL; // cache first
  if (p.endsWith('/') || p.endsWith('.html')) {  // every page (index.html, forecast/sky.html ...): network first, always asking the server (no 10-minute browser copy), so updates arrive
    e.respondWith(fetch(e.request.url, {cache: 'no-cache'}).then(r => { if (r.ok) { const c = r.clone(); caches.open(SHELL).then(x => x.put(e.request, c)); } return r; })
      .catch(() => caches.match(e.request).then(m => m || caches.match('index.html'))));
    return;
  }
  e.respondWith(caches.match(e.request).then(m => m || fetch(e.request).then(r => {
    if (r.ok) { const c = r.clone(); caches.open(store).then(x => x.put(e.request, c)); } return r; })));
});
