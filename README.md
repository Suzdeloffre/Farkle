# Farkle

Jeu de dés inspiré de *Kingdom Come: Deliverance II*, en cours de refonte en **Flutter** pour Android, iOS et le web.

> La première version, en **Kotlin / Jetpack Compose** pour Android (jeu local à plusieurs, mode didactique), est conservée dans la branche [`version-kotlin`](https://github.com/Suzdeloffre/Farkle/tree/version-kotlin).

## Objectif de la refonte

- Une seule base de code pour Android, iOS et le web.
- Un jeu en ligne avec comptes joueurs, système d'amis et invitations à jouer envoyées par notification.
- Un historique des parties : victoire ou défaite et points, mais pas le détail des tours.
- Deux modes de jeu :
  - **strict** : aucune aide ni mise en évidence des combinaisons, mais impossible de faire une action interdite ;
  - **didactique** : combinaisons mises en évidence, à choisir au lancement de la partie. Ce choix est affiché à l'adversaire.
- Une partie en ligne sécurisée : c'est le serveur (Firebase Cloud Functions) qui tire les dés et valide chaque action, jamais l'appli.

## Avancement

| Étape | Statut |
|---|---|
| Choix de la techno : Flutter + Firebase | ✅ Fait |
| Règles du jeu portées en Dart, avec tests | ✅ Fait |
| Projet Flutter créé (Android, iOS, web) | ✅ Fait |
| Écrans du jeu local portés depuis la version Kotlin | ⏳ À faire |
| Firebase : connexion et comptes | ⏳ À faire |
| Amis et invitations, avec notifications push | ⏳ À faire |
| Parties en ligne (Cloud Functions) | ⏳ À faire |
| Historique et choix du mode strict ou didactique | ⏳ À faire |

## Structure

- `packages/farkle_rules` : règles du jeu en Dart pur, sans dépendance à Flutter.
  - `scoring.dart` : calcul des scores, et validation des sélections (chaque dé gardé doit rapporter des points).
  - `turn.dart` : déroulement d'un tour sous forme d'états immuables. Toute action interdite est refusée.
- `lib/theme` : palette médiévale reprise de la version Kotlin.
- `lib/screens` : écrans de l'appli.

## Démarrage rapide

```bash
flutter pub get
flutter test                                    # tests de l'appli
(cd packages/farkle_rules && dart test)         # tests des règles
flutter run                                     # lancer sur un appareil ou un émulateur
flutter run -d chrome                           # lancer la version web
```

---

Projet présenté sur mon portfolio : https://suzdeloffre.github.io/portfolio-BUT3/
