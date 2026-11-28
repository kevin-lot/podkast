/// Free space on the device: see [StorageSpace].
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// How much room is left where files are saved.
abstract interface class StorageSpace {
  /// Bytes available at [path] to the app; null when unknown.
  Future<int?> freeBytes(String path);
}

/// Android: `StatFs.availableBytes` (`MainActivity`). Linux: `df`.
class DeviceStorageSpace implements StorageSpace {
  const DeviceStorageSpace();

  static const _channel = MethodChannel('podkast/storage');

  @override
  Future<int?> freeBytes(String path) async {
    try {
      if (Platform.isAndroid) {
        return await _channel.invokeMethod<int>('freeBytes', {'path': path});
      }
      // The folder may not exist yet: its parent is on the same disk.
      var dir = Directory(path);
      while (!dir.existsSync() && dir.parent.path != dir.path) {
        dir = dir.parent;
      }
      final result = await Process.run('df', [
        '--output=avail',
        '-B1',
        dir.path,
      ]);
      if (result.exitCode != 0) return null;
      final lines = (result.stdout as String).trim().split('\n');
      return int.tryParse(lines.last.trim());
    } on Exception catch (e) {
      debugPrint('Free space unknown at $path: $e');
      return null;
    }
  }
}
