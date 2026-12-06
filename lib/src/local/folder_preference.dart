/// Which folder holds the podcasts on the device.
library;

import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

/// The key of the folder in `shared_preferences`. A restore reads it too.
const localFolderKey = 'local.folder';

/// Remembers which folder holds the local podcasts.
abstract interface class FolderPreference {
  Future<String?> load();
  Future<void> save(String path);
}

class SharedPreferencesFolderPreference implements FolderPreference {
  SharedPreferencesFolderPreference({SharedPreferencesAsync? preferences})
    : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  @override
  Future<String?> load() => _preferences.getString(localFolderKey);

  @override
  Future<void> save(String path) =>
      _preferences.setString(localFolderKey, path);
}

/// `Podcasts/` in Android's shared storage (a standard folder that exists
/// on every device), `~/Podcasts` on Linux.
String defaultPodcastsFolder() => Platform.isAndroid
    ? '/storage/emulated/0/Podcasts'
    : '${Platform.environment['HOME'] ?? '.'}/Podcasts';
