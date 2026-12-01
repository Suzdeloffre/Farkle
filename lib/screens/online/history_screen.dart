import 'package:material_ui/material_ui.dart';

import '../../online/online_scope.dart';
import '../../online/online_service.dart';
import '../../theme/app_theme.dart';
import '../game_screen.dart' show ModeBadge;

/// Historique des parties en ligne : résultat et points, sans le détail des
/// tours.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late final Stream<List<HistoryEntry>> _stream = OnlineScope.of(context)
      .history();

  static String _date(DateTime? d) {
    if (d == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: MedColors.dark,
        foregroundColor: MedColors.gold,
        title: const Text('Historique'),
      ),
      body: SafeArea(
        child: StreamBuilder<List<HistoryEntry>>(
          stream: _stream,
          builder: (context, snap) {
            if (snap.hasError) {
              return const Center(
                child: Text('Impossible de charger l’historique.'),
              );
            }
            final entries = snap.data;
            if (entries == null) {
              return const Center(child: CircularProgressIndicator());
            }
            final wins = entries.where((e) => e.won).length;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  color: MedColors.dark,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      entries.isEmpty
                          ? 'Aucune partie terminée pour l’instant.'
                          : '$wins victoire${wins > 1 ? 's' : ''} sur ${entries.length} partie${entries.length > 1 ? 's' : ''}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: MedColors.gold,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                for (final e in entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Card(
                      color: e.won ? MedColors.winnerBg : MedColors.card,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${e.won ? 'Victoire' : 'Défaite'} contre ${e.opponentPseudo}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: MedColors.dark,
                                    ),
                                  ),
                                  Text(
                                    [
                                      _date(e.finishedAt),
                                      if (e.timeout)
                                        'délai de 24 h dépassé'
                                      else if (e.abandoned)
                                        'abandon',
                                    ].where((s) => s.isNotEmpty).join(' · '),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: MedColors.textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 6,
                                    children: [
                                      ModeBadge(
                                        didactic: e.myDidactic,
                                        onDark: false,
                                      ),
                                      Text(
                                        'vs',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: MedColors.textMuted,
                                        ),
                                      ),
                                      ModeBadge(
                                        didactic: e.opponentDidactic,
                                        onDark: false,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '${e.myScore} – ${e.opponentScore}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: MedColors.dark,
                              ),
                            ),
                          ],
                        ),
                      ),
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
