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

/// One podcast in a [PodcastGrid].
class PodcastTileData {
  const PodcastTileData({required this.podcast, required this.onTap});

  final Podcast podcast;
  final VoidCallback onTap;
}

/// Podcasts as a grid of square artwork tiles, without captions: at least
/// 4 per row in portrait and 5 in landscape (a phone), more on a wide
/// window. The title is in the artwork, or drawn in its place, and in the
/// tooltip. The podcast in the player is marked (see [NowPlayingMark]).
class PodcastGrid extends StatelessWidget {
  const PodcastGrid({super.key, required this.tiles, this.physics});

  final List<PodcastTileData> tiles;
  final ScrollPhysics? physics;

  static const _padding = 12.0;
  static const _spacing = 12.0;
  static const _targetWidth = 110.0;
  static const _minColumnsPortrait = 4;
  static const _minColumnsLandscape = 5;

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
          10,
        );
        final tileWidth = (available - (columns - 1) * _spacing) / columns;
        return EntranceStagger(
          // The tiles come in a random order, and again when the app comes
          // back.
          replaysOnResume: true,
          shuffle: Random(),
          child: GridView.builder(
            physics: physics,
            padding: const EdgeInsets.all(_padding),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: _spacing,
              mainAxisSpacing: _spacing,
              // The artwork, then the counts' line.
              mainAxisExtent: tileWidth + TileCounts.height,
            ),
            itemCount: tiles.length,
            itemBuilder: (context, index) => Entrance(
              index: index,
              child: _PodcastTile(data: tiles[index], size: tileWidth),
            ),
          ),
        );
      },
    );
  }
}

class _PodcastTile extends ConsumerWidget {
  const _PodcastTile({required this.data, required this.size});

  final PodcastTileData data;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final podcast = data.podcast;
    final radius = BorderRadius.circular(size / 8);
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
    return Tooltip(
      message: [
        podcast.title,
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
          onTap: data.onTap,
          borderRadius: radius,
          child: Column(
            crossAxisAlignment: .stretch,
            children: [
              Stack(
                children: [
                  ArtworkHero(
                    feedUrl: podcast.feedUrl,
                    child: Artwork(
                      url: podcast.artworkUrl,
                      size: size,
                      fallbackTitle: podcast.title,
                    ),
                  ),
                  if (counts?.fresh case final fresh? when fresh > 0)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: NewBadge(count: fresh, colors: colors),
                    ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: NowPlayingMark(
                        colors: colors,
                        shown: current,
                        playing: playing,
                        radius: radius,
                        size: size,
                      ),
                    ),
                  ),
                ],
              ),
              TileCounts(counts: counts, colors: colors),
            ],
          ),
        ),
      ),
    );
  }
}
