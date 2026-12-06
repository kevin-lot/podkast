import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podkast/src/db/database.dart';
import 'package:podkast/src/library/backup.dart';
import 'package:podkast/src/library/settings.dart';
import 'package:podkast/src/library/subscriptions.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/fake_storage.dart';
import '../support/fixtures.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;
  late Directory folder;
  late MemorySettings settings;
  late String support;

  setUp(() async {
    db = memoryDatabase();
    folder = Directory.systemTemp.createTempSync('podkast_backup_');
    settings = MemorySettings();
    support = '${folder.path}/support';
    Directory(support).createSync();
    await SubscriptionStore(db).subscribe(dartPodcast);
    await settings.setBool('episodes.hidePlayed', true);
  });

  tearDown(() async {
    await db.close();
    folder.deleteSync(recursive: true);
  });

  Backups backupsOf(AppDatabase db) =>
      Backups(db: db, settings: settings, supportFolder: support);

  Future<File> export() =>
      backupsOf(db)
          .export('${folder.path}/Download', now: DateTime(2026, 12, 6));

  test('export writes the database with the choices', () async {
    final file = await export();

    expect(file.path, endsWith('/podkast-backup-2026-12-06.sqlite'));
    final copy = sqlite3.open(file.path);
    addTearDown(copy.close);
    expect(copy.select('SELECT * FROM subscriptions'), hasLength(1));
    expect(
      copy.select("SELECT value FROM podkast_backup WHERE key = 'format'"),
      [
        {'value': '$backupFormat'},
      ],
    );
  });

  test('a second export on the same day replaces the file', () async {
    await export();
    await export();
    expect(Directory('${folder.path}/Download').listSync(), hasLength(1));
  });

  test('a restore at the next start brings back the data', () async {
    final file = await export();
    await backupsOf(db).stageRestore(file.path);
    final restored = MemorySettings();
    await restored.setString('other', 'gone');

    expect(await applyPendingRestore(support, restored), isTrue);

    expect(await restored.getAll(), {'episodes.hidePlayed': true});
    expect(File('$support/restore-pending.sqlite').existsSync(), isFalse);
    final reopened = AppDatabase(
      NativeDatabase(File('$support/podkast.sqlite')),
    );
    addTearDown(reopened.close);
    final subscriptions = SubscriptionStore(reopened);
    await subscriptions.load();
    expect(subscriptions.isSubscribed(dartPodcast.feedUrl), isTrue);
    final tables = await reopened
        .customSelect(
          "SELECT name FROM sqlite_master WHERE name = 'podkast_backup'",
        )
        .get();
    expect(tables, isEmpty);
  });

  test('without a staged backup, the start changes nothing', () async {
    expect(await applyPendingRestore(support, settings), isFalse);
    expect(await settings.getAll(), {'episodes.hidePlayed': true});
  });

  test('a bad staged file is dropped, and the data stays', () async {
    File('$support/restore-pending.sqlite').writeAsStringSync('not sqlite');
    File('$support/podkast.sqlite').writeAsStringSync('current');

    expect(await applyPendingRestore(support, settings), isFalse);

    expect(File('$support/restore-pending.sqlite').existsSync(), isFalse);
    expect(File('$support/podkast.sqlite').readAsStringSync(), 'current');
    expect(await settings.getAll(), {'episodes.hidePlayed': true});
  });

  group('check', () {
    test('accepts a backup of an older schema', () async {
      final file = await export();
      final copy = sqlite3.open(file.path)..userVersion = 1;
      copy.close();
      expect(() => backupsOf(db).check(file.path), returnsNormally);
    });

    test('refuses a file that is not a database', () {
      final file = File('${folder.path}/notes.txt')..writeAsStringSync('hi');
      expect(
        () => backupsOf(db).check(file.path),
        throwsA(_message('Not a Podkast backup.')),
      );
    });

    test('refuses a database that is not a backup', () {
      final path = '${folder.path}/other.sqlite';
      sqlite3.open(path)
        ..execute('CREATE TABLE t (x)')
        ..close();
      expect(
        () => backupsOf(db).check(path),
        throwsA(_message('Not a Podkast backup.')),
      );
    });

    test('refuses a backup of a newer schema', () async {
      final file = await export();
      final copy = sqlite3.open(file.path)..userVersion = db.schemaVersion + 1;
      copy.close();
      expect(
        () => backupsOf(db).check(file.path),
        throwsA(_message(contains('newer Podkast'))),
      );
    });

    test('refuses a backup of a newer format', () async {
      final file = await export();
      sqlite3.open(file.path)
        ..execute(
          "UPDATE podkast_backup SET value = '${backupFormat + 1}' "
          "WHERE key = 'format'",
        )
        ..close();
      expect(
        () => backupsOf(db).check(file.path),
        throwsA(_message(contains('newer Podkast'))),
      );
    });

    test('a refused file is not staged', () async {
      final file = File('${folder.path}/notes.txt')..writeAsStringSync('hi');
      await expectLater(
        backupsOf(db).stageRestore(file.path),
        throwsA(isA<BackupException>()),
      );
      expect(File('$support/restore-pending.sqlite').existsSync(), isFalse);
    });
  });
}

Matcher _message(Object matcher) =>
    isA<BackupException>().having((e) => e.message, 'message', matcher);
