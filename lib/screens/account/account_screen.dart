import 'package:material_ui/material_ui.dart';

import '../../account/account_scope.dart';
import '../../account/account_service.dart';
import '../../theme/app_theme.dart';
import 'pseudo_screen.dart';

/// Compte : pseudo, email, déconnexion et suppression du compte.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  Future<void> _confirmDelete(BuildContext context) async {
    final service = AccountScope.of(context);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer mon compte ?'),
        content: const Text(
          'Votre pseudo et votre profil seront supprimés définitivement.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'Supprimer',
              style: TextStyle(color: MedColors.red),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await service.deleteAccount();
      navigator.pop();
    } on AccountException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = AccountScope.of(context);
    final user = service.currentUser;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: MedColors.dark,
        foregroundColor: MedColors.gold,
        title: const Text('Mon compte'),
      ),
      body: SafeArea(
        child: user == null
            ? const Center(child: Text('Vous n’êtes pas connecté.'))
            : StreamBuilder<Profile?>(
                stream: service.profile(user.uid),
                builder: (context, snap) {
                  final pseudo = snap.data?.pseudo;
                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      ListTile(
                        title: const Text('Pseudo'),
                        subtitle: Text(pseudo ?? '—'),
                        trailing: const Icon(Icons.edit),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PseudoScreen(current: pseudo),
                          ),
                        ),
                      ),
                      ListTile(
                        title: const Text('Email (privé)'),
                        subtitle: Text(user.email ?? '—'),
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        style: filledStyle(MedColors.mid, height: 48),
                        onPressed: () async {
                          await service.signOut();
                          if (context.mounted) Navigator.of(context).pop();
                        },
                        child: const Text('Se déconnecter'),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => _confirmDelete(context),
                        child: const Text(
                          'Supprimer mon compte',
                          style: TextStyle(color: MedColors.red),
                        ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }
}
