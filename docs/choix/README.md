# Choix d'implémentation : améliorations de décembre 2026

Demande du 7 décembre 2026 : bust plus court, chat chiffré en partie, notifications fiables,
Henris plus vif avec choix du mode, moins de requêtes au serveur, écran de chargement « taverne ».
Les spécifications ont été fixées avec l'utilisateur avant de coder (réponses ci-dessous).

| Sujet | Décision de l'utilisateur | Détail |
|---|---|---|
| Bust | *(revu le 8 décembre 2026 : 1,5 s + 1,2 s, voir plus bas)* ≈ 1,5 s au total : dés rouges 1 s, puis « Bust ! » 0,5 s (avant ≈ 4 s) | `GameScreen` et `OnlineGameScreen` (`bustDelay`), A-12, A-13 |
| Chat | Chiffré de bout en bout ; disparaît 5 min après la fin ; ✓ / ✓✓ ; texte + émojis (300 car.) ; pas de push | [chat.md](chat.md) |
| Notifications | Sur la partie : rien ; ailleurs dans l'appli : bannière ; appli fermée : notification système. Le téléphone utilise la PWA | [notifications.md](notifications.md) |
| Henris | Lancer immédiat, sélection visible 0,9 s ; fenêtre Strict / Didactique avec le dernier choix mis en avant | [henris.md](henris.md) |
| Requêtes | Cache web, présence toutes les 60 s, profils et pseudos en cache ; seuls les dés et leur sélection restent en temps réel | [cache-chargement.md](cache-chargement.md) |
| Nouveautés | Fenêtre « Nouveautés de la version 1.01 » à la prochaine ouverture, bouton « ✓ Fermer », une fois par version, pas pour un nouveau joueur | `lib/whats_new/whats_new.dart` : `appDisplayVersion` et `releaseNotes` à mettre à jour à chaque version ; version vue mémorisée avec `shared_preferences` ; « nouveau joueur » = rien de mémorisé et non connecté |
| Chargement | Dé qui roule + « Vous entrez dans une taverne… » au démarrage et à l'ouverture d'une partie ou d'un salon | [cache-chargement.md](cache-chargement.md) |

## Organisation du travail

Une exploration unique du code a produit une carte (fichiers, lignes, problèmes). Les contrats partagés ont
été posés avant de répartir le travail (commit « Contrats partagés ») :

- `lib/notifications/active_game.dart` : `activeGameId`, la partie affichée, renseignée par `OnlineGameScreen`
  et lue par les notifications pour rester silencieuses sur cette partie ;
- `lib/app_keys.dart` : `appNavigatorKey`, pour qu'une notification ouvre un écran sans `BuildContext` ;
- `lib/widgets/tavern_loader.dart` : API du chargeur, déjà branchée à l'ouverture d'une partie ;
- dépendances `cryptography` et `shared_preferences` ; constantes de bust et de présence.

Quatre agents ont ensuite travaillé en parallèle, chacun dans son worktree et sur ses propres fichiers (chat,
notifications, Henris, cache et chargement), puis leurs branches ont été relues et fusionnées.

## Problèmes transverses et solutions

| Problème | Solution |
|---|---|
| Quatre chantiers touchaient l'écran de partie en ligne (bust, chat, notifications, chargement). | Les petites modifications communes (bust, `activeGameId`, chargeur) ont été faites avant de répartir ; seul le chat modifiait ensuite ce fichier. |
| Les notifications devaient ouvrir un écran et le chat devait s'insérer dans `app.dart` : deux chantiers sur le même fichier. | `appNavigatorKey` posé à l'avance : les notifications n'ont pas eu besoin de modifier `app.dart`. |
| Le projet n'avait pas de `scripts/tests.sh` (exigé pour tous les projets). | Script ajouté : analyse, tests Flutter, `farkle_rules`, Cloud Functions, `--rules` pour l'émulateur, liste des scénarios manuels. |
| Les durées du bust étaient vérifiées par A-12 / A-13. | Exigence changée par l'utilisateur : les durées des tests ont été adaptées, les vérifications (ordre dés rouges → message → tour suivant, boutons bloqués) sont inchangées. |

## Ajustements du 8 décembre 2026

| Sujet | Décision | Détail |
|---|---|---|
| Rythme | Henris et le bust jugés trop rapides ; délais rassemblés et nommés | `lib/settings/game_timings.dart` : Henris 0,8 s avant chaque lancer + sélection 1,5 s ; bust : dés rouges 1,5 s + « Bust ! » 1,2 s. A-10, A-12, A-42, A-43, A-100 |
| Dés gardés | Dégradé de vert : une teinte par validation du tour | `DiceBoard.lockedGroup`, palette dans `MedColors`. A-101, A-102 |
| Plateau | Dés plus grands ; sur le web, boutons rapprochés des dés | A-103, A-104 |
| Rapports | Les rapports et bilans sont aussi enregistrés dans `docs/rapports/` | un fichier daté par tâche |
| Historique | Bug : « Impossible de charger l'historique » dès qu'une partie en groupe y figure | [historique.md](historique.md), A-105 |
