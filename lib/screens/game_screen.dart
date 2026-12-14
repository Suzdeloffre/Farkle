import 'dart:async';
import 'dart:math';

import 'package:farkle_rules/farkle_rules.dart';
import 'package:material_ui/material_ui.dart';

import '../online/turn_log.dart';
import '../settings/game_timings.dart';
import '../theme/app_theme.dart';
import '../widgets/dice_board.dart';
import 'final_results_screen.dart';
import 'rules_screen.dart';
import 'score_table_screen.dart';

/// Partie locale : les joueurs jouent à tour de rôle sur le même appareil.
///
/// Toutes les règles passent par `farkle_rules` : une action interdite est
/// refusée quel que soit le mode. Le mode didactique ajoute seulement la mise
/// en évidence des dés qui marquent et le calcul des combinaisons.
class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.match,
    this.rollDie,
    this.bot,
    this.bustDelay = bustRedDiceDelay,
    this.bustMessageDelay = bustMessageDuration,
    this.botRollDelay = henrisRollDelay,
    this.botSelectionDelay = henrisSelectionDelay,
    this.botPickDelay = henrisPickDelay,
  });

  final Match match;

  /// Cerveau des joueurs `isBot` ; par défaut, Henris.
  final HenrisBot? bot;

  /// Durée des dés rouges avant le message « Bust ! » (réglage :
  /// `lib/settings/game_timings.dart`).
  final Duration bustDelay;

  /// Durée du message « Bust ! » avant que le tour passe.
  final Duration bustMessageDelay;

  /// Pause du bot avant chacun de ses lancers.
  final Duration botRollDelay;

  /// Durée pendant laquelle la sélection du bot reste visible avant qu'il
  /// valide.
  final Duration botSelectionDelay;

  /// Pause entre deux dés choisis par le bot (il les prend un par un).
  final Duration botPickDelay;

  /// Source des dés ; par défaut, un tirage aléatoire.
  final DieRoller? rollDie;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

/// Rank of the validation that kept each locked die during the current turn
/// (0 = first). New dice get the next rank; an empty or smaller [locked] set
/// (new turn, hot dice) restarts from scratch.
Map<int, int> nextLockedGroups(Map<int, int> previous, Set<int> locked) {
  if (locked.isEmpty) return const {};
  final kept = {
    for (final e in previous.entries)
      if (locked.contains(e.key)) e.key: e.value,
  };
  final added = locked.where((i) => !kept.containsKey(i)).toList();
  if (added.isEmpty) return kept;
  if (kept.length < previous.length) {
    // Some previously locked die disappeared: restart the ranks.
    return {for (final i in locked) i: 0};
  }
  final rank = kept.isEmpty ? 0 : kept.values.reduce(max) + 1;
  return {...kept, for (final i in added) i: rank};
}

/// Compact style of the header buttons (Scores, Règles, Quitter), so that
/// they fit on a 360 dp phone.
final ButtonStyle headerButtonStyle = TextButton.styleFrom(
  padding: const EdgeInsets.symmetric(horizontal: 6),
  minimumSize: const Size(0, 40),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

/// Width from which the game uses the centered, compact layout (web/tablet).
const double wideLayoutWidth = 700;
const double gameContentMaxWidth = 560;

class _GameScreenState extends State<GameScreen> {
  static final _rng = Random();
  late final DieRoller _rollDie = widget.rollDie ?? () => _rng.nextInt(6) + 1;
  late Match _match = widget.match;
  TurnState _turn = TurnState.start();
  Set<int> _selected = {};
  Map<int, int> _lockedGroup = {};
  bool _hotDiceBanner = false;
  late final HenrisBot _bot = widget.bot ?? HenrisBot();
  final Random _quipRandom = Random();

  /// Vrai quand le message « Bust ! » est affiché (après les dés rouges).
  bool _bustMessage = false;
  bool _botRunning = false;
  String? _quip;

  /// Throws of the current turn, and the finished turns (score board).
  List<TurnStep> _steps = [];
  final List<TurnLogEntry> _log = [];

  /// Result of the previous turn, shown until the next roll.
  String? _lastTurnText;

  bool get _isBust => _turn.phase == TurnPhase.busted;
  bool get _botTurn => _match.current.isBot;

  /// Rien ne se joue à la main pendant le tour du bot ni le bust.
  bool get _inputLocked => _isBust || _botTurn;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeStartBot());
  }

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
    _recordStep(_turn, next);
    setState(() {
      if (next.phase == TurnPhase.choosing) _lastTurnText = null;
      _lockedGroup = nextLockedGroups(_lockedGroup, {...next.locked});
      _turn = next;
      _selected = {};
      _hotDiceBanner = hotDice && next.phase == TurnPhase.choosing;
    });
    switch (next.phase) {
      case TurnPhase.busted:
        _runBust();
      case TurnPhase.banked:
        _finishTurn();
      case TurnPhase.awaitingRoll || TurnPhase.choosing:
        break;
    }
  }

  /// Keeps the detail of the turn for the score board: the selection kept
  /// from the last throw (valid, since the action succeeded), then the new throw.
  void _recordStep(TurnState before, TurnState next) {
    final steps = [..._steps];
    if (steps.isNotEmpty && _selected.isNotEmpty) {
      steps.last = steps.last.withKept([
        for (final i in _selected) before.dice[i],
      ]);
    }
    if (next.phase == TurnPhase.choosing || next.phase == TurnPhase.busted) {
      if (!identical(next.dice, before.dice)) {
        steps.add(
          TurnStep(
            dice: [
              for (var i = 0; i < numDice; i++)
                if (!next.locked.contains(i)) next.dice[i],
            ],
          ),
        );
      }
    }
    _steps = steps;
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

  void _toggle(int i) {
    if (_inputLocked) return;
    _toggleSelection(i);
  }

  void _toggleSelection(int i) => setState(() {
    _selected = _selected.contains(i)
        ? ({..._selected}..remove(i))
        : {..._selected, i};
  });

  /// Bust en deux temps : dés rouges, puis message « Bust ! », puis le tour passe.
  Future<void> _runBust() async {
    await Future<void>.delayed(widget.bustDelay);
    if (!mounted) return;
    setState(() => _bustMessage = true);
    await Future<void>.delayed(widget.bustMessageDelay);
    if (!mounted) return;
    _finishTurn();
  }

  // ── Bot ────────────────────────────────────────────────────────────────────

  Future<void> _botPause() => Future<void>.delayed(widget.botSelectionDelay);

  /// Le bot prend ses dés un par un, pour qu'on voie chaque choix.
  /// Faux si l'écran a été fermé entre-temps.
  Future<bool> _botPick(Set<int> selection) async {
    final order = selection.toList()..sort();
    for (final (n, i) in order.indexed) {
      if (n > 0) {
        await Future<void>.delayed(widget.botPickDelay);
        if (!mounted) return false;
      }
      setState(() => _selected = {..._selected, i});
    }
    return mounted;
  }

  /// Lance le tour du bot si c'est à lui de jouer (sans effet sinon).
  void _maybeStartBot() {
    if (mounted && _botTurn && !_match.isOver && !_botRunning) _playBot();
  }

  /// Joue un tour complet : pause (`botRollDelay`), lancer, sélection
  /// visible (`botSelectionDelay`), puis validation.
  Future<void> _playBot() async {
    _botRunning = true;
    try {
      while (mounted && _botTurn && !_isBust) {
        if (_turn.phase != TurnPhase.awaitingRoll) {
          // Les dés doivent être affichés (une frame) avant la sélection.
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted) return;
        }
        final before = _turn;
        if (_turn.phase == TurnPhase.awaitingRoll) {
          await Future<void>.delayed(widget.botRollDelay);
          if (!mounted || !_botTurn) return;
          _roll();
        } else if (_turn.phase == TurnPhase.choosing) {
          final action = _bot.decide(_turn, myTotal: _match.current.total);
          switch (action) {
            case BotRerollAll():
              _rerollAll();
            case BotKeepAndReroll(:final selection, :final folly):
              setState(
                () => _quip = folly
                    ? henrisQuips[_quipRandom.nextInt(henrisQuips.length)]
                    : null,
              );
              if (!await _botPick(selection)) return;
              await _botPause();
              if (!mounted) return;
              _keepAndReroll();
            case BotBank(:final selection):
              setState(() => _quip = null);
              if (!await _botPick(selection)) return;
              await _botPause();
              if (!mounted) return;
              _bank();
          }
        } else {
          break;
        }
        // Geste refusé : on s'arrête plutôt que de boucler indéfiniment.
        if (identical(before, _turn) && !_isBust) break;
        if (_turn.phase == TurnPhase.banked) break;
      }
    } finally {
      _botRunning = false;
    }
  }

  void _finishTurn() {
    final player = _match.current;
    final banked = _turn.phase == TurnPhase.banked;
    _log.add(
      TurnLogEntry(
        by: player.name,
        round: _match.round,
        points: banked ? _turn.turnScore : 0,
        outcome: banked ? TurnOutcome.banked : TurnOutcome.bust,
        steps: _steps,
      ),
    );
    final match = _match.endTurn(_turn);
    if (match.isOver) {
      _goToResults(match);
      return;
    }
    setState(() {
      _match = match;
      _lastTurnText = banked
          ? '${player.name} a mis ${_turn.turnScore} points en banque.'
          : '${player.name} a fait un bust.';
      _steps = [];
      _turn = TurnState.start();
      _lockedGroup = {};
      _selected = {};
      _hotDiceBanner = false;
      _bustMessage = false;
      _quip = null;
    });
    _maybeStartBot();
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
    final wide = MediaQuery.sizeOf(context).width >= wideLayoutWidth;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: wide ? gameContentMaxWidth : double.infinity,
            ),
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
                        if (_lastTurnText case final text?) ...[
                          Card(
                            key: const ValueKey('last-turn'),
                            color: MedColors.greenLight,
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Text(
                                text,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: MedColors.dark,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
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
                        if (_bustMessage) ...[
                          const BustMessage(),
                          const SizedBox(height: 8),
                        ],
                        if (_quip != null && _botTurn) ...[
                          _quipBubble(_quip!),
                          const SizedBox(height: 8),
                        ],
                        Center(
                          child: Text(
                            _botTurn
                                ? 'Dés de ${_match.current.name}'
                                : 'Vos dés',
                            style: const TextStyle(
                              fontSize: 12,
                              color: MedColors.textMuted,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        _diceBoard(),
                        if (wide) ...[
                          const SizedBox(height: 12),
                          ..._actions(),
                        ],
                        if (_rolled && _didactic && !_isBust) ...[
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
                  if (!wide) ...[
                    const SizedBox(height: 8),
                    ..._actions(),
                    const SizedBox(height: 8),
                  ],
                ],
              ),
            ),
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
                if (player.isBot)
                  const Text(
                    'Bot',
                    style: TextStyle(
                      fontSize: 10,
                      color: MedColors.parchmentText,
                    ),
                  )
                else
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
                  style: headerButtonStyle,
                  key: const ValueKey('scores-button'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ScoreTableScreen(
                        players: ScoreTableScreen.rowsOf(_match),
                        round: _match.round,
                        log: _log,
                      ),
                    ),
                  ),
                  child: const Text(
                    'Scores',
                    style: TextStyle(
                      fontSize: 12,
                      color: MedColors.parchmentText,
                    ),
                  ),
                ),
                TextButton(
                  style: headerButtonStyle,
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
                  style: headerButtonStyle,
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
                Flexible(
                  child: Text(
                    'Total : ${player.total} / $targetScore',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: MedColors.parchmentText,
                    ),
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

  Widget _diceBoard() {
    final active = _turn.activeIndices;
    final scoring = _rolled && _didactic && !_botTurn
        ? {
            for (final i in scoringDiceIndices([
              for (final a in active) _turn.dice[a],
            ]))
              active[i],
          }
        : const <int>{};
    return DiceBoard(
      dice: _turn.dice,
      locked: _turn.locked,
      lockedGroup: _lockedGroup,
      selected: _selected,
      scoring: scoring,
      rolled: _rolled,
      canPick: _turn.phase == TurnPhase.choosing && !_turn.canRerollAll,
      didactic: _didactic,
      onToggle: _inputLocked ? null : _toggle,
      bust: _isBust,
    );
  }

  /// Phrase de bouffon de Henris lors d'une folie.
  Widget _quipBubble(String text) => Card(
    color: MedColors.goldLight,
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: Text(
        '« $text »',
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 13,
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w600,
          color: MedColors.dark,
        ),
      ),
    ),
  );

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
          onPressed: _inputLocked ? null : _roll,
          child: const Text('Lancer les dés'),
        ),
      ];
    }
    if (_turn.canRerollAll) {
      return [
        FilledButton(
          style: filledStyle(MedColors.mid),
          onPressed: _inputLocked ? null : _rerollAll,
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
        onPressed: _inputLocked || _selected.isEmpty ? null : _keepAndReroll,
        child: Text(
          _allDiceSetAside ? 'Relancer les 6 dés' : 'Garder et relancer',
        ),
      ),
      const SizedBox(height: 8),
      FilledButton(
        style: filledStyle(MedColors.green),
        onPressed: !_inputLocked && canBank ? _bank : null,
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

/// Message rouge affiché après les dés rouges d'un bust.
class BustMessage extends StatelessWidget {
  const BustMessage({super.key, this.detail});

  /// Précision sous le titre ; par défaut, la règle pour le joueur local.
  final String? detail;

  @override
  Widget build(BuildContext context) => Card(
    color: MedColors.red,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: Column(
        children: [
          const Text(
            'Bust !',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          Text(
            detail ?? 'Aucun dé ne marque : points du tour perdus.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: Colors.white),
          ),
        ],
      ),
    ),
  );
}
