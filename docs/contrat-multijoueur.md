# Contrat : parties en groupe, sélection en direct, présence

Partagé entre le serveur (`functions/`, `firestore.rules`) et l'appli (`lib/online/`).
Toute modification de ce contrat passe par la session principale.

## `games/{id}` (écrit par le serveur seulement)

Champs existants conservés (`scores`, `turns`, `current`, `first`, `round`, `turn`, `status`, `winner`,
`lastEvent`, `pseudos`, `didactic`, `createdAt`, `updatedAt`, `turnStartedAt`, `reminderSent`), plus :

| Champ | Type | Sens |
|---|---|---|
| `kind` | `'duel' \| 'group'` | absent = `duel` (parties existantes) |
| `players` | `string[]` (2 à 6) | ordre de jeu, tiré au sort |
| `removed` | `string[]` | joueurs retirés : ils ne jouent plus, leur score reste affiché (ligne grisée, « retiré ») |
| `turnLimitSec` | `number` | 86 400 en duel, 180 en groupe |
| `finalRound` | `{ by: string } \| null` | groupe : `by` a atteint 4 000 ; les joueurs restants du tour de table jouent, puis le meilleur score gagne |
| `askHostRemove` | `string \| null` | groupe : joueur dont le tour a expiré ; l'hôte doit répondre (retirer ou garder) |
| `host`, `tableId` | `string` | groupe seulement |

- Duel : inchangé (victoire immédiate à 4 000, forfait après 24 h).
- Groupe : fin de partie après le dernier tour ; égalité : le joueur qui a déclenché le dernier tour gagne s'il est à égalité, sinon le premier dans l'ordre de jeu.
- Groupe : un joueur retiré ou qui abandonne sort de la partie ; s'il n'en reste qu'un, il gagne.
- `lastEvent.type` peut aussi valoir `turnTimeout` (tour passé à 0 après le délai), `removed` et `finalRound`.
- Écritures partielles (`update` des champs modifiés), pas de réécriture complète.

## `games/{id}/live/state` (écrit par le joueur dont c'est le tour)

`{ by: uid, selection: int[] (indices 0-5, non gardés, sans doublon), updatedAt: request.time }`.
Règles : écriture si `by == auth.uid == game.current` et partie active ; lecture par les joueurs.
L'appli regroupe les clics pendant 150 ms avant d'écrire.

## Présence : Realtime Database `presence/{games|tables}/{id}/{uid}`

`{ at: heure du serveur }`, écrit par le joueur lui-même à l'ouverture de l'écran (et à chaque reconnexion), retiré
à la fermeture de l'écran, au passage en arrière-plan, et par le serveur à la perte de connexion (`onDisconnect`).
Présent = l'entrée existe. Règles : `database.rules.json` (écriture de sa propre entrée seulement, heure du serveur,
aucun autre champ ; lecture par un joueur connecté qui connaît l'identifiant, pas de liste des parties).
Les anciennes sous-collections Firestore `presence` sont fermées aux clients (la maintenance supprime les restes).

## `games/{id}/chat/{msgId}` (chat chiffré de bout en bout)

`{ from: uid, sentAt: request.time, nonce, ct, eph, keys: {deviceId: enveloppe}, seenBy: [uid] }` (base64).
Écrit par un joueur de la partie (`from == auth.uid`, `seenBy == [auth.uid]`), tant que la partie est active
ou terminée depuis moins de 5 min ; seule mise à jour : ajouter son propre uid à `seenBy`.
Supprimé par la maintenance 5 min après la fin (`chatPurged: true` posé ensuite sur la partie).
Clés publiques : `users/{uid}/chatDevices/{deviceId}` = `{ pub, updatedAt }`, écrites par leur propriétaire.
Protocole : [choix/chat.md](choix/chat.md).

## `tables/{id}` (salon, écrit par le serveur seulement)

| Champ | Type |
|---|---|
| `host` | `string` |
| `members` | `string[]` (hôte compris, 6 au plus) : sert aux règles de lecture |
| `seats` | `{ [uid]: { status: 'invited' \| 'joined' \| 'declined' \| 'removed', didactic: bool \| null } }` |
| `pseudos` | `{ [uid]: string }` |
| `status` | `'lobby' \| 'started' \| 'cancelled'` |
| `gameId` | `string \| null` |
| `createdAt`, `expiresAt` | timestamps (expiration : 1 h) |

Lecture : membres seulement. L'hôte est `joined` dès la création.

## Fonctions appelables (`europe-west9`, App Check obligatoire)

| Fonction | Données | Qui | Contrôles |
|---|---|---|---|
| `createTable` | `{ invitees: string[] (1-5), didactic: bool }` → `{ tableId }` | tout joueur | chaque invité est **ami de l'hôte** (pas entre eux), pas de doublon |
| `respondTable` | `{ tableId, accept: bool, didactic?: bool }` | invité | salon ouvert, non expiré |
| `startTable` | `{ tableId }` → `{ gameId }` | hôte | au moins 2 joueurs `joined` ; les autres passent `removed` |
| `cancelTable` | `{ tableId }` | hôte | salon ouvert |
| `removePlayer` | `{ tableId }` ou `{ gameId }`, `uid` | hôte | salon : à tout moment ; partie : seulement si `askHostRemove == uid` |
| `keepPlayer` | `{ gameId, uid }` | hôte | efface `askHostRemove` |
| `claimTimeout` | `{ gameId }` | tout joueur de la partie | le serveur vérifie `now - turnStartedAt >= turnLimitSec` ; groupe : tour à 0, joueur suivant, `askHostRemove` ; duel : forfait (comme la maintenance) |
| `playMove` | inchangé ; `{ warmup: true }` répond tout de suite (réveil du serveur) | | |

Erreurs : `HttpsError('failed-precondition', code, { code })` avec des codes courts (`not-friend`, `not-host`, `too-many`, `table-closed`, `not-enough-players`, `too-early`…).

## Notifications

Envoyées par des déclencheurs `onDocumentWritten` sur `games/{id}` et `tables/{id}` (plus dans `playMove`) :
invitation de groupe, salon lancé, c'est ton tour, question à l'hôte, fin de partie.
Chaque envoi porte `webpush` (Urgency high, TTL 24 h, `tag` par partie, lien `/?screen=…&id=…`),
`android` (priorité haute) et `apns` ; `data` = `{ screen, gameId | tableId }`. Pas de notification pour le chat.

## Historique `users/{uid}/history/{gameId}`

Ajout pour les groupes : `kind`, `rank`, `scores` (`{ uid: points }`), `pseudos`, `removed`.
