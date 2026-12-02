/// Docks the compact player next to a screen, where [PlayerDock] says.
library;

import 'package:material_ui/material_ui.dart';

import '../layout.dart';
import '../podcast_colors.dart';
import 'mini_player.dart';
import 'side_player.dart';

/// A screen with the compact player docked where [PlayerDock] says: the
/// screen's own bottom bar ([builder] gets the [MiniPlayer] to use as its
/// `bottomNavigationBar`), or a [SidePlayer] column on its left.
class PlayerFrame extends StatelessWidget {
  const PlayerFrame({super.key, required this.builder});

  final Widget Function(BuildContext context, Widget? bottomBar) builder;

  /// The same tree in both docks (a row, the screen keyed in it): turning
  /// the phone keeps the screen's state (scroll, loaded episodes, live
  /// queries) instead of building it anew.
  @override
  Widget build(BuildContext context) {
    final side = PlayerDock.of(context) == PlayerDock.side;
    return Row(
      children: [
        if (side) const NowPlayingColors(child: SidePlayer()),
        Expanded(
          key: const ValueKey('screen'),
          child: builder(
            context,
            side ? null : const NowPlayingColors(child: MiniPlayer()),
          ),
        ),
      ],
    );
  }
}
