# Acceptation : Henris (rythme et choix du mode)

Tests automatisés dans `test/henris_test.dart` (JVM, sans appareil).

| Id | Scénario | Vérif. |
|---|---|---|
| A-40 | Au début de son tour, Henris lance ses dés immédiatement (aucune attente). | Auto (`henris_test.dart`) |
| A-41 | Les dés s'affichent (une frame) avant que la sélection de Henris apparaisse. | Auto |
| A-42 | La sélection de Henris reste visible 0,9 s (délai par défaut), puis il valide. | Auto |
| A-43 | Après une validation (garde et relance), Henris relance aussitôt. | Auto |
| A-44 | « Jouer contre Henris » ouvre une fenêtre avec deux gros boutons « Strict » et « Didactique », chacun avec une phrase d'explication. | Auto |
| A-45 | Choisir « Strict » lance la partie, joueur 1 en mode strict. | Auto |
| A-46 | Choisir « Didactique » lance la partie, joueur 1 avec l'aide (remplace l'interrupteur du joueur 1). | Auto |
| A-47 | Le dernier choix est mis en avant (bouton plein, « dernier choix ») ; didactique par défaut. | Auto |
| A-48 | Le choix est mémorisé (shared_preferences) pour la fois suivante. | Auto (magasin en mémoire) ; persistance réelle à vérifier sur le téléphone |
| A-49 | « Annuler » ne lance rien et ne change pas le choix mémorisé. | Auto |

## Nouvelle formulation proposée pour A-10

> A-10 : Henris (bot) joue seul son tour. Il lance ses dés dès que c'est son tour et après chaque validation ;
> sa sélection reste visible 0,9 s avant qu'il valide ou mette en banque. Ses dés ne sont pas touchables.
> Un bust affiche les dés rouges 1 s, puis « Bust ! » 0,5 s, puis le tour passe. « Jouer contre Henris »
> nomme le joueur « Vous » et ajoute Henris comme adversaire (après choix du mode, voir A-44 à A-49).
