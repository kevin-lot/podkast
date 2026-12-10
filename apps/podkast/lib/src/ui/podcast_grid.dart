import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/podcast.dart';
import '../providers/feeds.dart';
import '../providers/state.dart';
import 'artwork.dart';
import 'motion.dart';
import 'podcast_colors.dart';
import 'podcast_tile_marks.dart';

/// Podcasts as a grid of artwork tiles without captions: at least 4 a row in
/// portrait, 5 in landscape. The title is in the tooltip.
class PodcastGrid extends StatelessWidget {
  const PodcastGrid({super.key, required this.tiles, this.physics});

  static const _maxColumns = 10;
  static const _minColumnsLandscape = 5;
  static const _minColumnsPortrait = 4;
  static const _padding = 12.0;
  static const _spacing = 12.0;
  static const _targetWidth = 110.0;

  final ScrollPhysics? physics;
  final List<PodcastTileData> tiles;

  @override
  Widget build(BuildContext context) {
    final minColumns = MediaQuery.orientationOf(context) == .landscape
        ? _minColumnsLandscape
        : _minColumnsPortrait;
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth - 2 * _padding;
        final columns = (available / _targetWidth).floor().clamp(
          minColumns,
          _maxColumns,
        );
        final tileWidth = (available - (columns - 1) * _spacing) / columns;
        return EntranceStagger(
          // The tiles come in a random order, and again when the app comes
          // back.
          replaysOnResume: true,
          shuffle: Random(),
          child: GridView.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: _spacing,
              // The artwork, then the counts' line.
              mainAxisExtent: tileWidth + TileCounts.height,
              mainAxisSpacing: _spacing,
            ),
            itemBuilder: (context, index) => Entrance(
              index: index,
              child: _PodcastTile(data: tiles[index], size: tileWidth),
            ),
            itemCount: tiles.length,
            padding: const EdgeInsets.all(_padding),
            physics: physics,
          ),
        );
      },
    );
  }
}

/// One podcast in a [PodcastGrid].
class PodcastTileData {
  const PodcastTileData({required this.onTap, required this.podcast});

  final VoidCallback onTap;
  final Podcast podcast;
}

class _PodcastTile extends ConsumerWidget {
  const _PodcastTile({required this.data, required this.size});

  final PodcastTileData data;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final podcast = data.podcast;
    final radius = BorderRadius.circular(Artwork.radiusOf(size));
    final current = ref.watch(
      nowPlayingProvider.select(
        (now) => now?.podcast.feedUrl == podcast.feedUrl,
      ),
    );
    final playing =
        current && ref.watch(playbackStatusProvider.select((s) => s.playing));
    final counts = ref.watch(
      listeningCountsProvider.select((all) => all.value?[podcast.feedUrl]),
    );
    final colors = podcastColors(context, ref, podcast);
    final local = podcast.feedUrl.isScheme('file');
    return Tooltip(
      message: [
        podcast.title,
        if (local) 'on the phone',
        if (current) 'now playing',
        if (counts case (:final started, :final unplayed, :final fresh)) ...[
          if (fresh > 0) '$fresh new',
          if (started > 0) '$started started',
          '$unplayed unplayed',
        ],
      ].join(' · '),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: data.onTap,
          child: Column(
            crossAxisAlignment: .stretch,
            children: [
              Stack(
                children: [
                  ArtworkHero(
                    feedUrl: podcast.feedUrl,
                    child: Artwork(
                      fallbackTitle: podcast.title,
                      size: size,
                      url: podcast.artworkUrl,
                    ),
                  ),
                  if (local)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: LocalMark(colors: colors),
                    ),
                  if (counts?.fresh case final fresh? when fresh > 0)
                    Positioned(
                      right: 6,
                      top: 6,
                      child: NewBadge(colors: colors, count: fresh),
                    ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: NowPlayingMark(
                        colors: colors,
                        playing: playing,
                        radius: radius,
                        shown: current,
                        size: size,
                      ),
                    ),
                  ),
                ],
              ),
              TileCounts(colors: colors, counts: counts),
            ],
          ),
        ),
      ),
    );
  }
}
