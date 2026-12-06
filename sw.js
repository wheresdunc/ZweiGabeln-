/* Zwei Gabeln: Service Worker (Offline-Hülle). Bei größeren Änderungen V erhöhen. */
const V = 'zg-v2';
const SHELL = ['./', 'index.html', 'design-tokens.css', 'manifest.json', 'logo.svg', 'icon.png', 'icon-192.png', 'apple-touch-icon.png'];
const LIBS = [
  'https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.css',
  'https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.js',
  'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.119.0/dist/umd/supabase.js'
];

self.addEventListener('install', e => e.waitUntil((async () => {
  const c = await caches.open(V);
  await c.addAll(SHELL);
  await Promise.allSettled(LIBS.map(u => c.add(new Request(u, {mode:'no-cors'}))));
  await self.skipWaiting();
})()));

self.addEventListener('activate', e => e.waitUntil((async () => {
  for (const k of await caches.keys()) if (k !== V) await caches.delete(k);
  await self.clients.claim();
})()));

self.addEventListener('fetch', e => {
  const r = e.request, u = new URL(r.url);
  if (r.method !== 'GET') return;
  const sup = u.hostname.endsWith('supabase.co');
  if (sup && !u.pathname.includes('/storage/v1/object/public/')) return;   // Datenbank und Echtzeit nie abfangen
  if (u.hostname.endsWith('openstreetmap.org') || u.hostname.includes('nominatim')) return;  // Karten-Kacheln und Adresssuche
  e.respondWith(u.origin === location.origin ? netFirst(r) : cacheFirst(r, sup ? 120 : 0));
});

async function netFirst(r){
  const c = await caches.open(V);
  try {
    const res = await fetch(r);
    if (res.ok) c.put(r, res.clone());
    return res;
  } catch (err) {
    return (await c.match(r, {ignoreSearch:true})) || (r.mode === 'navigate' ? await c.match('index.html') : Response.error());
  }
}
async function cacheFirst(r, cap){
  const c = await caches.open(V), hit = await c.match(r);
  if (hit) return hit;
  try {
    const res = await fetch(r);
    if (res.ok || res.type === 'opaque') { c.put(r, res.clone()); if (cap) trim(c, cap); }
    return res;
  } catch (err) { return Response.error(); }
}
async function trim(c, n){
  const media = (await c.keys()).filter(k => k.url.includes('/storage/v1/'));
  for (let i = 0; i < media.length - n; i++) await c.delete(media[i]);
}
