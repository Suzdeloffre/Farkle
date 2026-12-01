import 'package:material_ui/material_ui.dart';

import 'online_service.dart';

/// Rend le service des parties en ligne accessible aux écrans.
class OnlineScope extends InheritedWidget {
  const OnlineScope({super.key, required this.service, required super.child});

  final OnlineService service;

  static OnlineService of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<OnlineScope>();
    assert(scope != null, 'OnlineScope manquant au-dessus de ce widget');
    return scope!.service;
  }

  @override
  bool updateShouldNotify(OnlineScope oldWidget) =>
      oldWidget.service != service;
}
