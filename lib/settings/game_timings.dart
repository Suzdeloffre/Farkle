/// Réglages du rythme du jeu : modifier ces valeurs pour ralentir ou
/// accélérer Henris et le bust. Ce sont les seuls endroits où ces délais
/// sont fixés ; les écrans les reçoivent en paramètres par défaut (les tests
/// passent des délais plus courts).
library;

// ── Henris le fou du roi (bot, jeu local) ───────────────────────────────────

/// Pause avant chaque lancer d'Henris (début de son tour et après chaque
/// validation), pour qu'on voie le tour passer avant que les dés roulent.
const henrisRollDelay = Duration(milliseconds: 800);

/// Pause entre deux dés choisis par Henris : il les prend un par un, pour
/// qu'on voie chaque choix (surtout quand il en garde 5 ou 6).
const henrisPickDelay = Duration(milliseconds: 450);

/// Durée pendant laquelle la sélection complète d'Henris reste visible avant qu'il
/// valide ou mette en banque.
const henrisSelectionDelay = Duration(milliseconds: 1200);

// ── Bust (jeu local et en ligne) ────────────────────────────────────────────

/// Durée d'affichage des dés rouges avant le message « Bust ! ».
const bustRedDiceDelay = Duration(milliseconds: 1500);

/// Durée d'affichage du message « Bust ! » avant que le tour passe.
const bustMessageDuration = Duration(milliseconds: 1200);
