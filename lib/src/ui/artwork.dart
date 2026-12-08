import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import 'artwork_cache.dart';

/// The image behind a cover URL: a file on the device (folder images and
/// extracted tag art), or an online cover, cached on disk.
ImageProvider artworkImage(Uri url) => url.isScheme('file')
    ? FileImage(File(url.toFilePath()))
    : CachedNetworkImageProvider(
        url.toString(),
        cacheManager: ArtworkCacheManager.instance,
      );

/// Square podcast artwork with rounded corners. Without an image, shows
/// [fallbackTitle] on a colour, else a podcast icon.
class Artwork extends StatefulWidget {
  const Artwork({
    super.key,
    required this.url,
    this.fallbackTitle,
    this.size = 56,
  });

  /// Shown in place of a missing image, e.g. in podcast tiles.
  final String? fallbackTitle;

  final double size;
  final Uri? url;

  /// The corner radius of an artwork of [size].
  static double radiusOf(double size) => size / 8;

  @override
  State<Artwork> createState() => _ArtworkState();
}

/// A podcast's title on a coloured square, for podcasts without artwork. The
/// title sets the colour, so it is always the same.
class TitleArtwork extends StatelessWidget {
  const TitleArtwork({super.key, required this.size, required this.title});

  final double size;
  final String title;

  /// The square's colour for [title].
  static Color colorOf(String title) =>
      HSLColor.fromAHSL(1, hueOf(title), 0.45, 0.40).toColor();

  /// Stable across runs (unlike `String.hashCode`, which isn't guaranteed).
  static double hueOf(String text) {
    var hash = 0;
    for (final unit in text.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return (hash % 360).toDouble();
  }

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
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontSize: (size * 0.13).clamp(9.0, 22.0),
              fontWeight: FontWeight.w600,
              height: 1.15,
            ),
            textAlign: .center,
          ),
        ),
      ),
    );
  }
}

class _ArtworkState extends State<Artwork> {
  /// The image has been on screen: a reload (see `gaplessPlayback`) doesn't
  /// fade it in again.
  var _shown = false;

  @override
  Widget build(BuildContext context) {
    final Artwork(:size, :fallbackTitle) = widget;
    final colors = Theme.of(context).colorScheme;
    final Widget placeholder = switch (fallbackTitle) {
      final title? => TitleArtwork(size: size, title: title),
      null => ColoredBox(
        color: colors.surfaceContainerHighest,
        child: Icon(Icons.podcasts, color: colors.onSurfaceVariant),
      ),
    };

    final cacheWidth = (size * MediaQuery.devicePixelRatioOf(context)).round();
    final url = widget.url;

    final image = url == null ? null : artworkImage(url);

    return ClipRRect(
      borderRadius: BorderRadius.circular(Artwork.radiusOf(size)),
      child: SizedBox.square(
        dimension: size,
        child: image == null
            ? placeholder
            : Image(
                errorBuilder: (_, _, _) => placeholder,
                fit: BoxFit.cover,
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
                        duration: const Duration(milliseconds: 150),
                        opacity: frame == null ? 0 : 1,
                        child: child,
                      ),
                    ],
                  );
                },
                // Android clears decoded images in the background. On
                // return, keep the old frame while it reloads: no flash.
                gaplessPlayback: true,
                // Decoded at display size.
                image: ResizeImage(image, width: cacheWidth),
              ),
      ),
    );
  }

  @override
  void didUpdateWidget(Artwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _shown = false;
  }
}
