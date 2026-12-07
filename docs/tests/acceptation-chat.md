# Acceptation : chat chiffré en partie en ligne

| Id | Scénario | Vérif. |
|---|---|---|
| A-60 | Le chiffrement fait l'aller-retour : chaque appareil destinataire lit le message, le texte n'apparaît pas dans `ct` (`test/chat_test.dart`). La maintenance supprime le chat 5 min après la fin de la partie, pas avant ni pendant la partie (`functions/src/maintenance.emu.ts`). | Auto |
| A-61 | Un appareil sans enveloppe (ou avec une autre clé) ne peut pas lire le message. | Auto |
| A-62 | Un message altéré, rejoué dans une autre partie ou sous un autre expéditeur est refusé. | Auto |
| A-63 | Un bouton « Chat » est présent dans la partie ; un message reçu affiche un pop-up (expéditeur et texte) et une pastille de non lus. | Auto |
| A-64 | Le pop-up disparaît seul après environ 4 s ; la pastille reste tant que le message n'est pas lu. | Auto |
| A-65 | Ouvrir le panneau marque les messages comme vus (y compris ceux qui arrivent panneau ouvert). | Auto |
| A-66 | Un message envoyé affiche ✓, puis ✓✓ quand tous les autres joueurs l'ont vu. Émojis acceptés. | Auto |
| A-67 | Un message sans enveloppe affiche « Message illisible sur cet appareil ». | Auto |
| A-68 | La saisie est limitée à 300 caractères. | Auto |
| A-69 | Les messages de soi ne déclenchent ni pop-up ni pastille ; la clé de l'appareil est publiée à la connexion. | Auto |
| A-60r | Règles Firestore : seuls les joueurs lisent et écrivent le chat ; `from` = auteur ; taille bornée ; écriture refusée 5 min après la fin ; seule mise à jour permise : ajouter son uid à `seenBy` ; `chatDevices` écrits par leur propriétaire (`firestore-tests/rules.test.js`, émulateur). | Auto |
| A-60m | Chat réel entre 2 téléphones : message reçu, pop-up, pastille, ✓✓ après lecture. | Manuel |
| A-61m | Partie à 3 joueurs ou plus : tous reçoivent le message. | Manuel |
| A-62m | Après la fin d'une partie : le chat reste visible sur l'écran de fin, puis disparaît (compter jusqu'à 10 min, la maintenance passe toutes les 5 min). | Manuel |
| A-63m | Se connecter sur un second appareil : il ne lit pas les anciens messages (« illisible »), mais lit les nouveaux. | Manuel |
| A-64m | Vérifier dans la console Firebase qu'un message ne contient que du texte chiffré. | Manuel |
