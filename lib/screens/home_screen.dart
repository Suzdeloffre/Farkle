import 'package:farkle_rules/farkle_rules.dart';
import 'package:material_ui/material_ui.dart';

import '../account/account_scope.dart';
import '../install/install_card.dart';
import '../notifications/notifications_card.dart';
import '../account/account_service.dart';
import '../theme/app_theme.dart';
import 'account/account_screen.dart';
import 'account/auth_screen.dart';
import 'account/pseudo_screen.dart';
import '../online/online_scope.dart';
import '../online/online_service.dart';
import '../social/social_scope.dart';
import '../social/social_service.dart';
import 'online/history_screen.dart';
import 'online/online_game_screen.dart';
import 'rules_screen.dart';
import 'social/friends_screen.dart';
import 'social/invites_screen.dart';
import 'setup_screen.dart';

/// Accueil : partie locale (sans compte) ou espace en ligne (avec compte).
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.rollDie});

  final DieRoller? rollDie;

  @override
  Widget build(BuildContext context) {
    final accounts = AccountScope.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const SizedBox(height: 24),
            const Center(
              child: Text(
                'Farkle',
                style: TextStyle(
                  fontSize: 44,
                  fontWeight: FontWeight.bold,
                  color: MedColors.dark,
                  letterSpacing: 3,
                ),
              ),
            ),
            const Center(
              child: Text(
                'Premier à $targetScore points',
                style: TextStyle(fontSize: 15, color: MedColors.textMuted),
              ),
            ),
            const SizedBox(height: 28),
            const InstallCard(),
            FilledButton(
              style: filledStyle(MedColors.dark, fg: MedColors.gold),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SetupScreen(rollDie: rollDie),
                ),
              ),
              child: const Text('Partie locale'),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 4, bottom: 20),
              child: Text(
                'À plusieurs, sur cet appareil. Sans compte.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: MedColors.textMuted),
              ),
            ),
            StreamBuilder<AccountUser?>(
              stream: accounts.userChanges(),
              initialData: accounts.currentUser,
              builder: (context, snap) {
                final user = snap.data;
                return user == null
                    ? _signedOutCard(context)
                    : _OnlineCard(user: user, service: accounts);
              },
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => RulesScreen.open(context),
              child: const Text(
                'Lire les règles',
                style: TextStyle(color: MedColors.mid),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _signedOutCard(BuildContext context) => Card(
    color: MedColors.card,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Jouer en ligne',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: MedColors.dark,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Créez un compte pour défier vos amis et garder '
            "l'historique de vos parties.",
            style: TextStyle(fontSize: 13, color: MedColors.mid),
          ),
          const SizedBox(height: 12),
          FilledButton(
            style: filledStyle(MedColors.mid, height: 48),
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => const AuthScreen())),
            child: const Text('Se connecter ou créer un compte'),
          ),
        ],
      ),
    ),
  );
}

class _OnlineCard extends StatefulWidget {
  const _OnlineCard({required this.user, required this.service});

  final AccountUser user;
  final AccountService service;

  @override
  State<_OnlineCard> createState() => _OnlineCardState();
}

class _OnlineCardState extends State<_OnlineCard> {
  // One stream per user, kept across rebuilds (no new subscription).
  late Stream<Profile?> _profile = widget.service.profile(widget.user.uid);

  @override
  void didUpdateWidget(_OnlineCard old) {
    super.didUpdateWidget(old);
    if (old.user.uid != widget.user.uid || old.service != widget.service) {
      _profile = widget.service.profile(widget.user.uid);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Profile?>(
      stream: _profile,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final profile = snap.data;
        return Card(
          color: MedColors.card,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Jouer en ligne',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: MedColors.dark,
                  ),
                ),
                const SizedBox(height: 4),
                if (profile == null) ...[
                  const Text(
                    'Il ne vous reste qu’à choisir votre pseudo.',
                    style: TextStyle(fontSize: 13, color: MedColors.mid),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: filledStyle(MedColors.green, height: 48),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const PseudoScreen(),
                      ),
                    ),
                    child: const Text('Choisir mon pseudo'),
                  ),
                ] else ...[
                  Text(
                    'Connecté en tant que ${profile.pseudo}',
                    style: const TextStyle(fontSize: 13, color: MedColors.mid),
                  ),
                  const SizedBox(height: 12),
                  const _SocialButtons(),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AccountScreen(),
                      ),
                    ),
                    child: const Text('Mon compte'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Accès aux amis et aux invitations, avec le nombre de demandes en attente.
class _SocialButtons extends StatefulWidget {
  const _SocialButtons();

  @override
  State<_SocialButtons> createState() => _SocialButtonsState();
}

class _SocialButtonsState extends State<_SocialButtons> {
  late final Stream<List<Friendship>> _friends = SocialScope.of(context)
      .friendships();
  late final Stream<List<Invite>> _invites = SocialScope.of(context)
      .pendingInvites();

  Widget _button(String label, int count, Widget screen) => Expanded(
    child: FilledButton(
      style: filledStyle(MedColors.mid, height: 48),
      onPressed: () =>
          Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => screen)),
      child: Badge(
        isLabelVisible: count > 0,
        label: Text('$count'),
        offset: const Offset(14, -8),
        child: Text(label),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Friendship>>(
      stream: _friends,
      builder: (context, friends) => StreamBuilder<List<Invite>>(
        stream: _invites,
        builder: (context, invites) {
          final requests = (friends.data ?? const <Friendship>[])
              .where((f) => f.status == FriendshipStatus.pending && !f.sentByMe)
              .length;
          final received = (invites.data ?? const <Invite>[])
              .where((i) => !i.sentByMe)
              .length;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _button('Amis', requests, const FriendsScreen()),
                  const SizedBox(width: 8),
                  _button('Invitations', received, const InvitesScreen()),
                ],
              ),
              const SizedBox(height: 8),
              const NotificationsCard(),
              const _ActiveGames(),
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const HistoryScreen(),
                  ),
                ),
                child: const Text('Historique de mes parties'),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Parties en ligne en cours, avec qui doit jouer.
///
/// L'écoute des parties n'existe que tant que l'accueil est l'écran visible :
/// dès qu'une partie (ou un autre écran) est ouvert par-dessus, on se
/// désabonne, et on se réabonne au retour.
class _ActiveGames extends StatefulWidget {
  const _ActiveGames();

  @override
  State<_ActiveGames> createState() => _ActiveGamesState();
}

class _ActiveGamesState extends State<_ActiveGames> {
  Stream<List<OnlineGame>>? _stream;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // `isCurrent` change quand une route est empilée ou retirée au-dessus.
    final visible = ModalRoute.of(context)?.isCurrent ?? true;
    if (!visible) {
      _stream = null;
    } else {
      _stream ??= OnlineScope.of(context).activeGames();
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = AccountScope.of(context).currentUser?.uid;
    return StreamBuilder<List<OnlineGame>>(
      stream: _stream,
      builder: (context, snap) {
        final games = snap.data ?? const <OnlineGame>[];
        if (me == null || games.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 4, bottom: 4),
              child: Text(
                'Parties en cours',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: MedColors.dark,
                ),
              ),
            ),
            for (final g in games)
              Card(
                color: g.current == me ? MedColors.leaderBg : MedColors.bg,
                child: ListTile(
                  dense: true,
                  title: Text(
                    g.isGroup
                        ? 'Partie à ${g.players.length} joueurs'
                        : 'Contre ${g.pseudos[g.opponentOf(me)]}',
                  ),
                  subtitle: Text(
                    '${g.isGroup ? '${g.scores[me]} pts' : '${g.scores[me]} – ${g.scores[g.opponentOf(me)]}'} · '
                    '${g.current == me ? 'à vous de jouer' : 'tour de ${g.pseudos[g.current]}'}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => OnlineGameScreen(gameId: g.id, me: me),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
