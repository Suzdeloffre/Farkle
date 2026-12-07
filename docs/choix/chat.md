# Chat chiffré de bout en bout

## Protocole
- Chaque appareil possède une paire **X25519** créée au premier usage et gardée dans `shared_preferences` ; la clé privée n'est jamais envoyée. Un identifiant d'appareil aléatoire (96 bits) l'accompagne.
- À la connexion (`ChatHost`, sous `AccountScope`), l'appareil publie `users/{uid}/chatDevices/{deviceId}` = `{pub, updatedAt}`.
- Pour chaque message : clé AES-256 aléatoire ; le texte est chiffré **une fois** en AES-256-GCM (nonce 96 bits, données authentifiées = `protocole|gameId|expéditeur`). Cette clé est enveloppée pour chaque appareil de chaque joueur (expéditeur compris) : X25519 avec une clé éphémère unique, HKDF-SHA256 (sel = clé éphémère, info = `protocole|wrap|deviceId`), puis AES-GCM. Le message ne peut donc ni être rejoué dans une autre partie ni attribué à un autre expéditeur.
- Document `games/{gameId}/chat/{msgId}` : `from, sentAt (serverTimestamp), nonce, ct, eph, keys{deviceId: enveloppe}, seenBy[uid]`. Code : `lib/chat/chat_crypto.dart`.
- Pas de notification push (choix de l'utilisateur) ; pas de chat contre Henris.

## Interface
Bouton « Chat » au-dessus de la partie (duel et groupe), pastille des non lus, pop-up translucide de 4 s (toucher = ouvrir), panneau en feuille modale. L'ouverture du panneau fait `arrayUnion(mon uid)` sur les messages non vus ; ✓ = envoyé, ✓✓ = vu par tous les autres joueurs non retirés. Un message sans enveloppe pour l'appareil affiche « Message illisible sur cet appareil ».

## Règles Firestore
Lecture et création réservées aux joueurs (`isPlayer`), `from == auth.uid`, `sentAt == request.time`, champs exacts, `ct` ≤ 1700 caractères (300 caractères Unicode ≤ 1200 octets), 1 à 40 enveloppes (6 joueurs x 5 appareils), `seenBy == [moi]`, partie active ou terminée depuis moins de 5 min (`updatedAt`). Mise à jour : uniquement `seenBy`, un seul uid ajouté, le sien. Suppression interdite aux clients. `chatDevices` : lisible par les connectés, écrit par son propriétaire (clé publique de 43-44 caractères).

## Nettoyage
`runMaintenance` (toutes les 5 min) supprime `games/{id}/chat` des parties `finished`/`abandoned` dont `updatedAt` (dernière écriture du serveur, donc la fin) a plus de 5 min, puis pose `chatPurged: true` pour ne pas relire la partie. Le chat reste donc visible sur l'écran de fin 5 à 10 min. Aucun champ n'a été ajouté côté `index.ts`.

## Problèmes rencontrés
- `arrayUnion` d'un uid déjà présent ne change rien et la règle (taille + 1) refuserait : l'appli n'envoie que les messages non vus.
- Tests existants sans Firebase : `ChatHost` n'active le chat que si un service est fourni ou si Firebase est initialisé (sinon pas de bouton), donc `main.dart` n'a pas changé.
- Le pop-up recouvre le bouton Chat pendant 4 s : toucher le pop-up ouvre le chat.

## Limites
- Un appareil ajouté après coup ne lit pas les anciens messages.
- Au plus 5 appareils par joueur (les plus récents) reçoivent une enveloppe.
- La clé privée est dans `shared_preferences` (stockage privé de l'appli, non chiffré) ; effacer les données de l'appli fait perdre l'accès aux messages en cours (sans conséquence, ils sont éphémères).
- Pas de vérification des clés (pas de « numéro de sécurité ») : un serveur malveillant pourrait publier une fausse clé publique. Le serveur Firebase honnête ne lit rien.
- Les valeurs des enveloppes ne sont pas bornées une à une par les règles (le total est borné par la limite de 1 Mio d'un document).
- Un message est envoyé avec une clé publique lue à l'instant de l'envoi ; un joueur qui se connecte entre-temps ne le lira pas.
