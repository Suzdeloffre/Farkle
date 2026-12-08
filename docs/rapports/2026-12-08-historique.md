# Rapport — l'historique ne s'affiche pas (8 décembre 2026)

## Symptôme
L'écran Historique affiche « Impossible de charger l'historique » au lieu de la liste des parties.

## Enquête
1. `HistoryScreen` affiche ce message quand le flux `OnlineService.history()` est en erreur (`snap.hasError`).
2. Le flux lit `users/{uid}/history` (tri par `finishedAt`, 50 dernières) et construit chaque entrée.
   Trois champs étaient lus avec `d['…']` au lieu de `d.data()['…']`.
3. Le serveur (`functions/src/gamestore.ts:35`) écrit les entrées des parties en groupe **sans**
   `opponentDidactic` (ni `opponentPseudo`, ni `opponentScore`).
4. Dans `cloud_firestore_platform_interface` (`platform_interface_document_snapshot.dart:95`), `get()` lève
   `StateError('field "…" does not exist…')` pour un champ absent. Le flux tombe donc en erreur dès qu'une partie
   en groupe est dans l'historique.
5. Les tests n'ont rien vu : ils utilisent un faux service qui construit directement des `HistoryEntry`.

## Correctif
- `HistoryEntry.fromData` : lecture pure, tous les champs facultatifs.
- Une entrée illisible est ignorée et notée dans la console, au lieu de bloquer tout l'historique.
- Aucun changement côté serveur ni dans les données : les entrées existantes s'affichent telles quelles.

## Tests
- Nouveau : A-105, 3 tests dans `test/history_test.dart` (groupe, duel, entrée vide).
- `flutter analyze` : aucun problème ; `flutter test` : 97 tests réussis.
- Limite : ce test vérifie la nouvelle lecture. Il ne rejoue pas l'ancienne erreur Firestore, qui dépend du
  vrai SDK. La cause a été confirmée en lisant le code du SDK.

## À vérifier à la main
Après déploiement : ouvrir l'historique avec un compte qui a terminé une partie en groupe.

Source et solution détaillées : [../choix/historique.md](../choix/historique.md).
