import 'package:file/file.dart' as fs;
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';

/// Disk cache for podcast and episode artwork, so covers show instantly on
/// later launches and without network.
///
/// Keeps up to [maxObjects] images, each for [stalePeriod] after last use.
/// Originals are stored as downloaded (`Artwork` decodes them at display
/// size); the package's own downscaling is not used, as it keeps the
/// original *and* adds a larger PNG.
class ArtworkCacheManager extends CacheManager {
  ArtworkCacheManager._()
    : super(
        Config(
          key,
          stalePeriod: stalePeriod,
          maxNrOfCacheObjects: maxObjects,
          fileSystem: _AppCacheFileSystem(key),
        ),
      );

  static final instance = ArtworkCacheManager._();

  static const key = 'podkastArtwork';
  static const stalePeriod = Duration(days: 30);
  static const maxObjects = 300;
}

/// Stores files in the app's cache directory rather than the system temp
/// directory, which is `/tmp` on Linux: emptied at every reboot.
///
/// `~/.cache/me.kevinlot.podkast/podkastArtwork` on Linux; the app's cache
/// directory on Android (which the system may clear when low on space).
class _AppCacheFileSystem implements FileSystem {
  _AppCacheFileSystem(this._key) : _directory = _create(_key);

  final String _key;
  final Future<fs.Directory> _directory;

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
