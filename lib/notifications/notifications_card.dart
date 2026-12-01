import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'push_service.dart';

/// Sur le web : propose d'activer les notifications d'un clic (les
/// navigateurs refusent une demande automatique).
class NotificationsCard extends StatefulWidget {
  const NotificationsCard({super.key});

  @override
  State<NotificationsCard> createState() => _NotificationsCardState();
}

class _NotificationsCardState extends State<NotificationsCard> {
  late final Future<bool> _needed =
      pushService?.needsUserPermission() ?? Future.value(false);
  bool _hidden = false;

  Future<void> _enable() async {
    final ok = await pushService?.enableFromUserGesture() ?? false;
    if (!mounted) return;
    setState(() => _hidden = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? 'Notifications activées sur cet appareil.' : 'Notifications refusées. Vous pourrez les autoriser dans les réglages du navigateur.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _needed,
      builder: (context, snap) {
        if (snap.data != true || _hidden) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            color: MedColors.leaderBg,
            child: ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: const Text('Être prévenu quand c’est à vous de jouer'),
              trailing: TextButton(
                onPressed: _enable,
                child: const Text('Activer'),
              ),
            ),
          ),
        );
      },
    );
  }
}
