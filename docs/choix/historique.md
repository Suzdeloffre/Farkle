# Historique : écran « Impossible de charger l'historique » (corrigé le 8 décembre 2026)

## Source du problème
- Le serveur (`functions/src/gamestore.ts`) écrit deux formes d'entrée dans `users/{uid}/history` :
  un **duel** (`opponentPseudo`, `opponentScore`, `opponentDidactic`…) et une **partie en groupe**
  (`kind: 'group'`, `rank`, `scores`, `pseudos`, `removed`), **sans** les champs `opponent*`.
- Le client (`firebase_online_service.dart`) lisait certains champs avec `d['opponentDidactic']`,
  `d['myDidactic']`, `d['abandoned']`. Sur un document Firestore, `d['champ']` appelle `get()`, qui **lève une
  `StateError` quand le champ n'existe pas** (contrairement à `d.data()['champ']`, qui renvoie `null`).
  Le `?? true` qui suivait ne servait donc à rien.
- Une seule partie en groupe terminée suffisait : l'exception cassait tout le flux, et l'écran affichait
  « Impossible de charger l'historique » à la place de toute la liste. Le problème existait depuis l'arrivée
  des parties en groupe (3 décembre 2026) et n'avait pas de test, car les tests utilisent un faux service.

## Solution
- Lecture déplacée dans `HistoryEntry.fromData` (`lib/online/online_service.dart`), une fonction pure qui
  ne lit qu'une `Map` : chaque champ absent prend une valeur par défaut.
- `FirebaseOnlineService` lit chaque entrée séparément : une entrée illisible est ignorée (et notée dans la
  console avec `debugPrint`) au lieu de masquer tout l'historique.
- Test de non-régression A-105 (`test/history_test.dart`) : partie en groupe sans champs de duel, duel complet,
  entrée presque vide.

## À retenir
Avec Firestore, toujours lire les champs avec `d.data()['champ']` (ou `data()?['champ']`), jamais `d['champ']`
quand le champ peut manquer.
