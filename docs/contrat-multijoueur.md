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

## `games/{id}/presence/{uid}` et `tables/{id}/presence/{uid}`

`{ lastSeen: request.time }`, écrit par le joueur lui-même toutes les 30 s tant que l'écran est ouvert.
Absent = `lastSeen` de plus de 75 s.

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

## Historique `users/{uid}/history/{gameId}`

Ajout pour les groupes : `kind`, `rank`, `scores` (`{ uid: points }`), `pseudos`, `removed`.
