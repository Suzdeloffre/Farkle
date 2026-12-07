# Scénarios d'acceptation — Farkle

Un scénario par exigence. **Auto** : test automatique qui porte l'identifiant dans son nom.
**Manuel** : à vérifier sur le téléphone ou le navigateur.

## Henris le fou du roi (bot, jeu local)

| Id | Scénario | Vérif. |
|---|---|---|
| A-01 | Si tous les dés en jeu marquent (grande suite, suite + 1 ou 5, deux brelans…), Henris les prend tous et relance les 6 dés. | Auto |
| A-02 | Petite suite : il la prend ; s'il reste un dé, il banque (avec ce dé s'il marque). | Auto |
| A-03 | Brelan (ou plus) valant moins de 400 : il ne prend que le brelan. | Auto |
| A-04 | Brelan valant 400 ou plus : il prend aussi les 1 et les 5 restants s'il y en a moins de 3. | Auto |
| A-05 | Carré, 5 ou 6 dés identiques : il garde tous les dés de cette face. | Auto |
| A-06 | Sinon : il garde un seul dé, un 1 de préférence, sinon un 5. | Auto |
| A-07 | Il banque (avec le maximum de points) s'il reste 2 dés ou moins, ou si 3, 4 ou 5 dés restent et que le tour vaut au moins 400, 1 000 ou 2 000 points. | Auto |
| A-08 | Si banquer le fait gagner, il banque. Premier lancer sans points : relance gratuite. | Auto |
| A-09 | Folie : une chance sur 4, à chaque occasion où il banquerait avec 2 dés ou moins, de relancer quand même, avec une phrase de bouffon. Simulation : environ 1 folie par partie. | Auto |
| A-10 | À la configuration, « Jouer contre Henris » lance une partie à deux ; Henris joue seul, un geste toutes les 0,9 s environ, ses dés sélectionnés sont visibles ; on ne peut pas toucher ses dés. | Auto |

## Plateau de dés et bust (local et en ligne)

| Id | Scénario | Vérif. |
|---|---|---|
| A-11 | Les dés gardés s'affichent dans une colonne à gauche ; seuls les dés relancés restent au centre. Après des dés chauds, les 6 reviennent au centre. | Auto |
| A-12 | Bust : les dés s'affichent en rouge, puis après 1 s un message rouge « Bust ! » pendant 0,5 s ; le tour passe ensuite (≈ 1,5 s au total). | Auto |
| A-13 | En ligne, l'adversaire voit le bust de la même façon (dés rouges, puis message). | Auto |
| A-14 | Pendant l'attente du serveur, les dés roulent à l'écran au lieu de boutons seulement grisés. | Auto |

## En ligne : sélection en direct et fluidité

| Id | Scénario | Vérif. |
|---|---|---|
| A-20 | Quand le joueur actif sélectionne ou désélectionne un dé, les autres joueurs voient la sélection changer (moins d'une demi-seconde). | Auto (règles) + Manuel |
| A-21 | Seul le joueur dont c'est le tour peut écrire la sélection ; une sélection invalide (indice hors 0-5, doublon, dé gardé) est refusée par les règles. | Auto (émulateur) |
| A-22 | La notification de fin de tour ne retarde plus la réponse de `playMove` (envoyée par un déclencheur). | Auto |
| A-23 | À l'ouverture d'une partie, l'appli réveille `playMove` (`warmup`) et prépare le jeton App Check. | Auto |
| A-24 | Un coup ne met à jour que les champs modifiés de la partie. | Auto |
| A-25 | L'écran d'accueil n'écoute plus les parties pendant qu'une partie est ouverte. | Auto |

## Parties en groupe

| Id | Scénario | Vérif. |
|---|---|---|
| A-30 | « Partie à plusieurs » : je cherche mes amis, je les ajoute à la liste (5 au plus) et j'invite ; je deviens l'hôte. Mes amis n'ont pas besoin d'être amis entre eux. | Auto |
| A-31 | Le salon montre pour chacun : rejoint, en attente, refusé, et s'il est présent. L'hôte peut retirer un invité et lancer dès que 2 joueurs ont rejoint. | Auto |
| A-32 | Un joueur qui n'est pas ami de l'hôte ne peut pas être invité ; un non-hôte ne peut ni lancer ni retirer. | Auto (émulateur) |
| A-33 | Tour de 3 min au plus : compte à rebours visible ; à l'expiration, le tour vaut 0 et l'hôte reçoit la question « Retirer X ? » (retirer ou garder). | Auto |
| A-34 | Quand un joueur atteint 4 000, les joueurs restants du tour de table jouent encore une fois ; le meilleur score gagne. | Auto |
| A-35 | Un joueur retiré ne joue plus ; il reste au classement sur une ligne grisée avec la mention « retiré ». S'il ne reste qu'un joueur, il gagne. | Auto |
| A-36 | Les parties à deux (invitations actuelles) fonctionnent comme avant. | Auto |
| A-37 | Partie en groupe réelle à 3 sur deux téléphones et un navigateur. | Manuel |
