/// Maximum length of a chat message, in characters.
const chatMaxLength = 300;

/// A decrypted chat message.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.from,
    required this.sentAt,
    required this.text,
    required this.seenBy,
  });

  final String id;
  final String from;
  final DateTime sentAt;

  /// Null when this device cannot read the message.
  final String? text;

  final List<String> seenBy;

  bool get readable => text != null;
}

/// End-to-end encrypted chat of an online game.
abstract class ChatService {
  /// Publishes this device's public key for [uid] (called at sign-in).
  Future<void> registerDevice(String uid);

  /// Messages of a game, oldest first, already decrypted.
  Stream<List<ChatMessage>> messages(String gameId);

  /// Sends [text] (at most [chatMaxLength] characters) to all [players].
  Future<void> send({
    required String gameId,
    required String me,
    required List<String> players,
    required String text,
  });

  /// Adds [me] to `seenBy` of the given messages.
  Future<void> markSeen({
    required String gameId,
    required String me,
    required List<String> messageIds,
  });
}
