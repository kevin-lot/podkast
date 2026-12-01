import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app_logo.dart';
import 'common.dart';
import 'discover_screen.dart';
import 'latest_episodes_screen.dart';
import 'layout.dart';
import 'library_screen.dart';
import 'player/player_frame.dart';
import 'settings_screen.dart';

/// Top level: the logo (settings), "Podcasts" with how many, the search,
/// every podcast in one grid, and the mini player at the bottom.
class RootScreen extends ConsumerWidget {
  const RootScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Landscape: the height is scarce, a lower bar.
    final low = PlayerDock.of(context) == PlayerDock.side;
    return PlayerFrame(
      builder: (context, bottomBar) => Scaffold(
        appBar: AppBar(
          toolbarHeight: low ? 48 : kToolbarHeight,
          titleSpacing: 4,
          leading: IconButton(
            // The logo opens the settings.
            tooltip: 'Settings',
            icon: AppLogo(size: low ? 24 : 32),
            onPressed: () => Navigator.of(context).push(SettingsScreen.route()),
          ),
          title: CountedTitle(
            title: 'Podcasts',
            count: libraryCount(ref),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          actions: [
            IconButton(
              tooltip: 'Latest episodes',
              icon: const Icon(Icons.new_releases_outlined),
              onPressed: () =>
                  Navigator.of(context).push(LatestEpisodesScreen.route()),
            ),
            IconButton(
              tooltip: 'Find podcasts',
              icon: const Icon(Icons.search),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const DiscoverScreen()),
              ),
            ),
          ],
        ),
        body: const LibraryScreen(),
        // Same bar as on a podcast's screen.
        bottomNavigationBar: bottomBar,
      ),
    );
  }
}
