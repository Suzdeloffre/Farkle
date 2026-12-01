import 'package:material_ui/material_ui.dart';

import 'account_service.dart';

/// Rend le service de comptes accessible à tous les écrans.
class AccountScope extends InheritedWidget {
  const AccountScope({super.key, required this.service, required super.child});

  final AccountService service;

  static AccountService of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AccountScope>();
    assert(scope != null, 'AccountScope manquant au-dessus de ce widget');
    return scope!.service;
  }

  @override
  bool updateShouldNotify(AccountScope oldWidget) =>
      oldWidget.service != service;
}
