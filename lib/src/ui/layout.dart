import 'package:material_ui/material_ui.dart';

/// Where the compact player sits, from the window's shape. The one place
/// that decides between the phone layouts; add breakpoints here.
enum PlayerDock {
  /// Portrait (and narrow windows): a bar under each screen.
  bottom,

  /// Landscape: a column on the left, full height, next to each screen.
  side;

  /// Below this width, landscape keeps the bottom bar (too narrow for a
  /// side column and content side by side).
  static const minSideWidth = 600.0;

  /// Clearly landscape: a phone on its side is about 2.2; a nearly square
  /// window keeps the bottom bar.
  static const minSideAspectRatio = 1.5;

  /// Width of the side column.
  static const sideWidth = 280.0;

  static PlayerDock of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return size.width >= minSideWidth &&
            size.width >= size.height * minSideAspectRatio
        ? side
        : bottom;
  }
}
