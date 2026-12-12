/// The map under the graph: the rain around the place.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/retry.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_ui/motion.dart';

import '../place.dart';
import '../providers.dart';
import '../rain/arome_pi.dart';
import '../rain/meteo_france_client.dart';
import 'rain_words.dart';
import 'settings_screen.dart';

/// The tiles of the map, with the client of the app: a map that goes closes
/// a client of its own, and the next map has no tiles.
final mapTilesProvider = Provider<TileProvider>(
  (ref) => NetworkTileProvider(
    httpClient: RetryClient(ref.watch(httpClientProvider)),
  ),
);

/// Météo-France refuses the key of the portal: the map can show no rain.
/// False while it is not known, for example with no connection.
final portalKeyRefusedProvider = FutureProvider<bool>((ref) async {
  final key = ref.watch(portalKeyProvider);
  if (key.isEmpty) return false;
  final now = ref.watch(clockProvider)();
  // The smallest image: only the answer of Météo-France is necessary.
  final response = await ref
      .watch(httpClientProvider)
      .get(
        aromePiImage(
          height: 1,
          north: const LatLng(46.1, 2.1),
          south: const LatLng(46, 2),
          time: aromePiSteps(now).first,
          width: 1,
        ),
        headers: {aromePiKeyHeader: key},
      )
      .timeout(meteoFranceTimeout);
  return response.statusCode == 401 || response.statusCode == 403;
});

/// The image of the rain at an address, with the key of the portal in its
/// header. Tests give a blank image: no network.
final rainImageProvider = Provider<RainImageOf>((ref) => RainImage.new);

/// The theme of the map in dark mode: the light tiles of OpenStreetMap,
/// as dark grays.
final _darkTiles = _grays(-0.4, 90);

/// The theme of the map in light mode: pale grays, so the rain shows.
final _lightTiles = _grays(0.5, 120);

/// The image of the rain at an address, with a key, for one reading of the
/// forecast.
typedef RainImageOf = ImageProvider Function(
  Uri address,
  String key,
  Object reading,
);

/// Only grays: [scale] times the light of a pixel, plus [lift].
ColorFilter _grays(double scale, double lift) {
  final row = [0.2126 * scale, 0.7152 * scale, 0.0722 * scale, 0.0, lift];
  return ColorFilter.matrix([...row, ...row, ...row, 0, 0, 0, 1, 0]);
}

double _rounded(double degrees) => (degrees * 100).round() / 100;

/// The rain of [steps] on the map, one step after the other, in a loop.
/// Without animations, the step of now only.
class RainFrames extends ConsumerStatefulWidget {
  const RainFrames({
    super.key,
    required this.portalKey,
    required this.reading,
    required this.steps,
  });

  /// The time of one step on the screen.
  static const stepTime = Duration(seconds: 1);

  final String portalKey;

  /// The reading of the forecast: a new one loads the images again.
  final Object reading;

  final List<DateTime> steps;

  @override
  ConsumerState<RainFrames> createState() => _RainFramesState();
}

/// The image of the rain at [address]. A new [key] or [reading] loads it
/// again: the address stays the same after an error or a new run.
class RainImage extends ImageProvider<RainImage> {
  const RainImage(this.address, this.key, this.reading);

  final Uri address;

  final String key;

  final Object reading;

  @override
  int get hashCode => Object.hash(address, key, reading);

  @override
  ImageStreamCompleter loadImage(RainImage key, ImageDecoderCallback decode) {
    final image = NetworkImage(
      key.address.toString(),
      headers: {aromePiKeyHeader: key.key},
    );
    return image.loadImage(image, decode);
  }

  @override
  Future<RainImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  bool operator ==(Object other) =>
      other is RainImage &&
      other.address == address &&
      other.key == key &&
      other.reading == reading;
}

/// The map of the rain around [place], in its middle. The finger does not
/// move it: the place is where the phone is.
class RainMap extends ConsumerWidget {
  const RainMap({super.key, required this.place, required this.reading});

  static const height = 280.0;

  /// About 30 to 40 km around the place: the showers that can come.
  static const zoom = 9.0;

  final Place place;

  /// The reading of the forecast: see [RainFrames.reading].
  final Object reading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // To about 1 km: the noise of the position does not build the map again.
    final center = LatLng(_rounded(place.latitude), _rounded(place.longitude));
    final colors = ColorScheme.of(context);
    final key = ref.watch(portalKeyProvider);
    // Not value: it keeps the answer for the old key.
    final refused = switch (ref.watch(portalKeyRefusedProvider)) {
      AsyncData(:final value) => value,
      _ => false,
    };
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
                  // The map reads its center only once.
                  key: ValueKey(center),
                  options: MapOptions(
                    initialCenter: center,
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
                    if (key.isNotEmpty && !refused)
                      RainFrames(
                        portalKey: key,
                        reading: reading,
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
        if (key.isEmpty || refused) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  refused
                      ? 'Météo-France refused the API key. Check it in the '
                            'settings.'
                      : 'Enter the Météo-France API key to see the rain on '
                            'the map.',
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

/// The image of a step did not load.
class _NoRainImage extends StatelessWidget {
  const _NoRainImage();

  @override
  Widget build(BuildContext context) => Center(
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: .circular(12),
        color: ColorScheme.of(context).surface.withValues(alpha: 0.85),
      ),
      child: const Padding(
        padding: .symmetric(horizontal: 12, vertical: 6),
        child: Text('Rain not available'),
      ),
    ),
  );
}

class _RainFramesState extends ConsumerState<RainFrames> {
  late final AppLifecycleListener _lifecycle;

  var _shown = 0;

  /// A timer, not a ticker: one build for each step, not for each frame.
  Timer? _timer;

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final bounds = camera.visibleBounds;
    final pixels = MediaQuery.devicePixelRatioOf(context);
    // The model has cells of about 1.3 km: more pixels show nothing more.
    final width = math.min(1024, (camera.size.width * pixels).round());
    final height = math.min(1024, (camera.size.height * pixels).round());
    final image = ref.watch(rainImageProvider);
    final shown = math.min(_shown, widget.steps.length - 1);
    return Stack(
      fit: .expand,
      children: [
        // Each step loads at once, and shows at its time.
        IndexedStack(
          index: shown,
          sizing: .expand,
          children: [
            for (final time in widget.steps)
              Image(
                // A new time does not keep the image of the old one.
                key: ValueKey(time),
                // Without it, an error looks like dry weather.
                errorBuilder: (_, _, _) => const _NoRainImage(),
                fit: .fill,
                gaplessPlayback: true,
                image: image(
                  aromePiImage(
                    height: height,
                    north: bounds.northEast,
                    south: bounds.southWest,
                    time: time,
                    width: width,
                  ),
                  widget.portalKey,
                  widget.reading,
                ),
                opacity: const AlwaysStoppedAnimation(0.8),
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
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void dispose() {
    _stop();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _stop, onShow: _follow);
  }

  void _follow() {
    if (animationsOff(context)) {
      _stop();
      // A build follows a change of the setting.
      _shown = 0;
      return;
    }
    // Off under another screen, as a ticker.
    if (!TickerMode.valuesOf(context).enabled) return _stop();
    _timer ??= Timer.periodic(
      RainFrames.stepTime,
      (_) => setState(() => _shown = (_shown + 1) % widget.steps.length),
    );
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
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
