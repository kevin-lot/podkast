/// The Podcast Index key and secret, entered in the settings: see
/// [PodcastIndexKeyStore].
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../data/podcast_index_client.dart';

/// Short secret strings kept on the device.
abstract interface class SecretStorage {
  Future<void> delete(String name);
  Future<String?> read(String name);
  Future<void> write(String name, String value);
}

/// Encrypted on the device: with a key of the Android Keystore, which never
/// leaves the phone's secure hardware; with the keyring (libsecret) on
/// Linux. Not in the phone's backups.
class DeviceSecretStorage implements SecretStorage {
  const DeviceSecretStorage();

  static const _storage = FlutterSecureStorage();

  @override
  Future<void> delete(String name) => _storage.delete(key: name);

  @override
  Future<String?> read(String name) => _storage.read(key: name);

  @override
  Future<void> write(String name, String value) =>
      _storage.write(key: name, value: value);
}

/// In memory only: tests.
class MemorySecretStorage implements SecretStorage {
  final values = <String, String>{};

  @override
  Future<void> delete(String name) async => values.remove(name);

  @override
  Future<String?> read(String name) async => values[name];

  @override
  Future<void> write(String name, String value) async => values[name] = value;
}

/// The user's own Podcast Index key and secret, entered in the settings and
/// kept in a [SecretStorage]. They are never in the app's code: anyone
/// with the APK could read them there. Without them, search uses Apple
/// only and Trending asks for them.
class PodcastIndexKeyStore extends ChangeNotifier {
  PodcastIndexKeyStore(this._storage);

  static const _keyName = 'podcast_index_key';
  static const _secretName = 'podcast_index_secret';

  final SecretStorage _storage;
  PodcastIndexCredentials? _credentials;

  /// The key and secret, null while none are entered.
  PodcastIndexCredentials? get credentials => _credentials;

  /// Forgets the key and secret.
  Future<void> clear() async {
    await _storage.delete(_keyName);
    await _storage.delete(_secretName);
    _credentials = null;
    notifyListeners();
  }

  /// Reads the stored key and secret. Storage that cannot be read (its
  /// Keystore key lost, after a restore to another phone) counts as none.
  Future<void> load() async {
    try {
      // Future.wait, not a record's wait: the error comes as it is, not in
      // a ParallelWaitError.
      final [key, secret] = await Future.wait([
        _storage.read(_keyName),
        _storage.read(_secretName),
      ]);
      final credentials = PodcastIndexCredentials(
        apiKey: key ?? '',
        apiSecret: secret ?? '',
      );
      _credentials = credentials.isConfigured ? credentials : null;
    } on PlatformException catch (e) {
      debugPrint('Podcast Index key not readable: ${e.message}');
      _credentials = null;
    }
    notifyListeners();
  }

  /// Keeps [apiKey] and [apiSecret], without the spaces around them.
  Future<void> save({required String apiKey, required String apiSecret}) async {
    final credentials = PodcastIndexCredentials(
      apiKey: apiKey.trim(),
      apiSecret: apiSecret.trim(),
    );
    if (!credentials.isConfigured) return clear();
    await _storage.write(_keyName, credentials.apiKey);
    await _storage.write(_secretName, credentials.apiSecret);
    _credentials = credentials;
    notifyListeners();
  }
}
