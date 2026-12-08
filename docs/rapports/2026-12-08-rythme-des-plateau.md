# Rapport — rythme réglable, dés gardés en dégradé, plateau web (8 décembre 2026)

## Demande
Henris et le bust trop rapides, avec des délais faciles à retrouver ; dégradé de vert pour distinguer
les dés gardés à chaque validation ; dés plus grands ; boutons rapprochés sur la version web ;
rapports aussi enregistrés en local.

## Réalisé
- **Délais réglables** dans `lib/settings/game_timings.dart` (seul endroit à modifier) :
  `henrisRollDelay` 0,8 s (nouveau : pause avant chaque lancer d'Henris), `henrisSelectionDelay` 1,5 s (avant 0,9 s),
  `bustRedDiceDelay` 1,5 s (avant 1 s), `bustMessageDuration` 1,2 s (avant 0,5 s, calculé comme `bustDelay * 0.5`).
  Avant, ces valeurs étaient écrites en dur dans les constructeurs de `GameScreen` et `OnlineGameScreen`.
- **Dégradé de vert** : `MedColors.keptGreens` (6 teintes, D4E8C2 → 1A5A1E) ; `DiceBoard.lockedGroup` donne le rang
  de validation de chaque dé gardé, calculé par `nextLockedGroups` (écran local, Henris compris, et en ligne) ;
  la colonne des dés gardés est triée du plus ancien au plus récent.
- **Dés plus grands** : 80 dp au centre (avant 62), 48 dp dans la colonne (avant 38) ; réduits automatiquement
  sur écran étroit (≈ 71 / 42 dp à 360 dp de large).
- **Web** : à partir de 700 dp de large, la partie est centrée sur 560 dp et les boutons sont 12 dp sous les dés.
  Téléphone inchangé.
- **Rapports** : règle ajoutée dans `projet/CLAUDE.md` ; index dans `docs/rapports/README.md`.

## Cahier des charges
`docs/tests/ACCEPTATION.md` : A-10, A-12, A-42, A-43 mis à jour ; A-40 remplacé par A-100 ;
nouveaux A-100 à A-104. Décisions dans `docs/choix/README.md`.

## Tests
- `flutter analyze` : aucun problème ; `flutter test` : 94 tests réussis ; `farkle_rules` : 42 réussis ; Cloud Functions : réussis.
- Nouveaux tests : A-100 (`henris_test.dart`), A-101 et A-103 (`dice_board_test.dart`), A-102 et A-104 (`widget_test.dart`).
- Tests adaptés aux nouvelles durées (exigence changée) : A-10, A-12, A-13, A-40 à A-43. Aucun test supprimé ni affaibli.

## À vérifier à la main
- A-104 dans un navigateur (grand écran) et l'aspect du dégradé sur le téléphone.
- Avec 5 dés gardés, la colonne de gauche mesure environ 290 dp : vérifier le rendu sur un petit téléphone.
- La mise en page large de l'écran en ligne n'a pas de test dédié.

## Organisation
Contrat partagé posé d'abord (délais + paramètre `lockedGroup`), puis 2 agents Sonnet en parallèle sur des
fichiers séparés (plateau et couleurs ; écrans et tests) : environ 124 k jetons pour les agents, environ 4 min chacun.
À éviter la prochaine fois : vérifier les identifiants A-xx libres avant de lancer les agents (renumérotation en cours de route).
