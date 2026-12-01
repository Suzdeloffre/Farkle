import 'package:material_ui/material_ui.dart';

import 'social_service.dart';

/// Rend le service des amis et invitations accessible aux écrans.
class SocialScope extends InheritedWidget {
  const SocialScope({super.key, required this.service, required super.child});

  final SocialService service;

  static SocialService of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SocialScope>();
    assert(scope != null, 'SocialScope manquant au-dessus de ce widget');
    return scope!.service;
  }

  @override
  bool updateShouldNotify(SocialScope oldWidget) =>
      oldWidget.service != service;
}
