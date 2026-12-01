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
| Écrans du jeu local portés depuis la version Kotlin | ✅ Fait |
| Choix du mode didactique ou strict par joueur (en local) | ✅ Fait |
| Firebase : connexion, comptes et pseudo unique | ✅ Fait |
| Amis et invitations, avec notifications push | ⏳ À faire |
| Parties en ligne (Cloud Functions) | ⏳ À faire |
| Historique, et mode choisi au lancement d'une partie en ligne | ⏳ À faire |

## Structure

- `packages/farkle_rules` : règles du jeu en Dart pur, sans dépendance à Flutter.
  - `scoring.dart` : calcul des scores, et validation des sélections (chaque dé gardé doit rapporter des points).
  - `turn.dart` : déroulement d'un tour sous forme d'états immuables. Toute action interdite est refusée.
  - `match.dart` : partie à plusieurs joueurs (scores cumulés, tours, vainqueur, mode de chaque joueur).
- `lib/account` : comptes joueurs (interface, et implémentation Firebase Auth + Firestore).
- `lib/screens` : accueil, configuration, partie, règles, tableau des scores, résultats ; `lib/screens/account` : connexion, pseudo, compte.
- `firestore.rules` : règles de sécurité de la base.
- `lib/widgets/die_face.dart` : dé dessiné.
- `lib/theme` : palette médiévale reprise de la version Kotlin.

## Jeu local

Plusieurs joueurs (2 à 10) jouent à tour de rôle sur le même appareil. Avant la partie, chaque joueur choisit son mode, et ce choix est affiché à tous pendant la partie :

- **Aide didactique** : les dés qui peuvent marquer sont mis en évidence, et les combinaisons et points sont calculés.
- **Mode strict** : aucune aide. Tous les dés sont sélectionnables, mais une sélection interdite est refusée avec un simple « Sélection invalide ».

## Comptes et sécurité

- Connexion par email et mot de passe, ou avec Google (Firebase Auth). La partie locale reste jouable sans compte.
- Chaque joueur choisit un **pseudo unique**, seul nom visible des autres joueurs. L'email reste privé.
- Données Firestore, hébergées à Paris (`europe-west9`) :
  - `users/{uid}` : profil public (pseudo) ;
  - `pseudos/{pseudo}` : réservation du pseudo, ce qui garantit son unicité.
- Les **règles de sécurité** (`firestore.rules`) refusent tout par défaut. Chacun ne peut modifier que son propre profil, et le serveur vérifie qu'un pseudo n'appartient qu'à un seul joueur.
- Le compte peut être supprimé depuis l'appli.

## Démarrage rapide

```bash
flutter pub get
flutter test                                    # tests de l'appli
(cd packages/farkle_rules && dart test)         # tests des règles
flutter run                                     # lancer sur un appareil ou un émulateur
flutter run -d chrome                           # lancer la version web
firebase deploy --only firestore                # publier les règles de sécurité
```

Tests des règles de sécurité sur l'émulateur Firestore (Java 21 requis, par exemple celui d'Android Studio) :

```bash
(cd firestore-tests && npm install)
JAVA_HOME=/opt/android-studio/jbr firebase emulators:exec --only firestore --project demo-farkle "node firestore-tests/rules.test.js"
```

---

Projet présenté sur mon portfolio : https://suzdeloffre.github.io/portfolio-BUT3/
