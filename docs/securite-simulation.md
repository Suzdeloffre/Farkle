# Simulation de joueurs malveillants

Script : `tools/simulation/security_sim.mjs` (émulateurs uniquement, jamais la production).

## Méthode

- Le script crée des joueurs réels (Auth émulé, pseudo, amitiés) puis déroule de vraies parties : un duel (par invitation) et deux parties en groupe (3 et 5 joueurs, par salon).
- Les attaques passent par les mêmes API que l'appli : écritures Firestore REST (donc règles de sécurité) et fonctions appelables (`playMove`, `createTable`, etc.).
- Chaque attaque doit être **refusée** (HTTP 4xx). Pour les fonctions, le code métier attendu est vérifié (`not-your-turn`, `invalid-die`, etc.), pour s'assurer que l'attaque est refusée pour la bonne raison.
- Après chaque attaque visant une partie, le document `games/{id}` est relu : il doit être strictement identique.
- Des **contrôles positifs** (`[contrôle]`) prouvent que les requêtes sont bien formées : la même action légitime est acceptée (sélection en direct du joueur courant, présence, message chiffré, seenBy, jeton FCM, invitation, etc.).
- Les courses : 12 `roll` simultanés, 12 `bank` simultanés (un seul accepté, points crédités une fois), 10 `startTable` simultanés (une seule partie créée).
- Chaque partie est ensuite jouée jusqu'au bout (la partie reste cohérente : `finished`, gagnant membre), puis attaquée une fois terminée.
- Chat : le document stocké est vérifié (champs chiffrés uniquement, aucun texte clair ni son encodage base64/hex), le destinataire déchiffre, un tiers ne le peut pas.
- Code de sortie non nul si une attaque est acceptée. Sortie : tableau console et `tools/simulation/results/security-<date>.json` (`attaque`, `attendu`, `obtenu`, `OK`/`ÉCHEC`/`NON SIMULÉ`).

## Lancer

```bash
source ~/.nvm/nvm.sh && nvm use 22
(cd functions && npm run build)
export JAVA_HOME=/opt/android-studio/jbr PATH=/opt/android-studio/jbr/bin:$PATH
npx firebase emulators:exec --config tools/simulation/firebase.security.json \
  --only auth,firestore,functions,database --project farkle-bb20d \
  "EMU_AUTH_PORT=9199 EMU_FIRESTORE_PORT=8180 EMU_FUNCTIONS_PORT=5101 EMU_DATABASE_PORT=9100 node tools/simulation/security_sim.mjs"
```

Durée : environ 1 minute.

La config `tools/simulation/firebase.security.json` utilise des ports à part (auth 9199, firestore 8180, functions 5101, hub 4410, logging 4510, eventarc 9399, tasks 9599, interface désactivée) pour ne pas gêner d'autres émulateurs. Firebase CLI refuse les chemins hors du dossier de la config : `tools/simulation/links/` contient donc deux liens symboliques (`firestore.rules`, `functions`) vers les vrais fichiers.

## Particularités de l'émulateur

- L'émulateur Functions **exige la présence** d'un jeton App Check quand `enforceAppCheck: true`, mais n'en vérifie pas la signature : le script envoie un jeton factice. Un appel sans jeton App Check (avec un jeton utilisateur valide) est testé et refusé (401).
- L'émulateur Auth ne vérifie pas les signatures : un jeton forgé ne peut pas être testé (NON SIMULÉ). Un jeton illisible est testé et refusé.
- Expiration d'une invitation (1 h) : `createdAt` doit être l'heure du serveur, l'horloge ne peut pas être avancée (NON SIMULÉ ; couvert par `firestore-tests/rules.test.js`).
- Le serveur ne peut pas vérifier qu'un `ct` est réellement chiffré, seulement la forme et la taille : seul un client modifié pourrait y mettre du clair, et seulement pour ses propres messages (limite inhérente au chiffrement de bout en bout).

## Attaques (résultats du 7 décembre 2026 : 446 lignes, 0 échec, 3 non simulées)

Toutes refusées ; les trois parties restent cohérentes.

| Catégorie | Attaques |
|---|---|
| Coups (duel, groupe 3, groupe 5, ~30 chacun) | hors tour ; non-membre (coup, abandon, claimTimeout) ; délai pas dépassé ; partie inexistante, gameId avec « / » ou non texte ; coup inconnu ou nul ; bank / keepAndReroll / rerollAll hors phase ; bank sans points ; sélection vide ; indices hors bornes, négatifs, non entiers, texte, null, doublons, 7 indices ; dés non marquants ; dés déjà gardés ; rafales de `roll` et de `bank` |
| Écritures directes | `games/{id}` (scores, current, winner, status, remplacement, suppression, création), `users/{autre}/history`, son propre history, `tables/{id}` ; lecture d'une partie par un non-membre |
| Sélection en direct et présence | `live/state` hors tour, usurpation de `by`, non-membre, indices invalides, champ en plus, horodatage client, dé gardé, suppression, après la fin ; présence d'un autre, d'un non-membre, avec heure client |
| Amis et invitations | demande entre deux autres, `requester` usurpé, amitié déjà acceptée, uid sans profil, acceptation par le demandeur ou un tiers, lecture / suppression / modification par un tiers ; invitation à un non-ami, à une demande en attente, `from` usurpé, déjà acceptée, champ en plus ; acceptation par un tiers ou l'invitant, changement de `from`/`to`, statut inventé, rejeu après refus |
| Salons | createTable avec non-ami, soi-même, doublons, 0 ou 6 invités, types invalides ; startTable / cancelTable / removePlayer / keepPlayer par un non-hôte ou un tiers ; respondTable non invité ou retiré ; écritures directes sur `tables` ; présences ; rafale de `startTable` ; actions après le lancement |
| Pseudos et profils | pseudo volé (casse comprise), `users/{autre}` écrit ou supprimé, réservation au nom d'un autre, libération du pseudo d'un autre, champ en plus, pseudo invalide |
| Chat | lecture / liste / écriture hors partie ; `from` usurpé ; texte en clair ; `ct` > 1700 et 200 000 ; 41 enveloppes ; nonce trop long ; écrasement ; modification de `ct`, `from`, `keys` ; suppression ; seenBy (uid d'un autre, +2, retrait, doublon) ; chatDevices d'un autre, clé trop courte, deviceId trop long |
| Jetons FCM | lecture, liste, création, modification, suppression chez un autre ; plateforme inconnue ; champ en plus |
| Authentification | 8 fonctions sans jeton, avec jeton illisible, avec jeton valide sans App Check ; lectures / écritures Firestore sans jeton ou avec jeton illisible |

Le détail ligne par ligne (attendu, obtenu, résultat) est dans `tools/simulation/results/security-<date>.json`.

## Failles trouvées

Aucune : aucune attaque n'a été acceptée, et aucun refus n'est dû à une erreur 5xx.

Remarque : plusieurs refus de règles Firestore s'affichent comme `evaluation error` (par exemple sur `live/state`) au lieu de `false` : le refus est correct, la seule différence avec le contrôle positif étant l'identité ou la valeur testée.

## Présence dans Realtime Database (7 décembre 2026)

La présence a quitté Firestore (voir `docs/choix/presence.md`). La simulation vérifie désormais, à chaque partie :
écritures Firestore de présence refusées pour tous ; en Realtime Database, sa propre entrée acceptée (contrôle),
mais refus pour l'entrée d'un autre, son retrait, une heure choisie par le client, un champ en trop, une lecture
sans compte, la liste de toutes les parties et une écriture hors de `presence/`. Résultat : 432 attaques, toutes
refusées.

Piège rencontré : l'émulateur Realtime Database n'applique les règles qu'à l'instance par défaut
(`farkle-bb20d-default-rtdb`) ; une requête vers un autre espace de noms est ouverte. La première version de la
simulation visait le mauvais et a signalé toutes les attaques comme acceptées.
