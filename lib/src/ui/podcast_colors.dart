/// A podcast's colours, shared by its tile and its page: see
/// [podcastColors].
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/podcast.dart';
import '../providers/state.dart';
import 'artwork.dart';
import 'motion.dart';

part 'podcast_colors.g.dart';

/// A colour scheme from a podcast's look, for the app's [brightness]
/// (readable on the app's surfaces), its dominant colour kept close
/// (`fidelity`): from the cover at [artworkUrl], read at 48 px; without one,
/// or when it can't be read, from the colour its title tile is drawn in
/// ([TitleArtwork.colorOf]). Kept for the session: computed once.
@Riverpod(keepAlive: true)
Future<ColorScheme> coverColors(
  Ref ref,
  Uri? artworkUrl,
  String title,
  Brightness brightness,
) async {
  if (artworkUrl != null) {
    try {
      return await ColorScheme.fromImageProvider(
        provider: ResizeImage(artworkImage(artworkUrl), width: 48, height: 48),
        brightness: brightness,
        dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
      );
    } on Exception catch (_) {
      // Unreadable (offline, never cached, broken file): the title's.
    }
  }
  return ColorScheme.fromSeed(
    seedColor: TitleArtwork.colorOf(title),
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  );
}

/// [podcast]'s colours (see [coverColors]); the theme's while they're
/// computed.
ColorScheme podcastColors(
  BuildContext context,
  WidgetRef ref,
  Podcast podcast,
) {
  final theme = Theme.of(context);
  return ref
          .watch(
            coverColorsProvider(
              podcast.artworkUrl,
              podcast.title,
              theme.brightness,
            ),
          )
          .value ??
      theme.colorScheme;
}

/// The colours of listening, the same on a podcast's tile and in its
/// episode list.
extension ListeningColors on ColorScheme {
  /// Episodes started, not finished.
  Color get started => primary;

  /// Episodes not finished at all: the same hue, softer (towards the
  /// scheme's grey).
  Color get unplayed => Color.lerp(primary, onSurfaceVariant, 0.35)!;
}

/// Gives [child] the colours of the podcast in the player (the app's with
/// nothing playing): the mini, side and full players.
class NowPlayingColors extends ConsumerWidget {
  const NowPlayingColors({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(nowPlayingProvider.select((now) => now?.podcast))) {
        final podcast? => PodcastColors(podcast: podcast, child: child),
        null => child,
      };
}

/// Gives [child] [podcast]'s colours: its page's episode list. A change of
/// colours (another podcast, or its cover read) fades over [fade].
class PodcastColors extends ConsumerWidget {
  const PodcastColors({super.key, required this.podcast, required this.child});

  final Podcast podcast;
  final Widget child;

  static const fade = Duration(milliseconds: 400);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return AnimatedTheme(
      data: theme.copyWith(colorScheme: podcastColors(context, ref, podcast)),
      duration: motionDuration(context, fade),
      child: child,
    );
  }
}
