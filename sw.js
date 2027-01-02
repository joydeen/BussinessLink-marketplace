/* BusinessLink service worker: makes the app installable and opens the app shell offline. */
const CACHE = 'bl-shell-v4';
const FILES = [
  './',
  'index.html',
  'manifest.webmanifest',
  'logo-mark.png',
  'icon-192.png',
  'icon-512.png',
  'apple-touch-icon.png',
  'og-image.png'
];

self.addEventListener('install', event => {
  event.waitUntil(
    caches
      .open(CACHE)
      .then(cache =>
        Promise.all(
          FILES.map(file =>
            fetch(file, { cache: 'reload' })
              .then(res => (res && res.ok ? cache.put(file, res) : undefined))
              .catch(() => undefined)
          )
        )
      )
      .then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', event => {
  event.waitUntil(
    caches
      .keys()
      .then(keys => Promise.all(keys.filter(k => k.startsWith('bl-shell-') && k !== CACHE).map(k => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', event => {
  const req = event.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== location.origin) return;

  const keep = (key, res) => {
    if (res && res.ok) {
      const copy = res.clone();
      caches.open(CACHE).then(cache => cache.put(key, copy));
    }
    return res;
  };

  /* Pages and the manifest go to the network first, so a new upload shows at once.
     Other same-origin files come from the cache first. Supabase calls pass through. */
  const isPage = req.mode === 'navigate';
  const isManifest = url.pathname.endsWith('/manifest.webmanifest');

  if (isPage || isManifest) {
    const key = isPage ? 'index.html' : req;
    event.respondWith(
      fetch(req, { cache: 'no-cache' })
        .then(res => keep(key, res))
        .catch(() => caches.match(key).then(hit => hit || caches.match('index.html') || Response.error()))
    );
    return;
  }

  event.respondWith(
    caches.match(req).then(hit => hit || fetch(req).then(res => keep(req, res)))
  );
});
