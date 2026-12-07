import 'package:flutter/foundation.dart';

/// Id of the online game currently displayed on screen, or null.
/// Set by OnlineGameScreen; read by the notification layer to stay silent
/// for the game the player is already looking at.
final ValueNotifier<String?> activeGameId = ValueNotifier<String?>(null);
