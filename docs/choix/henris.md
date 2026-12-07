# Henris : rythme et choix du mode

## Choix
- **Rythme** : Henris lance sans attendre, sa sélection reste visible 0,9 s (`GameScreen.botSelectionDelay`,
  injectable, remplace `botStepDelay`), puis il valide aussitôt. Avant : 0,9 s d'attente avant chaque geste.
- **Mode** : une fenêtre au clic sur « Jouer contre Henris » (`henris_mode_dialog.dart`) avec deux gros boutons
  « Strict » / « Didactique » et une phrase chacun. Le dernier choix est un bouton plein libellé « dernier choix »
  (l'autre est cerclé) ; défaut : didactique. Annuler ne lance rien.
- **Mémoire** : `HenrisModeStore` (`lib/settings/`), version `shared_preferences` et version en mémoire pour les tests ;
  `SetupScreen` reçoit le magasin en paramètre.
- Le choix de la fenêtre remplace l'interrupteur du joueur 1 pour la partie contre Henris ; les interrupteurs restent
  pour les parties entre humains.

## Problèmes et solutions
- Afficher les dés avant la sélection alors qu'il n'y a plus de pause : le bot attend `WidgetsBinding.endOfFrame`
  avant de décider, donc une frame montre les dés, puis la sélection apparaît.
- Test A-10 : le test qui touchait un dé juste après le lancer tombait sur la sélection déjà affichée ; il vérifie
  maintenant qu'un dé non sélectionné reste intact. Le rythme (exigence changée) est adapté, rien d'autre n'est affaibli.
- Tests via `FarkleApp` : `SharedPreferences.setMockInitialValues({})` est nécessaire.
