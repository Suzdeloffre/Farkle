import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../online/online_scope.dart';
import '../../online/online_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/tavern_loader.dart';
import '../game_screen.dart' show ModeBadge;
import '../social/mode_choice.dart';
import 'online_game_screen.dart';

/// Salon d'une partie en groupe (`tables/{id}`) : statut et présence de chaque
/// joueur. L'invité accepte ou refuse ; l'hôte retire, lance (dès 2 joueurs
/// ayant rejoint) ou annule. Quand le salon est lancé, la partie s'ouvre.
class TableScreen extends StatefulWidget {
  const TableScreen({super.key, required this.tableId, required this.me});

  final String tableId;
  final String me;

  @override
  State<TableScreen> createState() => _TableScreenState();
}

class _TableScreenState extends State<TableScreen> {
  late final OnlineService _service = OnlineScope.of(context);
  late final Stream<OnlineTable?> _table = _service.table(widget.tableId);
  StreamSubscription<Set<String>>? _presenceSub;
  AppLifecycleListener? _lifecycle;
  Set<String> _seen = {};
  bool _busy = false;
  bool _opened = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startPresence());
  }

  void _enter() => unawaited(
    _service
        .enterPresence(table: true, id: widget.tableId)
        .catchError((Object _) {}),
  );

  void _leave() => unawaited(
    _service
        .leavePresence(table: true, id: widget.tableId)
        .catchError((Object _) {}),
  );

  /// Présent tant que l'écran est ouvert et visible ; le serveur me retire
  /// seul si la connexion tombe.
  void _startPresence() {
    if (!mounted) return;
    _enter();
    _lifecycle = AppLifecycleListener(onHide: _leave, onShow: _enter);
    _presenceSub = _service.presence(table: true, id: widget.tableId).listen((
      m,
    ) {
      if (mounted) setState(() => _seen = m);
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    if (_presenceSub != null) _leave();
    _presenceSub?.cancel();
    super.dispose();
  }

  Future<void> _do(Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
    } on OnlineMoveException catch (e) {
      final text = switch (e.code) {
        'not-enough-players' ||
        'too-few' => 'Il faut au moins 2 joueurs qui ont rejoint.',
        'table-closed' => 'Ce salon est fermé.',
        'not-host' => 'Action réservée à l’hôte.',
        _ => 'Action impossible, réessayez.',
      };
      messenger.showSnackBar(
        SnackBar(content: Text(text), backgroundColor: MedColors.red),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _accept(OnlineTable t) async {
    final didactic = await askMode(
      context,
      title: 'Rejoindre la partie',
      opponentInfo:
          '${t.pseudos[t.host] ?? 'L’hôte'} joue ${modeLabel(t.seats[t.host]?.didactic ?? true)}.',
    );
    if (didactic == null || !mounted) return;
    await _do(
      () => _service.respondTable(t.id, accept: true, didactic: didactic),
    );
  }

  void _openGame(OnlineTable t) {
    if (_opened) return;
    _opened = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) =>
              OnlineGameScreen(gameId: t.gameId ?? t.id, me: widget.me),
        ),
      );
    });
  }

  static String _statusText(SeatStatus s) => switch (s) {
    SeatStatus.joined => 'Rejoint',
    SeatStatus.invited => 'En attente',
    SeatStatus.declined => 'Refusé',
    SeatStatus.removed => 'Retiré',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: MedColors.dark,
        foregroundColor: MedColors.gold,
        title: const Text('Salon'),
      ),
      body: SafeArea(
        child: StreamBuilder<OnlineTable?>(
          stream: _table,
          builder: (context, snap) {
            final t = snap.data;
            if (t == null) {
              return const TavernLoader();
            }
            if (t.status == TableStatus.started) {
              _openGame(t);
              return const TavernLoader();
            }
            return _body(t);
          },
        ),
      ),
    );
  }

  Widget _body(OnlineTable t) {
    final isHost = t.host == widget.me;
    final mySeat = t.seats[widget.me];
    final cancelled = t.status == TableStatus.cancelled;
    final order = [t.host, ...t.members.where((m) => m != t.host)];
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            cancelled
                ? 'Ce salon a été annulé.'
                : isHost
                ? 'Vous organisez une partie'
                : '${t.pseudos[t.host] ?? 'L’hôte'} vous invite à une partie',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: MedColors.dark,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              children: [
                for (final uid in order)
                  _seatRow(t, uid, canRemove: isHost && !cancelled),
              ],
            ),
          ),
          if (cancelled)
            FilledButton(
              style: filledStyle(MedColors.dark, fg: MedColors.gold),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Retour'),
            )
          else if (isHost) ...[
            FilledButton(
              key: const ValueKey('start-table'),
              style: filledStyle(MedColors.green),
              onPressed: _busy || t.joinedCount < 2
                  ? null
                  : () => _do(() async {
                      await _service.startTable(t.id);
                    }),
              child: Text(
                t.joinedCount < 2
                    ? 'Lancer (2 joueurs au moins)'
                    : 'Lancer la partie (${t.joinedCount} joueurs)',
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              key: const ValueKey('cancel-table'),
              onPressed: _busy
                  ? null
                  : () => _do(() async {
                      await _service.cancelTable(t.id);
                      if (mounted) Navigator.of(context).pop();
                    }),
              child: const Text('Annuler'),
            ),
          ] else if (mySeat?.status == SeatStatus.invited) ...[
            FilledButton(
              key: const ValueKey('accept-table'),
              style: filledStyle(MedColors.green),
              onPressed: _busy ? null : () => _accept(t),
              child: const Text('Accepter'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              key: const ValueKey('decline-table'),
              onPressed: _busy
                  ? null
                  : () => _do(() async {
                      await _service.respondTable(t.id, accept: false);
                      if (mounted) Navigator.of(context).pop();
                    }),
              child: const Text('Refuser'),
            ),
          ] else
            const Text(
              'En attente du lancement par l’hôte…',
              textAlign: TextAlign.center,
              style: TextStyle(color: MedColors.textMuted),
            ),
        ],
      ),
    );
  }

  Widget _seatRow(OnlineTable t, String uid, {required bool canRemove}) {
    final seat = t.seats[uid];
    final status = seat?.status ?? SeatStatus.invited;
    final inactive =
        status == SeatStatus.declined || status == SeatStatus.removed;
    return Card(
      key: ValueKey('seat-$uid'),
      color: inactive ? MedColors.bg : MedColors.card,
      child: ListTile(
        leading: Icon(
          Icons.circle,
          key: ValueKey('presence-$uid'),
          size: 12,
          color: _seen.contains(uid)
              ? const Color(0xFF7CB342)
              : MedColors.disabled,
        ),
        title: Text(
          uid == widget.me
              ? '${t.pseudos[uid] ?? 'Vous'} (vous)'
              : t.pseudos[uid] ?? 'Joueur',
        ),
        subtitle: Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              uid == t.host && status == SeatStatus.joined
                  ? 'Hôte'
                  : _statusText(status),
            ),
            if (status == SeatStatus.joined && seat?.didactic != null)
              ModeBadge(didactic: seat!.didactic!, onDark: false),
          ],
        ),
        trailing: canRemove && uid != t.host && !inactive
            ? TextButton(
                key: ValueKey('remove-$uid'),
                onPressed: _busy
                    ? null
                    : () => _do(() => _service.removeFromTable(t.id, uid)),
                child: const Text(
                  'Retirer',
                  style: TextStyle(color: MedColors.red),
                ),
              )
            : null,
      ),
    );
  }
}
