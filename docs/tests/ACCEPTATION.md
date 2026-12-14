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
| A-10 | Henris (bot) joue seul son tour. Il marque une pause de 0,8 s avant chaque lancer (début de son tour et après chaque validation) ; sa sélection reste visible 1,5 s avant qu'il valide ou mette en banque. Ses dés ne sont pas touchables. Un bust affiche les dés rouges 1,5 s, puis « Bust ! » 1,2 s, puis le tour passe. Délais réglables dans `lib/settings/game_timings.dart`. « Jouer contre Henris » nomme le joueur « Vous » et ajoute Henris comme adversaire (après choix du mode, voir A-44 à A-49). | Auto |

## Plateau de dés et bust (local et en ligne)

| Id | Scénario | Vérif. |
|---|---|---|
| A-11 | Les dés gardés s'affichent dans une colonne à gauche ; seuls les dés relancés restent au centre. Après des dés chauds, les 6 reviennent au centre. | Auto |
| A-12 | Bust : les dés s'affichent en rouge, puis après 1,5 s (`bustRedDiceDelay`) un message rouge « Bust ! » pendant 1,2 s (`bustMessageDuration`) ; le tour passe ensuite (≈ 2,7 s au total). | Auto |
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

## Henris : rythme et choix du mode

| Id | Scénario | Vérif. |
|---|---|---|
| A-40 | ~~Au début de son tour, Henris lance ses dés immédiatement.~~ Remplacé par A-100 (8 décembre 2026 : trop rapide). | — |
| A-41 | Les dés s'affichent (une frame) avant que la sélection de Henris apparaisse. | Auto |
| A-42 | La sélection de Henris reste visible 1,5 s (`henrisSelectionDelay`, avant 0,9 s), puis il valide. | Auto |
| A-43 | Après une validation (garde et relance), Henris relance après la pause `henrisRollDelay` (voir A-100). | Auto |
| A-44 | « Jouer contre Henris » ouvre une fenêtre avec deux gros boutons « Strict » et « Didactique », chacun avec une phrase d'explication. | Auto |
| A-45 | Choisir « Strict » lance la partie, joueur 1 en mode strict. | Auto |
| A-46 | Choisir « Didactique » lance la partie, joueur 1 avec l'aide (remplace l'interrupteur du joueur 1). | Auto |
| A-47 | Le dernier choix est mis en avant (bouton plein, « dernier choix ») ; didactique par défaut. | Auto |
| A-48 | Le choix est mémorisé (shared_preferences) pour la fois suivante. | Auto (magasin en mémoire) ; persistance réelle à vérifier sur le téléphone |
| A-49 | « Annuler » ne lance rien et ne change pas le choix mémorisé. | Auto |

## Notifications

| Id | Scénario | Vérif. |
|---|---|---|
| A-50 | Sur la page de la partie concernée, aucune bannière | Auto (test/notifications_test.dart) |
| A-51 | Ailleurs dans l'appli, une notification déclenche une bannière | Auto |
| A-52 | Le lien `/?screen=game&id=…` est lu au démarrage | Auto |
| A-53 | Chaque écran (partie, invitations, amis) a sa destination | Auto |
| A-54 | La bannière s'affiche puis disparaît seule | Auto |
| A-55 | Aucune bannière pour la partie à l'écran (widget) | Auto |
| A-56 | Le message serveur contient webpush (Urgency high, tag, lien), android (priorité, canal), apns | Auto (functions/src/messages.test.ts) |
| A-57 | Demande d'ami et invitation produisent un envoi au bon destinataire avec le bon lien | Auto (functions) |
| A-58 | PWA du téléphone fermée : « À vous de jouer » arrive en notification système ; la toucher ouvre la partie | Manuel |
| A-91 | Retour de l'appli au premier plan : le jeton de notification est réenregistré (au plus toutes les 5 min), car le service worker peut le renouveler sans prévenir la page. | Auto (`test/token_refresher_test.dart`) |
| A-92 | PWA du téléphone : après un renouvellement du jeton, remettre l'appli au premier plan suffit pour recevoir de nouveau « À vous de jouer » appli fermée. | Manuel |
| A-59 | PWA ouverte sur l'accueil : bannière en haut, touchable, ouvre la partie ; demande d'ami et invitation de même (écrans amis / invitations) | Manuel |

## Chat chiffré en partie

| Id | Scénario | Vérif. |
|---|---|---|
| A-60 | Le chiffrement fait l'aller-retour : chaque appareil destinataire lit le message, le texte n'apparaît pas dans `ct` (`test/chat_test.dart`). La maintenance supprime le chat 5 min après la fin de la partie, pas avant ni pendant la partie (`functions/src/maintenance.emu.ts`). | Auto |
| A-61 | Un appareil sans enveloppe (ou avec une autre clé) ne peut pas lire le message. | Auto |
| A-62 | Un message altéré, rejoué dans une autre partie ou sous un autre expéditeur est refusé. | Auto |
| A-63 | Un bouton « Chat » est présent dans la partie ; un message reçu affiche un pop-up (expéditeur et texte) et une pastille de non lus. | Auto |
| A-64 | Le pop-up disparaît seul après environ 4 s ; la pastille reste tant que le message n'est pas lu. | Auto |
| A-65 | Ouvrir le panneau marque les messages comme vus (y compris ceux qui arrivent panneau ouvert). | Auto |
| A-66 | Un message envoyé affiche ✓, puis ✓✓ quand tous les autres joueurs l'ont vu. Émojis acceptés. | Auto |
| A-67 | Un message sans enveloppe affiche « Message illisible sur cet appareil ». | Auto |
| A-68 | La saisie est limitée à 300 caractères. | Auto |
| A-69 | Les messages de soi ne déclenchent ni pop-up ni pastille ; la clé de l'appareil est publiée à la connexion. | Auto |
| A-80 | Règles Firestore du chat : seuls les joueurs lisent et écrivent le chat ; `from` = auteur ; taille bornée ; écriture refusée 5 min après la fin ; seule mise à jour permise : ajouter son uid à `seenBy` ; `chatDevices` écrits par leur propriétaire (`firestore-tests/rules.test.js`, émulateur). | Auto |
| A-81 | Chat réel entre 2 téléphones : message reçu, pop-up, pastille, ✓✓ après lecture. | Manuel |
| A-82 | Partie à 3 joueurs ou plus : tous reçoivent le message. | Manuel |
| A-83 | Après la fin d'une partie : le chat reste visible sur l'écran de fin, puis disparaît (compter jusqu'à 10 min, la maintenance passe toutes les 5 min). | Manuel |
| A-84 | Se connecter sur un second appareil : il ne lit pas les anciens messages (« illisible »), mais lit les nouveaux. | Manuel |
| A-85 | Vérifier dans la console Firebase qu'un message ne contient que du texte chiffré. | Manuel |

## Cache et écran de chargement

| Id | Scénario | Vérif. |
|---|---|---|
| A-70 | Plusieurs écrans qui écoutent la même donnée (profil, amis, invitations, parties en cours, salons, historique) partagent un seul abonnement Firestore ; le même objet `Stream` est rendu à chaque appel. | Auto (`test/cache_test.dart`) |
| A-71 | Quand le dernier écran se désabonne, l'abonnement Firestore est fermé ; le suivant le rouvre (l'accueil reste silencieux pendant une partie, cf. A-25). | Auto |
| A-72 | Un écran qui arrive plus tard reçoit tout de suite la dernière valeur sans relecture ; après une erreur, l'abonnement est rouvert au prochain écouteur. | Auto |
| A-73 | Redessiner l'accueil (compte réémis, pseudo modifié) ne recrée aucun flux : 1 profil, 1 amis, 1 invitations, 1 parties en cours. | Auto |
| A-74 | Le chargeur affiche le dé et le message exact « Vous entrez dans une taverne, mais un gros barbu vous empêche d'accéder aux tables de jeu, patientez… ». | Auto (`test/loader_test.dart`) |
| A-75 | Le dé roule (position et face changent). | Auto |
| A-76 | Avec « réduire les animations », le dé reste immobile et aucune animation ne tourne. | Auto |
| A-77 | Le salon (`TableScreen`) affiche le chargeur tant que le salon n'est pas arrivé, puis le remplace. | Auto |
| A-78 | Au démarrage sur le web : dé CSS animé et message sur fond parchemin dès l'ouverture, puis le même écran dans Flutter pendant Firebase/App Check, sans clignotement, puis l'accueil. | Manuel (navigateur) |
| A-79 | Persistance web : après un premier chargement, recharger la page (même hors ligne un instant) affiche amis, parties en cours et historique depuis le cache ; deux onglets ouverts ensemble fonctionnent. Sur mobile, le cache est déjà actif. | Manuel (navigateur, téléphone) |

## Fenêtre « Nouveautés »

| Id | Scénario | Vérif. |
|---|---|---|
| A-86 | Règle : la fenêtre s'affiche une fois par version ; pas pour un nouveau joueur (non connecté, rien de mémorisé). | Auto (`test/whats_new_test.dart`) |
| A-87 | Un joueur existant voit « Nouveautés de la version 1.01 » et la liste des changements ; « ✓ Fermer » la ferme et mémorise la version. | Auto |
| A-88 | Une fois fermée, elle ne revient pas pour cette version. | Auto |
| A-89 | Nouveau joueur : pas de fenêtre, la version est mémorisée. | Auto |
| A-90 | Sur le téléphone (PWA mise à jour) : la fenêtre apparaît à la prochaine ouverture, puis plus jamais pour la 1.01. | Manuel |

## Simulation (sécurité et charge)

| Id | Scénario | Vérif. |
|---|---|---|
| A-93 | 432 attaques de bout en bout pendant de vraies parties (2, 3, 5 joueurs) : coups hors tour, écritures directes, courses, usurpations, chat, jetons… toutes refusées, parties inchangées (`docs/securite-simulation.md`). | Auto (`scripts/tests.sh --securite`) |
| A-95 | Présence : entrée à l'ouverture de la partie ou du salon, aucune écriture répétée, retrait en arrière-plan et rétablissement au retour, retrait à la sortie. | Auto (`test/group_test.dart`) |
| A-96 | Règles Realtime Database de la présence : sa propre entrée seulement, heure du serveur, aucun autre champ, lecture d'une partie précise par un joueur connecté. | Auto (émulateur, `firestore-tests/database.rules.test.js`) |
| A-97 | Deux appareils dans un salon : couper le réseau de l'un, son point passe au gris en quelques secondes. | Manuel |
| A-94 | Charge : 1, 10 et 50 parties simultanées à l'émulateur terminées sans erreur (`docs/performance.md`). | Manuel (outil `tools/simulation/load_sim.mjs`) |

## Rythme réglable, dés gardés en dégradé, plateau web (8 décembre 2026)

Tous les délais sont dans `lib/settings/game_timings.dart` : `henrisRollDelay`, `henrisSelectionDelay`,
`bustRedDiceDelay`, `bustMessageDuration`.

| Id | Scénario | Vérif. |
|---|---|---|
| A-100 | Henris attend `henrisRollDelay` (0,8 s) avant chaque lancer : aucun dé lancé pendant la pause, lancé après. | Auto |
| A-101 | Les dés gardés prennent une teinte de vert par validation du tour : clair pour la première, de plus en plus foncé ensuite ; même validation = même teinte ; la colonne les range du plus ancien au plus récent. | Auto (`dice_board_test.dart`) |
| A-102 | Les écrans (local, Henris compris, et en ligne) donnent au plateau le rang de validation de chaque dé gardé ; remise à zéro à chaque nouveau tour et après des dés chauds. | Auto |
| A-103 | Les dés sont plus grands (≥ 76 dp au centre sur grand écran), 3 par ligne, sans débordement sur un téléphone de 360 dp. | Auto |
| A-104 | Version web (grand écran) : la partie est centrée sur une largeur limitée et les boutons d'action sont juste sous les dés (≤ 48 dp) ; l'affichage téléphone ne change pas. | Auto + Manuel (navigateur) |

## Historique

| Id | Scénario | Vérif. |
|---|---|---|
| A-105 | L'historique s'affiche même avec des parties en groupe (entrées sans champs de duel) ; une entrée illisible est ignorée sans masquer les autres (`docs/choix/historique.md`). | Auto (`test/history_test.dart`) + Manuel (compte ayant joué en groupe) |

## Chat, Henris, chargement, bust et tableau des scores (14 décembre 2026)

| Id | Scénario | Vérif. |
|---|---|---|
| A-106 | Partie en ligne terminée : en bas du chat, une ligne indique pour chaque autre joueur s'il est encore sur la partie ou s'il l'a quittée (messages risquant de ne pas être lus) ; rien pendant la partie. | Auto (`chat_test.dart`) + Manuel (deux appareils) |
| A-107 | Après l'envoi d'un message (bouton ou touche « envoyer »), le curseur reste dans le champ du chat. | Auto + Manuel (clavier du téléphone) |
| A-108 | Henris prend ses dés un par un (`henrisPickDelay`, 0,45 s entre deux dés), puis garde la sélection visible avant de valider. | Auto |
| A-109 | Chargement : une seule animation au démarrage web (le splash HTML reste jusqu'à ce que l'appli soit prête) ; plusieurs messages de taverne au hasard, changés toutes les ~3,5 s. | Auto (`loader_test.dart`) + Manuel (navigateur) |
| A-110 | Encart du bust (en ligne) : seulement les dés relancés au lancer perdant (les 6 après des dés chauds ; les 6 dés pour une ancienne partie). | Auto (`online_test.dart`, `functions`) |
| A-111 | Jeu local : plus de tableau des scores entre les tours ; un bandeau rappelle le tour précédent ; bouton « Scores » à côté de « Règles » (local et en ligne). | Auto |
| A-112 | Tableau des scores : totaux, puis le détail des 12 derniers tours (chaque lancer, dés gardés et leurs points, relance gratuite, bust, délai) ; en ligne, le serveur garde les 30 derniers tours (`log`). | Auto (`widget_test.dart`, `online_test.dart`, `functions`) + Manuel (après déploiement des fonctions) |
