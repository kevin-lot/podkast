/// A full copy of Podkast's data in one file, to restore it on this phone or
/// on another one: see [Backups] and [applyPendingRestore].
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sqlite3/sqlite3.dart';

import '../db/database.dart';
import 'export_name.dart';
import 'settings.dart';

/// The version of the file layout. A change that an older app cannot read
/// increases it.
const backupFormat = 1;

/// The file of [AppDatabase.open], in the app's support folder.
const _databaseName = 'podkast.sqlite';
const _metaTable = 'podkast_backup';
const _pendingName = 'restore-pending.sqlite';

/// A file that this version of Podkast cannot restore. [message] is for the
/// user.
class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Writes backups, and gets a backup ready for the next start.
class Backups {
  Backups({
    required this._db,
    required this._settings,
    required this._supportFolder,
  });

  final AppDatabase _db;
  final Settings _settings;
  final String _supportFolder;

  /// Throws a [BackupException] when this version cannot restore the backup
  /// at [path].
  void check(String path) => _check(path, _db.schemaVersion);

  /// Writes `podkast-backup-<yyyy-mm-dd>.sqlite` in [folder]: the database
  /// and the small choices. The Podcast Index key stays out: it is a secret.
  Future<File> export(String folder, {DateTime? now}) async {
    final file = File(
      '$folder/${exportName('backup', 'sqlite', now ?? DateTime.now())}',
    );
    await file.parent.create(recursive: true);
    // VACUUM INTO refuses a file that exists.
    if (await file.exists()) await file.delete();
    await _db.customStatement('VACUUM INTO ?', [file.path]);
    final preferences = await _settings.getAll();
    final copy = sqlite3.open(file.path);
    try {
      copy.execute(
        'CREATE TABLE $_metaTable (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
      );
      final insert = copy.prepare(
        'INSERT INTO $_metaTable (key, value) VALUES (?, ?)',
      );
      insert
        ..execute(['format', '$backupFormat'])
        ..execute(['preferences', jsonEncode(preferences)])
        ..close();
    } finally {
      copy.close();
    }
    return file;
  }

  /// Checks the backup at [path], then copies it for [applyPendingRestore].
  Future<void> stageRestore(String path) async {
    check(path);
    final pending = '$_supportFolder/$_pendingName';
    // A copy cut short must not look like a backup at the next start.
    final part = await File(path).copy('$pending.part');
    await part.rename(pending);
  }
}

/// Puts a staged backup in place of the database and the choices. Call it
/// before the database opens. Returns whether it restored a backup.
Future<bool> applyPendingRestore(
  String supportFolder,
  Settings settings,
) async {
  final pending = File('$supportFolder/$_pendingName');
  if (!await pending.exists()) return false;
  try {
    final copy = sqlite3.open(pending.path);
    final Map<String, Object?> preferences;
    try {
      preferences = _readPreferences(copy);
      copy.execute('DROP TABLE $_metaTable');
    } finally {
      copy.close();
    }
    for (final suffix in const ['-journal', '-shm', '-wal']) {
      final side = File('$supportFolder/$_databaseName$suffix');
      if (await side.exists()) await side.delete();
    }
    await pending.rename('$supportFolder/$_databaseName');
    await settings.replaceAll(preferences);
    return true;
  } on Exception catch (e) {
    // A bad file must not stop every start: the data stays as it was.
    debugPrint('Restore failed: $e');
    if (await pending.exists()) await pending.delete();
    return false;
  }
}

void _check(String path, int schemaVersion) {
  final Database copy;
  try {
    copy = sqlite3.open(path, mode: OpenMode.readOnly);
  } on SqliteException {
    throw const BackupException('Not a Podkast backup.');
  }
  try {
    final format = _readFormat(copy);
    if (format == null) throw const BackupException('Not a Podkast backup.');
    if (format > backupFormat || copy.userVersion > schemaVersion) {
      throw const BackupException(
        'This backup comes from a newer Podkast. Update the app first.',
      );
    }
  } finally {
    copy.close();
  }
}

int? _readFormat(Database copy) {
  try {
    final rows = copy.select('SELECT value FROM $_metaTable WHERE key = ?', [
      'format',
    ]);
    if (rows.isEmpty) return null;
    return int.tryParse(rows.first['value'] as String);
  } on SqliteException {
    // Not a database, or a database without the table of a backup.
    return null;
  }
}

Map<String, Object?> _readPreferences(Database copy) {
  final rows = copy.select('SELECT value FROM $_metaTable WHERE key = ?', [
    'preferences',
  ]);
  if (rows.isEmpty) return const {};
  return (jsonDecode(rows.first['value'] as String) as Map)
      .cast<String, Object?>();
}
