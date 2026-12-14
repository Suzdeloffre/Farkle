# Chat, Henris, chargement, bust et tableau des scores — 14 décembre 2026

## Demandes et réponses
- **Chat en fin de partie** : la présence (Realtime Database) est maintenant suivie aussi en duel et après la fin ; le chat affiche en bas si l'autre joueur est encore là ou a quitté la partie (A-106).
- **Curseur du chat** : le champ garde le focus après chaque envoi (A-107).
- **Henris** : il prend ses dés un par un (`henrisPickDelay` = 0,45 s, `lib/settings/game_timings.dart`) ; la pause finale passe de 1,5 s à 1,2 s (A-108).
- **Deux animations de chargement** : sur le web, le splash HTML (dé CSS) était retiré au premier rendu Flutter, puis Flutter affichait son propre dé pendant le démarrage de Firebase. Le splash reste désormais jusqu'à ce que l'appli soit prête (`window.farkleHideSplash`, filet de 20 s) ; 11 messages tournent au hasard (A-109).
- **Encart du bust** : le serveur envoie `rolled` (dés relancés) ; l'encart n'affiche qu'eux (A-110).
- **Tableau des scores** : supprimé entre les tours en local (un bandeau rappelle le tour précédent) ; bouton « Scores » dans l'en-tête, local et en ligne, avec le détail des derniers tours. Côté serveur, `turn.steps` et `log` (30 tours au plus) dans `functions/src/game.ts` (A-111, A-112).

## Vérifications
- `scripts/tests.sh` : analyse sans problème, 106 tests Flutter, 42 tests `farkle_rules`, 63 tests Cloud Functions : tout passe.
- Non vérifié : navigateur, téléphone, émulateur Firebase. **Les Cloud Functions doivent être déployées** pour le détail des tours en ligne et l'encart du bust réduit ; sans déploiement, l'appli affiche « Aucun tour terminé » et les 6 dés.

## Bilan agents
- 2 agents Sonnet : serveur (journal des tours, ~53 k tokens, 1 min) et écran de chargement (worktree, ~50 k tokens, 8 min). Le reste fait dans la session principale.
- À éviter : `dart format lib` sur tout le projet reformate des fichiers hors sujet (restaurés).
