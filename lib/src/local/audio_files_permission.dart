/// Read access to the audio files of the podcasts folder.
library;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';

/// Read access to audio files in shared storage.
abstract interface class AudioFilesPermission {
  Future<LocalAccess> check();

  /// Opens the system settings page where a refused permission is granted.
  Future<void> openSettings();

  Future<LocalAccess> request();
}

/// Whether the app may read the folder's audio files.
enum LocalAccess { unknown, granted, denied, permanentlyDenied }

/// Android: `READ_MEDIA_AUDIO` from Android 13, `READ_EXTERNAL_STORAGE`
/// before (where the audio permission doesn't exist).
class AndroidAudioFilesPermission implements AudioFilesPermission {
  Future<Permission>? _permission;

  Future<Permission> get _resolve => _permission ??= () async {
    final sdk = (await DeviceInfoPlugin().androidInfo).version.sdkInt;
    return sdk >= 33 ? Permission.audio : Permission.storage;
  }();

  static LocalAccess _map(PermissionStatus status) => switch (status) {
    PermissionStatus.granted || PermissionStatus.limited => LocalAccess.granted,
    PermissionStatus.permanentlyDenied ||
    PermissionStatus.restricted => LocalAccess.permanentlyDenied,
    _ => LocalAccess.denied,
  };

  @override
  Future<LocalAccess> check() async => _map(await (await _resolve).status);

  @override
  Future<void> openSettings() => openAppSettings();

  @override
  Future<LocalAccess> request() async => _map(await (await _resolve).request());
}

/// Desktop: the user's own files need no runtime permission.
class NoPermissionNeeded implements AudioFilesPermission {
  const NoPermissionNeeded();

  @override
  Future<LocalAccess> check() async => LocalAccess.granted;

  @override
  Future<void> openSettings() async {}

  @override
  Future<LocalAccess> request() async => LocalAccess.granted;
}
