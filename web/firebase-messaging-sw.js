// Service worker des notifications push sur le web (Firebase Cloud Messaging).
// Affiche les notifications quand Farkle n'est pas ouvert. La configuration
// est publique (identifiants du projet, pas des secrets).
// Registered before the Firebase SDK so that it runs first and replaces the
// SDK's own click handling (which does not reach an already open PWA).
self.addEventListener('notificationclick', (event) => {
  event.stopImmediatePropagation();
  event.notification.close();
  const n = event.notification.data || {};
  const fcm = n.FCM_MSG || {};
  const data = fcm.data || n.data || n;
  const q = new URLSearchParams();
  if (data.screen) q.set('screen', data.screen);
  const id = data.gameId || data.tableId;
  if (id) q.set('id', id);
  const qs = q.toString();
  const url = qs ? '/?' + qs : '/';
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((list) => {
      for (const c of list) {
        if ('focus' in c) {
          // App already open: let the page navigate, then bring it forward.
          c.postMessage({ type: 'farkle-notification-click', data: { screen: data.screen, gameId: data.gameId, tableId: data.tableId } });
          return c.focus();
        }
      }
      return clients.openWindow(url);
    }),
  );
});

importScripts('https://www.gstatic.com/firebasejs/13.3.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/13.3.0/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyAO9uRjkBx_5yCwAYbEgyP5pvs3gvKmR3o',
  appId: '1:4252832401:web:23d1182f556cbbe60ce530',
  messagingSenderId: '4252832401',
  projectId: 'farkle-bb20d',
  authDomain: 'farkle-bb20d.firebaseapp.com',
  storageBucket: 'farkle-bb20d.firebasestorage.app',
});

firebase.messaging();
