/// A podcast's colours, shared by its tile and its page: see
/// [podcastColors].
library;

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_color_utilities/material_color_utilities.dart'
    show QuantizerCelebi, Score;
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../models/podcast.dart';
import '../providers/services.dart';
import '../providers/state.dart';
import 'artwork.dart';
import 'motion.dart';

part 'podcast_colors.g.dart';

/// The dominant colour (ARGB) of the cover at [artworkUrl], read at 48 px
/// as [ColorScheme.fromImageProvider] does, and kept in the database
/// ([CoverSeeds]): the next starts of the app do not read the cover again.
/// Kept for the session: read once.
@Riverpod(keepAlive: true)
Future<int> coverSeed(Ref ref, Uri artworkUrl) async {
  final image = await _decode(
    ResizeImage(artworkImage(artworkUrl), width: 48, height: 48),
  );
  try {
    final bytes = await image.toByteData();
    if (bytes == null) throw StateError('No pixels in $artworkUrl');
    final quantized = await QuantizerCelebi().quantize(
      bytes.buffer.asUint32List(),
      128,
    );
    final seed = Score.score({
      for (final MapEntry(:key, :value) in quantized.colorToCount.entries)
        _argbFromAbgr(key): value,
    }, desired: 1).first;
    await ref.read(coverSeedsProvider).save(artworkUrl, seed);
    return seed;
  } finally {
    image.dispose();
  }
}

/// A podcast's colour scheme from its [seed] colour, for the app's
/// [brightness] (readable on the app's surfaces), the seed kept close
/// (`fidelity`).
@Riverpod(keepAlive: true)
ColorScheme seedColors(Ref ref, int seed, Brightness brightness) =>
    ColorScheme.fromSeed(
      seedColor: Color(seed),
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    );

/// [podcast]'s colours: from the dominant colour of its cover (stored, or
/// read once: the theme's meanwhile); without a cover, or when it can't be
/// read (offline, never cached, broken file), from the colour its title
/// tile is drawn in ([TitleArtwork.colorOf]).
ColorScheme podcastColors(
  BuildContext context,
  WidgetRef ref,
  Podcast podcast,
) {
  final theme = Theme.of(context);
  final seed = _seedOf(ref, podcast);
  if (seed == null) return theme.colorScheme;
  return ref.watch(seedColorsProvider(seed, theme.brightness));
}

/// [podcast]'s seed colour; null while its cover is read.
int? _seedOf(WidgetRef ref, Podcast podcast) {
  final fromTitle = TitleArtwork.colorOf(podcast.title).toARGB32();
  final url = podcast.artworkUrl;
  if (url == null) return fromTitle;
  // Read, not watched: a new colour comes through coverSeedProvider.
  final stored = ref.read(coverSeedsProvider)[url];
  if (stored != null) return stored;
  return switch (ref.watch(coverSeedProvider(url))) {
    AsyncData(:final value) => value,
    AsyncError() => fromTitle,
    _ => null,
  };
}

/// The image of [provider], decoded; at most 5 s.
Future<ui.Image> _decode(ImageProvider provider) {
  final decoded = Completer<ui.Image>();
  final stream = provider.resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      stream.removeListener(listener);
      decoded.complete(info.image);
    },
    onError: (error, stackTrace) {
      stream.removeListener(listener);
      decoded.completeError(error, stackTrace);
    },
  );
  stream.addListener(listener);
  return decoded.future.timeout(
    const Duration(seconds: 5),
    onTimeout: () {
      stream.removeListener(listener);
      throw TimeoutException('Cover not decoded', const Duration(seconds: 5));
    },
  );
}

/// The pixels come as AABBGGRR: AARRGGBB.
int _argbFromAbgr(int abgr) =>
    (abgr & 0xFF00FF00) | ((abgr & 0xFF) << 16) | ((abgr >> 16) & 0xFF);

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
/// nothing playing): the mini, side and full players. The same widgets in
/// both cases: [child] keeps its state when the player empties.
class NowPlayingColors extends ConsumerWidget {
  const NowPlayingColors({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PodcastColors(
    podcast: ref.watch(nowPlayingProvider.select((now) => now?.podcast)),
    child: child,
  );
}

/// Gives [child] [podcast]'s colours: its page's episode list. A change of
/// colours (another podcast, or its cover read) fades over [fade]. Without
/// a podcast: the colours above it.
class PodcastColors extends ConsumerWidget {
  const PodcastColors({super.key, required this.podcast, required this.child});

  final Podcast? podcast;
  final Widget child;

  static const fade = Duration(milliseconds: 400);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final podcast = this.podcast;
    return AnimatedTheme(
      data: podcast == null
          ? theme
          : theme.copyWith(colorScheme: podcastColors(context, ref, podcast)),
      duration: motionDuration(context, fade),
      child: child,
    );
  }
}
