import 'sw_bridge_stub.dart' if (dart.library.js_interop) 'sw_bridge_web.dart' as impl;

/// Web only: notification clicks forwarded by the service worker to an
/// already open page (`{screen, gameId, tableId}` maps).
Stream<Map<String, dynamic>> serviceWorkerClicks() => impl.serviceWorkerClicks();

/// Web only: URL the page was opened with (`/?screen=game&id=…`).
Uri launchUri() => impl.launchUri();
