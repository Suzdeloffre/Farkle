import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart' show MaxLengthEnforcement;
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'chat_service.dart';

/// Text shown for a message this device cannot decrypt.
const chatUnreadableText = 'Message illisible sur cet appareil';

/// Chat panel of a game: message list, ticks and input field. Opening it (and
/// every message that arrives while it is open) marks messages as seen.
class ChatPanel extends StatefulWidget {
  const ChatPanel({
    super.key,
    required this.messages,
    required this.me,
    required this.others,
    required this.nameOf,
    required this.onSend,
    required this.onSeen,
    this.canSend = true,
    this.notices,
  });

  /// Lines shown under the messages, such as "X left the game".
  final ValueListenable<List<String>>? notices;

  final ValueListenable<List<ChatMessage>> messages;
  final String me;

  /// Other players whose "seen" is needed for the double tick.
  final List<String> others;
  final String Function(String uid) nameOf;
  final Future<void> Function(String text) onSend;
  final void Function(List<String> ids) onSeen;
  final bool canSend;

  @override
  State<ChatPanel> createState() => _ChatPanelState();
}

class _ChatPanelState extends State<ChatPanel> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  final _requested = <String>{};
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.messages.addListener(_onMessages);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onMessages());
  }

  @override
  void dispose() {
    widget.messages.removeListener(_onMessages);
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onMessages() {
    if (!mounted) return;
    final ids = [
      for (final m in widget.messages.value)
        if (m.from != widget.me &&
            !m.seenBy.contains(widget.me) &&
            _requested.add(m.id))
          m.id,
    ];
    if (ids.isNotEmpty) widget.onSeen(ids);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.onSend(text);
      _controller.clear();
    } on Object {
      _error = 'Envoi impossible (la partie est peut-être terminée).';
    }
    if (!mounted) return;
    setState(() => _sending = false);
    // Keep the cursor in the field to write the next message right away.
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.6,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'Chat de la partie',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'Messages chiffrés de bout en bout, effacés peu après la '
                  'fin de la partie.',
                  style: TextStyle(fontSize: 12, color: MedColors.textMuted),
                ),
              ),
              Expanded(
                child: ValueListenableBuilder<List<ChatMessage>>(
                  valueListenable: widget.messages,
                  builder: (context, list, _) {
                    final notices = widget.notices;
                    final messages = list.isEmpty
                        ? const Center(child: Text('Aucun message.'))
                        : ListView.builder(
                            controller: _scroll,
                            padding: const EdgeInsets.all(12),
                            itemCount: list.length,
                            itemBuilder: (_, i) => _bubble(list[i]),
                          );
                    if (notices == null) return messages;
                    return Column(
                      children: [
                        Expanded(child: messages),
                        ValueListenableBuilder<List<String>>(
                          valueListenable: notices,
                          builder: (_, lines, _) => Column(
                            children: [
                              for (final line in lines)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    line,
                                    key: const ValueKey('chat-notice'),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontStyle: FontStyle.italic,
                                      color: MedColors.textMuted,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              if (_error != null)
                Text(_error!, style: const TextStyle(color: Colors.red)),
              if (widget.canSend)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('chat-input'),
                          controller: _controller,
                          focusNode: _focus,
                          maxLength: chatMaxLength,
                          maxLengthEnforcement: MaxLengthEnforcement.enforced,
                          minLines: 1,
                          maxLines: 3,
                          textInputAction: TextInputAction.send,
                          // Sending with the keyboard key keeps the focus.
                          onEditingComplete: () {},
                          onSubmitted: (_) => _send(),
                          decoration: const InputDecoration(
                            hintText: 'Votre message',
                            counterText: '',
                          ),
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('chat-send'),
                        tooltip: 'Envoyer',
                        onPressed: _sending ? null : _send,
                        icon: const Icon(Icons.send),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bubble(ChatMessage m) {
    final mine = m.from == widget.me;
    final allSeen = widget.others.every(m.seenBy.contains);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        key: ValueKey('chat-msg-${m.id}'),
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        constraints: const BoxConstraints(maxWidth: 280),
        decoration: BoxDecoration(
          color: mine ? MedColors.gold.withValues(alpha: 0.35) : Colors.white70,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!mine)
              Text(
                widget.nameOf(m.from),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            Text(
              m.text ?? chatUnreadableText,
              style: TextStyle(
                fontStyle: m.readable ? FontStyle.normal : FontStyle.italic,
              ),
            ),
            if (mine)
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  allSeen ? '✓✓' : '✓',
                  key: ValueKey('chat-tick-${m.id}'),
                  style: TextStyle(
                    fontSize: 12,
                    color: allSeen ? Colors.blue : MedColors.textMuted,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
