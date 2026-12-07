import 'dart:async';

import 'package:farkle/chat/chat_service.dart';

/// In-memory chat for widget tests: nothing is encrypted here (the crypto is
/// tested separately in chat_test.dart).
class FakeChatService implements ChatService {
  final Map<String, List<ChatMessage>> _byGame = {};
  final _changes = StreamController<String>.broadcast();
  final List<String> registered = [];
  final List<String> markedSeen = [];
  bool failSend = false;
  int _n = 0;

  /// Simulates a message from another player.
  void receive(
    String gameId, {
    required String from,
    String? text,
    List<String>? seenBy,
  }) {
    _byGame
        .putIfAbsent(gameId, () => [])
        .add(
          ChatMessage(
            id: 'm${_n++}',
            from: from,
            sentAt: DateTime.now(),
            text: text,
            seenBy: seenBy ?? [from],
          ),
        );
    _changes.add(gameId);
  }

  /// Simulates `uid` seeing the message [id].
  void see(String gameId, String id, String uid) {
    final list = _byGame[gameId]!;
    final i = list.indexWhere((m) => m.id == id);
    final m = list[i];
    list[i] = ChatMessage(
      id: m.id,
      from: m.from,
      sentAt: m.sentAt,
      text: m.text,
      seenBy: [...m.seenBy, uid],
    );
    _changes.add(gameId);
  }

  List<ChatMessage> of(String gameId) => _byGame[gameId] ?? const [];

  @override
  Future<void> registerDevice(String uid) async => registered.add(uid);

  @override
  Stream<List<ChatMessage>> messages(String gameId) async* {
    yield List.of(of(gameId));
    await for (final g in _changes.stream) {
      if (g == gameId) yield List.of(of(gameId));
    }
  }

  @override
  Future<void> send({
    required String gameId,
    required String me,
    required List<String> players,
    required String text,
  }) async {
    if (failSend) throw StateError('refused');
    receive(gameId, from: me, text: text);
  }

  @override
  Future<void> markSeen({
    required String gameId,
    required String me,
    required List<String> messageIds,
  }) async {
    for (final id in messageIds) {
      markedSeen.add(id);
      see(gameId, id, me);
    }
  }
}
