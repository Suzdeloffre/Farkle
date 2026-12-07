import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import '../account/account_scope.dart';
import 'chat_service.dart';
import 'firebase_chat_service.dart';

/// Makes the chat service available to screens (null: chat unavailable).
class ChatScope extends InheritedWidget {
  const ChatScope({super.key, required this.service, required super.child});

  final ChatService? service;

  static ChatService? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ChatScope>()?.service;

  @override
  bool updateShouldNotify(ChatScope oldWidget) => oldWidget.service != service;
}

/// Creates the chat service and publishes this device's key at each sign-in.
/// Must sit under AccountScope. Without [service], uses Firebase when it is
/// initialised, otherwise the chat is simply unavailable (widget tests).
class ChatHost extends StatefulWidget {
  const ChatHost({super.key, this.service, required this.child});

  final ChatService? service;
  final Widget child;

  @override
  State<ChatHost> createState() => _ChatHostState();
}

class _ChatHostState extends State<ChatHost> {
  ChatService? _service;
  StreamSubscription<dynamic>? _sub;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final accounts = AccountScope.of(context);
    _service =
        widget.service ??
        (Firebase.apps.isEmpty ? null : FirebaseChatService());
    final service = _service;
    if (service == null) return;
    _sub = accounts.userChanges().listen((user) {
      if (user != null) {
        unawaited(service.registerDevice(user.uid).catchError((Object _) {}));
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ChatScope(service: _service, child: widget.child);
}
