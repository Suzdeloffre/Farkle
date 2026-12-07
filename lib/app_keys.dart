import 'package:material_ui/material_ui.dart';

/// Global navigator: lets services (notifications) open a screen or show an
/// overlay banner without a BuildContext.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();
