# Présence des joueurs dans Realtime Database

## Pourquoi
La présence (point vert/gris dans le salon et les parties de groupe) était un document Firestore réécrit toutes
les 60 s par chaque joueur et relu par tous les autres : N² lectures par minute, 44 % des lectures d'une partie à
5 joueurs, et une absence visible seulement après 150 s (`docs/performance.md`, section 3).

## Choix
- **Realtime Database** plutôt qu'un signal plus rare : la base détecte seule la déconnexion (`onDisconnect`), donc
  aucun signal périodique, et l'absence se voit en quelques secondes. Instance par défaut en `europe-west1`
  (Belgique, seule région européenne proposée ; Firestore reste à Paris).
- Interface `OnlineService` : `enterPresence` / `leavePresence` / `presence` (ensemble des uids présents) au lieu de
  `heartbeat` + horodatages. Les écrans entrent à l'ouverture, sortent à la fermeture et quand l'appli passe en
  arrière-plan (`AppLifecycleListener`), et reviennent au premier plan.
- À chaque (re)connexion (`.info/connected`), l'appli réarme `onDisconnect` puis réécrit son entrée : modèle
  recommandé par Firebase, qui couvre les coupures réseau.
- Firestore : sous-collections `presence` fermées aux clients (les anciennes versions de l'appli échouent sans
  gravité) ; la maintenance supprime les restes comme avant.

## Problèmes et solutions
- **Les règles Realtime Database ne peuvent pas lire Firestore**, donc pas vérifier qu'un joueur est membre de la
  partie. Compromis : écriture limitée à sa propre entrée ; lecture par un joueur connecté qui connaît l'identifiant
  de la partie (20 caractères aléatoires) ; impossible de lister les parties. Ce qui peut fuiter : quels uids sont
  sur l'écran d'une partie dont on connaît l'identifiant. Amélioration possible : un miroir des membres écrit par les
  Cloud Functions dans Realtime Database, lu par les règles.
- **Simulation de sécurité** : la première version visait l'espace de noms `farkle-bb20d` de l'émulateur, sans
  règles donc ouvert, et a signalé toutes les attaques comme acceptées. Les règles s'appliquent à l'instance par
  défaut `farkle-bb20d-default-rtdb`, celle de l'appli : espace de noms corrigé, toutes les attaques sont refusées.
- **App Check** : laissé en mode « non appliqué » pour Realtime Database au déploiement ; à appliquer après avoir
  vérifié dans la console (App Check → Realtime Database) que les requêtes sont vérifiées, comme pour Firestore.

## Tests
A-95 (écran : entrée, aucune écriture répétée, arrière-plan, retour, sortie), A-96 (règles, émulateur),
simulation de sécurité (12 attaques de présence par partie).
