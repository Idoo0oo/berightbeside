/* eslint-disable no-undef */
// Pure native Web Push Service Worker for iOS 16.4+ Safari PWA & Web (berightbeside / brb!)

self.addEventListener('install', () => {
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(self.clients.claim());
});

self.addEventListener('push', (event) => {
  let title = 'brb!';
  let body = 'Ada kabar baru nih 🤍';
  let action = 'home';
  let tag = `brb-${Date.now()}`;

  if (event.data) {
    try {
      const payload = event.data.json();
      const data = payload.data || {};
      const notif = payload.notification || {};
      title = notif.title || data.title || title;
      body = notif.body || data.body || body;
      action = data.action || action;
      tag = data.tag || tag;
    } catch {
      const text = event.data.text();
      if (text) body = text;
    }
  }

  // iOS Safari WebKit requires showNotification() inside event.waitUntil() on every push.
  // renotify: true guarantees consecutive alerts still buzz even when reusing a tag.
  event.waitUntil(
    self.registration.showNotification(title, {
      body,
      icon: '/icons/Icon-192.png',
      badge: '/icons/Icon-192.png',
      tag,
      renotify: true,
      data: { action },
    })
  );
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const action = event.notification.data?.action || 'home';
  const targetUrl =
    action === 'extend'
      ? '/?action=extend'
      : action === 'photo'
      ? '/?action=photo'
      : action === 'update'
      ? '/?action=update'
      : '/';

  event.waitUntil(
    self.clients
      .matchAll({ type: 'window', includeUncontrolled: true })
      .then(async (windowClients) => {
        for (const client of windowClients) {
          if ('focus' in client) {
            // Avoid full 3MB cold-reload when the PWA is already open — message it directly!
            if (
              (action === 'extend' || action === 'photo' || action === 'update') &&
              'postMessage' in client
            ) {
              client.postMessage({ type: 'brb-action', action });
            }
            return client.focus();
          }
        }
        if (self.clients.openWindow) {
          return self.clients.openWindow(targetUrl);
        }
        return undefined;
      })
  );
});
