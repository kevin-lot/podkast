/// The bar at the top of the first screen of each app.
library;

import 'package:material_ui/material_ui.dart';

import 'layout.dart';

/// The logo, which opens the settings, then [title] and [actions]. It is
/// lower in landscape: [logo] gives the logo at the size of the bar.
AppBar homeBar(
  BuildContext context, {
  required Widget Function(double size) logo,
  required VoidCallback onSettings,
  required Widget title,
  List<Widget>? actions,
}) {
  final low = isLandscape(context);
  return AppBar(
    actions: actions,
    leading: IconButton(
      icon: logo(low ? 24 : 32),
      onPressed: onSettings,
      tooltip: 'Settings',
    ),
    title: title,
    titleSpacing: 4,
    titleTextStyle: TextTheme.of(context).titleMedium,
    toolbarHeight: low ? 48 : kToolbarHeight,
  );
}
