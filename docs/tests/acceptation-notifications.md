# Acceptation : notifications

| Id | Scénario | Vérif. |
|---|---|---|
| A-50 | Sur la page de la partie concernée, aucune bannière | Auto (test/notifications_test.dart) |
| A-51 | Ailleurs dans l'appli, une notification déclenche une bannière | Auto |
| A-52 | Le lien `/?screen=game&id=…` est lu au démarrage | Auto |
| A-53 | Chaque écran (partie, invitations, amis) a sa destination | Auto |
| A-54 | La bannière s'affiche puis disparaît seule | Auto |
| A-55 | Aucune bannière pour la partie à l'écran (widget) | Auto |
| A-56 | Le message serveur contient webpush (Urgency high, tag, lien), android (priorité, canal), apns | Auto (functions/src/messages.test.ts) |
| A-57 | Demande d'ami et invitation produisent un envoi au bon destinataire avec le bon lien | Auto (functions) |
| A-58 | PWA du téléphone fermée : « À vous de jouer » arrive en notification système ; la toucher ouvre la partie | Manuel |
| A-59 | PWA ouverte sur l'accueil : bannière en haut, touchable, ouvre la partie ; demande d'ami et invitation de même (écrans amis / invitations) | Manuel |
