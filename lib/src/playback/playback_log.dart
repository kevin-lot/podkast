/// What the player does, written down to find why playback stops: see
/// [PlaybackLog].
library;

import 'dart:io';

import 'package:flutter/foundation.dart';

/// A log of the player's commands, states, errors and of the app's
/// lifecycle, one timestamped line each, kept in [path] (the last
/// [maxBytes] or so: the file before is kept as `<path>.1`). Exported from
/// the settings. Each line also goes to the system log (`adb logcat`),
/// prefixed with `PLAYBACK`.
class PlaybackLog {
  PlaybackLog(this.path, {this.maxBytes = 1 << 20, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// Kept in memory only: tests, and builds without a file.
  PlaybackLog.memory({DateTime Function()? clock})
    : path = null,
      maxBytes = 0,
      _clock = clock ?? DateTime.now;

  final String? path;
  final int maxBytes;
  final DateTime Function() _clock;

  /// The lines of a log kept in memory.
  final lines = <String>[];
  int _written = 0;

  /// Adds [event], timestamped to the millisecond.
  void add(String event) {
    final line = '${_clock().toIso8601String()} $event';
    debugPrint('PLAYBACK $event');
    final path = this.path;
    if (path == null) {
      lines.add(line);
      return;
    }
    try {
      _rotateIfFull(path);
      File(path)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('$line\n', mode: FileMode.append);
      _written += line.length + 1;
    } on FileSystemException catch (e) {
      debugPrint('Playback log not written: $e');
    }
  }

  /// The whole log, oldest first: the file before, then the current one.
  Future<String> read() async {
    final path = this.path;
    if (path == null) return lines.map((line) => '$line\n').join();
    final parts = <String>[];
    for (final file in [File('$path.1'), File(path)]) {
      if (file.existsSync()) parts.add(await file.readAsString());
    }
    return parts.join();
  }

  void _rotateIfFull(String path) {
    // The size is read once, then counted.
    if (_written == 0) {
      final file = File(path);
      _written = file.existsSync() ? file.lengthSync() : 0;
    }
    if (_written < maxBytes) return;
    File(path).renameSync('$path.1');
    _written = 0;
  }
}

/// `1:02:03`, `2:03`: a position in the log.
String logPosition(Duration position) {
  final hours = position.inHours;
  final minutes = position.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = position.inSeconds.remainder(60).toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
}
