import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Disk cache of the artwork, so covers show at once and offline. Keeps the
/// originals: the package's downscale adds a larger PNG.
class ArtworkCacheManager extends CacheManager {
  ArtworkCacheManager._()
    : super(
        Config(key, maxNrOfCacheObjects: maxObjects, stalePeriod: stalePeriod),
      );

  static const key = 'podkastArtwork';
  static const maxObjects = 300;
  static const stalePeriod = Duration(days: 30);

  static final instance = ArtworkCacheManager._();
}
