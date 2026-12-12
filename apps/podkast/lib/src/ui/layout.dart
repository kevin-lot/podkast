import 'package:material_ui/material_ui.dart';
import 'package:shared_ui/layout.dart';

/// Where the compact player sits, from the window's shape. The one place
/// that decides between the phone layouts; add breakpoints here.
enum PlayerDock {
  /// Portrait (and narrow windows): a bar under each screen.
  bottom,

  /// Landscape: a column on the left, full height, next to each screen.
  side;

  /// Width of the side column.
  static const sideWidth = 280.0;

  static PlayerDock of(BuildContext context) =>
      isLandscape(context) ? side : bottom;
}
