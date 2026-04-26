// Firebase Messaging Service Worker
// Handles background push notifications for web

importScripts('https://www.gstatic.com/firebasejs/10.7.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.7.0/firebase-messaging-compat.js');

// Web push is intentionally disabled until this project has its own Firebase config.
const firebaseConfig = {
    apiKey: '',
    authDomain: '',
    projectId: '',
    storageBucket: '',
    messagingSenderId: '',
    appId: ''
};

const isFirebaseConfigured = firebaseConfig.apiKey && firebaseConfig.projectId;
let messaging = null;

if (isFirebaseConfigured) {
    firebase.initializeApp(firebaseConfig);
    messaging = firebase.messaging();
}

// Handle background messages (when app is not in foreground)
// NOTE: FCM handles notification display via webpush.notification config
// We only log here for debugging - DO NOT call showNotification (causes duplicates)
if (messaging) {
    messaging.onBackgroundMessage((payload) => {
        console.log('[FCM SW] Background message received:', payload);
        // FCM automatically shows notification via webpush.notification config
        // No need to call showNotification here
    });
}

// Handle notification click - deep link to specific chat
self.addEventListener('notificationclick', (event) => {
    console.log('[FCM SW] Notification clicked:', event.notification.data);
    event.notification.close();

    const conversationId = event.notification.data?.conversation_id;
    const targetUrl = conversationId
        ? `/chat?conversation=${conversationId}`
        : '/chat';

    event.waitUntil(
        clients.matchAll({ type: 'window', includeUncontrolled: true }).then((clientList) => {
            // Try to focus an existing window
            for (const client of clientList) {
                if ('focus' in client) {
                    return client.focus().then(() => {
                        // Navigate to the chat after focusing
                        return client.navigate(targetUrl);
                    });
                }
            }
            // No existing window, open a new one
            return clients.openWindow(targetUrl);
        })
    );
});

console.log(
    isFirebaseConfigured
        ? '[FCM SW] Firebase Messaging Service Worker loaded'
        : '[FCM SW] Firebase Messaging disabled - missing project config'
);
