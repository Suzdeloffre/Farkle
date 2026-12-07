import 'dart:async';

/// One upstream subscription shared by every listener of the same data.
///
/// The upstream is opened on the first listener, closed when the last one
/// leaves (so a screen that is hidden costs nothing), and the last value is
/// replayed to late listeners. [stream] always returns the same object, so a
/// `StreamBuilder` rebuilt by its parent never resubscribes.
class SharedStream<T> {
  SharedStream(this._open);

  final Stream<T> Function() _open;
  final _listeners = <MultiStreamController<T>>{};
  StreamSubscription<T>? _sub;
  T? _last;
  bool _hasLast = false;

  /// Number of upstream subscriptions opened so far (used by tests).
  int opened = 0;

  late final Stream<T> stream = Stream<T>.multi((c) {
    if (_hasLast) c.add(_last as T);
    _listeners.add(c);
    if (_sub == null) {
      opened++;
      _sub = _open().listen(
        (v) {
          _last = v;
          _hasLast = true;
          for (final l in _listeners.toList()) {
            l.add(v);
          }
        },
        onError: (Object e, StackTrace s) {
          // The upstream is dead after an error: reopen on the next listener.
          final ls = _listeners.toList();
          _reset();
          for (final l in ls) {
            l.addError(e, s);
          }
        },
        onDone: _reset,
      );
    }
    c.onCancel = () {
      _listeners.remove(c);
      if (_listeners.isEmpty) _close();
    };
  }, isBroadcast: true);

  void _reset() {
    _sub = null;
    _last = null;
    _hasLast = false;
  }

  void _close() {
    final s = _sub;
    _reset();
    s?.cancel();
  }
}

/// A set of [SharedStream]s indexed by a key (kind of data + user or id).
class SharedStreams {
  final _streams = <String, SharedStream<Object?>>{};

  /// Same key, same stream object; [open] is called only to (re)open upstream.
  Stream<T> of<T>(String key, Stream<T> Function() open) {
    final s = _streams.putIfAbsent(
      key,
      () => SharedStream<T>(open) as SharedStream<Object?>,
    );
    return (s as SharedStream<T>).stream;
  }

  /// Upstream subscriptions opened so far, all keys together.
  int get opened => _streams.values.fold(0, (n, s) => n + s.opened);
}
