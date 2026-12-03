import 'package:material_ui/material_ui.dart';

import '../../online/online_scope.dart';
import '../../online/online_service.dart';
import '../../social/social_scope.dart';
import '../../social/social_service.dart';
import '../../theme/app_theme.dart';
import '../online/table_screen.dart';

/// Nombre maximum d'invités (6 joueurs avec l'hôte).
const maxGroupInvitees = 5;

/// « Partie à plusieurs » : on cherche parmi ses amis, on les ajoute en
/// pastilles (5 au plus), on choisit son mode, puis on invite. On devient
/// l'hôte du salon. Les amis n'ont pas besoin d'être amis entre eux.
class GroupInviteScreen extends StatefulWidget {
  const GroupInviteScreen({super.key, required this.me});

  final String me;

  @override
  State<GroupInviteScreen> createState() => _GroupInviteScreenState();
}

class _GroupInviteScreenState extends State<GroupInviteScreen> {
  final _search = TextEditingController();
  late final Stream<List<Friendship>> _friends = SocialScope.of(context)
      .friendships();
  final Map<String, String> _chosen = {}; // uid → pseudo, dans l'ordre d'ajout
  bool _didactic = true;
  bool _busy = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _invite() async {
    final online = OnlineScope.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final tableId = await online.createTable(
        invitees: _chosen.keys.toList(),
        didactic: _didactic,
      );
      if (!mounted) return;
      await navigator.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => TableScreen(tableId: tableId, me: widget.me),
        ),
      );
    } on OnlineMoveException catch (e) {
      final text = switch (e.code) {
        'not-friend' => 'Vous ne pouvez inviter que vos amis.',
        'too-many' => 'Cinq invités au plus.',
        _ => 'Impossible de créer le salon, réessayez.',
      };
      messenger.showSnackBar(
        SnackBar(content: Text(text), backgroundColor: MedColors.red),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: MedColors.dark,
        foregroundColor: MedColors.gold,
        title: const Text('Partie à plusieurs'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const ValueKey('friend-search'),
                controller: _search,
                decoration: const InputDecoration(
                  labelText: 'Chercher parmi mes amis',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              Text(
                'Invités : ${_chosen.length} / $maxGroupInvitees',
                style: const TextStyle(color: MedColors.textMuted),
              ),
              Wrap(
                spacing: 6,
                children: [
                  for (final e in _chosen.entries)
                    InputChip(
                      key: ValueKey('chip-${e.key}'),
                      label: Text(e.value),
                      onDeleted: () => setState(() => _chosen.remove(e.key)),
                    ),
                ],
              ),
              Expanded(
                child: StreamBuilder<List<Friendship>>(
                  stream: _friends,
                  builder: (context, snap) {
                    final query = _search.text.trim().toLowerCase();
                    final friends = [
                      for (final f in snap.data ?? const <Friendship>[])
                        if (f.status == FriendshipStatus.accepted &&
                            !_chosen.containsKey(f.otherUid) &&
                            f.otherPseudo.toLowerCase().contains(query))
                          f,
                    ];
                    if (friends.isEmpty) {
                      return const Center(
                        child: Text(
                          'Aucun ami à ajouter.',
                          style: TextStyle(color: MedColors.textMuted),
                        ),
                      );
                    }
                    final full = _chosen.length >= maxGroupInvitees;
                    return ListView(
                      children: [
                        for (final f in friends)
                          ListTile(
                            key: ValueKey('friend-${f.otherUid}'),
                            title: Text(f.otherPseudo),
                            trailing: const Icon(Icons.add_circle_outline),
                            enabled: !full,
                            onTap: () => setState(
                              () => _chosen[f.otherUid] = f.otherPseudo,
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              const Text(
                'Mon mode (visible par tous les joueurs)',
                style: TextStyle(fontSize: 12, color: MedColors.textMuted),
              ),
              const SizedBox(height: 4),
              SegmentedButton<bool>(
                key: const ValueKey('group-mode'),
                segments: const [
                  ButtonSegment(value: true, label: Text('Avec aide')),
                  ButtonSegment(value: false, label: Text('Strict')),
                ],
                selected: {_didactic},
                onSelectionChanged: (v) => setState(() => _didactic = v.first),
              ),
              const SizedBox(height: 12),
              FilledButton(
                style: filledStyle(MedColors.dark, fg: MedColors.gold),
                onPressed: _busy || _chosen.isEmpty ? null : _invite,
                child: const Text('Inviter'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
