/// Content of a push notification, as sent by the Cloud Functions
/// (`data.screen`: game | invites | friends | table).
class NoticeData {
  const NoticeData({this.screen, this.gameId, this.tableId, this.title, this.body});

  final String? screen;
  final String? gameId;
  final String? tableId;
  final String? title;
  final String? body;

  factory NoticeData.fromMap(Map<String, dynamic> data, {String? title, String? body}) =>
      NoticeData(
        screen: data['screen'] as String?,
        gameId: data['gameId'] as String?,
        tableId: data['tableId'] as String?,
        title: title,
        body: body,
      );

  /// Parses `/?screen=game&id=…` (opened by a click on a web notification).
  static NoticeData? fromUri(Uri uri) {
    final screen = uri.queryParameters['screen'];
    if (screen == null) return null;
    final id = uri.queryParameters['id'];
    return NoticeData(
      screen: screen,
      gameId: screen == 'game' ? id : null,
      tableId: screen == 'table' ? id : null,
    );
  }

  /// True when the notification is about the game already on screen.
  bool isForGame(String? activeGame) =>
      activeGame != null && gameId != null && gameId == activeGame;
}

/// Whether a foreground message deserves an in-app banner: never for the
/// game the player is looking at.
bool shouldShowBanner(NoticeData notice, String? activeGame) =>
    !notice.isForGame(activeGame) && (notice.title?.isNotEmpty ?? false);
