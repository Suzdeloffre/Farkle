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
  late final Future<bool> _blocked =
      pushService?.isBlocked() ?? Future.value(false);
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
        if (_hidden) return const SizedBox.shrink();
        if (snap.data != true) {
          return FutureBuilder<bool>(
            future: _blocked,
            builder: (context, b) => b.data != true
                ? const SizedBox.shrink()
                : const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Card(
                      color: MedColors.leaderBg,
                      child: ListTile(
                        leading: Icon(Icons.notifications_off_outlined),
                        title: Text('Notifications bloquées'),
                        subtitle: Text(
                          'Autorisez-les dans les réglages du site (cadenas du navigateur, ou réglages Android de l’appli) pour être prévenu.',
                        ),
                      ),
                    ),
                  ),
          );
        }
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
