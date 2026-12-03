import 'package:material_ui/material_ui.dart';

import '../../account/account_scope.dart';
import '../../online/online_scope.dart';
import '../../online/online_service.dart';
import '../../social/social_scope.dart';
import '../../social/social_service.dart';
import '../../theme/app_theme.dart';
import '../online/online_game_screen.dart';
import '../online/table_screen.dart';
import 'group_invite_screen.dart';
import 'mode_choice.dart';

/// Invitations à jouer en attente : reçues (accepter, refuser) et envoyées
/// (annuler). Le mode de l'adversaire est toujours affiché.
class InvitesScreen extends StatefulWidget {
  const InvitesScreen({super.key});

  @override
  State<InvitesScreen> createState() => _InvitesScreenState();
}

class _InvitesScreenState extends State<InvitesScreen> {
  bool _busy = false;
  late final Stream<List<Invite>> _stream = SocialScope.of(context)
      .pendingInvites();
  late final Stream<List<OnlineTable>> _tables = OnlineScope.of(context)
      .myTables();

  void _openTable(OnlineTable t) {
    final me = AccountScope.of(context).currentUser!.uid;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TableScreen(tableId: t.id, me: me),
      ),
    );
  }

  /// Bouton « Partie à plusieurs » et salons de groupe en cours.
  Widget _groupSection() {
    final me = AccountScope.of(context).currentUser!.uid;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton(
          key: const ValueKey('group-game'),
          style: filledStyle(MedColors.dark, fg: MedColors.gold, height: 48),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => GroupInviteScreen(me: me)),
          ),
          child: const Text('Partie à plusieurs'),
        ),
        StreamBuilder<List<OnlineTable>>(
          stream: _tables,
          builder: (context, snap) {
            final tables = snap.data ?? const <OnlineTable>[];
            if (tables.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _section('Parties à plusieurs'),
                for (final t in tables)
                  Card(
                    key: ValueKey('table-${t.id}'),
                    color: MedColors.leaderBg,
                    child: ListTile(
                      title: Text(
                        t.host == me
                            ? 'Votre salon (${t.members.length} joueurs)'
                            : '${t.pseudos[t.host] ?? 'Un ami'} vous invite à une partie à ${t.members.length}',
                      ),
                      subtitle: Text(
                        t.seats[me]?.status == SeatStatus.invited
                            ? 'En attente de votre réponse'
                            : '${t.joinedCount} joueur(s) ont rejoint',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _openTable(t),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _do(Future<void> Function() action, {String? success}) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
      if (success != null) {
        messenger.showSnackBar(SnackBar(content: Text(success)));
      }
    } on SocialException catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: MedColors.red),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _accept(Invite invite) async {
    final social = SocialScope.of(context);
    final didactic = await askMode(
      context,
      title: 'Jouer contre ${invite.otherPseudo}',
      opponentInfo:
          '${invite.otherPseudo} joue ${modeLabel(invite.fromDidactic)}.',
    );
    if (didactic == null || !mounted) return;
    final me = AccountScope.of(context).currentUser!.uid;
    final navigator = Navigator.of(context);
    var accepted = false;
    await _do(() async {
      await social.acceptInvite(invite.id, didactic: didactic);
      accepted = true;
    });
    if (!accepted || !mounted) return;
    // Le serveur crée la partie avec le même identifiant que l'invitation ;
    // l'écran de jeu attend qu'elle apparaisse.
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => OnlineGameScreen(gameId: invite.id, me: me),
      ),
    );
  }

  static String _remaining(Invite i) {
    final minutes = i.expiresAt.difference(DateTime.now()).inMinutes;
    return minutes <= 1 ? 'expire dans un instant' : 'expire dans $minutes min';
  }

  @override
  Widget build(BuildContext context) {
    final social = SocialScope.of(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: MedColors.dark,
        foregroundColor: MedColors.gold,
        title: const Text('Invitations'),
      ),
      body: SafeArea(
        child: StreamBuilder<List<Invite>>(
          stream: _stream,
          builder: (context, snap) {
            final all = snap.data ?? const <Invite>[];
            final received = all.where((i) => !i.sentByMe).toList();
            final sent = all.where((i) => i.sentByMe).toList();
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _groupSection(),
                if (snap.hasError)
                  const Text(
                    'Impossible de charger les invitations.',
                    style: TextStyle(color: MedColors.red),
                  ),
                if (all.isEmpty && !snap.hasError)
                  const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: Text(
                      'Aucune invitation en attente.\n'
                      'Défiez un ami depuis l’écran « Amis ».',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: MedColors.textMuted),
                    ),
                  ),
                if (received.isNotEmpty) _section('Reçues'),
                for (final i in received)
                  Card(
                    color: MedColors.leaderBg,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${i.otherPseudo} vous défie',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: MedColors.dark,
                            ),
                          ),
                          Text(
                            '${i.otherPseudo} joue ${modeLabel(i.fromDidactic)} · ${_remaining(i)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: MedColors.mid,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () =>
                                          _do(() => social.declineInvite(i.id)),
                                child: const Text(
                                  'Refuser',
                                  style: TextStyle(color: MedColors.red),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                style: filledStyle(MedColors.green, height: 40)
                                    .copyWith(
                                      minimumSize: const WidgetStatePropertyAll(
                                        Size(0, 40),
                                      ),
                                    ),
                                onPressed: _busy ? null : () => _accept(i),
                                child: const Text('Accepter'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                if (sent.isNotEmpty) _section('Envoyées'),
                for (final i in sent)
                  ListTile(
                    title: Text(i.otherPseudo),
                    subtitle: Text(
                      'Vous jouez ${modeLabel(i.fromDidactic)} · ${_remaining(i)}',
                    ),
                    trailing: TextButton(
                      onPressed: _busy
                          ? null
                          : () => _do(() => social.cancelInvite(i.id)),
                      child: const Text('Annuler'),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 6),
    child: Text(
      title,
      style: const TextStyle(
        fontWeight: FontWeight.bold,
        fontSize: 15,
        color: MedColors.dark,
      ),
    ),
  );
}
