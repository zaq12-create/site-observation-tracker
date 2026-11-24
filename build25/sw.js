// Service worker for the Site Observation Tracker.
// Lets the app open and keep working with no signal at all, as long as it
// has been opened at least once with signal after this file last changed —
// that's the one time a phone needs to "check in" to pick up an update.
const CACHE_NAME = 'sot-shell-v13';
const CORE_ASSETS = [
  './',
  './index.html',
  './manifest.json',
  './icon-192.png',
  './icon-512.png',
  'https://cdn.sheetjs.com/xlsx-0.20.3/package/dist/xlsx.full.min.js',
  'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.119.2/dist/umd/supabase.js',
  'https://cdnjs.cloudflare.com/ajax/libs/Chart.js/4.4.1/chart.umd.min.js?b=23',
  'https://cdnjs.cloudflare.com/ajax/libs/jspdf/2.5.1/jspdf.umd.min.js?b=23',
  'https://cdnjs.cloudflare.com/ajax/libs/jszip/3.10.1/jszip.min.js'
];

self.addEventListener('install', (event)=>{
  event.waitUntil(
    caches.open(CACHE_NAME).then((cache)=>{
      return Promise.all(CORE_ASSETS.map((url)=>
        // Only a good answer is saved. If one fails, the install fails and the
        // phone keeps its previous working copy until the next try.
        fetch(url, url.startsWith('http') ? { mode: 'cors', credentials: 'omit' } : { cache: 'reload' })
          .then((res)=>{ if(!res.ok) throw new Error(url + ' ' + res.status); return cache.put(url, res); })
      ));
    }).then(()=>self.skipWaiting())
  );
});

self.addEventListener('activate', (event)=>{
  event.waitUntil(
    caches.keys().then((names)=>Promise.all(
      names.filter((n)=>n !== CACHE_NAME).map((n)=>caches.delete(n))
    )).then(()=>self.clients.claim())
  );
});

self.addEventListener('fetch', (event)=>{
  const req = event.request;
  // Only ever handle simple GETs for our own static assets. Every call to
  // Supabase (auth, the database, storage) always goes straight to the
  // network so data stays live — if there's no signal it fails naturally,
  // which is exactly what the app's own offline queue is there to catch.
  if(req.method !== 'GET') return;
  if(req.url.includes('supabase.co')) return;

  if(req.mode === 'navigate'){
    // Opening the app: try the network for up to 3 seconds (so updates still
    // arrive), then use the saved copy. With bars but no working data, the
    // network can hang for a minute or more; nobody should wait for that.
    event.respondWith((async ()=>{
      const cached = await caches.match('./index.html');
      const network = fetch(req).then((res)=>{
        if(res && res.ok){
          const copy = res.clone();
          caches.open(CACHE_NAME).then((cache)=>cache.put('./index.html', copy));
        }
        return res;
      });
      if(!cached) return network.catch(()=>new Response('<h3 style="font-family:sans-serif;padding:24px">No connection. Open the app once with signal so it can save itself on this phone.</h3>', { headers: { 'Content-Type': 'text/html' } }));
      const timeout = new Promise((resolve)=>setTimeout(()=>resolve(null), 3000));
      try{
        const res = await Promise.race([network, timeout]);
        return (res && res.ok) ? res : cached;
      }catch(e){
        return cached;
      }
    })());
    return;
  }

  event.respondWith(
    caches.match(req).then((cached)=>{
      if(cached) return cached;
      return fetch(req).then((res)=>{
        if(res && res.ok){
          const copy = res.clone();
          caches.open(CACHE_NAME).then((cache)=>cache.put(req, copy));
        }
        return res;
      }).catch(()=>cached);
    })
  );
});
