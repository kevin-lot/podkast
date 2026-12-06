import 'package:file/file.dart' as fs;
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';

/// Disk cache of the artwork, so covers show at once and offline. Keeps the
/// originals: the package's downscale adds a larger PNG.
class ArtworkCacheManager extends CacheManager {
  ArtworkCacheManager._()
    : super(
        Config(
          key,
          fileSystem: _AppCacheFileSystem(key),
          maxNrOfCacheObjects: maxObjects,
          stalePeriod: stalePeriod,
        ),
      );

  static const key = 'podkastArtwork';
  static const maxObjects = 300;
  static const stalePeriod = Duration(days: 30);

  static final instance = ArtworkCacheManager._();
}

/// Stores files in the app's cache, not the system temp directory: on Linux
/// that is `/tmp`, emptied at each reboot.
class _AppCacheFileSystem implements FileSystem {
  _AppCacheFileSystem(this._key) : _directory = _create(_key);

  final Future<fs.Directory> _directory;
  final String _key;

  static Future<fs.Directory> _create(String key) async {
    final base = await getApplicationCacheDirectory();
    final directory = const LocalFileSystem().directory('${base.path}/$key');
    await directory.create(recursive: true);
    return directory;
  }

  @override
  Future<fs.File> createFile(String name) async {
    final directory = await _directory;
    if (!await directory.exists()) await _create(_key);
    return directory.childFile(name);
  }
}
