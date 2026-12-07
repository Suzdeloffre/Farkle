# Notifications : diagnostic et choix

## Diagnostic (7 décembre 2026)

Preuves (logs Cloud Functions, 3 derniers jours, message « notification envoyée ») :
- la plupart des envois réussissent (`success: 1`) : les notifications sont bien émises et acceptées par FCM ;
- plusieurs envois échouent avec `messaging/registration-token-not-registered` (jeton retiré aussitôt) : des jetons web deviennent invalides (PWA réinstallée, données du navigateur effacées, jeton renouvelé) ;
- il y a 4 jetons enregistrés, tous `web`, aucun `android` (cohérent : la PWA est utilisée, pas l'APK).

On ne peut pas distinguer dans les logs le jeton du téléphone de ceux de l'ordinateur. Hypothèses classées :
1. **Livraison différée ou perdue sur Android** : le message n'avait ni `Urgency: high` ni TTL ; sur Chrome Android en économie d'énergie (Doze), un message de priorité normale attend la fenêtre de maintenance, donc la notification arrive tard ou jamais. Corrigé côté serveur.
2. **Jeton du téléphone absent ou périmé** : sur le web la permission n'est jamais demandée automatiquement et le jeton n'était enregistré qu'à la connexion ; un jeton retiré (point ci-dessus) n'était jamais recréé tant que l'appli n'était pas rouverte et reconnectée. Corrigé : renouvellement à chaque ouverture et toutes les 12 h, carte « Activer » conservée, message explicite si le navigateur a bloqué.
3. **Clic sans effet / appli ouverte sans bannière** : aucun `onMessage` ; le clic ouvrait seulement `/`. Corrigé (bannière interne, lien profond).
4. À vérifier : la permission « Notifications » de l'app installée dans les réglages Android (canal du site désactivé), et la version du SDK JS du service worker (13.3.0) par rapport à celle chargée par `firebase_core_web` (non modifiée ici).

La cause n'est pas prouvable sans l'appareil ; l'hypothèse 1 est la plus probable.

## Choix
- Serveur : `buildMessage` (functions/src/messages.ts) ajoute `webpush` (Urgency high, TTL 24 h, icône, `tag` par partie, `fcmOptions.link`), `android` (priorité haute, canal `farkle_turns`) et `apns` (priorité 10).
- Lien profond `https://farkle-jeu.web.app/?screen=game&id=…` : lu au démarrage (`Uri.base`) ; si la PWA est déjà ouverte, le service worker lui envoie un message `farkle-notification-click`.
- Client : `onMessage` → bannière interne (OverlayEntry via `appNavigatorKey`), sauf pour la partie affichée (`activeGameId`). Natif : `onMessageOpenedApp` + `getInitialMessage`.
- Service worker : son gestionnaire de clic est enregistré avant le SDK Firebase et le remplace (`stopImmediatePropagation`).
- Android : permission `POST_NOTIFICATIONS`, meta-data du canal par défaut.

## Problèmes et solutions
- Le canal `farkle_turns` n'est pas créé nativement (cela demanderait du code Kotlin dans MainActivity, hors périmètre) : Android utilise alors le canal de secours de FCM. Sans conséquence pour la PWA.
- `register`/`onRegistered` (firebase_messaging 17) renvoie l'identifiant d'installation ; le serveur l'utilise comme jeton comme avant (les envois réussissent).

## Cause réelle trouvée sur le téléphone (7 décembre 2026, après déploiement)

Test piloté sur le téléphone (PWA Chrome Android, inspectée par le débogage à distance de Chrome via adb) :

1. Demande d'ami, invitation : notifications système reçues ; les toucher ouvre Amis / Invitations. Bannière interne
   sur l'accueil, rien sur la page de la partie : conforme.
2. Puis plus rien sur le téléphone, alors que l'ordinateur recevait. Les logs montrent un envoi réussi vers 2 appareils
   à 08:58:48, puis `registration-token-not-registered` pour l'un d'eux à 08:59:38 (jeton supprimé par le serveur).
3. Dans la PWA : permission accordée, abonnement push présent, mais un **nouveau jeton créé à 08:58:53** dans
   `firebase-messaging-database`, jamais enregistré dans `users/{uid}/fcmTokens`. Un rechargement de la page
   l'a enregistré aussitôt.

**Cause** : le service worker Firebase renouvelle le jeton de lui-même (ici après la mise à jour du service worker
déployée le jour même), sans prévenir la page. L'ancien jeton devient invalide et le serveur le retire ; le nouveau
n'était enregistré qu'au démarrage complet de l'appli. Une PWA sur téléphone est rarement relancée, seulement remise
au premier plan : le téléphone restait sans jeton. L'ordinateur, rouvert plus souvent, continuait de recevoir.
C'est l'explication du symptôme d'origine (« reçu sur l'ordinateur, pas sur le téléphone »).

**Solution** : `TokenRefresher` (lib/notifications/token_refresher.dart). Le jeton est réenregistré à chaque retour
au premier plan (au plus une fois toutes les 5 min), au démarrage et toutes les 12 h. Test de non-régression A-91.

**Limite** : si le service worker renouvelle le jeton alors que l'appli n'est jamais rouverte, le téléphone ne reçoit
plus rien jusqu'à la prochaine ouverture. Éviter de modifier `web/firebase-messaging-sw.js` sans raison : chaque
modification déclenche une mise à jour du service worker sur tous les appareils.
