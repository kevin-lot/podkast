/// The map under the graph: the rain around the place.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/retry.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_ui/motion.dart';

import '../place.dart';
import '../providers.dart';
import '../rain/arome_pi.dart';
import 'rain_words.dart';
import 'settings_screen.dart';

/// The tiles of Plan IGN, for the whole of France, with no key.
const _planIgn =
    'https://data.geopf.fr/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0'
    '&LAYER=GEOGRAPHICALGRIDSYSTEMS.PLANIGNV2&STYLE=normal&FORMAT=image/png'
    '&TILEMATRIXSET=PM&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}';

final aromePiProvider = Provider<AromePiClient>(
  (ref) => AromePiClient(
    ref.watch(httpClientProvider),
    key: ref.watch(portalKeyProvider),
  ),
);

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
  if (ref.watch(portalKeyProvider).isEmpty) return false;
  return ref.watch(aromePiProvider).refusesKey(ref.watch(clockProvider)());
});

/// The image of the rain at an address. While it loads again, and after an
/// error, its last image stays.
final rainImageProvider = FutureProvider.autoDispose.family<Uint8List, Uri>((
  ref,
  address,
) {
  // To the next reading: a map that comes back, after a scroll or another
  // view, does not load it again.
  ref.keepAlive();
  return ref.watch(aromePiProvider).image(address);
});

/// The rain at one time.
typedef RainFrame = ({Uint8List image, DateTime time});

double _rounded(double degrees) => (degrees * 100).round() / 100;

/// The rain of [frames] on the map, one after the other, in a loop. Without
/// animations, the first one only.
class RainFrames extends StatefulWidget {
  const RainFrames({super.key, required this.frames});

  /// The time of one frame on the screen.
  static const stepTime = Duration(seconds: 1);

  /// At least one.
  final List<RainFrame> frames;

  @override
  State<RainFrames> createState() => _RainFramesState();
}

/// The map of the rain around [place], in its middle. The finger does not
/// move it: the place is where the phone is.
class RainMap extends StatelessWidget {
  const RainMap({super.key, required this.place});

  static const height = 280.0;

  /// About 30 to 40 km around the place: the showers that can come.
  static const zoom = 9.0;

  final Place place;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, constraints) => _SizedRainMap(
      // To about 1 km: the noise of the position does not build it again.
      center: LatLng(_rounded(place.latitude), _rounded(place.longitude)),
      // A zone with no width has no image.
      width: math.max(1, constraints.maxWidth),
    ),
  );
}

class _RainFramesState extends State<RainFrames> {
  late final AppLifecycleListener _lifecycle;

  var _shown = 0;

  /// A timer, not a ticker: one build for each step, not for each frame.
  Timer? _timer;

  @override
  Widget build(BuildContext context) {
    final shown = _shown % widget.frames.length;
    return Stack(
      fit: .expand,
      children: [
        IndexedStack(
          index: shown,
          sizing: .expand,
          children: [
            for (final frame in widget.frames)
              Image.memory(
                frame.image,
                // A new time does not keep the image of the old one.
                key: ValueKey(frame.time),
                fit: .fill,
                gaplessPlayback: true,
                opacity: const AlwaysStoppedAnimation(0.8),
              ),
          ],
        ),
        Positioned(
          left: 8,
          top: 8,
          child: _StepTime(time: widget.frames[shown].time),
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
      (_) => setState(() => _shown++),
    );
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }
}

/// The [RainMap] at the [width] of the screen: the images of the rain need it.
class _SizedRainMap extends ConsumerWidget {
  const _SizedRainMap({required this.center, required this.width});

  final LatLng center;

  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ColorScheme.of(context);
    final key = ref.watch(portalKeyProvider);
    // Not value: it keeps the answer for the old key.
    final refused = switch (ref.watch(portalKeyRefusedProvider)) {
      AsyncData(:final value) => value,
      _ => false,
    };
    final bounds = MapCamera(
      center: center,
      crs: const Epsg3857(),
      nonRotatedSize: Size(width, RainMap.height),
      rotation: 0,
      zoom: RainMap.zoom,
    ).visibleBounds;
    // The model has cells of about 1.3 km: more pixels show nothing more.
    final pixels = width * MediaQuery.devicePixelRatioOf(context);
    final rain = [
      if (key.isNotEmpty && !refused)
        for (final time in aromePiSteps(ref.watch(clockProvider)()))
          (
            image: ref.watch(
              rainImageProvider(
                aromePiImage(
                  north: bounds.northEast,
                  south: bounds.southWest,
                  time: time,
                  width: math.min(1024, pixels.round()),
                ),
              ),
            ),
            time: time,
          ),
    ];
    // A step with no image is not in the loop.
    final frames = [
      for (final (:image, :time) in rain)
        if (image.value case final image?) (image: image, time: time),
    ];
    // Without a word, a map with no rain looks like dry weather.
    final unavailable =
        rain.isNotEmpty &&
        rain.every((step) => step.image.hasError && !step.image.hasValue);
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
                height: RainMap.height,
                child: FlutterMap(
                  // The map reads its center only once.
                  key: ValueKey(center),
                  options: MapOptions(
                    initialCenter: center,
                    initialZoom: RainMap.zoom,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.none,
                    ),
                  ),
                  children: [
                    TileLayer(
                      tileProvider: ref.watch(mapTilesProvider),
                      urlTemplate: _planIgn,
                      userAgentPackageName: 'me.kevinlot.meteok',
                    ),
                    if (frames.isNotEmpty) RainFrames(frames: frames),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (unavailable) ...[
          const SizedBox(height: 8),
          Text(
            'The rain on the map is not available now.',
            style: TextTheme.of(context).bodyMedium
                ?.copyWith(color: colors.onSurfaceVariant),
          ),
        ],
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
