import 'dart:async';

import 'package:farkle_rules/farkle_rules.dart';
import 'package:material_ui/material_ui.dart';

import '../../settings/game_timings.dart';
import '../../chat/chat_panel.dart';
import '../../chat/chat_scope.dart';
import '../../chat/chat_service.dart';
import '../../online/online_scope.dart';
import '../../online/online_service.dart';
import '../../notifications/active_game.dart';
import '../../theme/app_theme.dart';
import '../../widgets/dice_board.dart';
import '../../widgets/die_face.dart';
import '../../widgets/tavern_loader.dart';
import '../game_screen.dart'
    show
        BustMessage,
        ModeBadge,
        gameContentMaxWidth,
        headerButtonStyle,
        nextLockedGroups,
        wideLayoutWidth;
import '../rules_screen.dart';
import '../score_table_screen.dart';

/// Partie en ligne contre un ami. L'état vient du serveur : l'écran affiche
/// la partie en direct et envoie les choix du joueur. En mode strict, rien
/// n'est mis en évidence et un coup interdit est refusé sans explication.
class OnlineGameScreen extends StatefulWidget {
  const OnlineGameScreen({
    super.key,
    required this.gameId,
    required this.me,
    this.bustDelay = bustRedDiceDelay,
    this.bustMessageDelay = bustMessageDuration,
  });

  final String gameId;
  final String me;

  /// Durée des dés rouges avant le message « Bust ! » (réglage :
  /// `lib/settings/game_timings.dart`).
  final Duration bustDelay;

  /// Durée du message « Bust ! ».
  final Duration bustMessageDelay;

  @override
  State<OnlineGameScreen> createState() => _OnlineGameScreenState();
}

class _OnlineGameScreenState extends State<OnlineGameScreen> {
  @override
  void initState() {
    super.initState();
    // Partie affichée : ses notifications ne s'affichent pas.
    activeGameId.value = widget.gameId;
  }

  late Stream<OnlineGame?> _stream = OnlineScope.of(context)
      .game(widget.gameId);
  Set<int> _selected = {};
  List<int>? _diceSeen;

  /// Rank of the validation that kept each locked die this turn (0 = first).
  Map<int, int> _lockedGroup = {};
  bool _busy = false;

  /// Action en attente du serveur ('roll', 'reroll', 'keep', 'bank').
  String? _busyTag;

  // Séquence de bust : dés rouges, puis message. Elle ne bloque pas le flux.
  GameEventInfo? _bustEvent;
  bool _bustMessage = false;
  bool _eventsSeen = false;
  String? _handledEventKey;
  final List<Timer> _timers = [];

  bool get _locked => _busy || _bustEvent != null;

  // Sélection en direct, présence et délai de 3 min (parties en groupe).
  Timer? _selectTimer;
  StreamSubscription<LiveSelection?>? _liveSub;
  StreamSubscription<Set<String>>? _presenceSub;
  AppLifecycleListener? _lifecycle;
  OnlineService? _presenceService;
  LiveSelection? _live;
  Set<String> _seen = {};

  /// True once the presence of the other players is known.
  bool _presenceKnown = false;
  bool _setupDone = false;
  bool _presenceStarted = false;
  bool _claiming = false;
  String? _askShownFor;

  // Chat: messages (decrypted by the service), unread badge, pop-up.
  final ValueNotifier<List<ChatMessage>> _chatMessages = ValueNotifier([]);
  StreamSubscription<List<ChatMessage>>? _chatSub;
  Set<String>? _chatKnown; // null until the first snapshot
  ChatMessage? _toast;
  Timer? _toastTimer;
  bool _chatOpen = false;

  /// Lines shown under the messages (end of game: who is still there).
  final ValueNotifier<List<String>> _chatNotices = ValueNotifier(const []);

  /// Unread messages from other players.
  int get _unread => _chatMessages.value
      .where((m) => m.from != widget.me && !m.seenBy.contains(widget.me))
      .length;

  void _startChat(OnlineGame g) {
    if (_chatSub != null) return;
    final chat = ChatScope.maybeOf(context);
    if (chat == null) return;
    _chatSub = chat.messages(g.id).listen((list) {
      if (!mounted) return;
      final known = _chatKnown;
      _chatKnown = {for (final m in list) m.id};
      _chatMessages.value = list;
      if (known != null && !_chatOpen) {
        final fresh = list.where(
          (m) => !known.contains(m.id) && m.from != widget.me,
        );
        if (fresh.isNotEmpty) _showToast(fresh.last);
      }
      setState(() {});
    }, onError: (Object _) {});
  }

  void _showToast(ChatMessage m) {
    _toastTimer?.cancel();
    setState(() => _toast = m);
    _toastTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  Future<void> _openChat(OnlineGame g) async {
    final chat = ChatScope.maybeOf(context);
    if (chat == null) return;
    _toastTimer?.cancel();
    setState(() {
      _chatOpen = true;
      _toast = null;
    });
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ChatPanel(
        messages: _chatMessages,
        notices: _chatNotices,
        me: widget.me,
        others: [
          for (final p in g.players)
            if (p != widget.me && !g.removed.contains(p)) p,
        ],
        nameOf: (uid) => _name(g, uid),
        onSend: (text) => chat.send(
          gameId: g.id,
          me: widget.me,
          players: g.players,
          text: text,
        ),
        onSeen: (ids) => unawaited(
          chat
              .markSeen(gameId: g.id, me: widget.me, messageIds: ids)
              .catchError((Object _) {}),
        ),
      ),
    );
    if (mounted) setState(() => _chatOpen = false);
  }

  Widget _chatButton(OnlineGame g) {
    final unread = _unread;
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton.icon(
        key: const ValueKey('chat-button'),
        onPressed: () => _openChat(g),
        icon: const Icon(Icons.chat_bubble_outline),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Chat'),
            if (unread > 0) ...[
              const SizedBox(width: 6),
              Container(
                key: const ValueKey('chat-badge'),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.red,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$unread',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _chatToast(OnlineGame g, ChatMessage m) {
    return Positioned(
      top: 8,
      left: 16,
      right: 16,
      child: SafeArea(
        child: GestureDetector(
          onTap: () => _openChat(g),
          child: Container(
            key: const ValueKey('chat-toast'),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _name(g, m.from),
                  style: const TextStyle(
                    color: MedColors.gold,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
                Text(
                  m.text ?? chatUnreadableText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_setupDone) return;
    _setupDone = true;
    final service = OnlineScope.of(context);
    // Réveil du serveur : sans attendre, erreurs ignorées.
    unawaited(service.warmup(widget.gameId).catchError((Object _) {}));
    _liveSub = service.liveSelection(widget.gameId).listen((l) {
      if (mounted) setState(() => _live = l);
    }, onError: (Object _) {});
  }

  void _enterPresence() => unawaited(
    _presenceService
        ?.enterPresence(table: false, id: widget.gameId)
        .catchError((Object _) {}),
  );

  void _leavePresence() => unawaited(
    _presenceService
        ?.leavePresence(table: false, id: widget.gameId)
        .catchError((Object _) {}),
  );

  /// Présent tant que l'écran est ouvert et visible (le serveur me retire
  /// seul si la connexion tombe), et suivi de la présence des autres joueurs.
  void _startPresence() {
    if (_presenceStarted) return;
    _presenceStarted = true;
    final service = _presenceService = OnlineScope.of(context);
    _enterPresence();
    _lifecycle = AppLifecycleListener(
      onHide: _leavePresence,
      onShow: _enterPresence,
    );
    _presenceSub = service.presence(table: false, id: widget.gameId).listen((
      m,
    ) {
      if (mounted) {
        setState(() {
          _seen = m;
          _presenceKnown = true;
        });
      }
    }, onError: (Object _) {});
  }

  /// Regroupe les clics sur 150 ms avant d'écrire la sélection.
  void _scheduleSelect() {
    _selectTimer?.cancel();
    _selectTimer = Timer(const Duration(milliseconds: 150), () {
      if (!mounted) return;
      unawaited(
        OnlineScope.of(context)
            .select(widget.gameId, {..._selected})
            .catchError((Object _) {}),
      );
    });
  }

  /// Le délai de 3 min est écoulé : le serveur vérifie et passe le tour.
  Future<void> _claimTimeout(OnlineGame g) async {
    if (_claiming) return;
    _claiming = true;
    try {
      await OnlineScope.of(context).claimTimeout(g.id);
    } on Object {
      // « too-early » ou réseau : on réessaiera au prochain tick.
    } finally {
      _claiming = false;
    }
  }

  /// Question à l'hôte : retirer le joueur dont le tour a expiré, ou le garder.
  Future<void> _askRemove(OnlineGame g, String uid) async {
    final name = g.pseudos[uid] ?? 'ce joueur';
    final remove = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text('Retirer $name ?'),
        content: const Text('Son tour de 3 minutes est écoulé.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Garder'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'Retirer',
              style: TextStyle(color: MedColors.red),
            ),
          ),
        ],
      ),
    );
    if (remove == null || !mounted) return;
    await _send(
      g,
      (s) => remove ? s.removeFromGame(g.id, uid) : s.keepPlayer(g.id, uid),
    );
  }

  @override
  void dispose() {
    if (activeGameId.value == widget.gameId) activeGameId.value = null;
    for (final t in _timers) {
      t.cancel();
    }
    _selectTimer?.cancel();
    _lifecycle?.dispose();
    if (_presenceStarted) _leavePresence();
    _liveSub?.cancel();
    _presenceSub?.cancel();
    _chatSub?.cancel();
    _toastTimer?.cancel();
    _chatMessages.dispose();
    _chatNotices.dispose();
    super.dispose();
  }

  /// Détecte un nouveau bust dans le flux et lance la séquence côté client.
  /// Le premier état reçu n'est qu'enregistré : un vieux bust ne se rejoue pas.
  void _watchEvents(OnlineGame g) {
    final e = g.lastEvent;
    final key = e == null ? null : '${g.round}|${e.type}|${e.by}|${e.dice}';
    if (key == _handledEventKey) return;
    _handledEventKey = key;
    final first = !_eventsSeen;
    _eventsSeen = true;
    if (first || e == null || e.type != 'bust' || g.isOver) return;
    _bustEvent = e;
    _bustMessage = false;
    _timers.add(
      Timer(widget.bustDelay, () {
        if (!mounted) return;
        setState(() => _bustMessage = true);
        _timers.add(
          Timer(widget.bustMessageDelay, () {
            if (mounted) setState(() => _bustEvent = null);
          }),
        );
      }),
    );
  }

  Future<void> _send(
    OnlineGame g,
    Future<void> Function(OnlineService s) action, {
    String? tag,
  }) async {
    final service = OnlineScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final didactic = g.didactic[widget.me] ?? true;
    setState(() {
      _busy = true;
      _busyTag = tag;
    });
    try {
      await action(service);
      // Après « garder », la main reste au joueur : on efface sa sélection
      // chez les autres (après banque, le tour est déjà passé).
      if (tag == 'keep') {
        _selectTimer?.cancel();
        unawaited(service.select(g.id, {}).catchError((Object _) {}));
      }
      if (mounted) setState(() => _selected = {});
    } on OnlineMoveException catch (e) {
      final message = switch (e.code) {
        'invalid-selection' || 'invalid-die' =>
          didactic
              ? 'Chaque dé gardé doit rapporter des points.'
              : 'Sélection invalide.',
        'nothing-to-bank' => 'Aucun point à mettre en banque.',
        'not-your-turn' => 'Ce n’est pas votre tour.',
        'game-over' => 'La partie est terminée.',
        'too-early' => '',
        'not-host' || 'not-asked' => 'Action réservée à l’hôte.',
        'network' || 'unavailable' => 'Connexion impossible, réessayez.',
        _ => 'Action impossible pour le moment.',
      };
      if (message.isNotEmpty) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(message), backgroundColor: MedColors.red),
          );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyTag = null;
        });
      }
    }
  }

  Future<void> _confirmAbandon(OnlineGame g) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Abandonner la partie ?'),
        content: Text(
          g.isGroup
              ? 'Vous quitterez la partie ; elle continuera sans vous.'
              : '${g.pseudos[g.opponentOf(widget.me)]} sera déclaré vainqueur.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Continuer'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'Abandonner',
              style: TextStyle(color: MedColors.red),
            ),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await _send(g, (s) => s.abandon(g.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: StreamBuilder<OnlineGame?>(
          stream: _stream,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Impossible de charger la partie.'),
                    const SizedBox(height: 12),
                    FilledButton(
                      style: filledStyle(MedColors.mid, height: 44).copyWith(
                        minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
                      ),
                      onPressed: () => setState(
                        () =>
                            _stream = OnlineScope.of(context)
                                .game(widget.gameId),
                      ),
                      child: const Text('Réessayer'),
                    ),
                  ],
                ),
              );
            }
            final g = snap.data;
            if (g == null) {
              return const TavernLoader();
            }
            _watchEvents(g);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _startChat(g);
            });
            // Presence: green dots of a group, and "who left" in the chat
            // once the game is over (duels too).
            _startPresence();
            final notices = _noticesFor(g);
            if (!_sameStrings(notices, _chatNotices.value)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _chatNotices.value = notices;
              });
            }
            if (g.askHostRemove == null) _askShownFor = null;
            if (g.askHostRemove case final uid?
                when g.host == widget.me && _askShownFor != uid && !g.isOver) {
              _askShownFor = uid;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _askRemove(g, uid);
              });
            }
            // Nouveau lancer : la sélection en cours n'a plus de sens.
            if (_diceSeen == null || !_sameDice(_diceSeen!, g.turn.dice)) {
              _diceSeen = g.turn.dice;
              _selected = {};
            }
            _lockedGroup = nextLockedGroups(_lockedGroup, g.turn.locked);
            final wide = MediaQuery.sizeOf(context).width >= wideLayoutWidth;
            final showActionsBelowBoard = wide && !g.isOver;
            Widget body = Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Column(
                children: [
                  if (ChatScope.maybeOf(context) != null) _chatButton(g),
                  Expanded(
                    child: ListView(
                      children: [
                        g.isGroup ? _groupHeader(g) : _header(g),
                        const SizedBox(height: 10),
                        if (g.isGroup && !g.isOver) ..._groupBanners(g),
                        if (_bustEvent != null) ...[
                          if (_bustMessage) ...[
                            BustMessage(detail: _bustDetail(g, _bustEvent!)),
                            const SizedBox(height: 8),
                          ],
                        ] else if (_eventText(g) case final text?) ...[
                          _banner(text, g),
                          const SizedBox(height: 8),
                        ],
                        if (g.isOver)
                          (g.isGroup ? _groupResult(g) : _result(g))
                        else ...[
                          Center(
                            child: Text(
                              g.current == widget.me
                                  ? 'À vous de jouer'
                                  : 'Au tour de ${g.pseudos[g.current]}',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: MedColors.dark,
                              ),
                            ),
                          ),
                          if (g.isGroup)
                            if (g.turnStartedAt case final started?)
                              Center(
                                child: _Countdown(
                                  key: const ValueKey('countdown'),
                                  endsAt: started.add(g.turnDuration),
                                  onExpired: () => _claimTimeout(g),
                                ),
                              ),
                          if (!g.isGroup)
                            if (_timeLeftText(g) case final left?)
                              Center(
                                child: Text(
                                  left,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: MedColors.textMuted,
                                  ),
                                ),
                              ),
                          const SizedBox(height: 6),
                          _diceBoard(g),
                          if (showActionsBelowBoard) ...[
                            const SizedBox(height: 12),
                            ..._actions(g),
                          ],
                          if (_myTurn(g) && _didactic(g) && g.turn.rolled) ...[
                            const SizedBox(height: 8),
                            _combinations(g),
                          ],
                          if (g.turn.turnScore > 0) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Accumulé ce tour : ${g.turn.turnScore} pts',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                color: MedColors.green,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                  if (!showActionsBelowBoard) ...[
                    const SizedBox(height: 8),
                    ..._actions(g),
                  ],
                ],
              ),
            );
            if (wide) {
              body = Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: gameContentMaxWidth,
                  ),
                  child: body,
                ),
              );
            }
            return Stack(
              children: [
                Positioned.fill(child: body),
                if (_toast case final t?) _chatToast(g, t),
              ],
            );
          },
        ),
      ),
    );
  }

  /// End of game: tells, under the chat, whether each other player is still
  /// on the game screen (and so will see new messages).
  List<String> _noticesFor(OnlineGame g) {
    if (!g.isOver || !_presenceKnown) return const [];
    return [
      for (final p in g.players)
        if (p != widget.me && !g.removed.contains(p))
          _seen.contains(p)
              ? '${_name(g, p)} est encore sur la partie.'
              : '${_name(g, p)} a quitté la partie : vos nouveaux messages '
                    'risquent de ne pas être lus.',
    ];
  }

  static bool _sameStrings(List<String> a, List<String> b) =>
      a.length == b.length &&
      [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);

  void _openScores(OnlineGame g) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ScoreTableScreen(
        round: g.round,
        log: g.log,
        nameOf: (uid) => _name(g, uid),
        players: [
          for (final p in g.players)
            ScoreBoardRow(
              name: _name(g, p),
              total: g.scores[p] ?? 0,
              didactic: g.didactic[p] ?? true,
              removed: g.removed.contains(p),
              history: g.turns[p] ?? const [],
            ),
        ],
      ),
    ),
  );

  Widget _scoresButton(OnlineGame g) => TextButton(
    key: const ValueKey('scores-button'),
    style: headerButtonStyle,
    onPressed: () => _openScores(g),
    child: const Text(
      'Scores',
      style: TextStyle(fontSize: 12, color: MedColors.parchmentText),
    ),
  );

  static bool _sameDice(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Temps restant pour jouer le tour (24 h), arrondi à l'heure.
  String? _timeLeftText(OnlineGame g) {
    final left = g.timeLeft;
    if (left == null) return null;
    final who = g.current == widget.me
        ? 'Vous avez'
        : '${g.pseudos[g.current]} a';
    if (left.inMinutes <= 0) return '$who dépassé le délai de 24 h.';
    final h = left.inHours;
    return h >= 1
        ? '$who encore $h h pour jouer ce tour.'
        : '$who encore ${left.inMinutes} min pour jouer ce tour.';
  }

  bool _myTurn(OnlineGame g) => !g.isOver && g.current == widget.me;
  bool _didactic(OnlineGame g) => g.didactic[widget.me] ?? true;

  Widget _header(OnlineGame g) {
    final opponent = g.opponentOf(widget.me);
    Widget player(String uid, String label) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: g.current == uid && !g.isOver
                  ? MedColors.gold
                  : MedColors.parchmentText,
            ),
          ),
          Text(
            '${g.scores[uid]} / $targetScore',
            style: const TextStyle(
              fontSize: 13,
              color: MedColors.parchmentText,
            ),
          ),
          const SizedBox(height: 2),
          ModeBadge(didactic: g.didactic[uid] ?? true),
        ],
      ),
    );
    return Card(
      color: MedColors.dark,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                Text(
                  'Tour ${g.round}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: MedColors.textMuted,
                  ),
                ),
                const Spacer(),
                _scoresButton(g),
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
                if (!g.isOver)
                  TextButton(
                    style: headerButtonStyle,
                    onPressed: _busy ? null : () => _confirmAbandon(g),
                    child: const Text(
                      'Abandonner',
                      style: TextStyle(fontSize: 12, color: Color(0xFFE57373)),
                    ),
                  ),
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                player(widget.me, 'Vous'),
                const SizedBox(width: 12),
                player(opponent, g.pseudos[opponent] ?? 'Adversaire'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String? _eventText(OnlineGame g) {
    final e = g.lastEvent;
    if (e == null || g.isOver) return null;
    final who = e.by == widget.me ? 'Vous' : g.pseudos[e.by] ?? 'Adversaire';
    final mine = e.by == widget.me;
    return switch (e.type) {
      'bust' =>
        mine
            ? 'Bust ! Aucun dé ne marquait : points du tour perdus.'
            : '$who a fait un bust.',
      'banked' =>
        mine
            ? 'Vous avez mis ${e.points} points en banque.'
            : '$who a mis ${e.points} points en banque.',
      'turnTimeout' =>
        mine
            ? 'Délai de 3 minutes dépassé : votre tour vaut 0.'
            : '$who n’a pas joué à temps : son tour vaut 0.',
      'removed' =>
        mine ? 'Vous avez été retiré de la partie.' : '$who a été retiré.',
      'abandoned' => mine ? null : '$who a quitté la partie.',
      'hotDice' =>
        mine ? 'Les 6 dés ont été mis de côté : 6 nouveaux dés lancés !' : null,
      _ => null,
    };
  }

  String _bustDetail(OnlineGame g, GameEventInfo e) => e.by == widget.me
      ? 'Aucun dé ne marque : points du tour perdus.'
      : '${g.pseudos[e.by] ?? 'Adversaire'} a fait un bust.';

  Widget _banner(String text, OnlineGame g) {
    final e = g.lastEvent!;
    return Card(
      color: e.type == 'bust' ? MedColors.bustBg : MedColors.greenLight,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: MedColors.dark,
              ),
            ),
            // Only the dice of the losing throw (all 6 on old games).
            if (e.type == 'bust' && (e.rolled ?? e.dice) != null)
              Wrap(
                key: const ValueKey('bust-dice'),
                alignment: WrapAlignment.center,
                children: [
                  for (final v in (e.rolled ?? e.dice)!)
                    DieFace(value: v, look: DieLook.rolled, size: 30),
                ],
              ),
          ],
        ),
      ),
    );
  }

  // ── Parties en groupe ──────────────────────────────────────────────────────

  String _name(OnlineGame g, String uid) =>
      uid == widget.me ? 'Vous' : g.pseudos[uid] ?? 'Joueur';

  List<Widget> _groupBanners(OnlineGame g) => [
    if (g.removed.contains(widget.me)) ...[
      _info('Vous avez été retiré de la partie.', MedColors.bustBg),
      const SizedBox(height: 8),
    ],
    if (g.finalRoundBy case final by?) ...[
      _info(
        key: const ValueKey('final-round'),
        'Dernier tour : ${_name(g, by)} '
        '${by == widget.me ? 'avez' : 'a'} atteint $targetScore points. '
        'Les autres joueurs jouent une dernière fois.',
        MedColors.leaderBg,
      ),
      const SizedBox(height: 8),
    ],
    if (g.askHostRemove case final uid? when g.host != widget.me) ...[
      _info(
        'Le tour de ${_name(g, uid)} a expiré : l’hôte décide de le retirer '
        'ou non.',
        MedColors.leaderBg,
      ),
      const SizedBox(height: 8),
    ],
  ];

  Widget _info(String text, Color color, {Key? key}) => Card(
    key: key,
    color: color,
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
  );

  Widget _groupHeader(OnlineGame g) {
    Widget row(String uid) {
      final removed = g.removed.contains(uid);
      final isCurrent = g.current == uid && !g.isOver && !removed;
      final color = removed
          ? MedColors.textMuted
          : isCurrent
          ? MedColors.gold
          : MedColors.parchmentText;
      return Padding(
        key: ValueKey('score-$uid'),
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Opacity(
          opacity: removed ? 0.5 : 1,
          child: Row(
            children: [
              if (!removed)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(
                    Icons.circle,
                    key: ValueKey('presence-$uid'),
                    size: 10,
                    color: _seen.contains(uid)
                        ? const Color(0xFF7CB342)
                        : MedColors.disabled,
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      removed ? '${_name(g, uid)} (retiré)' : _name(g, uid),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: isCurrent
                            ? FontWeight.bold
                            : FontWeight.w500,
                        color: color,
                        decoration: removed ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    ModeBadge(didactic: g.didactic[uid] ?? true),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${g.scores[uid] ?? 0} / $targetScore',
                style: TextStyle(fontSize: 13, color: color),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      color: MedColors.dark,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    'Tour ${g.round}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: MedColors.textMuted,
                    ),
                  ),
                ),
                const Spacer(),
                _scoresButton(g),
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
                if (!g.isOver && !g.removed.contains(widget.me))
                  TextButton(
                    style: headerButtonStyle,
                    onPressed: _busy ? null : () => _confirmAbandon(g),
                    child: const Text(
                      'Quitter',
                      style: TextStyle(fontSize: 12, color: Color(0xFFE57373)),
                    ),
                  ),
              ],
            ),
            for (final uid in g.players) row(uid),
          ],
        ),
      ),
    );
  }

  Widget _groupResult(OnlineGame g) {
    final won = g.winner == widget.me;
    final ranking = [...g.players]
      ..sort((a, b) => (g.scores[b] ?? 0).compareTo(g.scores[a] ?? 0));
    return Card(
      color: won ? MedColors.winnerBg : MedColors.card,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text(
              won ? 'Victoire' : 'Partie terminée',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: won ? MedColors.green : MedColors.dark,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              won
                  ? 'Vous remportez la partie.'
                  : '${g.pseudos[g.winner] ?? 'Un joueur'} remporte la partie.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < ranking.length; i++)
              Text(
                '${i + 1}. ${_name(g, ranking[i])} : ${g.scores[ranking[i]] ?? 0}'
                '${g.removed.contains(ranking[i]) ? ' (retiré)' : ''}',
                style: const TextStyle(fontSize: 13, color: MedColors.dark),
              ),
          ],
        ),
      ),
    );
  }

  Widget _result(OnlineGame g) {
    final won = g.winner == widget.me;
    final opponent = g.pseudos[g.opponentOf(widget.me)] ?? 'Votre adversaire';
    final timeout = g.lastEvent?.type == 'timeout';
    final text = timeout
        ? (won
              ? '$opponent n’a pas joué depuis 24 h.'
              : 'Délai de 24 h dépassé.')
        : g.status == OnlineStatus.abandoned
        ? (won ? '$opponent a abandonné.' : 'Vous avez abandonné.')
        : (won
              ? 'Vous avez atteint $targetScore points !'
              : '$opponent a atteint $targetScore points.');
    return Card(
      color: won ? MedColors.winnerBg : MedColors.card,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text(
              won ? 'Victoire' : 'Défaite',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: won ? MedColors.green : MedColors.red,
              ),
            ),
            const SizedBox(height: 6),
            Text(text, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            const Text(
              'Résultat enregistré dans votre historique.',
              style: TextStyle(fontSize: 12, color: MedColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _diceBoard(OnlineGame g) {
    final t = g.turn;
    final bustEvent = _bustEvent;
    // Pendant la séquence de bust, on montre les dés du lancer perdant.
    if (bustEvent?.dice case final dice? when dice.length == numDice) {
      return DiceBoard(dice: dice, bust: true);
    }
    final mine = _myTurn(g);
    final didactic = _didactic(g);
    final active = t.activeIndices;
    // Les autres joueurs voient la sélection du joueur actif en direct.
    final liveShown = !mine && _live != null && _live!.by == g.current
        ? {
            for (final i in _live!.selection)
              if (i >= 0 && i < numDice && !t.locked.contains(i)) i,
          }
        : const <int>{};
    final scoring = mine && didactic && t.rolled
        ? {
            for (final i in scoringDiceIndices([
              for (final a in active) t.dice[a],
            ]))
              active[i],
          }
        : const <int>{};
    return DiceBoard(
      dice: t.dice,
      locked: t.locked,
      lockedGroup: _lockedGroup,
      selected: mine ? _selected : liveShown,
      scoring: scoring,
      rolled: t.rolled,
      canPick: mine && t.rolled && !t.canRerollAll && !_locked,
      didactic: didactic,
      rolling: mine && _busy,
      bust: bustEvent != null,
      onToggle: !mine
          ? null
          : (i) {
              setState(
                () => _selected = _selected.contains(i)
                    ? ({..._selected}..remove(i))
                    : {..._selected, i},
              );
              _scheduleSelect();
            },
    );
  }

  /// Texte d'un bouton, avec un petit indicateur quand il attend le serveur.
  Widget _label(String text, String tag) {
    if (!(_busy && _busyTag == tag)) return Text(text);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        ),
        const SizedBox(width: 8),
        Text(text),
      ],
    );
  }

  /// Aide affichée seulement en mode didactique.
  Widget _combinations(OnlineGame g) {
    final t = g.turn;
    final available = [
      for (final i in t.activeIndices)
        if (!_selected.contains(i)) t.dice[i],
    ];
    final selectedValues = [for (final i in _selected) t.dice[i]]..sort();
    final valid = isValidSelection(selectedValues);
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
            Text(
              description.isEmpty || description == 'Aucun point'
                  ? 'Aucune autre combinaison'
                  : description,
              style: const TextStyle(fontSize: 13, color: MedColors.mid),
            ),
            if (_selected.isNotEmpty) ...[
              const Divider(color: MedColors.parchmentText, height: 14),
              Text(
                valid
                    ? 'Sélection : +${scoreForDice(selectedValues)} pts'
                    : 'Un dé sélectionné ne marque pas',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: valid ? MedColors.green : MedColors.red,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _actions(OnlineGame g) {
    if (g.isOver) {
      return [
        FilledButton(
          style: filledStyle(MedColors.dark, fg: MedColors.gold),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Retour'),
        ),
      ];
    }
    if (!_myTurn(g)) {
      return [
        Text(
          'En attente de ${g.pseudos[g.current]}…',
          textAlign: TextAlign.center,
          style: const TextStyle(color: MedColors.textMuted),
        ),
        const SizedBox(height: 8),
      ];
    }
    final t = g.turn;
    final id = g.id;
    if (!t.rolled) {
      return [
        FilledButton(
          style: filledStyle(MedColors.mid),
          onPressed: _locked
              ? null
              : () => _send(g, (s) => s.roll(id), tag: 'roll'),
          child: _label('Lancer les dés', 'roll'),
        ),
      ];
    }
    if (t.canRerollAll) {
      return [
        const Text(
          'Aucun point sur ce premier lancer : relancez les 6 dés sans pénalité.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        FilledButton(
          style: filledStyle(MedColors.mid),
          onPressed: _locked
              ? null
              : () => _send(g, (s) => s.rerollAll(id), tag: 'reroll'),
          child: _label('Relancer les 6 dés', 'reroll'),
        ),
      ];
    }
    final allAside = t.locked.length + _selected.length == numDice;
    final values = [for (final i in _selected) t.dice[i]];
    final bankable =
        t.turnScore + (isValidSelection(values) ? scoreForDice(values) : 0);
    final selection = {..._selected};
    return [
      FilledButton(
        style: filledStyle(
          allAside ? MedColors.green : MedColors.mid,
          height: 48,
        ),
        onPressed: _locked || _selected.isEmpty
            ? null
            : () =>
                  _send(g, (s) => s.keepAndReroll(id, selection), tag: 'keep'),
        child: _label(
          allAside ? 'Relancer les 6 dés' : 'Garder et relancer',
          'keep',
        ),
      ),
      const SizedBox(height: 8),
      FilledButton(
        style: filledStyle(MedColors.green),
        onPressed: _locked || (t.turnScore == 0 && _selected.isEmpty)
            ? null
            : () => _send(g, (s) => s.bank(id, selection), tag: 'bank'),
        // En mode strict, pas de montant : il révélerait si la sélection est valide.
        child: _label(
          _didactic(g) && bankable > 0
              ? 'Banquer  (+$bankable pts)'
              : 'Banquer',
          'bank',
        ),
      ),
    ];
  }
}

/// Compte à rebours d'un tour de groupe, calculé depuis `turnStartedAt`
/// (aucune écriture). À zéro, [onExpired] est rappelé chaque seconde jusqu'à
/// ce que le serveur ait changé de tour.
class _Countdown extends StatefulWidget {
  const _Countdown({super.key, required this.endsAt, required this.onExpired});

  final DateTime endsAt;
  final VoidCallback onExpired;

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (!widget.endsAt.isAfter(DateTime.now())) widget.onExpired();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    var left = widget.endsAt.difference(DateTime.now());
    if (left.isNegative) left = Duration.zero;
    final secs = left.inSeconds + (left.inMilliseconds % 1000 > 0 ? 1 : 0);
    final text = '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}';
    return Text(
      'Temps restant : $text',
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: secs <= 30 ? MedColors.red : MedColors.textMuted,
      ),
    );
  }
}
