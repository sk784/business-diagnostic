from pathlib import Path
import hashlib,json
from urllib.parse import quote
root=Path('build/web')
assert (root/'index.html').is_file(), 'Build web first'
files=sorted(p for p in root.rglob('*') if p.is_file() and p.name not in ('offline-worker.js','.DS_Store'))
h=hashlib.sha256()
for p in files: h.update(str(p.relative_to(root)).encode());h.update(p.read_bytes())
urls=['./']+['./'+quote(p.relative_to(root).as_posix()) for p in files]
js='const CACHE='+json.dumps('business-diagnostic-'+h.hexdigest()[:16])+';\nconst FILES='+json.dumps(urls)+';\n'+'''self.addEventListener('install', e => e.waitUntil(caches.open(CACHE).then(c=>c.addAll(FILES)).then(()=>self.skipWaiting())));
self.addEventListener('activate', e=>e.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith('business-diagnostic-')&&k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim())));
self.addEventListener('fetch', e=>{if(e.request.method!=='GET'||!e.request.url.startsWith(self.registration.scope))return;
if(e.request.mode==='navigate'){e.respondWith(fetch(e.request).catch(()=>caches.open(CACHE).then(c=>c.match('./index.html'))));return;}
e.respondWith(caches.open(CACHE).then(c=>c.match(e.request,{ignoreSearch:true})).then(r=>r||fetch(e.request)));});
'''
(root/'offline-worker.js').write_text(js)
print(f'Offline cache: {len(files)} files, {sum(p.stat().st_size for p in files)/1024/1024:.1f} MB')
