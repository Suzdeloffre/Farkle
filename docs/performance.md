# Performance et coût Firestore

Méthode, mesures à l'émulateur (charge), modèle de requêtes avant/après la mise en cache, mesures réelles en production, goulots.

## 1. Méthode

- Outil : `tools/simulation/load_sim.mjs` (clients REST : mêmes documents, mêmes fonctions appelables et mêmes règles que l'appli ; stratégie automatique de `strategy.mjs`).
- Parties simultanées par palier : 1, 10 et 50, tailles réparties à tour de rôle entre 2, 3 et 5 joueurs (2 = duel par invitation, 3 et 5 = groupe par salon). Chaque partie crée ses joueurs (inscription, pseudo, amitié), puis joue jusqu'à la fin.
- Un préchauffage (une partie de chaque taille, non mesurée) précède les paliers : sans lui, les démarrages à froid des fonctions émulées (5 à 6 s) faussent le premier palier.
- Commande (Java 21 obligatoire, Node 22) :

```bash
source ~/.nvm/nvm.sh && nvm use 22
(cd functions && npm run build)
JAVA_HOME=/opt/android-studio/jbr PATH=/opt/android-studio/jbr/bin:$PATH \
  npx firebase emulators:exec --only auth,firestore,functions --project farkle-bb20d \
  "node tools/simulation/load_sim.mjs --env emu --players 2,3,5 --games 1,10,50"
```

  Options : `--players`, `--games` (liste de paliers), `--max-moves`, `--out`, `--no-warmup`. Sortie : résumé en console et `tools/simulation/results/<date>-<env>.json` (ignoré par git).
- **App Check à l'émulateur** : les appelables ont `enforceAppCheck: true` et refusent (401) une requête sans en-tête `X-Firebase-AppCheck`, même à l'émulateur. Mais l'émulateur des fonctions tourne en `skipTokenVerification` (il décode les jetons sans les vérifier) : un faux jeton en forme de JWT suffit. `load_sim.mjs` en envoie un ; `functions/src` n'est pas modifié, et cela ne marche pas en production.
- Limites : client et émulateurs tournent sur la même machine et se disputent le processeur ; les latences sont donc des bornes hautes pour le serveur, mais **sans réseau** (pas de latence Internet ni de démarrage à froid réel). Elles servent à comparer les paliers et à repérer les goulots, pas à prédire les temps réels. Les déclencheurs (`trigger.inviteToGame`) sont très lents à 50 parties : l'émulateur les met en file ; ce n'est pas représentatif de Cloud Functions.
- Après chaque coup, un seul joueur relit la partie (pas un écouteur par joueur) : les lectures d'écouteurs sont comptées dans le modèle (section 3), pas mesurées.

## 2. Résultats à l'émulateur (2026-12-07)

Latences en ms (p50 / p95 / max). Erreurs : 0 sur les trois paliers, toutes les parties terminées.

| Appel | 1 partie | 10 parties | 50 parties |
|---|---|---|---|
| `call.playMove` | 14 / 17 / 20 (n=43) | 41 / 112 / 5358 (n=501) | 85 / 463 / 13520 (n=2800) |
| `call.createTable` | – | 84 / 119 / 119 | 2053 / 16090 / 16473 |
| `call.respondTable` | – | 76 / 5114 / 5114 | 443 / 15651 / 19802 |
| `call.startTable` | – | 59 / 200 / 200 | 381 / 13296 / 13555 |
| `trigger.inviteToGame` | 535 | 1887 / 2181 | 40732 / 42139 |
| Lecture de partie (Firestore) | 7 / 9 / 11 | 12 / 29 / 80 | 13 / 79 / 202 |
| Écriture d'amitié (demande) | 21 | 29 / 59 / 62 | 102 / 282 / 356 |
| Préparation d'une partie (joueurs, amitiés, démarrage) | 646 | 1245 / 6197 | 19582 / 43837 |

| Palier | Coups joués | Débit (coups/s) | Erreurs | Parties terminées |
|---|---|---|---|---|
| 1 | 43 | 45,5 | 0 % | 1/1 |
| 10 | 501 | 50,9 | 0 % | 10/10 |
| 50 | 2800 | 64,3 | 0 % | 50/50 |

Débit calculé du premier au dernier coup : il inclut les moments où peu de parties jouent encore (démarrages échelonnés), donc il sous-estime le débit de pointe.

Coups et tours par partie (moyenne sur les paliers 10 et 50) :

| Taille | Coups | Tours (dont tours à 0) | Répartition des coups | Durée à l'émulateur |
|---|---|---|---|---|
| 2 joueurs | 41 | 14 | 36 % lancers, 32 % garder et relancer, 32 % encaisser | 1 à 10 s |
| 3 joueurs | 55 | 20 | idem | 4 à 20 s |
| 5 joueurs | 80 | 27 | idem | 4 à 22 s |

Lecture :
- Jusqu'à 10 parties simultanées (soit 10 à 30 joueurs actifs), `playMove` reste sous 115 ms au p95 ; les maximums de 5 s sont des démarrages à froid d'instances.
- À 50 parties, le p95 de `playMove` passe à 460 ms, et les fonctions de salon (`createTable`, `respondTable`, `startTable`) montent à 13-20 s au p95 : ce sont les appels qui déclenchent le plus d'instances neuves en même temps (démarrages à froid émulés, un seul processus Node). En production, cela correspond à la montée en charge de Cloud Functions (`maxInstances: 10` dans `index.ts`) : à surveiller.
- Les coups d'une partie sont séquentiels (un seul joueur joue à la fois) : la charge est portée par le nombre de parties, pas par leur taille.

## 3. Modèle de requêtes Firestore par partie

Hypothèses (à confirmer par la console Firebase) :
- Tarif utilisé (non vérifié : la page de tarifs n'a pas pu être lue) : lecture 0,04 $ / 100 000, écriture 0,12 $ / 100 000, suppression 0,013 $ / 100 000 (ordre de grandeur Standard, Europe). À remplacer par les tarifs europe-west9.
- Un écouteur facture 1 lecture par document renvoyé au départ, puis 1 par document modifié, pour **chaque** joueur qui écoute (on compte les N joueurs, écrivain compris : borne haute).
- Durée réelle d'une partie jouée par des humains, joueurs tous présents : 15 min (2), 25 min (3), 40 min (5). Coups et tours : mesures de la section 2.
- Sélection en direct : 62 % des coups portent une sélection, 2 écritures de `live/state` par coup (clics regroupés sur 150 ms).
- Notifications : 1 lecture de `fcmTokens` par notification (1 appareil par joueur ; 1,5 compté). Une notification par changement de tour, plus une par joueur à la fin.
- Chat (branche actuelle seulement ; absent de `main`) : 10 messages par partie, 1,5 appareil par joueur, tous les messages lus (`seenBy`).
- Avant (`main`) : présence toutes les 30 s ; l'écouteur « parties en cours » de l'accueil reste ouvert sous l'écran de partie (donc N lectures de plus à chaque coup). Après : présence 60 s ; l'écouteur est fermé quand l'accueil se cache (A-25) ; chat ajouté. Le cache partagé (`SharedStream`) et le cache disque web réduisent les lectures hors partie (accueil, amis, invitations : de 9 à 5 écoutes ouvertes), non comptées ici car indépendantes de la partie.

Détail par poste (lectures / écritures), pour une partie complète :

| Poste | 2 joueurs avant | 2 après | 3 avant | 3 après | 5 avant | 5 après |
|---|---|---|---|---|---|---|
| Coups : écritures serveur de `games/{id}` (1 par coup + création) | 42 écr. | 42 écr. | 56 écr. | 56 écr. | 81 écr. | 81 écr. |
| Coups : lecture par écouteur de partie | 84 lect. | 84 lect. | 168 lect. | 168 lect. | 405 lect. | 405 lect. |
| Écouteur « parties en cours » de l'accueil | 82 lect. | 0 | 165 lect. | 0 | 400 lect. | 0 |
| Sélection en direct (écritures + lectures) | 51 écr. / 102 lect. | idem | 68 / 205 | idem | 99 / 496 | idem |
| Présence (écritures + lectures) | 62 écr. / 128 lect. | 32 écr. / 68 lect. | 153 / 468 | 78 / 243 | 405 / 2050 | 205 / 1050 |
| Notifications (lecture `fcmTokens`) | 24 lect. | 24 lect. | 35 | 35 | 48 | 48 |
| Chat (10 messages : clés, envois, écouteurs, `seenBy`, purge) | – | 10 écr. + 10 suppr. + ~95 lect. | – | 10 + 20 écr. + ~200 lect. | – | 10 + 40 écr. + ~400 lect. |
| Historique (1 écriture par joueur) et préparation | 5 écr. | 5 écr. | 7 écr. | 7 écr. | 10 écr. | 10 écr. |

Totaux par partie :

| Taille | Avant (lect. / écr.) | Après (lect. / écr. / suppr.) | Coût avant | Coût après | Variation |
|---|---|---|---|---|---|
| 2 joueurs | 424 / 160 | 377 / 150 / 10 | 0,036 ¢ | 0,033 ¢ | -8 % |
| 3 joueurs | 1 048 / 285 | 818 / 240 / 10 | 0,076 ¢ | 0,062 ¢ | -18 % |
| 5 joueurs | 3 413 / 597 | 2 363 / 447 / 10 | 0,208 ¢ | 0,148 ¢ | -29 % |

Le détail inclut aussi la préparation (invitation ou salon, lectures de pseudos), comptée dans les totaux.

Ordres de grandeur : 1 000 parties à 5 joueurs coûtent environ 1,5 $ après, soit 2,1 $ avant ; la gratuité quotidienne (50 000 lectures, 20 000 écritures) couvre environ 20 parties à 5 joueurs par jour après (lectures : 2 363 par partie). Le coût Firestore reste négligeable à cette échelle ; seul le quota gratuit quotidien peut être atteint.

## 4. Goulots et recommandations

1. **Présence** : premier poste de lecture à 5 joueurs (1 050 lect. après, soit 44 % du total ; 2 050 avant) car chaque battement est relu par chaque joueur (N² lectures). Passer à 60 s a divisé ce poste par 2. **Fait ensuite (voir section 6)** : présence déplacée dans Realtime Database, sans signal périodique.
2. **Lectures par écouteur de partie et sélection en direct** : proportionnelles à N × coups ; incompressibles tant que tous les joueurs voient la partie en direct. Seul levier : écrire moins souvent la sélection (regrouper sur 300 ms au lieu de 150 ms), au prix d'un affichage moins fluide.
3. **Écouteur de l'accueil sous l'écran de partie** (avant) : N lectures par coup, supprimées par A-25 (-82 à -400 lectures par partie).
4. **Chat** : ~95 à ~400 lectures et 10 suppressions par partie à 10 messages ; le plus coûteux est `seenBy` (une mise à jour par lecteur et par message, relue par tous). Option : regrouper les accusés de lecture à la fermeture du panneau (déjà un lot), ou limiter à l'hôte.
5. **Démarrage à froid / charge de fonctions** : à 50 parties simultanées, les appelables de salon dépassent 13 s au p95 à l'émulateur. En production, `warmup` au chargement de l'écran de partie et `minInstances: 1` sur `playMove` (coût fixe d'environ quelques dollars par mois, à chiffrer) évitent le premier coup lent ; `maxInstances: 10` borne la concurrence à ce palier.
6. **Notifications** : 1 lecture de `fcmTokens` par notification (24 à 48 par partie) : négligeable ; un cache de jetons dans le document de partie n'apporterait presque rien.

## 5. Mesures en production (7 décembre 2026, 10 h 19)

Outil : `tools/simulation/prod_probe.mjs` : une vraie partie à 2, 3 et 5 joueurs de test, depuis un poste fixe en France
(fibre), vers europe-west9, App Check actif (jeton de debug), puis suppression de tous les comptes et documents créés.
Format : p50 / p95 / max en ms.

| Mesure | Résultats |
|---|---|
| `playMove` (à chaud) | 2 j. : 97 / 127 / 277 (n=22) ; 3 j. : 88 / 111 / 125 (n=85) ; 5 j. : 98 / 145 / 176 (n=52) |
| Lecture de la partie (Firestore) | 2 j. : 50 / 119 / 357 (n=44) ; 3 j. : 51 / 91 / 375 (n=255) ; 5 j. : 59 / 140 / 427 (n=260) |
| `createTable` | 3 j. : 3044 / 3044 / 3044 (n=1) ; 5 j. : 130 / 130 / 130 (n=1) |
| `respondTable` | 3 j. : 3063 / 3063 / 3063 (n=2) ; 5 j. : 216 / 360 / 360 (n=4) |
| `startTable` | 3 j. : 2562 / 2562 / 2562 (n=1) ; 5 j. : 192 / 192 / 192 (n=1) |
| Invitation acceptée → partie créée (déclencheur) | 2 j. : 3335 / 3335 / 3335 (n=1) |
| Inscription (Auth) | 2 j. : 745 / 745 / 745 (n=2) ; 3 j. : 677 / 679 / 679 (n=3) ; 5 j. : 585 / 651 / 651 (n=5) |
| Pseudo (transaction Firestore) | 2 j. : 254 / 254 / 254 (n=2) ; 3 j. : 240 / 300 / 300 (n=3) ; 5 j. : 79 / 211 / 211 (n=5) |

| Partie | Coups | Tours de table | Durée (sans pause humaine) | Fin |
|---|---|---|---|---|
| 2 joueurs | 22 | 4 | 4 s | finished |
| 3 joueurs | 85 | 10 | 14 s | finished |
| 5 joueurs | 52 | 4 | 12 s | finished |

Lecture :
- **`playMove` ≈ 90-100 ms en médiane et < 150 ms au 95ᵉ centile**, quelle que soit la taille de la partie : le
  serveur n'est pas le facteur limitant pour un jeu au tour par tour.
- **Démarrages à froid ≈ 2,5 à 3,3 s** : première invitation acceptée (déclencheur `onInviteWritten`) et premier
  salon (`createTable`, `respondTable`, `startTable` de la partie à 3) ; une fois chaudes, ces fonctions répondent en
  130-360 ms (partie à 5). Le `warmup` déjà envoyé à l'ouverture d'une partie masque ce coût pour `playMove`.
- Notifications sur le téléphone (PWA en arrière-plan) : **≈ 1,5 s** entre l'envoi FCM et l'affichage.
- Les nombres de coups (22, 85, 52) sont dans la dispersion de la simulation (41 / 55 / 80 en moyenne à l'émulateur) :
  la stratégie automatique banque dès 350 points.
- Lectures/écritures facturées par partie : à relever dans la console Firebase (Utilisation) sur une journée de jeu
  réel ; le modèle de la section 3 donne l'ordre de grandeur.

## 6. Présence dans Realtime Database (7 décembre 2026)

Suite à la recommandation 1 : la présence (point vert/gris des salons et des parties de groupe) quitte Firestore.

- Chemin `presence/{games|tables}/{id}/{uid}` = `{ at: heure du serveur }` (`database.rules.json`).
- Écrite **une fois** à l'ouverture de l'écran (et à chaque reconnexion), retirée à la fermeture de l'écran, au
  passage de l'appli en arrière-plan, et **par le serveur lui-même** à la perte de connexion (`onDisconnect`).
- Plus aucun battement : absence visible en quelques secondes au lieu de 150 s.
- Coût Realtime Database : facturé au volume téléchargé (quelques centaines d'octets par changement de présence),
  largement dans la gratuité mensuelle (10 Go).

Modèle Firestore par partie après ce changement (mêmes hypothèses que la section 3 ; la ligne « Présence » passe à 0) :

| Taille | Avant le cache (lect. / écr.) | Cache + présence 60 s | Cache + présence RTDB | Coût | Variation totale |
|---|---|---|---|---|---|
| 2 joueurs | 424 / 160 | 377 / 150 | 309 / 118 | 0,027 ¢ | -26 % |
| 3 joueurs | 1 048 / 285 | 818 / 240 | 575 / 162 | 0,043 ¢ | -44 % |
| 5 joueurs | 3 413 / 597 | 2 363 / 447 | 1 313 / 242 | 0,082 ¢ | -61 % |

Le modèle de la section 3 comptait une présence aussi pour les duels ; l'appli ne l'utilise qu'en groupe : la ligne
« 2 joueurs » était donc pessimiste dès l'origine. La gratuité quotidienne couvre désormais environ 38 parties à
5 joueurs par jour (lectures : 1 313 par partie).
