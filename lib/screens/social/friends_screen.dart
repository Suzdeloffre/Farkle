import 'package:material_ui/material_ui.dart';

import '../../social/social_scope.dart';
import '../../social/social_service.dart';
import '../../theme/app_theme.dart';
import 'mode_choice.dart';

/// Amis : ajout par pseudo, demandes reçues et envoyées, défier un ami.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _pseudo = TextEditingController();
  bool _busy = false;
  late final Stream<List<Friendship>> _stream = SocialScope.of(context)
      .friendships();

  @override
  void dispose() {
    _pseudo.dispose();
    super.dispose();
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

  Future<void> _add() async {
    final pseudo = _pseudo.text.trim();
    if (pseudo.isEmpty) return;
    await _do(
      () => SocialScope.of(context).sendFriendRequest(pseudo),
      success: 'Demande envoyée à $pseudo.',
    );
    _pseudo.clear();
  }

  Future<void> _challenge(Friendship f) async {
    final social = SocialScope.of(context);
    final didactic = await askMode(context, title: 'Défier ${f.otherPseudo}');
    if (didactic == null) return;
    await _do(
      () => social.sendInvite(f.otherUid, didactic: didactic),
      success: 'Invitation envoyée à ${f.otherPseudo}.',
    );
  }

  Future<void> _confirmRemove(Friendship f) async {
    final social = SocialScope.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Retirer ${f.otherPseudo} de vos amis ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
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
    if (ok == true) await _do(() => social.removeFriendship(f.id));
  }

  @override
  Widget build(BuildContext context) {
    final social = SocialScope.of(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: MedColors.dark,
        foregroundColor: MedColors.gold,
        title: const Text('Amis'),
      ),
      body: SafeArea(
        child: StreamBuilder<List<Friendship>>(
          stream: _stream,
          builder: (context, snap) {
            final all = snap.data ?? const <Friendship>[];
            final received = all
                .where(
                  (f) => f.status == FriendshipStatus.pending && !f.sentByMe,
                )
                .toList();
            final sent = all
                .where(
                  (f) => f.status == FriendshipStatus.pending && f.sentByMe,
                )
                .toList();
            final friends =
                all.where((f) => f.status == FriendshipStatus.accepted).toList()
                  ..sort(
                    (a, b) => a.otherPseudo.toLowerCase().compareTo(
                      b.otherPseudo.toLowerCase(),
                    ),
                  );

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('friend-pseudo'),
                        controller: _pseudo,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _add(),
                        decoration: const InputDecoration(
                          labelText: 'Ajouter un ami par son pseudo',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: filledStyle(MedColors.mid, height: 44).copyWith(
                        minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
                      ),
                      onPressed: _busy ? null : _add,
                      child: const Text('Ajouter'),
                    ),
                  ],
                ),
                if (snap.hasError)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: Text(
                      'Impossible de charger vos amis.',
                      style: TextStyle(color: MedColors.red),
                    ),
                  ),
                if (received.isNotEmpty) ...[
                  _section('Demandes reçues'),
                  for (final f in received)
                    Card(
                      color: MedColors.leaderBg,
                      child: ListTile(
                        title: Text(f.otherPseudo),
                        subtitle: const Text('veut devenir votre ami'),
                        trailing: Wrap(
                          spacing: 4,
                          children: [
                            IconButton(
                              tooltip: 'Refuser',
                              icon: const Icon(
                                Icons.close,
                                color: MedColors.red,
                              ),
                              onPressed: _busy
                                  ? null
                                  : () => _do(
                                      () => social.removeFriendship(f.id),
                                    ),
                            ),
                            IconButton(
                              tooltip: 'Accepter',
                              icon: const Icon(
                                Icons.check,
                                color: MedColors.green,
                              ),
                              onPressed: _busy
                                  ? null
                                  : () => _do(
                                      () => social.acceptFriendRequest(f.id),
                                      success:
                                          '${f.otherPseudo} fait partie de vos amis.',
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
                _section('Mes amis'),
                if (friends.isEmpty)
                  const Text(
                    'Pas encore d’amis. Ajoutez-en un avec son pseudo.',
                    style: TextStyle(color: MedColors.textMuted),
                  ),
                for (final f in friends)
                  Card(
                    color: MedColors.card,
                    child: ListTile(
                      title: Text(f.otherPseudo),
                      onLongPress: () => _confirmRemove(f),
                      trailing: Wrap(
                        spacing: 4,
                        children: [
                          FilledButton(
                            style:
                                filledStyle(
                                  MedColors.dark,
                                  fg: MedColors.gold,
                                  height: 36,
                                ).copyWith(
                                  minimumSize: const WidgetStatePropertyAll(
                                    Size(0, 36),
                                  ),
                                ),
                            onPressed: _busy ? null : () => _challenge(f),
                            child: const Text('Défier'),
                          ),
                          IconButton(
                            tooltip: 'Retirer de mes amis',
                            icon: const Icon(Icons.person_remove_outlined),
                            onPressed: _busy ? null : () => _confirmRemove(f),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (sent.isNotEmpty) ...[
                  _section('Demandes envoyées'),
                  for (final f in sent)
                    ListTile(
                      title: Text(f.otherPseudo),
                      subtitle: const Text('en attente de réponse'),
                      trailing: TextButton(
                        onPressed: _busy
                            ? null
                            : () => _do(() => social.removeFriendship(f.id)),
                        child: const Text('Annuler'),
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 6),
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
