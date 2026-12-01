// Service worker des notifications push sur le web (Firebase Cloud Messaging).
// Affiche les notifications quand Farkle n'est pas ouvert. La configuration
// est publique (identifiants du projet, pas des secrets).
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

// Un appui sur la notification ouvre (ou ramène au premier plan) Farkle.
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((list) => {
      for (const c of list) {
        if ('focus' in c) return c.focus();
      }
      return clients.openWindow('/');
    }),
  );
});
