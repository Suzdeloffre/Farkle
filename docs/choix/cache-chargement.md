# Cache des requêtes et écran de chargement

## Objectif
Moins de lectures Firestore, sans toucher au contrat serveur ni au modèle de données. Seuls les dés et leur sélection ont besoin du temps réel (`games/{id}`, `live/state`, inchangés, sélection toujours avec debounce 150 ms).

## Inventaire des requêtes

| Donnée | Avant | Après |
|---|---|---|
| Profil `users/{uid}` | 1 écoute par appel de `profile()` : accueil (recréée à chaque redessin) + écran Compte | 1 écoute partagée par uid |
| Amis `friendships` | 1 écoute par écran : accueil, Amis, invitation de groupe (3 en même temps possibles) | 1 écoute partagée |
| Invitations (reçues + envoyées) | 2 écoutes par écran : accueil, Invitations (jusqu'à 4) | 2 écoutes en tout |
| Parties en cours | 1 écoute par appel | 1 écoute partagée (fermée quand l'accueil se cache, A-25) |
| Salons `myTables`, salon `table(id)`, partie `game(id)`, historique | 1 écoute par appel (le bouton « Réessayer » en rouvrait une) | partagées par clé |
| Pseudos `users/{uid}` (`get()`) | mis en cache, mais deux lectures simultanées du même uid partaient en double | cache de `Future` : une seule lecture par uid et par session |
| Cache disque Firestore | web : désactivé ; mobile : actif | web : IndexedDB, plusieurs onglets (`WebPersistentMultipleTabManager`) ; mobile : actif, taille illimitée |
| Présence (60 s), sélection en direct, `playMove` | inchangés | inchangés |

Gain estimé (accueil connecté, ouvrir Amis puis Invitations puis Compte) : de 9 à 5 écoutes ouvertes simultanément ; chaque nouvel écran n'ajoute plus de lecture initiale (la dernière valeur est rejouée), et au rechargement de la page le cache IndexedDB sert les premiers résultats sans attendre le réseau.

## Choix
- `lib/online/shared_stream.dart` : `SharedStream` (un abonnement amont, ouvert au premier écouteur, fermé au dernier, dernière valeur rejouée, même objet `Stream` rendu à chaque fois). Utilisé par les services Firebase (compte, social, en ligne), pas par les écrans : les appelants n'ont rien à savoir.
- `_OnlineCard` (accueil) garde son flux dans le `State` au lieu de le recréer dans `build`.
- Les clés contiennent l'uid : un changement de compte n'hérite pas des données de l'autre.
- Les erreurs ferment l'amont ; le prochain écouteur le rouvre.

## Chargement
`TavernLoader` : dé (`DieFace`) qui saute, tourne et change de face, avec le message de la taverne ; immobile si `MediaQuery.disableAnimations`. `main()` lance tout de suite `runApp` avec le chargeur pendant `Firebase.initializeApp` et App Check, puis affiche l'appli. Sur le web, `web/index.html` montre le même écran en HTML/CSS jusqu'à l'événement `flutter-first-frame`. Utilisé aussi à l'ouverture d'une partie et d'un salon.

## Problèmes et solutions
- Une animation qui boucle empêche `pumpAndSettle` : les tests existants passent, car le chargeur n'est pas affiché à ces moments-là ; les nouveaux tests utilisent `pump`.
- Pas de faux Firestore dans les dépendances : les services Firebase ne sont pas testés directement ; `SharedStream` l'est, ainsi que l'effet sur l'accueil avec des faux services qui comptent leurs appels.

## Non fait
- Les points de chaque joueur viennent toujours du document de partie en temps réel : les séparer demanderait de changer le modèle de données.
- Pas de mesure en conditions réelles (compte de lectures dans la console Firebase) : à faire après déploiement.
