import 'dart:async';
import 'dart:js_interop';

@JS('navigator.serviceWorker')
external _ServiceWorkerContainer? get _container;

extension type _ServiceWorkerContainer._(JSObject _) implements JSObject {
  external void addEventListener(String type, JSFunction listener);
}

extension type _Message._(JSObject _) implements JSObject {
  external JSAny? get data;
}

extension type _Payload._(JSObject _) implements JSObject {
  external JSString? get type;
  external JSObject? get data;
}

extension type _Fields._(JSObject _) implements JSObject {
  external JSString? get screen;
  external JSString? get gameId;
  external JSString? get tableId;
}

Stream<Map<String, dynamic>> serviceWorkerClicks() {
  final controller = StreamController<Map<String, dynamic>>.broadcast();
  final container = _container;
  if (container == null) return controller.stream;
  container.addEventListener(
    'message',
    ((_Message e) {
      final raw = e.data;
      if (raw == null || !raw.isA<JSObject>()) return;
      final p = (raw as JSObject) as _Payload;
      if (p.type?.toDart != 'farkle-notification-click' || p.data == null) return;
      final f = p.data! as _Fields;
      controller.add({
        'screen': f.screen?.toDart,
        'gameId': f.gameId?.toDart,
        'tableId': f.tableId?.toDart,
      });
    }).toJS,
  );
  return controller.stream;
}

Uri launchUri() => Uri.base;
