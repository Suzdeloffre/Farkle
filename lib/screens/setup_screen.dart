import 'package:farkle_rules/farkle_rules.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../settings/henris_mode_store.dart';
import 'game_screen.dart';
import 'henris_mode_dialog.dart';
import 'rules_screen.dart';

/// Configuration d'une partie locale : joueurs, noms et mode de chacun.
class SetupScreen extends StatefulWidget {
  const SetupScreen({
    super.key,
    this.rollDie,
    this.henrisModeStore = const PrefsHenrisModeStore(),
  });

  /// Mémoire du dernier mode choisi contre Henris (remplacée dans les tests).
  final HenrisModeStore henrisModeStore;

  /// Source des dés, transmise à la partie (remplacée dans les tests).
  final DieRoller? rollDie;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _PlayerDraft {
  _PlayerDraft(int number)
    : controller = TextEditingController(text: 'Joueur $number');
  final TextEditingController controller;
  bool didactic = true;
}

class _SetupScreenState extends State<SetupScreen> {
  final List<_PlayerDraft> _players = [_PlayerDraft(1), _PlayerDraft(2)];

  @override
  void dispose() {
    for (final p in _players) {
      p.controller.dispose();
    }
    super.dispose();
  }

  void _setCount(int count) {
    setState(() {
      while (_players.length < count) {
        _players.add(_PlayerDraft(_players.length + 1));
      }
      while (_players.length > count) {
        _players.removeLast().controller.dispose();
      }
    });
  }

  void _start() {
    final players = [
      for (var i = 0; i < _players.length; i++)
        PlayerScore(
          name: _players[i].controller.text.trim().isEmpty
              ? 'Joueur ${i + 1}'
              : _players[i].controller.text.trim(),
          didactic: _players[i].didactic,
        ),
    ];
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) =>
            GameScreen(match: Match.start(players), rollDie: widget.rollDie),
      ),
    );
  }

  /// Partie à deux contre Henris, le bot : une fenêtre demande le mode d'aide
  /// (elle remplace l'interrupteur du joueur 1 pour cette partie).
  Future<void> _startAgainstHenris() async {
    final store = widget.henrisModeStore;
    final last = await store.loadDidactic() ?? true;
    if (!mounted) return;
    final didactic = await showHenrisModeDialog(context, lastDidactic: last);
    if (didactic == null || !mounted) return; // annulé : rien ne démarre
    await store.saveDidactic(didactic);
    if (!mounted) return;
    final typed = _players[0].controller.text.trim();
    final players = [
      PlayerScore(
        name: typed.isEmpty || typed == 'Joueur 1' ? 'Vous' : typed,
        didactic: didactic,
      ),
      const PlayerScore(name: henrisName, isBot: true, didactic: false),
    ];
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) =>
            GameScreen(match: Match.start(players), rollDie: widget.rollDie),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = _players.length;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  children: [
                    const SizedBox(height: 12),
                    const Center(
                      child: Text(
                        'Farkle',
                        style: TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.bold,
                          color: MedColors.dark,
                          letterSpacing: 3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _goalCard(context),
                    const SizedBox(height: 12),
                    _countCard(count),
                    const SizedBox(height: 12),
                    _namesCard(),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                style: filledStyle(MedColors.dark, fg: MedColors.gold),
                onPressed: _start,
                child: const Text('Commencer la partie'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                key: const ValueKey('play-henris'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  foregroundColor: MedColors.dark,
                  side: const BorderSide(color: MedColors.mid),
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(4)),
                  ),
                ),
                onPressed: _startAgainstHenris,
                child: const Text('Jouer contre Henris'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _goalCard(BuildContext context) => Card(
    color: MedColors.dark,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'But du jeu',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: MedColors.gold,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Soyez le premier joueur à atteindre $targetScore points en '
            'lançant 6 dés. Choisissez les dés qui rapportent des points, '
            'relancez les autres… mais attention au bust !',
            style: TextStyle(fontSize: 13, color: MedColors.parchmentText),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: MedColors.gold,
              side: const BorderSide(color: MedColors.gold),
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(4)),
              ),
            ),
            onPressed: () => RulesScreen.open(context),
            child: const Text(
              'Lire les règles complètes',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _countCard(int count) {
    final canDecrease = count > minPlayers;
    final canIncrease = count < maxPlayers;
    Widget stepButton(String label, String tooltip, VoidCallback? onPressed) =>
        SizedBox.square(
          dimension: 40,
          child: FilledButton(
            style: filledStyle(
              MedColors.mid,
              height: 40,
            ).copyWith(padding: const WidgetStatePropertyAll(EdgeInsets.zero)),
            onPressed: onPressed,
            child: Semantics(
              label: tooltip,
              excludeSemantics: true,
              child: Text(label, style: const TextStyle(fontSize: 22)),
            ),
          ),
        );
    return Card(
      color: MedColors.card,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Nombre de joueurs',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: MedColors.dark,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                stepButton(
                  '−',
                  'Retirer un joueur',
                  canDecrease ? () => _setCount(count - 1) : null,
                ),
                SizedBox(
                  width: 64,
                  child: Text(
                    '$count',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: MedColors.dark,
                    ),
                  ),
                ),
                stepButton(
                  '+',
                  'Ajouter un joueur',
                  canIncrease ? () => _setCount(count + 1) : null,
                ),
              ],
            ),
            if (!canDecrease || !canIncrease)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  !canDecrease
                      ? 'Minimum $minPlayers joueurs'
                      : 'Maximum $maxPlayers joueurs',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    color: MedColors.textMuted,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _namesCard() => Card(
    color: MedColors.card,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Joueurs',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: MedColors.dark,
            ),
          ),
          const Text(
            "L'aide didactique met en évidence les dés qui marquent et "
            'calcule les combinaisons. Le choix de chacun est affiché à tous.',
            style: TextStyle(fontSize: 11, color: MedColors.textMuted),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < _players.length; i++) _playerRow(i),
        ],
      ),
    ),
  );

  Widget _playerRow(int i) {
    final p = _players[i];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              key: ValueKey('name-$i'),
              controller: p.controller,
              textInputAction: TextInputAction.next,
              style: const TextStyle(color: MedColors.dark),
              decoration: InputDecoration(
                labelText: 'Joueur ${i + 1}',
                labelStyle: const TextStyle(color: MedColors.textMuted),
                border: const OutlineInputBorder(),
                enabledBorder: const OutlineInputBorder(
                  borderSide: BorderSide(color: MedColors.disabled),
                ),
                focusedBorder: const OutlineInputBorder(
                  borderSide: BorderSide(color: MedColors.mid, width: 2),
                ),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Switch(
                key: ValueKey('didactic-$i'),
                value: p.didactic,
                activeThumbColor: MedColors.green,
                onChanged: (v) => setState(() => p.didactic = v),
              ),
              Text(
                p.didactic ? 'Aide' : 'Strict',
                style: const TextStyle(
                  fontSize: 11,
                  color: MedColors.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
