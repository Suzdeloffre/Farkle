import 'dart:math';

import 'package:farkle_rules/farkle_rules.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../widgets/die_face.dart';
import 'final_results_screen.dart';
import 'rules_screen.dart';
import 'score_table_screen.dart';

/// Partie locale : les joueurs jouent à tour de rôle sur le même appareil.
///
/// Toutes les règles passent par `farkle_rules` : une action interdite est
/// refusée quel que soit le mode. Le mode didactique ajoute seulement la mise
/// en évidence des dés qui marquent et le calcul des combinaisons.
class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.match, this.rollDie});

  final Match match;

  /// Source des dés ; par défaut, un tirage aléatoire.
  final DieRoller? rollDie;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  static final _rng = Random();
  late final DieRoller _rollDie = widget.rollDie ?? () => _rng.nextInt(6) + 1;
  late Match _match = widget.match;
  TurnState _turn = TurnState.start();
  Set<int> _selected = {};
  bool _hotDiceBanner = false;

  bool get _didactic => _match.current.didactic;
  bool get _rolled => _turn.phase != TurnPhase.awaitingRoll;
  bool get _allDiceSetAside =>
      _turn.locked.length + _selected.length == numDice;

  // ── Actions ────────────────────────────────────────────────────────────────

  void _apply(TurnState Function() action, {bool hotDice = false}) {
    final TurnState next;
    try {
      next = action();
    } on FarkleRuleException catch (e) {
      _refuse(e.violation);
      return;
    }
    setState(() {
      _turn = next;
      _selected = {};
      _hotDiceBanner = hotDice && next.phase == TurnPhase.choosing;
    });
    switch (next.phase) {
      case TurnPhase.busted:
        _showBust();
      case TurnPhase.banked:
        _finishTurn();
      case TurnPhase.awaitingRoll || TurnPhase.choosing:
        break;
    }
  }

  void _refuse(RuleViolation violation) {
    final message = switch (violation) {
      RuleViolation.nothingToBank => 'Aucun point à mettre en banque.',
      RuleViolation.wrongPhase => 'Action impossible pour le moment.',
      // En mode strict, on refuse sans expliquer pourquoi.
      RuleViolation.invalidSelection || RuleViolation.invalidDie =>
        _didactic
            ? 'Chaque dé gardé doit rapporter des points.'
            : 'Sélection invalide.',
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: MedColors.red,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  void _roll() => _apply(() => _turn.roll(_rollDie));
  void _rerollAll() => _apply(() => _turn.rerollAll(_rollDie));
  void _keepAndReroll() => _apply(
    () => _turn.keepAndReroll(_selected, _rollDie),
    hotDice: _allDiceSetAside,
  );
  void _bank() => _apply(() => _turn.bank(_selected));

  void _toggle(int i) => setState(() {
    _selected = _selected.contains(i)
        ? ({..._selected}..remove(i))
        : {..._selected, i};
  });

  Future<void> _showBust() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: MedColors.card,
        title: const Text(
          'Bust !',
          style: TextStyle(fontWeight: FontWeight.bold, color: MedColors.red),
        ),
        content: const Text(
          'Aucun dé ne marque. Vous perdez les points accumulés ce tour.',
          style: TextStyle(color: MedColors.dark),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(
              'Compris',
              style: TextStyle(
                color: MedColors.mid,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (mounted) _finishTurn();
  }

  Future<void> _finishTurn() async {
    final round = _match.round;
    final match = _match.endTurn(_turn);
    if (match.isOver) {
      _goToResults(match);
      return;
    }
    setState(() => _match = match);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ScoreTableScreen(match: match, round: round),
      ),
    );
    if (!mounted) return;
    setState(() {
      _turn = TurnState.start();
      _selected = {};
      _hotDiceBanner = false;
    });
  }

  void _goToResults(Match match) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) =>
            FinalResultsScreen(match: match, rollDie: widget.rollDie),
      ),
    );
  }

  Future<void> _confirmQuit() async {
    final quit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: MedColors.card,
        title: const Text(
          'Quitter la partie ?',
          style: TextStyle(color: MedColors.dark),
        ),
        content: const Text(
          'La partie en cours sera arrêtée.',
          style: TextStyle(color: MedColors.dark),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(
              'Annuler',
              style: TextStyle(color: MedColors.mid),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'Quitter',
              style: TextStyle(
                color: MedColors.red,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (quit == true && mounted) _goToResults(_match);
  }

  // ── Affichage ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  children: [
                    const SizedBox(height: 6),
                    _header(),
                    const SizedBox(height: 10),
                    if (_hotDiceBanner) ...[
                      _banner(
                        'Les 6 dés ont été mis de côté : 6 nouveaux dés '
                        'ont été lancés !',
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (_turn.canRerollAll) ...[
                      _banner(
                        'Aucun point sur ce premier lancer : relancez '
                        'les 6 dés sans pénalité.',
                      ),
                      const SizedBox(height: 8),
                    ],
                    const Center(
                      child: Text(
                        'Vos dés',
                        style: TextStyle(
                          fontSize: 12,
                          color: MedColors.textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    _diceGrid(),
                    if (_rolled && _didactic) ...[
                      const SizedBox(height: 4),
                      _legend(),
                      const SizedBox(height: 8),
                      _combinationsCard(),
                    ],
                    if (_rolled && !_didactic && _turn.turnScore > 0) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Accumulé ce tour : ${_turn.turnScore} pts',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          color: MedColors.green,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
              ..._actions(),
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ScoreTableScreen(
                      match: _match,
                      round: _match.round,
                      midTurn: true,
                    ),
                  ),
                ),
                child: const Text(
                  'Voir le tableau des scores',
                  style: TextStyle(color: MedColors.textMuted, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final player = _match.current;
    return Card(
      color: MedColors.dark,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Tour ${_match.round}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: MedColors.textMuted,
                  ),
                ),
                const SizedBox(width: 8),
                ModeBadge(didactic: player.didactic),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    player.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: MedColors.gold,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => RulesScreen.open(context),
                  child: const Text(
                    'Règles',
                    style: TextStyle(
                      fontSize: 12,
                      color: MedColors.parchmentText,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _confirmQuit,
                  child: const Text(
                    'Quitter',
                    style: TextStyle(fontSize: 12, color: Color(0xFFE57373)),
                  ),
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Total : ${player.total} / $targetScore',
                  style: const TextStyle(
                    fontSize: 13,
                    color: MedColors.parchmentText,
                  ),
                ),
                if (_turn.turnScore > 0)
                  Text(
                    '+${_turn.turnScore} ce tour',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: MedColors.gold,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _banner(String text) => Card(
    color: MedColors.green,
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
    ),
  );

  Widget _diceGrid() {
    final active = _turn.activeIndices;
    final scoring = _rolled && _didactic
        ? {
            for (final i in scoringDiceIndices([
              for (final a in active) _turn.dice[a],
            ]))
              active[i],
          }
        : const <int>{};
    final canPick = _turn.phase == TurnPhase.choosing && !_turn.canRerollAll;

    Widget die(int i) {
      final locked = _turn.locked.contains(i);
      final selected = _selected.contains(i);
      final look = !_rolled
          ? DieLook.idle
          : locked
          ? DieLook.locked
          : selected
          ? DieLook.selected
          : scoring.contains(i)
          ? DieLook.scoring
          : DieLook.rolled;
      // Didactique : seuls les dés qui marquent sont sélectionnables.
      // Strict : tous les dés en jeu le sont, les règles refusent l'interdit.
      final tappable =
          canPick && !locked && (selected || !_didactic || scoring.contains(i));
      return DieFace(
        key: ValueKey('die-$i'),
        value: _turn.dice[i],
        look: look,
        onTap: tappable ? () => _toggle(i) : null,
      );
    }

    return Column(
      children: [
        for (var row = 0; row < 2; row++)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [for (var col = 0; col < 3; col++) die(row * 3 + col)],
          ),
      ],
    );
  }

  Widget _legend() {
    Widget item(Color bg, Color border, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: bg,
            border: Border.all(color: border),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: MedColors.textMuted),
        ),
      ],
    );
    return Wrap(
      spacing: 14,
      children: [
        item(MedColors.scoringBg, MedColors.goldLight, 'Peut marquer'),
        item(MedColors.greenLight, MedColors.green, 'Gardé'),
      ],
    );
  }

  /// Panneau d'aide, affiché uniquement en mode didactique.
  Widget _combinationsCard() {
    final available = [
      for (final i in _turn.activeIndices)
        if (!_selected.contains(i)) _turn.dice[i],
    ];
    final selectedValues = [for (final i in _selected) _turn.dice[i]]..sort();
    final validSelection = isValidSelection(selectedValues);
    final description = describeScore(available);

    return Card(
      color: MedColors.card,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Combinaisons de ce lancer',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: MedColors.dark,
              ),
            ),
            const SizedBox(height: 4),
            if (_allDiceSetAside)
              const Text(
                'Tous les dés sont de côté : relancez les 6 !',
                style: TextStyle(
                  fontSize: 13,
                  color: MedColors.green,
                  fontWeight: FontWeight.w600,
                ),
              )
            else if (description == 'Aucun point' || description.isEmpty)
              const Text(
                'Aucune autre combinaison',
                style: TextStyle(fontSize: 13, color: MedColors.red),
              )
            else
              Text(
                description,
                style: const TextStyle(fontSize: 13, color: MedColors.mid),
              ),
            if (_selected.isNotEmpty) ...[
              const Divider(color: MedColors.parchmentText, height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'Sélection : ${selectedValues.join(', ')}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: MedColors.green,
                      ),
                    ),
                  ),
                  Text(
                    validSelection
                        ? '+${scoreForDice(selectedValues)} pts'
                        : 'Un dé ne marque pas',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: validSelection ? MedColors.green : MedColors.red,
                    ),
                  ),
                ],
              ),
            ],
            if (_turn.turnScore > 0) ...[
              const SizedBox(height: 4),
              Text(
                'Accumulé ce tour : ${_turn.turnScore} pts',
                style: const TextStyle(
                  fontSize: 12,
                  color: MedColors.green,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _actions() {
    if (!_rolled) {
      return [
        FilledButton(
          style: filledStyle(MedColors.mid),
          onPressed: _roll,
          child: const Text('Lancer les dés'),
        ),
      ];
    }
    if (_turn.canRerollAll) {
      return [
        FilledButton(
          style: filledStyle(MedColors.mid),
          onPressed: _rerollAll,
          child: const Text('Relancer les 6 dés'),
        ),
      ];
    }

    // Le montant n'est annoncé qu'en mode didactique : en mode strict, il
    // révélerait si la sélection est valide.
    final selectedValues = [for (final i in _selected) _turn.dice[i]];
    final bankable =
        _turn.turnScore +
        (isValidSelection(selectedValues) ? scoreForDice(selectedValues) : 0);
    final canBank = _turn.turnScore > 0 || _selected.isNotEmpty;

    return [
      FilledButton(
        style: filledStyle(
          _allDiceSetAside ? MedColors.green : MedColors.mid,
          height: 48,
        ),
        onPressed: _selected.isEmpty ? null : _keepAndReroll,
        child: Text(
          _allDiceSetAside ? 'Relancer les 6 dés' : 'Garder et relancer',
        ),
      ),
      const SizedBox(height: 8),
      FilledButton(
        style: filledStyle(MedColors.green),
        onPressed: canBank ? _bank : null,
        child: Text(
          _didactic && bankable > 0 ? 'Banquer  (+$bankable pts)' : 'Banquer',
        ),
      ),
    ];
  }
}

/// Indique le mode d'un joueur, pour que tous sachent qui joue avec l'aide.
class ModeBadge extends StatelessWidget {
  const ModeBadge({super.key, required this.didactic, this.onDark = true});

  final bool didactic;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final color = didactic ? MedColors.goldLight : MedColors.parchmentText;
    final fg = onDark
        ? color
        : (didactic ? MedColors.gold : MedColors.textMuted);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        border: Border.all(color: fg),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        didactic ? 'Aide didactique' : 'Mode strict',
        style: TextStyle(fontSize: 10, color: fg),
      ),
    );
  }
}
