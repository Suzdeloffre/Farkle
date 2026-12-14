# Farkle

**Jouer : https://farkle-jeu.web.app** (installable sur le téléphone depuis la page d'accueil)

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
| Amis et invitations à jouer (mode de chacun annoncé) | ✅ Fait |
| Notifications push (Cloud Functions, région Paris) | ✅ Fait |
| Parties en ligne : dés tirés et coups validés par le serveur | ✅ Fait |
| Historique des parties (résultat et points) | ✅ Fait |
| Délai de 24 h par tour (rappel à 20 h, forfait à 24 h) et nettoyage automatique | ✅ Fait |
| Version web installable (PWA) sur farkle-jeu.web.app | ✅ Fait |
| Notifications web (clé Web Push) | ✅ Fait |
| App Check (reCAPTCHA Enterprise) : blocage actif (99 % de requêtes vérifiées pendant l'observation) | ✅ Fait |
| Henris le fou du roi : bot pour jouer seul (jeu local) | ✅ Fait |
| Dés gardés à gauche, bust en deux temps (dés rouges, puis message) | ✅ Fait |
| Parties en groupe (2 à 6 joueurs) : salon, hôte, délai de 3 min, dernier tour | ✅ Déployé, à tester à plusieurs |
| Fluidité en ligne : sélection visible en direct, réveil du serveur, notifications hors du coup | ✅ Déployé, à tester à plusieurs |
| Ouvrir le bon écran en touchant une notification ; bannière quand l'appli est ouverte | ✅ Fait, à vérifier sur le téléphone après déploiement |
| Notifications prioritaires (Chrome Android en veille), jeton renouvelé | ✅ Fait, à vérifier sur le téléphone après déploiement |
| Chat chiffré de bout en bout dans les parties en ligne | ✅ Fait, à tester à plusieurs |
| Bust plus court (≈ 1,5 s), Henris plus vif, choix Strict / Didactique contre Henris | ✅ Fait |
| Moins de requêtes (cache web, flux partagés, présence 60 s), écran de chargement « taverne » | ✅ Fait |
| Fenêtre « Nouveautés » à chaque nouvelle version (1.01) | ✅ Fait |
| Présence des joueurs dans Realtime Database (plus de signal périodique) | ✅ Fait |
| Bouton « Scores » (local et en ligne) avec le détail des derniers tours ; plus de tableau entre les tours en local | ✅ Fait (1.02) |
| Henris choisit ses dés un par un ; encart du bust réduit aux dés relancés | ✅ Fait (1.02) |
| Chat : départ de l'autre joueur signalé en fin de partie, curseur gardé après l'envoi | ✅ Fait (1.02), à tester à plusieurs |
| Un seul écran de chargement web, messages de taverne au hasard | ✅ Fait (1.02) |

## Structure

- `packages/farkle_rules` : règles du jeu en Dart pur, sans dépendance à Flutter.
  - `scoring.dart` : calcul des scores, et validation des sélections (chaque dé gardé doit rapporter des points).
  - `turn.dart` : déroulement d'un tour sous forme d'états immuables. Toute action interdite est refusée.
  - `match.dart` : partie à plusieurs joueurs (scores cumulés, tours, vainqueur, mode de chaque joueur).
- `lib/account` : comptes joueurs (interface, et implémentation Firebase Auth + Firestore).
- `lib/screens` : accueil, configuration, partie, règles, tableau des scores, résultats ; `lib/screens/account` : connexion, pseudo, compte.
- `lib/social` : amis et invitations (interface, et implémentation Firestore) ; `lib/screens/social` : écrans.
- `lib/online` : parties en ligne (lecture en direct, coups envoyés au serveur) ; `lib/screens/online` : partie et historique.
- `lib/notifications` : enregistrement du jeton de notification de l'appareil.
- `functions/` : Cloud Functions (TypeScript) : règles du jeu côté serveur, coups (`playMove`), création des parties, historique et notifications push.
- `firestore.rules` : règles de sécurité de la base ; `firestore-tests/` : leurs tests.
- `lib/widgets/die_face.dart` : dé dessiné.
- `lib/theme` : palette médiévale reprise de la version Kotlin.

## Barème

1 = 100 · 5 = 50 · brelan = face × 100 (1 000 pour les 1), chaque dé identique de plus double la valeur · petite suite 1-2-3-4-5 = 500 · petite suite 2-3-4-5-6 = 750 · grande suite 1-2-3-4-5-6 = 1 500. Un lancer se compte toujours de la façon qui rapporte le plus (1-2-3-4-5-5 = suite + un 5 = 550).

## Jeu local

Plusieurs joueurs (2 à 10) jouent à tour de rôle sur le même appareil. Avant la partie, chaque joueur choisit son mode, et ce choix est affiché à tous pendant la partie :

- **Aide didactique** : les dés qui peuvent marquer sont mis en évidence, et les combinaisons et points sont calculés.
- **Mode strict** : aucune aide. Tous les dés sont sélectionnables, mais une sélection interdite est refusée avec un simple « Sélection invalide ».

Le jeu enchaîne les tours sans écran intermédiaire (un bandeau rappelle le tour précédent). Le bouton **Scores**, à côté de « Règles », ouvre les totaux et le détail des 12 derniers tours : chaque lancer, les dés gardés et leurs points, relance gratuite ou bust.

## Henris le fou du roi

Henris est le bot du jeu local. Ses règles de décision (scénarios A-01 à A-09 de `docs/tests/ACCEPTATION.md`) :

- premier lancer sans points : relance gratuite des 6 dés ;
- s'il peut gagner en banquant, il banque ;
- il garde tous les dés si tous marquent (dés chauds), sinon une petite suite, sinon le brelan (ou plus), sinon un seul dé (un 1, à défaut un 5) ; avec un brelan d'au moins 400 points, il ajoute les 1 et les 5 restants s'il y en a moins de 3 ;
- avec 3, 4 ou 5 dés restants, il relance tant que le tour vaut moins de 400, 1 000 ou 2 000 points, sinon il banque ;
- avec 2 dés ou moins à relancer, il banque, sauf une fois sur 4 : c'est la **folie**, il relance quand même et lance une phrase de bouffon.

Il lance ses dés sans attendre et laisse sa sélection visible 0,9 s. Avant la partie, une fenêtre demande le mode
du joueur (Strict ou Didactique) ; le dernier choix est mis en avant.

Les choix d'implémentation des améliorations de décembre 2026 sont dans [docs/choix/](docs/choix/README.md).

Pourquoi une chance sur 4 : une partie à 4 000 points ne dure qu'environ 6 tours pour Henris (6,5 en simulation), et il se retrouve environ 4 fois par partie avec 2 dés ou moins à relancer. Une chance sur 4 à chaque occasion donne en moyenne une folie par partie (1,06 en simulation de 2 000 parties Henris contre Henris ; 84 % des parties en ont au moins une, simulation de 4 000 parties). Une folie plus fréquente le ferait perdre trop souvent, une plus rare ne se verrait presque jamais.

## Comptes et sécurité

- Connexion par email et mot de passe, ou avec Google (Firebase Auth). La partie locale reste jouable sans compte.
- Chaque joueur choisit un **pseudo unique**, seul nom visible des autres joueurs. L'email reste privé.
- Données Firestore, hébergées à Paris (`europe-west9`) :
  - `users/{uid}` : profil public (pseudo) ;
  - `pseudos/{pseudo}` : réservation du pseudo, ce qui garantit son unicité.
- Les **règles de sécurité** (`firestore.rules`) refusent tout par défaut. Chacun ne peut modifier que son propre profil, et le serveur vérifie qu'un pseudo n'appartient qu'à un seul joueur.
- Le compte peut être supprimé depuis l'appli (profil, amis, invitations en attente et jetons de notification compris).

## Amis et invitations

- Ajout d'un ami par son pseudo ; il accepte ou refuse. Si les deux s'ajoutent mutuellement, la demande est acceptée.
- On ne peut défier qu'un ami. Celui qui invite choisit son mode (aide didactique ou strict), affiché au destinataire, qui choisit le sien en acceptant.
- Une invitation expire au bout d'une heure.
- Les règles de sécurité vérifient chaque étape : seul le destinataire accepte, personne ne lit les invitations des autres, etc.
- Notifications push (demande d'ami, défi reçu, accepté ou refusé), envoyées par des Cloud Functions déclenchées par Firestore. Sur le web, elles nécessitent une clé Web Push (`--dart-define=FARKLE_VAPID_KEY=...`).

## Parties en ligne

- Une partie commence quand un ami accepte une invitation. Le serveur tire au sort le premier joueur.
- **Le serveur fait foi** : la Cloud Function `playMove` tire les dés (générateur aléatoire cryptographique) et valide chaque coup avec les mêmes règles que l'appli. L'appli n'envoie que les choix du joueur ; les règles Firestore interdisent toute écriture directe dans une partie.
- Les règles Dart et TypeScript sont vérifiées avec les mêmes cas de test (`packages/farkle_rules/test/vectors.json`).
- Chacun joue dans son mode (aide didactique ou strict), affiché à l'adversaire. En mode strict, un coup refusé par le serveur s'affiche sans explication.
- Notification au joueur dont c'est le tour, et en fin de partie. Abandon possible à tout moment.
- **Tableau des scores** (bouton « Scores ») : le serveur garde le détail des 30 derniers tours de la partie (champ `log` : lancers, dés gardés, points), pour voir ce qu'a fait l'autre joueur pendant son absence.
- **Bust** : l'encart montre seulement les dés relancés au lancer perdant (champ `rolled` de l'événement).
- **Chat** : en fin de partie, une ligne indique si chaque autre joueur est encore sur la partie (présence Realtime Database) ou l'a quittée.
- **Historique** : pour chaque partie, victoire ou défaite, points des deux joueurs et modes. Le détail des tours n'est pas conservé après la partie.
- **Délai de 24 h par tour** : rappel au bout de 20 h, puis forfait (l'adversaire gagne, c'est noté dans l'historique). Une tâche planifiée vérifie toutes les 5 minutes (elle sert aussi de filet de sécurité pour le délai de 3 min des parties en groupe).
- **Nettoyage automatique** : invitations de plus d'un jour, parties terminées depuis 7 jours (l'historique reste), jetons de notification inutilisés depuis 60 jours. La suppression d'un compte abandonne ses parties en cours.
- Limite connue : le mode strict engage le joueur, mais ne peut pas être imposé techniquement (les dés sont visibles, une appli modifiée pourrait calculer l'aide).

## Version web et installation

- Hébergée sur Firebase Hosting : https://farkle-jeu.web.app (`firebase deploy --only hosting` après `flutter build web`).
- Appli web installable : sur Android (Chrome) et sur ordinateur, le bouton « Installer » de l'accueil ajoute Farkle à l'écran d'accueil ; sur iPhone, l'appli explique la marche à suivre (Partager → Sur l'écran d'accueil).
- Pas de publication sur les stores.

## App Check

Chaque requête vers Firebase porte un jeton App Check (reCAPTCHA Enterprise sur le web) qui prouve qu'elle vient de la vraie appli. Après une phase d'observation (99 % de requêtes vérifiées), le blocage est actif : Firestore, Authentication et `playMove` refusent toute requête sans jeton valide. La clé d'API visible dans le code ne sert donc à rien en dehors du site. En local, un jeton de debug est utilisé (à enregistrer dans la console Firebase → App Check).

## Problèmes rencontrés et solutions

| Problème | Solution |
|---|---|
| Choisir une techno multiplateforme sans serveur à héberger. | Comparaison Kotlin Multiplatform / Flutter : Flutter + Firebase (Auth, Firestore, Cloud Functions, Messaging), mieux intégrés en Flutter. |
| Les règles du jeu existent en double : Dart (appli) et TypeScript (serveur). | Un même fichier de cas de test (`vectors.json`) vérifié des deux côtés : impossible que l'appli et le serveur divergent sans qu'un test échoue. |
| Empêcher la triche en ligne. | Le serveur fait foi : dés tirés par une Cloud Function (générateur cryptographique), chaque coup validé côté serveur, aucune écriture directe dans une partie (règles Firestore testées). |
| Le mode strict ne peut pas être imposé techniquement (les dés sont visibles, une appli modifiée pourrait calculer l'aide). | Transparence : le mode de chacun est affiché à l'adversaire et noté dans l'historique. |
| La base Firestore a été créée aux États-Unis par un déploiement (création automatique). | Base vide supprimée puis recréée à Paris (`europe-west9`) après le délai imposé de 5 minutes. |
| L'outil `firebase` autonome faisait échouer les scripts npm (il impose sa propre copie de Node). | Projet fixé sur Node 22 (`.nvmrc`) et outil `firebase` installé via npm. |
| L'émulateur Firestore exige Java 21. | Utilisation du JDK fourni avec Android Studio (`JAVA_HOME=/opt/android-studio/jbr`). |
| Premier déploiement des Cloud Functions refusé (permissions Eventarc pas encore propagées). | Nouvel essai quelques minutes plus tard, comme indiqué par Google. |
| Le premier joueur étant tiré au sort, le numéro de tour avançait au mauvais moment. | Le tour de table avance au retour du joueur qui a commencé (détecté par un test). |
| « Impossible de charger la partie » chez l'ami qui accepte un défi : l'appli lisait la partie une seconde avant que le serveur la crée, et la règle de lecture la refusait. | Lecture d'une partie absente permise (rien à révéler), test ajouté, bouton « Réessayer ». |
| Firefox refuse de demander l'autorisation des notifications sans clic de l'utilisateur. | Carte « Activer les notifications » sur l'accueil (demande sur un clic). |
| GitHub signale les clés d'API Firebase comme « secrets ». | Ce sont des identifiants publics du projet, présents dans toute appli publiée. Protection réelle : règles de sécurité, restriction des clés par domaine et App Check. |
| `com.example.farkle` est refusé par les stores. | Identifiant `fr.deloffre.farkle`, applis Firebase réenregistrées. |
| La notification « à vous de jouer » arrivait sur l'ordinateur mais pas sur le téléphone (PWA). | Envois en priorité haute (`Urgency: high`, TTL) pour Chrome Android en veille, jeton réenregistré à chaque ouverture et toutes les 12 h, bannière interne quand l'appli est ouverte. Détail : [docs/choix/notifications.md](docs/choix/notifications.md). |
| Chat « chiffré » alors que Firebase stocke les messages. | Chiffrement de bout en bout (X25519 + AES-GCM, une enveloppe par appareil) : Firebase ne voit que du texte chiffré. Détail : [docs/choix/chat.md](docs/choix/chat.md). |
| La présence (signal toutes les 60 s relu par chacun) faisait 44 % des lectures d'une partie à 5. | Présence dans Realtime Database, retirée par le serveur à la déconnexion : plus de signal périodique, -61 % de lectures par partie à 5 au total. Détail : [docs/choix/presence.md](docs/choix/presence.md). |
| Plusieurs écrans ouvraient chacun leur abonnement Firestore à la même donnée. | Flux partagés (`SharedStream`) et cache IndexedDB sur le web. Détail : [docs/choix/cache-chargement.md](docs/choix/cache-chargement.md). |

## Démarrage rapide

Le projet utilise **Node 22** (fichier `.nvmrc` : `nvm use`) pour les Cloud Functions, les tests des règles et l'outil `firebase`.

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

Cloud Functions :

```bash
(cd functions && npm install && npm test)       # textes des notifications
firebase deploy --only functions                # forfait Blaze (actif)
```

Test de la tâche d'entretien sur l'émulateur :

```bash
(cd functions && npm run build)
JAVA_HOME=/opt/android-studio/jbr firebase emulators:exec --only firestore --project demo-farkle "node --test functions/lib/maintenance.emu.js"
```

---

Projet présenté sur mon portfolio : https://suzdeloffre.github.io/portfolio-BUT3/
