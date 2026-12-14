import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../account/account_scope.dart';

/// Version shown to the player (format x.xx). Bump it with each release and
/// put the new entries at the top of [releaseNotes].
const appDisplayVersion = '1.02';

/// Changes of the current version, written for players (French).
const releaseNotes = <String>[
  'Nouveau bouton « Scores » à côté de « Règles » : les totaux et le détail '
      'des derniers tours (dés lancés, dés gardés, points), pour voir ce qu’a '
      'fait l’autre joueur pendant votre absence.',
  'En local, plus de tableau des scores entre les tours : le jeu enchaîne.',
  'Bust : l’encart ne montre que les dés relancés qui ont fait perdre le tour.',
  'Henris le fou du roi choisit ses dés un par un : on voit chaque choix.',
  'Chat : en fin de partie, on sait si l’autre joueur est encore là ; le '
      'curseur reste dans le champ après l’envoi.',
  'Un seul écran de chargement, avec des messages de taverne au hasard.',
];

/// Remembers the last version whose notes the player has closed.
abstract class WhatsNewStore {
  Future<String?> lastSeenVersion();
  Future<void> markSeen(String version);
}

class PrefsWhatsNewStore implements WhatsNewStore {
  const PrefsWhatsNewStore();
  static const _key = 'whats_new_seen_version';

  @override
  Future<String?> lastSeenVersion() async =>
      (await SharedPreferences.getInstance()).getString(_key);

  @override
  Future<void> markSeen(String version) async =>
      (await SharedPreferences.getInstance()).setString(_key, version);
}

/// In-memory store, for tests.
class MemoryWhatsNewStore implements WhatsNewStore {
  MemoryWhatsNewStore([this.value]);
  String? value;

  @override
  Future<String?> lastSeenVersion() async => value;

  @override
  Future<void> markSeen(String version) async => value = version;
}

/// Decides whether to show the notes.
/// - already closed for this version: no;
/// - an older version was seen: yes;
/// - nothing stored: yes only for an existing player (signed in), so that a
///   brand-new player is not greeted with a change list.
bool shouldShowWhatsNew({
  required String? lastSeen,
  required bool signedIn,
  String current = appDisplayVersion,
}) {
  if (lastSeen == current) return false;
  if (lastSeen != null) return true;
  return signedIn;
}

/// Shows the « Nouveautés » dialog once per version, after the first frame.
class WhatsNewGate extends StatefulWidget {
  const WhatsNewGate({super.key, required this.store, required this.child});

  final WhatsNewStore? store;
  final Widget child;

  @override
  State<WhatsNewGate> createState() => _WhatsNewGateState();
}

class _WhatsNewGateState extends State<WhatsNewGate> {
  bool _checked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_checked || widget.store == null) return;
    _checked = true;
    unawaited(_check(widget.store!));
  }

  Future<void> _check(WhatsNewStore store) async {
    final accounts = AccountScope.of(context);
    final lastSeen = await store.lastSeenVersion();
    if (lastSeen == appDisplayVersion) return;
    // Auth state is restored asynchronously at start-up.
    final user =
        accounts.currentUser ??
        await accounts.userChanges().first.timeout(
          const Duration(seconds: 5),
          onTimeout: () => null,
        );
    final show = shouldShowWhatsNew(lastSeen: lastSeen, signedIn: user != null);
    if (!show) {
      await store.markSeen(appDisplayVersion);
      return;
    }
    if (!mounted) return;
    await showWhatsNewDialog(context);
    await store.markSeen(appDisplayVersion);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The dialog itself: version, list of changes, then « ✓ Fermer ».
Future<void> showWhatsNewDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      key: const Key('whats-new'),
      title: const Text('Nouveautés de la version $appDisplayVersion'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final note in releaseNotes)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('•  '),
                    Expanded(child: Text(note)),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        FilledButton.icon(
          key: const Key('whats-new-close'),
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.check),
          label: const Text('Fermer'),
        ),
      ],
    ),
  );
}
