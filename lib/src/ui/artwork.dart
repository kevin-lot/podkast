import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import 'artwork_cache.dart';

/// Square podcast artwork with rounded corners.
///
/// Without an image (none, loading, or failed), shows [fallbackTitle] in a
/// coloured square when given, else a podcast icon.
class Artwork extends StatefulWidget {
  const Artwork({
    super.key,
    required this.url,
    this.size = 56,
    this.fallbackTitle,
  });

  final Uri? url;
  final double size;

  /// Shown in place of a missing image, e.g. in podcast tiles.
  final String? fallbackTitle;

  @override
  State<Artwork> createState() => _ArtworkState();
}

class _ArtworkState extends State<Artwork> {
  /// The image has been on screen: a reload (see `gaplessPlayback`) doesn't
  /// fade it in again.
  var _shown = false;

  @override
  void didUpdateWidget(Artwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _shown = false;
  }

  @override
  Widget build(BuildContext context) {
    final Artwork(:size, :fallbackTitle) = widget;
    final colors = Theme.of(context).colorScheme;
    final Widget placeholder = switch (fallbackTitle) {
      final title? => TitleArtwork(title: title, size: size),
      null => ColoredBox(
        color: colors.surfaceContainerHighest,
        child: Icon(Icons.podcasts, color: colors.onSurfaceVariant),
      ),
    };

    final cacheWidth = (size * MediaQuery.devicePixelRatioOf(context)).round();
    final url = widget.url;

    final image = url == null ? null : artworkImage(url);

    return ClipRRect(
      borderRadius: BorderRadius.circular(size / 8),
      child: SizedBox.square(
        dimension: size,
        child: image == null
            ? placeholder
            : Image(
                // Decoded at display size.
                image: ResizeImage(image, width: cacheWidth),
                fit: BoxFit.cover,
                // Android empties the decoded-image cache when the app goes
                // to the background: on return, covers reload from disk.
                // Keep showing the old frame meanwhile, no flash or fade.
                gaplessPlayback: true,
                frameBuilder: (_, child, frame, sync) {
                  // Checked before noting this frame, so the first one
                  // still fades in.
                  if (sync || _shown) return child;
                  if (frame != null) _shown = true;
                  // First load only: fade in over the placeholder.
                  return Stack(
                    fit: .expand,
                    children: [
                      placeholder,
                      AnimatedOpacity(
                        opacity: frame == null ? 0 : 1,
                        duration: const Duration(milliseconds: 150),
                        child: child,
                      ),
                    ],
                  );
                },
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}

/// A podcast's title on a coloured square, for podcasts without artwork.
///
/// The colour comes from the title, so a podcast always gets the same one.
class TitleArtwork extends StatelessWidget {
  const TitleArtwork({super.key, required this.title, required this.size});

  final String title;
  final double size;

  /// Stable across runs (unlike `String.hashCode`, which isn't guaranteed).
  static double hueOf(String text) {
    var hash = 0;
    for (final unit in text.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return (hash % 360).toDouble();
  }

  /// The square's colour for [title].
  static Color colorOf(String title) =>
      HSLColor.fromAHSL(1, hueOf(title), 0.45, 0.40).toColor();

  @override
  Widget build(BuildContext context) {
    final background = colorOf(title);
    return ColoredBox(
      color: background,
      child: Padding(
        padding: EdgeInsets.all(size * 0.1),
        child: Center(
          child: Text(
            title,
            textAlign: .center,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
              fontSize: (size * 0.13).clamp(9.0, 22.0),
              height: 1.15,
            ),
          ),
        ),
      ),
    );
  }
}

/// The image behind a cover URL: a file on the device (folder images and
/// extracted tag art), or an online cover, cached on disk.
ImageProvider artworkImage(Uri url) => url.isScheme('file')
    ? FileImage(File(url.toFilePath()))
    : CachedNetworkImageProvider(
        url.toString(),
        cacheManager: ArtworkCacheManager.instance,
      );
