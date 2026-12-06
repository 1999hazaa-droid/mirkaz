/* مركاز: خدمة العمل. تخزّن هيكل الصفحة والملفات الثابتة من نفس الموقع فقط.
   لا تخزّن أبدًا طلبات قاعدة البيانات أو الحسابات أو الصور الخاصة (كلها من نطاقات أخرى)،
   فالتطبيق لا يعمل دون إنترنت إلا في عرض آخر صفحة محفوظة. */
const VERSION = 'mirkaz-v11';
const SHELL = ['./', 'index.html', 'manifest.webmanifest', 'icons/icon-192.png', 'icons/icon-512.png'];
self.addEventListener('install', e => {
  e.waitUntil(caches.open(VERSION).then(c => Promise.all(SHELL.map(u => c.add(u).catch(() => null)))).then(() => self.skipWaiting()));
});
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(keys => Promise.all(keys.filter(k => k !== VERSION).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', e => {
  const r = e.request, u = new URL(r.url);
  if (r.method !== 'GET' || u.origin !== location.origin) return;
  if (r.mode === 'navigate') {
    e.respondWith(fetch(r).then(res => { if (res.ok) { const copy = res.clone(); caches.open(VERSION).then(c => c.put(r, copy)); } return res; })
      .catch(() => caches.match(r).then(m => m || caches.match('index.html') || caches.match('./'))));
    return;
  }
  const heavy = /\/pg\/postgres\./.test(u.pathname);
  e.respondWith(caches.match(r).then(hit => {
    const net = fetch(r).then(res => { if (res.ok) { const copy = res.clone(); caches.open(VERSION).then(c => c.put(r, copy)); } return res; });
    return hit ? (heavy ? hit : (net.catch(() => null), hit)) : net;
  }));
});
/* إشعارات التطبيق: لا تصل شيئًا حتى يُربط مزوّد إرسال فعليًا */
self.addEventListener('push', e => {
  let d = {}; try { d = e.data ? e.data.json() : {}; } catch (x) { d = {}; }
  const link = typeof d.link === 'string' && /^#\/[A-Za-z0-9/_?=&%.-]*$/.test(d.link) ? d.link : '#/notifications';
  e.waitUntil(self.registration.showNotification(String(d.title || 'مركاز').slice(0, 80), {body:String(d.body || '').slice(0, 200), icon:'icons/icon-192.png', badge:'icons/icon-192.png', dir:'rtl', lang:'ar', data:{link}}));
});
self.addEventListener('notificationclick', e => {
  e.notification.close();
  const to = new URL('./' + (e.notification.data && e.notification.data.link || ''), self.registration.scope).href;
  e.waitUntil(self.clients.matchAll({type:'window', includeUncontrolled:true}).then(list => { const c = list[0]; return c ? c.focus().then(() => c.navigate(to)) : self.clients.openWindow(to); }));
});
