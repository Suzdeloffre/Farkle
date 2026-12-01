import 'dart:async';

import 'package:farkle/social/social_service.dart';

/// Amis et invitations en mémoire, vus par le joueur [me].
class FakeSocialService implements SocialService {
  FakeSocialService({this.me = 'me', Map<String, String>? players})
    : players = players ?? {};

  final String me;

  /// uid → pseudo des joueurs existants.
  final Map<String, String> players;

  final Map<String, ({String requester, bool accepted})> links = {};
  final Map<String, Invite> invites = {};
  final _changes = StreamController<void>.broadcast();
  var _nextId = 0;

  void notify() => _changes.add(null);

  /// Valeur actuelle puis chaque changement (abonnement immédiat, pour ne
  /// manquer aucun changement).
  Stream<T> _watch<T>(T Function() read) {
    StreamSubscription<void>? sub;
    late final StreamController<T> c;
    c = StreamController<T>(
      onListen: () {
        c.add(read());
        sub = _changes.stream.listen((_) => c.add(read()));
      },
      onCancel: () => sub?.cancel(),
    );
    return c.stream;
  }

  String _other(String id) => id.split('_').firstWhere((u) => u != me);

  @override
  Stream<List<Friendship>> friendships() => _watch(
    () => [
      for (final e in links.entries)
        Friendship(
          id: e.key,
          otherUid: _other(e.key),
          otherPseudo: players[_other(e.key)]!,
          status: e.value.accepted
              ? FriendshipStatus.accepted
              : FriendshipStatus.pending,
          sentByMe: e.value.requester == me,
        ),
    ],
  );

  /// Simule une demande reçue d'un autre joueur.
  void receiveFriendRequest(String from) {
    links[pairId(me, from)] = (requester: from, accepted: false);
    notify();
  }

  @override
  Future<void> sendFriendRequest(String pseudo) async {
    final other = players.entries
        .where((e) => e.value.toLowerCase() == pseudo.toLowerCase())
        .map((e) => e.key)
        .firstOrNull;
    if (other == null) {
      throw const SocialException('Aucun joueur ne porte ce pseudo.');
    }
    links[pairId(me, other)] = (requester: me, accepted: false);
    notify();
  }

  @override
  Future<void> acceptFriendRequest(String id) async {
    links[id] = (requester: links[id]!.requester, accepted: true);
    notify();
  }

  @override
  Future<void> removeFriendship(String id) async {
    links.remove(id);
    notify();
  }

  @override
  Stream<List<Invite>> pendingInvites() => _watch(
    () =>
        invites.values.where((i) => i.status == InviteStatus.pending).toList(),
  );

  Invite _invite(String from, String to, bool didactic) => Invite(
    id: 'inv${_nextId++}',
    fromUid: from,
    toUid: to,
    otherPseudo: players[from == me ? to : from]!,
    fromDidactic: didactic,
    status: InviteStatus.pending,
    expiresAt: DateTime.now().add(inviteLifetime),
    sentByMe: from == me,
  );

  /// Simule une invitation reçue.
  void receiveInvite(String from, {required bool didactic}) {
    final i = _invite(from, me, didactic);
    invites[i.id] = i;
    notify();
  }

  @override
  Future<void> sendInvite(String friendUid, {required bool didactic}) async {
    final i = _invite(me, friendUid, didactic);
    invites[i.id] = i;
    notify();
  }

  void _set(String id, InviteStatus status, {bool? toDidactic}) {
    final i = invites[id]!;
    invites[id] = Invite(
      id: i.id,
      fromUid: i.fromUid,
      toUid: i.toUid,
      otherPseudo: i.otherPseudo,
      fromDidactic: i.fromDidactic,
      toDidactic: toDidactic,
      status: status,
      expiresAt: i.expiresAt,
      sentByMe: i.sentByMe,
    );
    notify();
  }

  @override
  Future<void> acceptInvite(String id, {required bool didactic}) async =>
      _set(id, InviteStatus.accepted, toDidactic: didactic);

  @override
  Future<void> declineInvite(String id) async =>
      _set(id, InviteStatus.declined);

  @override
  Future<void> cancelInvite(String id) async =>
      _set(id, InviteStatus.cancelled);
}
