/// Every podcast in one grid: the subscriptions and the folder on the
/// device. See [LibraryScreen].
library;

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/rss_feed.dart';
import '../local/local_library.dart';
import '../models/podcast.dart';
import '../providers/services.dart';
import '../providers/state.dart';
import 'app_logo.dart';
import 'podcast/podcast_screen.dart';
import 'podcast_grid.dart';
import 'spinning_refresh.dart';

/// Lets the user pick the podcasts folder, then rescans it. Shared by the
/// settings and the "Folder not found" banner.
Future<void> chooseFolder(BuildContext context, WidgetRef ref) async {
  final library = ref.read(localLibraryProvider);
  final pick = ref.read(folderPickerProvider);
  final messenger = ScaffoldMessenger.of(context);
  try {
    final path = await pick(initialDirectory: library.folder);
    if (path != null) await library.changeFolder(path);
  } on PlatformException catch (e) {
    // e.g. a folder on an SD card, which has no plain file path.
    messenger.showSnackBar(
      SnackBar(content: Text('Can’t use this folder: ${e.message}')),
    );
  }
}

/// The last part of [folder]'s path: `Podcasts` for
/// `/storage/emulated/0/Podcasts/`.
String folderName(String? folder) =>
    folder
        ?.split('/')
        .lastWhere((part) => part.isNotEmpty, orElse: () => '/') ??
    '';

/// The subscriptions and the folder's shows, in one list sorted by title:
/// a podcast is a podcast, wherever its episodes come from.
List<Podcast> libraryPodcasts(
  List<Podcast> subscribed,
  LocalFolderState folder,
) {
  final local = folder.access == LocalAccess.granted && !folder.folderMissing
      ? [for (final PodcastFeed(:podcast) in folder.shows ?? const []) podcast]
      : const <Podcast>[];
  return [...subscribed, ...local]
    ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
}

/// How many podcasts [libraryPodcasts] lists, live: the count in the bar.
int libraryCount(WidgetRef ref) => libraryPodcasts(
  ref.watch(subscribedPodcastsProvider),
  ref.watch(localFolderProvider),
).length;

/// The podcasts, as a grid. A banner above it only when the folder needs
/// something (access, or a folder that's gone). Pulling down refreshes
/// every subscription and rescans the folder.
class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  void _open(BuildContext context, Podcast podcast) => Navigator.of(context)
      .push(
        MaterialPageRoute<void>(
          builder: (_) => PodcastScreen(podcast: podcast),
        ),
      );

  Future<void> _refresh(WidgetRef ref) => Future.wait([
    ref.read(feedsProvider).refreshAll(ref.read(subscribedPodcastsProvider)),
    ref.read(localLibraryProvider).rescan(),
  ]);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final folder = ref.watch(localFolderProvider);
    final podcasts = libraryPodcasts(
      ref.watch(subscribedPodcastsProvider),
      folder,
    );

    final Widget content;
    if (podcasts.isEmpty) {
      content = LayoutBuilder(
        // Scrollable, so pulling down still rescans.
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: SizedBox(
            height: constraints.maxHeight,
            child: _Empty(folder: folder.folder ?? ''),
          ),
        ),
      );
    } else {
      content = PodcastGrid(
        // Pull-to-refresh needs it scrollable even when it fits.
        physics: const AlwaysScrollableScrollPhysics(),
        tiles: [
          for (final podcast in podcasts)
            PodcastTileData(
              podcast: podcast,
              onTap: () => _open(context, podcast),
            ),
        ],
      );
    }

    return Column(
      children: [
        ?_banner(context, ref, folder),
        Expanded(
          child: SpinningRefresh(
            mark: const Padding(padding: EdgeInsets.all(4), child: AppLogo()),
            onRefresh: () => _refresh(ref),
            child: content,
          ),
        ),
      ],
    );
  }

  /// What the folder needs, if anything.
  Widget? _banner(BuildContext context, WidgetRef ref, LocalFolderState state) {
    final library = ref.read(localLibraryProvider);
    final folder = state.folder ?? '';
    return switch (state.access) {
      LocalAccess.unknown => null,
      LocalAccess.denied => _FolderBanner(
        icon: Icons.library_music_outlined,
        text: 'Podkast needs access to your audio files to read $folder.',
        action: 'Allow access',
        onAction: library.requestAccess,
      ),
      LocalAccess.permanentlyDenied => _FolderBanner(
        icon: Icons.library_music_outlined,
        text:
            'Access to audio files was refused. Allow “Music and audio” '
            'for Podkast in the system settings to read $folder.',
        action: 'Open settings',
        onAction: library.requestAccess,
      ),
      LocalAccess.granted when state.folderMissing => _FolderBanner(
        icon: Icons.folder_off_outlined,
        text: 'Folder not found: $folder',
        action: 'Choose folder',
        onAction: () => chooseFolder(context, ref),
      ),
      LocalAccess.granted => null,
    };
  }
}

/// About the podcasts folder, above the grid.
class _FolderBanner extends StatelessWidget {
  const _FolderBanner({
    required this.icon,
    required this.text,
    required this.action,
    required this.onAction,
  });

  final IconData icon;
  final String text;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('folder-banner'),
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: colors.onSecondaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: colors.onSecondaryContainer),
            ),
          ),
          TextButton(onPressed: onAction, child: Text(action)),
        ],
      ),
    );
  }
}

/// No podcast at all: where they come from.
class _Empty extends StatelessWidget {
  const _Empty({required this.folder});

  final String folder;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: .min,
        children: [
          const Icon(Icons.podcasts, size: 48),
          const SizedBox(height: 16),
          Text(
            'No podcasts yet.\n\nTap the search icon to find podcasts and '
            'subscribe from their page, or copy audio files into $folder, '
            'one subfolder per podcast, then pull down.',
            textAlign: .center,
          ),
        ],
      ),
    ),
  );
}
