/// The map under the graph: the rain around the place.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../place.dart';
import '../providers.dart';
import '../rain/arome_pi.dart';
import 'rain_words.dart';
import 'settings_screen.dart';

/// The tiles of the map. Tests give blank tiles: no network.
final mapTilesProvider = Provider<TileProvider>((ref) => NetworkTileProvider());

/// The image of the rain at an address, with the key of the portal in its
/// header. Tests give a blank image: no network.
final rainImageProvider = Provider<ImageProvider Function(Uri, String)>(
  (ref) =>
      (address, key) =>
          NetworkImage(address.toString(), headers: {aromePiKeyHeader: key}),
);

/// The theme of the map in dark mode: the light tiles of OpenStreetMap,
/// as dark grays.
final _darkTiles = _grays(-0.4, 90);

/// The theme of the map in light mode: pale grays, so the rain shows.
final _lightTiles = _grays(0.5, 120);

/// Only grays: [scale] times the light of a pixel, plus [lift].
ColorFilter _grays(double scale, double lift) {
  final row = [0.2126 * scale, 0.7152 * scale, 0.0722 * scale, 0.0, lift];
  return ColorFilter.matrix([...row, ...row, ...row, 0, 0, 0, 1, 0]);
}

/// Blank tiles, with no network: for tests.
class BlankTiles extends TileProvider {
  BlankTiles();

  /// A transparent PNG of 1 × 1 pixel.
  static final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
    '60e6kgAAAABJRU5ErkJggg==',
  );

  /// A blank image of the rain, for [rainImageProvider].
  static ImageProvider rainImage(Uri address, String key) => MemoryImage(_png);

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(_png);
}

/// The rain of [steps] on the map, one step after the other, in a loop.
/// Without animations, the step of now only.
class RainFrames extends ConsumerStatefulWidget {
  const RainFrames({super.key, required this.portalKey, required this.steps});

  /// The time of one step on the screen.
  static const stepTime = Duration(seconds: 1);

  final String portalKey;

  final List<DateTime> steps;

  @override
  ConsumerState<RainFrames> createState() => _RainFramesState();
}

/// The map of the rain around [place], in its middle. It does not move:
/// the place is where the phone is.
class RainMap extends ConsumerWidget {
  const RainMap({super.key, required this.place});

  static const height = 280.0;

  /// About 50 km around the place: the showers that can come.
  static const zoom = 9.0;

  final Place place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ColorScheme.of(context);
    final key = ref.watch(portalKeyProvider);
    final dark = Theme.of(context).brightness == .dark;
    return Column(
      crossAxisAlignment: .start,
      children: [
        Semantics(
          image: true,
          label: 'Map of the rain around you',
          child: ExcludeSemantics(
            child: ClipRRect(
              borderRadius: .circular(12),
              child: SizedBox(
                height: height,
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: LatLng(place.latitude, place.longitude),
                    initialZoom: zoom,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.none,
                    ),
                  ),
                  children: [
                    ColorFiltered(
                      colorFilter: dark ? _darkTiles : _lightTiles,
                      child: TileLayer(
                        tileProvider: ref.watch(mapTilesProvider),
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        // The tile policy of OpenStreetMap asks for the name
                        // of the app.
                        userAgentPackageName: 'me.kevinlot.meteok',
                      ),
                    ),
                    if (key.isNotEmpty)
                      RainFrames(
                        portalKey: key,
                        steps: aromePiSteps(ref.watch(clockProvider)()),
                      ),
                    SimpleAttributionLayer(
                      builder: (_) => const Text(
                        '© OpenStreetMap contributors, Météo-France',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (key.isEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Enter the Météo-France API key to see the rain on the map.',
                  style: TextTheme.of(context).bodyMedium
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.of(context).push(SettingsScreen.route()),
                child: const Text('Settings'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _RainFramesState extends ConsumerState<RainFrames>
    with SingleTickerProviderStateMixin {
  // A ticker, not a timer: it stops when the app is in the background.
  late final _loop = AnimationController(
    duration: RainFrames.stepTime * widget.steps.length,
    vsync: this,
  );

  int get _shownStep => math.min(
    widget.steps.length - 1,
    (_loop.value * widget.steps.length).floor(),
  );

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final bounds = camera.visibleBounds;
    final pixels = MediaQuery.devicePixelRatioOf(context);
    // The model has cells of about 1.3 km: more pixels show nothing more.
    final width = math.min(1024, (camera.size.width * pixels).round());
    final height = math.min(1024, (camera.size.height * pixels).round());
    final image = ref.watch(rainImageProvider);
    return AnimatedBuilder(
      animation: _loop,
      builder: (context, _) {
        final shown = _shownStep;
        return Stack(
          children: [
            OverlayImageLayer(
              overlayImages: [
                // Each step loads at once, and shows at its time.
                for (final (i, time) in widget.steps.indexed)
                  OverlayImage(
                    bounds: bounds,
                    imageProvider: image(
                      aromePiImage(
                        height: height,
                        north: bounds.northEast,
                        south: bounds.southWest,
                        time: time,
                        width: width,
                      ),
                      widget.portalKey,
                    ),
                    opacity: i == shown ? 0.8 : 0,
                  ),
              ],
            ),
            Positioned(
              left: 8,
              top: 8,
              child: _StepTime(time: widget.steps[shown]),
            ),
          ],
        );
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _loop.stop();
      _loop.value = 0;
      return;
    }
    if (!_loop.isAnimating) unawaited(_loop.repeat());
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }
}

/// The time of the step on the map.
class _StepTime extends StatelessWidget {
  const _StepTime({required this.time});

  final DateTime time;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: .circular(12),
        color: colors.surface.withValues(alpha: 0.85),
      ),
      child: Padding(
        padding: const .symmetric(horizontal: 8, vertical: 2),
        child: Row(
          mainAxisSize: .min,
          children: [
            Icon(Icons.schedule, color: colors.onSurface, size: 14),
            const SizedBox(width: 4),
            Text(clock(time), style: TextTheme.of(context).labelLarge),
          ],
        ),
      ),
    );
  }
}
